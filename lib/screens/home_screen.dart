import 'package:material_ui/material_ui.dart';

import '../data/columns.dart';
import '../data/entry_filter.dart';
import '../data/journal.dart';
import '../vault/vault.dart';
import '../widgets/biometrics.dart';
import '../widgets/entry_tile.dart';
import '../widgets/watched.dart';
import 'change_password_screen.dart';
import 'entry_screen.dart';
import 'folders_screen.dart';
import 'settings_screen.dart';
import 'tags_screen.dart';
import 'turn_on_biometrics_screen.dart';

/// The open journal: everything in it, the newest first.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.vault});

  final Vault vault;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _journal = Journal(widget.vault.database);
  late final _entries = _journal.watchEntries(
    const EntryFilter(),
    limit: 1000000,
  );

  Vault get _vault => widget.vault;

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _create(EntryKind kind) =>
      _open(EntryScreen.create(vault: _vault, journal: _journal, kind: kind));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Privatium'),
      actions: [
        IconButton(
          tooltip: 'Folders',
          icon: const Icon(Icons.folder_outlined),
          onPressed: () => _open(FoldersScreen(journal: _journal)),
        ),
        IconButton(
          tooltip: 'Tags',
          icon: const Icon(Icons.label_outline),
          onPressed: () => _open(TagsScreen(journal: _journal)),
        ),
        IconButton(
          tooltip: 'Lock',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => _vault.lock(byHand: true),
        ),
        IconButton(
          tooltip: 'Settings',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => _open(SettingsScreen(vault: _vault)),
        ),
      ],
    ),
    floatingActionButton: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 12,
      children: [
        FloatingActionButton.small(
          heroTag: EntryKind.quickNote,
          tooltip: 'New quick note',
          onPressed: () => _create(EntryKind.quickNote),
          child: const Icon(Icons.sticky_note_2_outlined),
        ),
        FloatingActionButton.extended(
          heroTag: EntryKind.entry,
          onPressed: () => _create(EntryKind.entry),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('New entry'),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Watched(
          _entries,
          builder: (context, entries) => ListView.builder(
            // The last one can be scrolled out from under the buttons.
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 144),
            itemCount: entries.isEmpty ? 2 : entries.length + 1,
            itemBuilder: (context, place) {
              if (place == 0) return _notices(context);
              if (entries.isEmpty) return _empty;
              final entry = entries[place - 1];
              return EntryTile(
                entry,
                key: ValueKey(entry.id),
                onTap: () => _open(
                  EntryScreen.open(
                    vault: _vault,
                    journal: _journal,
                    id: entry.id,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  static const _empty = Padding(
    padding: EdgeInsets.symmetric(vertical: 48, horizontal: 16),
    child: Text(
      'Your journal is open, and still empty.',
      textAlign: TextAlign.center,
    ),
  );

  /// What to do about the vault, if anything.
  Widget _notices(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      children: [
        if (_vault.unlockedWith == UnlockedWith.recoveryCode)
          Card.outlined(
            margin: const EdgeInsets.only(bottom: 16),
            child: ListTile(
              title: const Text('Forgot your password?'),
              subtitle: const Text(
                'You used your recovery code. Choose a new password so you '
                "don't need the code next time.",
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  _open(ChangePasswordScreen(vault: _vault, forgotten: true)),
            ),
          ),
        BiometricOffer(
          vault: _vault,
          onTurnOn: () => _open(TurnOnBiometricsScreen(vault: _vault)),
        ),
      ],
    ),
  );
}
