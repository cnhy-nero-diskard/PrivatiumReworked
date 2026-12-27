import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/row_focus.dart';

class _Row extends StatelessWidget {
  const _Row(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 50,
    child: TextButton(onPressed: () {}, child: Text(name)),
  );
}

void main() {
  /// A page with 100 rows, of which ten fit, and other buttons around them.
  Future<FocusNode> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final node = FocusNode();
    addTearDown(node.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              TextButton(onPressed: () {}, child: const Text('before')),
              Expanded(
                child: RowFocus<_Row>(
                  node: node,
                  child: ListView(
                    primary: true,
                    children: [
                      TextButton(onPressed: () {}, child: const Text('notice')),
                      for (var row = 0; row < 100; row++) _Row('$row'),
                    ],
                  ),
                ),
              ),
              TextButton(onPressed: () {}, child: const Text('after')),
            ],
          ),
        ),
      ),
    );
    return node;
  }

  /// The words on the button that has the focus.
  String? focused() {
    final button = primaryFocus?.context
        ?.findAncestorWidgetOfExactType<TextButton>();
    return (button?.child as Text?)?.data;
  }

  Future<void> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool shift = false,
    int times = 1,
  }) async {
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    for (var time = 0; time < times; time++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  }

  testWidgets('Tab stops only once at the rows, and comes back to the same', (
    tester,
  ) async {
    await open(tester);
    final stops = <String?>[];
    for (var time = 0; time < 5; time++) {
      await press(tester, LogicalKeyboardKey.tab);
      stops.add(focused());
    }
    expect(stops, ['before', 'notice', '0', 'after', 'before']);

    await press(tester, LogicalKeyboardKey.tab, times: 2);
    await press(tester, LogicalKeyboardKey.arrowDown, times: 3);
    expect(focused(), '3');
    await press(tester, LogicalKeyboardKey.tab);
    expect(focused(), 'after');
    await press(tester, LogicalKeyboardKey.tab, shift: true);
    expect(focused(), '3');
    await press(tester, LogicalKeyboardKey.tab, shift: true);
    expect(focused(), 'notice');
  });

  testWidgets('the arrow keys go through all rows, which scroll into view', (
    tester,
  ) async {
    final node = await open(tester);
    RowFocus.enter(node);
    await tester.pumpAndSettle();
    expect(focused(), '0');
    for (var row = 1; row < 100; row++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focused(), '$row');
      final place = tester.getRect(find.byType(ListView));
      expect(place.contains(tester.getCenter(find.text('$row'))), isTrue);
    }
    await press(tester, LogicalKeyboardKey.arrowUp, times: 99);
    expect(focused(), '0');
  });

  testWidgets('goes on from what is in view after the page is scrolled', (
    tester,
  ) async {
    final node = await open(tester);
    RowFocus.enter(node);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.pageDown, times: 3);
    expect(find.text('0'), findsNothing);
    final inView = [
      for (final row in tester.widgetList<_Row>(find.byType(_Row)))
        if (tester
            .getRect(find.byType(ListView))
            .contains(tester.getCenter(find.byWidget(row))))
          row.name,
    ];
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), inView.first);

    // The other way, and when Tab or something else enters the list.
    await press(tester, LogicalKeyboardKey.pageDown, times: 3);
    await press(tester, LogicalKeyboardKey.arrowUp);
    final last = int.parse(focused()!);
    expect(last, greaterThan(int.parse(inView.last)));
    await press(tester, LogicalKeyboardKey.pageDown, times: 3);
    primaryFocus!.unfocus();
    RowFocus.enter(node);
    await tester.pumpAndSettle();
    expect(int.parse(focused()!), greaterThan(last));
  });
}
