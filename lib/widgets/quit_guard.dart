import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// How long something may take to be written, before the app says that it failed
/// or quits without it. Storage that needs longer has stopped answering.
const patience = Duration(seconds: 15);

/// For a page that may have something to save, or to ask, before the app quits
/// or someone locks the journal.
///
/// Flutter asks everyone who listens for the app to quit, in the order they
/// came. The app itself was there first, and would lock before a page had its
/// say. So only the app listens, and asks these pages before it locks.
mixin QuitGuard<T extends StatefulWidget> on State<T> {
  static final _open = <QuitGuard<StatefulWidget>>{};

  /// Asks the open pages one by one, until one says no. To [hide] them, they are
  /// covered from the start, and all there is to see is what they ask.
  static Future<bool> askAll({bool hide = false}) async {
    for (final page in [..._open]) {
      if (!await (hide ? page._canQuitHidden() : page.canQuit())) return false;
    }
    return true;
  }

  /// Whether the app can quit or lock, as far as this page is concerned.
  Future<bool> canQuit();

  Future<bool> _canQuitHidden() async {
    final page = ModalRoute.of(context)!;
    // On its way out, with another one in front already.
    if (!page.isActive) return canQuit();
    final navigator = page.navigator!
      // Also closes a question that was open. If it still matters, this asks it
      // again.
      ..popUntil((route) => route == page);
    final cover = PageRouteBuilder<void>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) =>
          const PopScope(canPop: false, child: Scaffold()),
    );
    unawaited(navigator.push(cover));
    final answer = await canQuit();
    if (!answer && cover.isActive) navigator.removeRoute(cover);
    return answer;
  }

  @override
  void initState() {
    super.initState();
    _open.add(this);
  }

  @override
  void dispose() {
    _open.remove(this);
    super.dispose();
  }
}
