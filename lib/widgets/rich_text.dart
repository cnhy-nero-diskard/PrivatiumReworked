import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:material_ui/material_ui.dart';

import '../data/entry.dart';
import '../data/journal_database.dart';
import 'dialogs.dart';
import 'journal_theme.dart';
import 'page_keys.dart';

/// The text of an entry while it is being edited.
class RichTextController extends QuillController {
  /// Throws a [JournalUnreadable] if [body] isn't rich text.
  RichTextController(EntryBody body)
    : super(
        document: _documentOf(body),
        selection: const TextSelection.collapsed(offset: 0),
      );

  static Document _documentOf(EntryBody body) {
    try {
      return Document.fromJson(jsonDecode(body.delta) as List<Object?>);
    } catch (_) {
      // Quill's errors quote the text.
      throw const JournalUnreadable.value();
    }
  }

  EntryBody get body => EntryBody(
    delta: jsonEncode(document.toDelta().toJson()),
    text: words.trimRight(),
  );

  /// The text without its formatting.
  String get words => document.toPlainText();

  /// Near a web address, Quill puts the new text in front of the old one and
  /// then deletes the wrong part. So there the old text goes first.
  @override
  void replaceText(
    int index,
    int len,
    Object? data,
    TextSelection? textSelection, {
    bool ignoreFocus = false,
    bool shouldNotifyListeners = true,
  }) {
    if (len > 0 && data is String && data.isNotEmpty) {
      final text = document.toPlainText();
      final before = text.substring(0, index).split(_space).last;
      final after = text.substring(index).split(_space).first;
      if ('$before$data$after'.contains('://')) {
        document.delete(index, len);
        len = 0;
      }
    }
    super.replaceText(
      index,
      len,
      data,
      textSelection,
      ignoreFocus: ignoreFocus,
      // Part of what is overridden here, so it has to be passed on.
      // ignore: experimental_member_use
      shouldNotifyListeners: shouldNotifyListeners,
    );
  }

  /// What ends a web address for Quill. A tab doesn't.
  static final _space = RegExp('[ \n]');

  /// Pastes words, and nothing else. Only what was copied in an entry keeps its
  /// formatting.
  ///
  /// Quill would rather take HTML, but glues words together where a line of it
  /// ends. It also leaves the cursor in the wrong place after pasting over a
  /// selection.
  @override
  Future<bool> clipboardPaste({void Function()? updateEditor}) async {
    final copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (copied == null || copied.isEmpty) return false;
    final text = copied.replaceAll(RegExp(r'\r\n?'), '\n');
    final TextSelection(:start, :end) = selection;
    replaceText(
      start,
      end - start,
      copied == pastePlainText ? pasteDelta : text,
      null,
      // Only once the cursor is in the text again, which may be shorter now.
      shouldNotifyListeners: false,
    );
    updateSelection(
      TextSelection.collapsed(offset: start + text.length),
      ChangeSource.local,
    );
    updateEditor?.call();
    return true;
  }
}

/// Where the text of an entry is written. It grows with the text, inside the
/// page that [scrollController] scrolls.
class RichTextEditor extends StatelessWidget {
  const RichTextEditor({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.scrollController,
    this.isNote = false,
    this.autofocus = false,
  });

  final RichTextController controller;
  final FocusNode focusNode;
  final ScrollController scrollController;

  /// Whether this is a quick note. Those don't go with the font and the size that
  /// were chosen for entries.
  final bool isNote;

  /// Whether to start writing here right away.
  final bool autofocus;

  /// Shift and Tab go back to what is before the text, or out of a list one level.
  /// Quill mostly writes a tab for them too.
  KeyEventResult? _onBackTab(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event.logicalKey != LogicalKeyboardKey.tab ||
        !keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed) {
      return null;
    }
    if (event is! KeyUpEvent) {
      controller.getSelectionStyle().containsKey(Attribute.list.key)
          ? controller.indentSelection(false)
          : focusNode.previousFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final page = JournalStyle.of(context);
    final style = isNote ? page.forNotes : page;
    return EscapeToPage(
      child: QuillEditor(
        controller: controller,
        focusNode: focusNode,
        scrollController: scrollController,
        config: QuillEditorConfig(
          scrollable: false,
          autoFocus: autofocus,
          minHeight: 160,
          placeholder: 'Write something',
          customStyles: _styles(context, style),
          customShortcuts: {
            ..._withoutDialogs,
            // Quill keeps Escape to itself, but it is for the page. On a Mac it
            // first goes to the system, as from any text field: there it may only
            // be meant for an accent or a word that isn't finished. If this were
            // equal to Quill's own shortcut, that would replace it.
            const SingleActivator(
              LogicalKeyboardKey.escape,
              includeRepeats: false,
            ): defaultTargetPlatform == TargetPlatform.macOS
                ? const DoNothingAndStopPropagationTextIntent()
                : const DismissIntent(),
            leaveKeys: const NextFocusIntent(),
          },
          // ignore: experimental_member_use
          onKeyPressed: (event, _) => _onBackTab(event),
          customActions: {DismissIntent: _DismissMenu()},
          // Quill would open a link, on Android even inside the app. That only
          // ever talks to Google Drive. The first is for a click with Cmd or Ctrl
          // held down, the second for a long press.
          onLaunchUrl: (link) => _showLink(context, link),
          linkActionPickerDelegate: (context, link, _) =>
              _askAboutLink(context, link, canRemove: true),
          unknownEmbedBuilder: const _NotText(),
          // The only way to know what a box is for.
          // ignore: experimental_member_use
          customLeadingBlockBuilder: (line, config) => switch (config.enabled) {
            null => null,
            final isEnabled => _TickBox(
              line.toPlainText().trim(),
              isTicked: config.value,
              onChanged: isEnabled ? config.onCheckboxTap : null,
              text: style.prose,
            ),
          },
        ),
      ),
    );
  }
}

