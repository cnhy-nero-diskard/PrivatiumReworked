import 'package:flutter/widgets.dart';

/// How long something may take to be written, before the app says that it failed
/// or quits without it. Storage that needs longer has stopped answering.
const patience = Duration(seconds: 15);

/// For a page that may have something to save before the app quits or someone
/// locks the journal.
///
/// Flutter asks everyone who listens for the app to quit, in the order they
/// came. The app itself was there first, and would lock before a page had saved
/// anything. So only the app listens, and has these pages save before it locks.
mixin QuitGuard<T extends StatefulWidget> on State<T> {
  static final _open = <QuitGuard<StatefulWidget>>{};

  /// Saves everything on the open pages. Returns why that failed, or null.
  static Future<String?> saveAll() async {
    for (final page in [..._open]) {
      if (await page.saveNow() case final problem?) return problem;
    }
    return null;
  }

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
