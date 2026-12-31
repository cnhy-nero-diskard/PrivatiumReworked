import 'package:material_ui/material_ui.dart';

import '../vault/vault.dart';
import '../widgets/narrow_page.dart';
import '../widgets/new_password_form.dart';
import '../widgets/one_line.dart';

class ChangePasswordScreen extends StatelessWidget {
  const ChangePasswordScreen({
    super.key,
    required this.vault,
    this.forgotten = false,
  });

  final Vault vault;

  /// Whether the recovery code was used, so the old password isn't needed.
  final bool forgotten;

  @override
  Widget build(BuildContext context) {
    void close() {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your new password works from now on.')),
      );
      Navigator.of(context).pop();
    }

    return NarrowPage(
      appBar: AppBar(title: const OneLine('Change password')),
      picture: const PagePicture(Icons.password),
      text: forgotten
          ? 'You opened your journal with your recovery code, so the old '
                'password is not needed. Your recovery code stays the same.'
          : 'Your recovery code stays the same.',
      children: [
        if (forgotten)
          NewPasswordForm(
            button: 'Change password',
            choose: (next) async {
              await vault.replaceForgottenPassword(next);
              close();
            },
          )
        else
          NewPasswordForm(
            button: 'Change password',
            change: ({required current, required next}) async {
              await vault.changePassword(current: current, next: next);
              close();
            },
          ),
      ],
    );
  }
}
