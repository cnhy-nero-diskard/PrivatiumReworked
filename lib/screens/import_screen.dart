import 'package:material_ui/material_ui.dart';

import '../data/journal.dart';
import '../widgets/callout.dart';
import '../widgets/group.dart';
import '../widgets/list_page.dart';
import '../widgets/page_keys.dart';
import '../widgets/step_bar.dart';
import 'import_diaro_screen.dart';
import 'import_old_screen.dart';

/// Where to import from.
class ImportScreen extends StatelessWidget {
  const ImportScreen({super.key, required this.journal});

  final Journal journal;

  @override
  Widget build(BuildContext context) => ListPage(
    title: 'Import',
    children: [
      const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            StepBar(importSteps, current: 0),
            Text(
              'Nothing is added before you have seen what there is. You can '
              'import the same again later: only what is new is added.',
            ),
          ],
        ),
      ),
      Group(
        title: 'Where your entries are',
        children: [
          OpenRow(
            icon: Icons.folder_zip_outlined,
            title: 'From Diaro',
            text: 'Out of a backup or a CSV file',
            onOpen: () =>
                openPage(context, ImportDiaroScreen(journal: journal)),
          ),
          OpenRow(
            icon: Icons.cloud_outlined,
            title: 'From the old Privatium',
            text: 'Out of its Supabase project',
            onOpen: () => openPage(context, ImportOldScreen(journal: journal)),
          ),
        ],
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Callout(
          'If your entries went from Diaro to the old Privatium, start '
          'with Diaro. The old Privatium lost their times.',
        ),
      ),
    ],
  );
}
