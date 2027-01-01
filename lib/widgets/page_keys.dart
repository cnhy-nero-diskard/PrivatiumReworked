import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Whether this is a device to tap on, and not one with a keyboard and a mouse.
bool isTouch(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

bool get _isMac => defaultTargetPlatform == TargetPlatform.macOS;

/// [key] together with Cmd on a Mac, and with Ctrl on anything else. Holding it
/// down counts once.
SingleActivator command(LogicalKeyboardKey key, {bool shift = false}) =>
    SingleActivator(
      key,
      meta: _isMac,
      control: !_isMac,
      shift: shift,
      includeRepeats: false,
    );

/// These lock the journal from every page and dialog.
SingleActivator get lockKeys => command(LogicalKeyboardKey.keyL);

/// These go back from any page, like Escape.
SingleActivator get backKeys => command(LogicalKeyboardKey.bracketLeft);

SingleActivator get searchKeys => command(LogicalKeyboardKey.keyF);
SingleActivator get entryKeys => command(LogicalKeyboardKey.keyN);
SingleActivator get noteKeys => command(LogicalKeyboardKey.keyN, shift: true);

/// These put a quick note in the journal, like Enter.
SingleActivator get doneKeys => command(LogicalKeyboardKey.enter);

/// These leave the text of an entry for what comes after it, as in other apps.
/// Tab alone writes something in there.
const leaveKeys = SingleActivator(LogicalKeyboardKey.tab, control: true);

/// These go into focus mode and out of it.
SingleActivator get focusKeys => command(LogicalKeyboardKey.keyF, shift: true);
SingleActivator get settingsKeys => command(LogicalKeyboardKey.comma);
SingleActivator get syncKeys => command(LogicalKeyboardKey.keyR);

/// These show what all the others are.
SingleActivator get shortcutsKeys => command(LogicalKeyboardKey.slash);

/// [keys] the way the system writes them, such as "⇧⌘N" or "Ctrl+Shift+N".
String keysText(SingleActivator keys) {
  final key = keys.trigger;
  if (!_isMac) {
    return [
      if (keys.control) 'Ctrl',
      if (keys.shift) 'Shift',
      _arrows[key] ?? key.keyLabel,
    ].join('+');
  }
  final name = switch (key) {
    // Not ↩, which a Mac shows as a colored picture.
    LogicalKeyboardKey.enter => '↵',
    LogicalKeyboardKey.escape => 'Esc',
    _ => _arrows[key] ?? key.keyLabel,
  };
  return [
    if (keys.control) '⌃',
    if (keys.shift) '⇧',
    if (keys.meta) '⌘',
    name,
  ].join();
}

final _arrows = {
  LogicalKeyboardKey.arrowUp: '↑',
  LogicalKeyboardKey.arrowDown: '↓',
};

/// The tooltip of a button that [keys] do the same as, such as "Search (⌘F)".
/// Without the keys where there is nothing to press them on.
String withKeys(BuildContext context, String label, SingleActivator keys) =>
    isTouch(context) ? label : '$label (${keysText(keys)})';

/// Opens [page] in front of this one, or in its place if it [replaces] that.
/// Escape goes back from it, like the arrow at its top.
Future<void> openPage(
  BuildContext context,
  Widget page, {
  bool replaces = false,
}) {
  final route = MaterialPageRoute<void>(
    builder: (context) {
      // This asks the page first, which may have something to save.
      void goBack() => Navigator.of(context).maybePop();
      return PageKeys(keys: {backKeys: goBack}, onEscape: goBack, child: page);
    },
  );
  final navigator = Navigator.of(context);
  return replaces ? navigator.pushReplacement(route) : navigator.push(route);
}

/// The [keys] that work anywhere on a page, whatever has the focus.
class PageKeys extends StatelessWidget {
  const PageKeys({
    super.key,
    required this.keys,
    required this.onEscape,
    this.focus,
    required this.child,
  });

  final Map<ShortcutActivator, VoidCallback> keys;

  /// Called for Escape, unless something nearer has a use for it, such as a menu
  /// that is open.
  final VoidCallback onEscape;

  /// What has the focus when nothing on the page does.
  final FocusScopeNode? focus;
  final Widget child;

  static const _escape = SingleActivator(
    LogicalKeyboardKey.escape,
    includeRepeats: false,
  );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_escape.accepts(event, HardwareKeyboard.instance) ||
        _isWanted(primaryFocus!.context!)) {
      return KeyEventResult.ignored;
    }
    onEscape();
    return KeyEventResult.handled;
  }

  /// Whether something around [context] wants to be dismissed. If there is
  /// nothing, Flutter would still ask the [Scaffold], which then says no.
  static bool _isWanted(BuildContext context) =>
      Actions.maybeFind<DismissIntent>(context)
          ?.isEnabled(const DismissIntent()) ??
      false;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: keys,
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      // The focus of the route itself is around all of this, so the keys would
      // not get here from there.
      child: FocusScope(node: focus, autofocus: true, child: child),
    ),
  );
}

/// Goes around what gets Escape first and may pass it on, such as a text field.
/// If nothing else wants it then, it is for the [PageKeys].
class EscapeToPage extends StatelessWidget {
  const EscapeToPage({super.key, this.endLetter, required this.child});

  /// Ends a letter that is only half typed, such as the accent of an é, and says
  /// whether there was one. Escape was for that then: a Mac passes it on all the
  /// same.
  final bool Function()? endLetter;
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      DismissIntent: CallbackAction<DismissIntent>(
        onInvoke: (intent) {
          if (_isMac && (endLetter?.call() ?? false)) return null;
          if (PageKeys._isWanted(context)) {
            return Actions.invoke(context, intent);
          }
          context.findAncestorWidgetOfExactType<PageKeys>()?.onEscape();
          return null;
        },
      ),
    },
    child: child,
  );
}