/// The box of a line in a checklist. The one that Quill has says nothing to a
/// screen reader, is hard to hit with a finger, and is next to the middle of
/// [words] that take several lines.
class _TickBox extends StatelessWidget {
  const _TickBox(
    this.words, {
    required this.isTicked,
    required this.onChanged,
    required this.text,
  });

  final String words;
  final bool isTicked;
  final ValueChanged<bool>? onChanged;

  /// The style of [words].
  final TextStyle text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fontSize = text.fontSize!;
    final shownSize = MediaQuery.textScalerOf(context).scale(fontSize);
    // The room for it doesn't grow with the text of the device.
    final size = min(shownSize, fontSize * 1.5);
    return MergeSemantics(
      child: Semantics(
        checked: isTicked,
        label: words,
        child: Material(
          type: MaterialType.transparency,
          // All that is next to the words, however many lines they take.
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: switch (onChanged) {
              null => null,
              final onChanged => () => onChanged(!isTicked),
            },
            child: Container(
              alignment: AlignmentDirectional.topEnd,
              padding: EdgeInsetsDirectional.only(end: fontSize / 2),
              child: SizedBox(
                height: shownSize * text.height!,
                child: Center(
                  widthFactor: 1,
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: isTicked ? colors.primary : null,
                      border: isTicked
                          ? null
                          : Border.all(color: colors.outline, width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: isTicked
                        ? Icon(Icons.check, size: size, color: colors.onPrimary)
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quill's shortcuts for a link, a picture and a search open windows of its own,
/// with text fields that aren't a PrivateTextField, or do nothing useful here.
///
/// The page may have a use for the keys of a search. Nothing in the editor knows
/// that intent, so they go on to there.
///
/// They are with Cmd on a Mac, where Ctrl+F moves the cursor in any text. Like
/// Quill, this looks only once at what it runs on.
final _withoutDialogs = {
  for (final key in [
    LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyG,
    LogicalKeyboardKey.keyF,
  ])
    SingleActivator(
      key,
      meta: _isMac,
      control: !_isMac,
    ): key == LogicalKeyboardKey.keyF
        ? const _PageIntent()
        : const DoNothingIntent(),
};

class _PageIntent extends Intent {
  const _PageIntent();
}

final _isMac = defaultTargetPlatform == TargetPlatform.macOS;

/// Closes the menu to copy and paste with. If it isn't open, this is for what is
/// around the editor.
class _DismissMenu extends ContextAction<DismissIntent> {
  @override
  Object? invoke(DismissIntent intent, [BuildContext? context]) {
    final editor = context!.findAncestorStateOfType<QuillRawEditorState>()!;
    // See EscapeToPage.endLetter.
    final TextRange(:isValid, :isCollapsed) = editor.composingRange.value;
    if (defaultTargetPlatform == TargetPlatform.macOS &&
        isValid &&
        !isCollapsed) {
      // The Mac only forgets about it with a new connection.
      editor
        ..closeConnectionIfNeeded()
        ..openConnectionIfNeeded();
      return null;
    }
    if (editor.selectionOverlay?.toolbar == null) {
      return Actions.invoke(editor.context, intent);
    }
    editor.hideToolbar();
    return null;
  }
}

/// Text that is made for reading, with headings a step up from it. Quill's own
/// styles have huge headings, and colors that can't be read on a dark page.
DefaultStyles _styles(BuildContext context, JournalStyle style) {
  final colors = Theme.of(context).colorScheme;
  final text = style.prose;
  final faint = text.copyWith(color: colors.onSurfaceVariant);

  DefaultTextBlockStyle block(
    TextStyle style, {
    double above = 0,
    double below = 0,
    BoxDecoration? box,
  }) => DefaultTextBlockStyle(
    style,
    HorizontalSpacing.zero,
    VerticalSpacing(above, below),
    VerticalSpacing.zero,
    box,
  );
  DefaultTextBlockStyle heading(double size) =>
      block(style.heading(size), above: 12, below: 4);
  // For text that says itself how large it is.
  TextStyle sized(double size) => TextStyle(fontSize: style.sizeOf(size));

  return DefaultStyles(
    paragraph: block(text),
    h1: heading(24),
    h2: heading(21),
    h3: heading(18),
    h4: heading(16),
    h5: heading(16),
    h6: heading(16),
    lists: DefaultListBlockStyle(
      text,
      HorizontalSpacing.zero,
      const VerticalSpacing(4, 4),
      VerticalSpacing.zero,
      null,
      null,
    ),
    leading: block(text),
    indent: block(text),
    align: block(text),
    quote: block(
      faint,
      above: 4,
      below: 4,
      box: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(width: 4, color: colors.outlineVariant),
        ),
      ),
    ),
    inlineCode: InlineCodeStyle(
      style: style.code,
      backgroundColor: colors.surfaceContainerHighest,
      radius: const Radius.circular(4),
    ),
    code: block(
      style.code,
      above: 4,
      below: 4,
      box: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
    ),
    link: TextStyle(
      color: colors.primary,
      decoration: TextDecoration.underline,
    ),
    placeHolder: block(faint),
    small: sized(12),
    sizeSmall: sized(10),
    sizeLarge: sized(18),
    sizeHuge: sized(22),
  );
}

Future<void> _showLink(BuildContext context, String link) async {
  final action = await _askAboutLink(context, link, canRemove: false);
  if (action == LinkMenuAction.copy) {
    await Clipboard.setData(ClipboardData(text: link));
  }
}

Future<LinkMenuAction> _askAboutLink(
  BuildContext context,
  String link, {
  required bool canRemove,
}) async =>
    await showSheet<LinkMenuAction>(
      context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(link, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            for (final (icon, label, action) in [
              (Icons.copy, 'Copy link', LinkMenuAction.copy),
              if (canRemove)
                (Icons.link_off, 'Remove link', LinkMenuAction.remove),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.of(context).pop(action),
              ),
          ],
        ),
      ),
    ) ??
    LinkMenuAction.none;

/// Stands in for a picture or anything else that isn't text. Entries never get
/// one here, but Quill throws an error if one is there and this isn't.
class _NotText extends EmbedBuilder {
  const _NotText();

  @override
  String get key => 'not-text';

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const Icon(Icons.broken_image_outlined, semanticLabel: 'Not text');
}

/// The formatting of a [RichTextEditor].
class RichTextToolbar extends StatelessWidget {
  const RichTextToolbar({super.key, required this.controller});

  final RichTextController controller;

  static const _buttons = [
    (Icons.format_bold, 'Bold', Attribute.bold),
    (Icons.format_italic, 'Italic', Attribute.italic),
    (Icons.format_underlined, 'Underline', Attribute.underline),
    (Icons.format_strikethrough, 'Strikethrough', Attribute.strikeThrough),
    (Icons.title, 'Heading', Attribute.h2),
    (Icons.text_fields, 'Smaller heading', Attribute.h3),
    (Icons.format_list_bulleted, 'Bulleted list', Attribute.ul),
    (Icons.format_list_numbered, 'Numbered list', Attribute.ol),
    (Icons.checklist, 'Checklist', Attribute.unchecked),
    (Icons.format_quote, 'Quote', Attribute.blockQuote),
  ];

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    // Counts as part of the editor, so that using it doesn't end the writing.
    // Tab skips it, as the keyboard has shortcuts for all these formats.
    child: FocusTraversalGroup(
      descendantsAreTraversable: false,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final style = controller.getSelectionStyle();
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo),
                  onPressed: controller.hasUndo ? controller.undo : null,
                ),
                IconButton(
                  tooltip: 'Redo',
                  icon: const Icon(Icons.redo),
                  onPressed: controller.hasRedo ? controller.redo : null,
                ),
                for (final (icon, name, format) in _buttons)
                  _toggle(icon, name, format, on: _isOn(format, style)),
                IconButton(
                  tooltip: 'Clear formatting',
                  icon: const Icon(Icons.format_clear),
                  onPressed: _clear,
                ),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _toggle(
    IconData icon,
    String name,
    Attribute<Object?> format, {
    required bool on,
  }) => IconButton(
    tooltip: name,
    icon: Icon(icon),
    isSelected: on,
    onPressed: () =>
        controller.formatSelection(on ? Attribute.clone(format, null) : format),
  );

  /// Takes everything off the selected text, also what came with pasted text and
  /// has no button here.
  void _clear() {
    final formats = {
      for (final style in controller.getAllSelectionStyles())
        ...style.attributes.values,
    };
    for (final format in formats) {
      controller.formatSelection(Attribute.clone(format, null));
    }
  }

  bool _isOn(Attribute<Object?> format, Style style) {
    final value = style.attributes[format.key]?.value;
    return value == format.value ||
        // A box that is ticked is still in a checklist.
        format == Attribute.unchecked && value == Attribute.checked.value;
  }
}
