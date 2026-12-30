import 'package:material_ui/material_ui.dart';

import '../data/journal.dart';
import '../widgets/journal_theme.dart';
import '../widgets/page_keys.dart';
import 'import_diaro_screen.dart';
import 'import_old_screen.dart';

/// Where to import from.
class ImportScreen extends StatelessWidget {
  const ImportScreen({super.key, required this.journal});

  final Journal journal;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Import')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: PageWidth.list),
        child: ListView(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Nothing is added before you have seen what there is. You can '
                'import the same again later: only what is new is added.\n\n'
                'If your entries went from Diaro to the old Privatium, start '
                'with Diaro. The old Privatium lost their times.',
              ),
            ),
            ListTile(
              title: const Text('From Diaro'),
              subtitle: const Text('Out of a backup or a CSV file'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  openPage(context, ImportDiaroScreen(journal: journal)),
            ),
            ListTile(
              title: const Text('From the old Privatium'),
              subtitle: const Text('Out of its Supabase project'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openPage(context, ImportOldScreen(journal: journal)),
            ),
          ],
        ),
      ),
    ),
  );
}
