import 'package:material_ui/material_ui.dart';

import '../widgets/narrow_page.dart';
import '../widgets/progress.dart';

/// Shown while the journal on this device becomes part of another one.
class JoiningScreen extends StatelessWidget {
  const JoiningScreen({super.key});

  @override
  Widget build(BuildContext context) => const NarrowPage(
    picture: PagePicture(Icons.merge),
    title: 'Putting your journals together',
    text: 'This only takes a moment.',
    children: [WorkingBar(label: 'Working')],
  );
}
