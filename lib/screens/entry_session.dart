import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/entry.dart';
import '../data/entry_draft.dart';
import '../data/ids.dart';
import '../data/journal.dart';
import '../data/journal_database.dart';
import '../vault/drafts.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/dialogs.dart';
import '../widgets/quit_guard.dart';
import '../widgets/rich_text.dart';

/// What has become of the last changes.
enum SaveState {
  /// Nothing is in the journal, and nothing should be.
  blank(''),
  saving('Saving…'),
  saved('Saved'),
  failed('Not saved');

  const SaveState(this.label);

  final String label;
}

/// Writes one entry or quick note, however it looks on the screen. There is only
/// ever one of these for each, and it goes along when a note becomes an entry.
///
/// There is no button to save. Changes are saved by themselves a moment later,
/// and at once when the page is left, when the app goes to the background and
/// when the journal locks.
mixin EntrySession<T extends StatefulWidget> on ActionState<T>, QuitGuard<T>
    implements DraftPage {
  /// How long a change may wait, so that writing isn't one save per letter.
  static const _pause = Duration(seconds: 2);

  Vault get vault;
  Journal get journal;
  String get id;

  /// Whether the journal doesn't have it yet.
  bool get isNew;

  /// What it said when the page was opened, and the stamp of that version.
  EntryContent get opened;
  String? get openedStamp;

  /// The text of [opened], as it is being edited.
  RichTextController get body;

  /// The names of the tags there are, by their id.
  Map<String, String> get knownTagNames;

  /// Called with what another device has made of the entry, or with null if it
  /// was deleted there. That is only while nobody is changing it here.
  void showElsewhere(EntryVersion? version);

  /// Takes the page away. Everything is saved by then, or given up.
  void close();

  /// What is on the page, except for the title and the text.
  late EntryContent _rest = opened;
  EntryContent get content => _rest;

  /// The names of the tags that were made here, by their id. The journal gets
  /// them together with the entry, so that leaving can't come in between.
  final newTags = <String, String>{};
  late final title = TextEditingController(text: opened.title);
  late String _lastTitle;

  /// What was typed for a tag, but not added yet. It is kept here, with the
  /// title, so that it is still there when the editor is built again in
  /// another place, and so that [addTypedTag] can add it before the page is
  /// left.
  late final tagText = TextEditingController();

  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<Object?> _bodyChanges;
  late final StreamSubscription<Object?> _versions;

  /// What the journal has, the way this page writes it, and its stamp.
  EntryContent? _stored;
  late String? _stamp = openedStamp;
  Timer? _saveSoon;
  int _writes = 0;
  bool _unsaved = false;
  bool _deleted = false;

  /// Whether the last save failed. Other problems, such as a failed delete,
  /// also land in [problem] but say nothing about saving.
  bool _saveFailed = false;

  /// Whether it is being asked if the entry should be deleted. That is about what
  /// is on the page, so nothing else takes its place meanwhile.
  bool _askingToDelete = false;

  bool get isNote => _rest.kind == EntryKind.quickNote;
  bool get isUnsaved => _unsaved;

  /// Whether a tag was typed, but not added yet. A blank field is nothing.
  bool get hasTypedTag => tagText.text.trim().isNotEmpty;

  /// Whether [hasTypedTag] last changed, so that only that rebuilds the page:
  /// what is in the field itself needs no frame.
  bool _hadTypedTag = false;

  void _onTagText() {
    if (hasTypedTag == _hadTypedTag) return;
    _hadTypedTag = hasTypedTag;
    if (mounted) setState(() {});
    // While a tag was typed, a change from another device had to wait, and
    // nothing looked for it again. Now that the field is blank, it may show:
    // [_follow] itself waits if anything else is unsaved here.
    if (!hasTypedTag) unawaited(_follow());
  }

  /// Whether there is something to delete. A new entry that says nothing isn't
  /// there.
  bool get isThere => _stored != null || _unsaved;

  SaveState get saveState => switch ((_unsaved, _saveFailed, _stored)) {
    (true, false, _) => SaveState.saving,
    (true, true, _) => SaveState.failed,
    (false, _, _?) => SaveState.saved,
    (false, _, null) => SaveState.blank,
  };

  /// What the journal should have: what is on the page now, or nothing. A new
  /// entry is only in there while it says something.
  EntryContent? get _wanted {
    final content = _rest.copyWith(title: title.text, body: body.body);
    return _deleted || isNew && content.isBlank ? null : content;
  }

  @override
  void initState() {
    super.initState();
    if (!isNew) _stored = _wanted;
    _lastTitle = title.text;
    tagText.addListener(_onTagText);
    title.addListener(() {
      // It also calls when only the cursor moves.
      if (title.text == _lastTitle) return;
      _lastTitle = title.text;
      _changed();
    });
    _bodyChanges = body.changes.listen((_) => _changed());
    _versions = journal
        .watchStamp(id)
        .listen((_) => _follow(), onError: (_, _) {});
    _lifecycle = AppLifecycleListener(onInactive: save);
    vault
      ..addListener(_onVaultChange)
      ..addPage(this);
  }

  @override
  void dispose() {
    vault
      ..removeListener(_onVaultChange)
      ..removePage(this);
    _lifecycle.dispose();
    _saveSoon?.cancel();
    _bodyChanges.cancel();
    _versions.cancel();
    title.dispose();
    tagText.removeListener(_onTagText);
    tagText.dispose();
    super.dispose();
  }

  @override
  Map<String, Object?>? get draft {
    final typedTag = _typedTag;
    final wanted = _wanted;
    // A tag only typed counts too, although it isn't in [_rest] yet. A new
    // entry that says nothing else then has that tag, and nothing else.
    final base = wanted ?? _rest.copyWith(title: title.text, body: body.body);
    final content = typedTag == null
        ? wanted
        : base.copyWith(tagIds: [...base.tagIds, typedTag.id]);
    // What is being saved right now may still fail.
    if (_writes == 0 && content == _stored) return null;
    return EntryDraft(
      id: id,
      content: content,
      newTags: {
        ...newTags,
        if (typedTag case final tag? when tag.isNewTag) tag.id: tag.name,
      },
      madeFrom: _stamp,
    ).toJson();
  }

  Future<bool>? _lastSave;

  @override
  Future<bool> get lastSave => _lastSave ?? Future.value(false);

  /// The vault tells this before it closes the file, which then waits for what
  /// is being saved.
  void _onVaultChange() {
    if (vault.status != VaultStatus.unlocked) _lastSave ??= _saveAndClose();
  }

  /// Like [save], for when the page is about to go. It says whether everything
  /// is in the journal, and takes as long as that needs.
  Future<bool> _saveAndClose() async {
    addTypedTag();
    _saveSoon?.cancel();
    _saveSoon = null;
    final wanted = _wanted;
    if (_writes == 0 && wanted == _stored) return true;
    try {
      await _write(wanted);
      return true;
    } catch (error, stack) {
      // Without its message, which can quote the entry.
      debugPrint('${error.runtimeType}\n$stack');
      return false;
    }
  }

  /// Changes something else than the title and the text.
  void change(EntryContent Function(EntryContent now) by) {
    setState(() => _rest = by(_rest));
    _changed();
  }

  /// The name of every tag, by its id. The journal has [known].
  Map<String, String> tagNames(Iterable<TagRow> known) => {
    ...newTags,
    for (final tag in known) tag.id: tag.name,
  };

  /// Adds the tag called [name], which is a new one if it isn't in [names].
  void addTag(String name, {required Map<String, String> names}) {
    final known = names.entries.where((tag) => tag.value == name);
    final id = known.firstOrNull?.key ?? newRecordId();
    if (known.isEmpty) newTags[id] = name;
    change((now) => now.copyWith(tagIds: [...now.tagIds, id]));
  }

  /// The tag typed in [tagText], as Enter would add it: the tag there is by
  /// that name, however it was typed, or a new one. Null if it is blank, if
  /// the entry has it already, or if it is being deleted. Saying what it is
  /// changes nothing, so that [draft] can keep it too.
  ({String id, String name, bool isNewTag})? get _typedTag {
    final typed = tagText.text.trim();
    if (typed.isEmpty || _deleted) return null;
    final names = knownTagNames;
    final name =
        names.values
            .where((tag) => tag.toLowerCase() == typed.toLowerCase())
            .firstOrNull ??
        typed;
    if (_rest.tagIds.any((id) => names[id] == name)) return null;
    final known = names.entries.where((tag) => tag.value == name);
    final id = known.firstOrNull?.key;
    return (id: id ?? newRecordId(), name: name, isNewTag: id == null);
  }

  /// Adds the tag that was typed in [tagText], as Enter does. Nothing if it is
  /// blank, or the entry has it already. Called before the page is left and
  /// before a note becomes an entry, so that what was typed is not lost by
  /// going away.
  void addTypedTag() {
    final tag = _typedTag;
    tagText.clear();
    if (tag == null) return;
    if (tag.isNewTag) newTags[tag.id] = tag.name;
    if (!mounted) {
      // The page is already going, such as after Back popped it. What will be
      // saved is still changed, without rebuilding anything.
      _rest = _rest.copyWith(tagIds: [..._rest.tagIds, tag.id]);
      return;
    }
    change((now) => now.copyWith(tagIds: [...now.tagIds, tag.id]));
  }

  void _changed() {
    _saveSoon ??= Timer(_pause, save);
    // A problem that isn't a failed save, such as a failed delete, is history
    // once there is a next change to save. Clearing it keeps the page from
    // saying "Not saved" before that save is even tried.
    final clearsProblem = !_saveFailed && problem != null;
    if (!_unsaved || clearsProblem) {
      setState(() {
        _unsaved = true;
        if (clearsProblem) problem = null;
      });
    }
  }

  /// Saves what is on the page. It starts right away, before anything else gets
  /// a turn.
  Future<void> save() async {
    _saveSoon?.cancel();
    _saveSoon = null;
    final wanted = _wanted;
    // During another write, what the journal has is about to change.
    if (_writes > 0 || wanted != _stored) {
      var failed = false;
      await attempt(() async {
        try {
          await _write(wanted).timeout(patience);
        } catch (_) {
          failed = true;
          rethrow;
        }
      });
      if (mounted) setState(() => _saveFailed = failed);
    } else if (mounted && _saveFailed && wanted == _stored) {
      // What is on the page is what the journal has again, such as after
      // typing it back. The failure is no longer about anything unsaved.
      setState(() {
        _saveFailed = false;
        problem = null;
      });
    }
    // More may have been typed in the meantime. That has a timer of its own.
    if (mounted) setState(() => _unsaved = _wanted != _stored);
    await _follow();
  }

  Future<void> _write(EntryContent? content) async {
    _writes++;
    try {
      _stamp = content == null
          ? await journal.deleteEntry(id, madeFrom: _stamp)
          : await journal.saveEntry(
              id,
              content,
              newTags: newTags,
              madeFrom: _stamp,
            );
      _stored = content;
    } finally {
      _writes--;
    }
    // It can take so long that the page has said it failed.
    if (mounted &&
        _unsaved &&
        (problem != null || _saveFailed) &&
        _wanted == _stored) {
      setState(() {
        _unsaved = false;
        _saveFailed = false;
        problem = null;
      });
    }
  }

  /// Shows what another device has made of the entry, if it has changed. If
  /// something is being changed here too, that goes on, and saving it keeps what
  /// the other one says as a copy. While the page is leaving, it does not show
  /// either: leaving empties the tag field first, and that looks for a change
  /// from elsewhere right away. Showing it then would put a new editor in the
  /// old one's place, and the close that follows would find nothing to close.
  Future<void> _follow() async {
    bool isBusy() =>
        !mounted ||
        _askingToDelete ||
        _leaving != null ||
        _writes > 0 ||
        _wanted != _stored ||
        hasTypedTag;
    if (isBusy()) return;
    final EntryVersion? version;
    try {
      version = await journal.readEntry(id);
    } catch (_) {
      return; // Such as when it locks. What is on the page is still right.
    }
    // If it isn't there, that is news only if this page hasn't deleted it.
    final isNews = version == null ? _stored != null : version.stamp != _stamp;
    if (!isBusy() && isNews) showElsewhere(version);
  }

  @override
  Future<String?> saveNow() async {
    // Again if more was typed while it was being saved. A tag still in its
    // field is typed too, and is added first: it is part of what is saved.
    do {
      addTypedTag();
      await save();
    } while (mounted && (_unsaved || hasTypedTag) && problem == null);
    return mounted && (_unsaved || hasTypedTag) ? problem : null;
  }

  /// Going on right now, however often it is asked for meanwhile.
  Future<bool>? _leaving;

  /// Whether this may go. It may once everything is saved, or if someone gives up
  /// on what can't be.
  Future<bool> leave() =>
      _leaving ??= _finish().whenComplete(() => _leaving = null);

  Future<bool> _finish() async {
    addTypedTag();
    final problem = await saveNow();
    if (problem == null || !mounted) return true;
    return confirm(
      context,
      title: 'Leave without saving?',
      text: '$problem\n\nIf you leave now, your last changes are lost.',
      yes: 'Leave',
      isDestructive: true,
      no: 'Stay',
    );
  }

  /// Deletes it, after a question.
  Future<void> delete() async {
    _askingToDelete = true;
    final sure = await confirm(
      context,
      title: isNote ? 'Delete this note?' : 'Delete this entry?',
      text: "It can't be brought back.",
      yes: 'Delete',
      isDestructive: true,
    );
    _askingToDelete = false;
    if (!mounted) return;
    if (!sure) return _follow();
    await run(() async {
      _deleted = true;
      try {
        await _write(null);
      } catch (_) {
        _deleted = false;
        rethrow;
      }
      close();
    });
  }
}
