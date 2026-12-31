import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/callout.dart';
import '../widgets/narrow_page.dart';

/// Shown instead of setup when there is a journal without a usable keyring.enc.
/// Setting up again would replace the only thing that can open it.
class DamagedScreen extends StatelessWidget {
  const DamagedScreen({super.key, required this.vault});

  final Vault vault;

  @override
  Widget build(BuildContext context) => NarrowPage(
    picture: const PagePicture(Icons.key_off, isProblem: true),
    title: "Your journal can't be opened",
    text:
        'Its key file is missing or damaged. Your entries are still on this '
        'device, but nothing can read them without that file, so keep the app '
        'and its data. If you have a copy of the file, put it here and try '
        'again:',
    children: [
      Callout(vault.keyringPath, icon: Icons.folder_outlined),
      FilledButton(onPressed: vault.reload, child: const Text('Try again')),
    ],
  );
}
