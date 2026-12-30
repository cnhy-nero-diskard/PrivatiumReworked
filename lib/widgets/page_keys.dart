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

/// The tooltip of a button that [keys] do the same as, such as "Search (⌘F)".
/// Without the keys where there is nothing to press them on.
String withKeys(BuildContext context, String label, SingleActivator keys) {
  if (isTouch(context)) return label;
  final key = keys.trigger.keyLabel;
  return _isMac
      ? '$label (${keys.shift ? '⇧' : ''}⌘$key)'
      : '$label (Ctrl+${keys.shift ? 'Shift+' : ''}$key)';
}

/// Opens [page] in front of this one. Escape goes back from it, like the arrow
/// at its top.
Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) {
          // This asks the page first, which may have something to save.
          void goBack() => Navigator.of(context).maybePop();
          return PageKeys(
            keys: {backKeys: goBack},
            onEscape: goBack,
            child: page,
          );
        },
      ),
    );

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
  const EscapeToPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      DismissIntent: CallbackAction<DismissIntent>(
        onInvoke: (intent) {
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
