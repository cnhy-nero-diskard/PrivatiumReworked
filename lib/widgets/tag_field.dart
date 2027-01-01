import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'chips.dart';
import 'page_keys.dart';
import 'private_text_field.dart';

/// The tags of an entry, and a field to add one. While typing, it suggests the
/// tags there are.
class TagField extends StatefulWidget {
  const TagField({
    super.key,
    required this.controller,
    required this.names,
    required this.known,
    required this.onAdd,
    required this.onRemove,
  });

  /// What was typed for a tag, but not added yet. Kept by the caller, so that
  /// it is still there when the field is built again in another place, and so
  /// that the caller can add it before leaving.
  final TextEditingController controller;

  /// The tags the entry has.
  final List<String> names;

  /// Every tag there is.
  final List<String> known;

  /// Called with a name from [known] or a new one.
  final ValueChanged<String> onAdd;

  /// Called with the place in [names].
  final ValueChanged<int> onRemove;

  @override
  State<TagField> createState() => _TagFieldState();
}

class _TagFieldState extends State<TagField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// What was typed, or the tag there is by that name, and then the other tags
  /// that start with it or have it in them. So Enter always takes what was
  /// typed, and the arrow keys or a tap take a suggestion.
  Iterable<String> _suggestions(TextEditingValue typed) {
    final name = typed.text.trim();
    if (name.isEmpty) return const [];
    final key = name.toLowerCase();
    final starting = <String>[];
    final others = <String>[];
    String? same;
    for (final tag in widget.known) {
      final place = tag.toLowerCase().indexOf(key);
      if (place == 0 && tag.length == name.length) {
        same = tag;
      } else if (place >= 0 && !widget.names.contains(tag)) {
        (place == 0 ? starting : others).add(tag);
      }
    }
    return [same ?? name, ...starting, ...others];
  }

  void _add(String name) {
    // Not right now: RawAutocomplete doesn't notice changes while it is telling
    // about a choice, and would suggest the same again later.
    scheduleMicrotask(widget.controller.clear);
    _focus.requestFocus();
    if (!widget.names.contains(name)) widget.onAdd(name);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.names.isNotEmpty)
        Chips(
          children: [
            for (final (place, name) in widget.names.indexed)
              InputChip(
                label: ChipText(name, icons: 1),
                deleteButtonTooltipMessage: 'Remove tag $name',
                onDeleted: () => widget.onRemove(place),
              ),
          ],
        ),
      EscapeToPage(
        child: RawAutocomplete<String>(
          textEditingController: widget.controller,
          focusNode: _focus,
          optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
          optionsBuilder: _suggestions,
          onSelected: _add,
          fieldViewBuilder: (context, controller, focus, submit) =>
              PrivateTextField(
                controller: controller,
                focusNode: focus,
                label: 'Add a tag',
                words: true,
                capitals: false,
                plain: true,
                onDone: submit,
              ),
          optionsViewBuilder: (context, select, options) =>
              _Suggestions(options, known: widget.known, onSelected: select),
        ),
      ),
    ],
  );
}

class _Suggestions extends StatelessWidget {
  const _Suggestions(
    this.names, {
    required this.known,
    required this.onSelected,
  });

  final Iterable<String> names;
  final List<String> known;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final highlighted = AutocompleteHighlightedOption.of(context);
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320, maxHeight: 220),
        child: SingleChildScrollView(
          child: Column(
            children: [
              for (final (place, name) in names.indexed)
                Builder(
                  builder: (context) {
                    if (place == highlighted) _show(context);
                    return ListTile(
                      dense: true,
                      selected: place == highlighted,
                      leading: Icon(
                        known.contains(name) ? Icons.label_outline : Icons.add,
                      ),
                      title: Text(
                        known.contains(name) ? name : 'New tag “$name”',
                      ),
                      onTap: () => onSelected(name),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Scrolls to a suggestion that the arrow keys have reached.
  void _show(BuildContext suggestion) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (suggestion.mounted) {
          Scrollable.ensureVisible(suggestion, alignment: 0.5);
        }
      });
}
