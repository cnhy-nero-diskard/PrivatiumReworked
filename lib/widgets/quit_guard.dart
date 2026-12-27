import 'package:flutter/widgets.dart';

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

  /// Asks the open pages one by one, until one says no.
  static Future<bool> askAll() async {
    for (final page in [..._open]) {
      if (!await page.canQuit()) return false;
    }
    return true;
  }

  /// Saves everything on the open pages, without asking anything. Returns why
  /// that failed, or null.
  static Future<String?> saveAll() async {
    for (final page in [..._open]) {
      if (await page.saveNow() case final problem?) return problem;
    }
    return null;
  }

  /// Whether the app can quit, as far as this page is concerned.
  Future<bool> canQuit();

  /// Saves everything on this page. Returns why that failed, or null.
  Future<String?> saveNow();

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
