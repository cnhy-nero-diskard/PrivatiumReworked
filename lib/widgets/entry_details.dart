import 'package:material_ui/material_ui.dart';

import '../data/day.dart';
import '../data/entry.dart';
import '../data/journal_database.dart';
import 'chips.dart';
import 'dates.dart';
import 'folder_colors.dart';
import 'journal_theme.dart';
import 'moods.dart';
import 'page_keys.dart';
import 'tag_field.dart';

/// All that an entry or a quick note has next to its words: on one line what it
/// is, and below that, once someone wants to change it, the controls for it.
class EntryDetails extends StatefulWidget {
  const EntryDetails({
    super.key,
    required this.content,
    required this.folders,
    required this.tagNames,
    required this.tagText,
    required this.isOpen,
    required this.onOpen,
    required this.onChange,
    required this.onAddTag,
    required this.onNewFolder,
    this.isAtBottom = false,
    this.isShort = false,
  });

  /// What was typed for a tag, but not added yet.
  final TextEditingController tagText;

  final EntryContent content;

  /// All there are to choose from.
  final List<FolderRow> folders;

  /// The name of every tag, by its id.
  final Map<String, String> tagNames;

  /// Whether the controls are there.
  final bool isOpen;
  final ValueChanged<bool> onOpen;

  /// Called with what to do to the content, which can be another one by then.
  final void Function(EntryContent Function(EntryContent now) by) onChange;
  final ValueChanged<String> onAddTag;

  /// Makes a new folder, and returns its id. Null if it was cancelled.
  final Future<String?> Function() onNewFolder;

  /// Whether this is at the bottom of the page, so that it opens upwards.
  final bool isAtBottom;

  /// Whether what it is gets a single line, and leaves out what doesn't fit.
  final bool isShort;

  @override
  State<EntryDetails> createState() => _EntryDetailsState();
}

class _EntryDetailsState extends State<EntryDetails> {
  /// Around the controls, to know whether one of them has the focus.
  final _controls = FocusNode(canRequestFocus: false, skipTraversal: true);
  final _folderFocus = FocusNode();

  /// Where someone was writing when they opened this.
  FocusNode? _before;

  EntryContent get _content => widget.content;

  @override
  void didUpdateWidget(EntryDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen == oldWidget.isOpen) return;
    if (widget.isOpen) {
      _before = primaryFocus;
    } else if (_controls.hasFocus) {
      // To go on writing at the same place, once nothing in here has the focus.
      final before = _before;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (before?.context?.mounted ?? false) before!.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _controls.dispose();
    _folderFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final day = await pickDay(context, day: _content.day);
    if (day == null || !mounted) return;
    widget.onChange((now) => now.copyWith(day: day));
  }

  Future<void> _pickTime() async {
    final now = _content.time ?? ClockTime.of(DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
      initialEntryMode: isTouch(context)
          ? TimePickerEntryMode.dial
          : TimePickerEntryMode.input,
    );
    if (picked == null || !mounted) return;
    final time = ClockTime(picked.hour, picked.minute);
    widget.onChange((now) => now.copyWith(time: () => time));
  }

  void _setFolder(String? id) =>
      widget.onChange((now) => now.copyWith(folderId: () => id));

  Future<void> _newFolder() async {
    final id = await widget.onNewFolder();
    if (id != null && mounted) _setFolder(id);
  }

  FolderRow? get _folder => widget.folders
      .where((folder) => folder.id == _content.folderId)
      .firstOrNull;

  /// The tags that it has. One that is on its way from another device has no name
  /// yet.
  List<String> get _tagIds => [
    ..._content.tagIds.where(widget.tagNames.containsKey),
  ];

