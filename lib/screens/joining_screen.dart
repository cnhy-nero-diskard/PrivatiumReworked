import 'package:material_ui/material_ui.dart';

import '../widgets/narrow_page.dart';

/// Shown while the journal on this device becomes part of another one.
class JoiningScreen extends StatelessWidget {
  const JoiningScreen({super.key});

  @override
  Widget build(BuildContext context) => const NarrowPage(
    title: 'Putting your journals together',
    text: 'This only takes a moment.',
    children: [LinearProgressIndicator(semanticsLabel: 'Working')],
  );
}
