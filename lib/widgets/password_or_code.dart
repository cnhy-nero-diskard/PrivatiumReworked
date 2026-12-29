import 'package:material_ui/material_ui.dart';

import '../vault/recovery_code.dart';
import 'action_state.dart';
import 'private_text_field.dart';

/// For a page that opens a journal with its password, or with its recovery code
/// for someone who has forgotten that.
mixin PasswordOrCode<T extends StatefulWidget> on ActionState<T> {
  final _password = TextEditingController();
  final _recoveryCode = TextEditingController();

  /// Whether it asks for the recovery code.
  bool forgotPassword = false;

  Future<void> openWithPassword(String password);
  Future<void> openWithRecoveryCode(RecoveryCode code);

  void open() => run(
    () async => forgotPassword
        ? await openWithRecoveryCode(RecoveryCode.parse(_recoveryCode.text))
        : await openWithPassword(_password.text),
  );

  void _switch() => setState(() {
    forgotPassword = !forgotPassword;
    problem = null;
  });

  @override
  void dispose() {
    _password.dispose();
    _recoveryCode.dispose();
    super.dispose();
  }

  /// If it isn't the [last] field of the page, Enter goes on to the next one.
  Widget secretField({
    String label = 'Password',
    bool autofocus = true,
    bool last = true,
  }) => forgotPassword
      ? PrivateTextField(
          key: const ValueKey('recovery code'),
          controller: _recoveryCode,
          label: 'Recovery code',
          lines: 5,
          autofocus: true,
          onDone: last ? open : null,
        )
      : PasswordField(
          key: const ValueKey('password'),
          controller: _password,
          label: label,
          autofocus: autofocus,
          onDone: last ? open : null,
        );

  /// [whose] is for a page that asks for more than one password.
  Widget switchButton({String whose = 'your'}) => TextButton(
    onPressed: busy ? null : _switch,
    child: Text(
      forgotPassword ? 'Use $whose password' : 'Forgot $whose password?',
    ),
  );
}