  /// All of it counts as part of the text, so that using it doesn't end the
  /// writing.
  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line(context),
        // What was typed for a tag is still there when it is opened again.
        Focus(
          focusNode: _controls,
          includeSemantics: false,
          child: ExcludeFocus(
            excluding: !widget.isOpen,
            child: Offstage(
              offstage: !widget.isOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.small),
                // Or a screen reader takes the name of the mood for a part of
                // the field for a tag.
                child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _dateTimeAndFolder(context),
                      MoodPicker(
                        mood: _content.mood,
                        onChanged: (mood) => widget.onChange(
                          (now) => now.copyWith(mood: () => mood),
                        ),
                      ),
                      _tags(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// Opens and closes the controls.
  Widget _line(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: widget.isOpen ? 'Hide details' : 'Show details',
      child: Semantics(
        button: true,
        expanded: widget.isOpen,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => widget.onOpen(!widget.isOpen),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            child: Padding(
              padding: const EdgeInsets.all(Gap.small),
              child: Row(
                spacing: Gap.small,
                children: [
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      child: widget.isOpen
                          ? const Text('Details')
                          : ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: widget.isShort
                                    ? _lineHeight(context)
                                    : double.infinity,
                              ),
                              child: _summary(context),
                            ),
                    ),
                  ),
                  Icon(
                    widget.isOpen == widget.isAtBottom
                        ? Icons.expand_more
                        : Icons.expand_less,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _lineHeight(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium!;
    final size = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    return size * style.height!;
  }

  Widget _summary(BuildContext context) => Wrap(
    clipBehavior: Clip.hardEdge,
    spacing: 12,
    runSpacing: Gap.tiny,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(dayText(context, _content.day)),
      if (_content.time case final time?) Text(timeText(context, time)),
      if (_folder case final folder?)
        _withIcon(FolderIcon(folder.color, size: 16), folder.name),
      if (_content.mood case final mood?)
        _withIcon(
          Icon(
            mood.icon,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          mood.label,
        ),
      for (final id in _tagIds) Text('#${widget.tagNames[id]}'),
    ],
  );

  Widget _withIcon(Widget icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: Gap.tiny,
    children: [
      icon,
      Flexible(child: Text(text)),
    ],
  );

  Widget _tags() {
    final shown = _tagIds;
    return TagField(
      controller: widget.tagText,
      names: [for (final id in shown) widget.tagNames[id]!],
      known: [...widget.tagNames.values],
      onAdd: widget.onAddTag,
      onRemove: (place) => widget.onChange(
        (now) => now.copyWith(
          tagIds: [...now.tagIds.where((id) => id != shown[place])],
        ),
      ),
    );
  }

  Widget _dateTimeAndFolder(BuildContext context) {
    final folder = _folder;
    return Chips(
      children: [
        ActionChip(
          tooltip: 'Change the date',
          avatar: const Icon(Icons.calendar_today_outlined),
          label: ChipText(dayText(context, _content.day), icons: 1),
          onPressed: _pickDay,
        ),
        if (_content.time case final time?)
          InputChip(
            tooltip: 'Change the time',
            avatar: const Icon(Icons.schedule),
            label: ChipText(timeText(context, time), icons: 2),
            onPressed: _pickTime,
            deleteButtonTooltipMessage: 'Remove the time',
            onDeleted: () =>
                widget.onChange((now) => now.copyWith(time: () => null)),
          )
        else
          ActionChip(
            avatar: const Icon(Icons.schedule),
            label: const ChipText('Add a time', icons: 1),
            onPressed: _pickTime,
          ),
        MenuAnchor(
          // Gets the focus back when the menu closes.
          childFocusNode: _folderFocus,
          menuChildren: [
            MenuItemButton(
              leadingIcon: const Icon(Icons.folder_off_outlined),
              onPressed: () => _setFolder(null),
              child: const Text('No folder'),
            ),
            for (final each in widget.folders)
              MenuItemButton(
                leadingIcon: FolderIcon(each.color),
                onPressed: () => _setFolder(each.id),
                child: Text(each.name),
              ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.create_new_folder_outlined),
              onPressed: _newFolder,
              child: const Text('New folder…'),
            ),
          ],
          builder: (context, menu, _) => ActionChip(
            focusNode: _folderFocus,
            tooltip: 'Change the folder',
            avatar: folder == null
                ? const Icon(Icons.folder_outlined)
                : FolderIcon(folder.color),
            label: ChipText(folder?.name ?? 'No folder', icons: 1),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
      ],
    );
  }
}
