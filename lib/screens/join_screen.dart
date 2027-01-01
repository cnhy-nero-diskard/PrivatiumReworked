import 'package:material_ui/material_ui.dart';

import '../sync/sync.dart';
import '../vault/keyring.dart';
import '../vault/recovery_code.dart';
import '../vault/vault.dart';
import '../widgets/action_state.dart';
import '../widgets/narrow_page.dart';
import '../widgets/password_or_code.dart';
import '../widgets/private_text_field.dart';

/// Opens the journal that is in someone's Google Drive already. If there is one
/// on this device too, the two become one.
class JoinScreen extends StatefulWidget {
  const JoinScreen({
    super.key,
    required this.vault,
    required this.sync,
    required this.found,
  });

  final Vault vault;
  final Sync sync;
  final FoundJournal found;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen>
    with ActionState, PasswordOrCode {
  /// Not asked again while the page moves out of sight.
  late final _hasOwn = widget.vault.status != VaultStatus.empty;

  /// Of the journal on this device, if there is one.
  final _ownPassword = TextEditingController();

  @override
  void dispose() {
    _ownPassword.dispose();
    super.dispose();
  }

  @override
  Future<void> openWithPassword(String password) => widget.sync
      .joinWithPassword(widget.found, password, ownPassword: _ownPassword.text);

  @override
  Future<void> openWithRecoveryCode(RecoveryCode code) => widget.sync
      .joinWithRecoveryCode(widget.found, code, ownPassword: _ownPassword.text);

  @override
  String? say(Object error, StackTrace stack) =>
      error is WrongPassword && _hasOwn
      ? "That isn't the password of the other journal."
      : super.say(error, stack);

  @override
  Widget build(BuildContext context) => NarrowPage(
    appBar: AppBar(),
    picture: const PagePicture(Icons.cloud_outlined),
    title: _hasOwn
        ? 'There is another journal in your Google Drive'
        : 'Your journal is in your Google Drive',
    text: _hasOwn
        ? 'You can put the two together. Every entry is then on all your '
              'devices.\n\n'
              'The password and the recovery code of the one in Google Drive '
              'open both from then on. Those of the one on this device stop '
              'working.'
        : 'Open it with its password, the one from your other device.',
    children: [
      if (forgotPassword)
        Text(
          'Type the 24 words of ${_hasOwn ? "the other journal's" : 'its'} '
          'recovery code, in order. If that code was replaced, use the last '
          'one that was confirmed.',
        ),
      secretField(
        label: _hasOwn ? 'Password of the other journal' : 'Password',
        last: !_hasOwn,
      ),
      if (_hasOwn)
        PasswordField(
          controller: _ownPassword,
          label: 'Password of this journal',
          onDone: open,
        ),
      if (problem case final problem?) ProblemText(problem),
      ActionButton(
        label: _hasOwn ? 'Put them together' : 'Open',
        busy: busy,
        onPressed: open,
      ),
      switchButton(whose: _hasOwn ? 'the other' : 'your'),
    ],
  );
}
