import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/dialogs.dart';
import 'package:privatium/widgets/lock_cover.dart';

void main() {
  testWidgets('takes the focus from what opens in the same moment', (
    tester,
  ) async {
    var stays = 0;
    Future<void> show(Leaving? leaving, {bool more = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, page) => LockCover(
            leaving: leaving,
            onStay: () => stays++,
            onLeave: (_) {},
            child: page!,
          ),
          home: Scaffold(
            body: Column(
              children: [
                const TextField(autofocus: true),
                // As in a dialog, which has a focus of its own.
                if (more) const FocusScope(child: TextField(autofocus: true)),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await show(null);
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await show(Leaving(Goal.lock, problem: 'Full.'), more: true);
    expect(tester.testTextInput.hasAnyClients, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(stays, 1);

    // The page gets it back.
    await show(null, more: true);
    expect(tester.testTextInput.hasAnyClients, isTrue);
  });

  testWidgets('hides a sheet that is still on its way in, and brings it back', (
    tester,
  ) async {
    Leaving? leaving;
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, page) => StatefulBuilder(
          builder: (_, setState) {
            change = setState;
            return LockCover(
              leaving: leaving,
              onStay: () {},
              onLeave: (_) {},
              child: page!,
            );
          },
        ),
        home: const Scaffold(body: Text('An entry')),
      ),
    );
    final page = tester.element(find.text('An entry'));
    final sheet = showSheet<void>(
      page,
      builder: (_) => const TextField(autofocus: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    tester.testTextInput.enterText('Buy stamps');
    await tester.pump();
    final place = tester.getTopLeft(find.byType(TextField)).dy;

    change(() => leaving = Leaving(Goal.lock));
    // The very next frame, with the sheet halfway.
    await tester.pump();
    for (final secret in ['An entry', 'Buy stamps']) {
      expect(find.text(secret), findsNothing);
      expect(find.bySemanticsLabel(secret), findsNothing);
    }
    expect(tester.testTextInput.hasAnyClients, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Buy stamps'), findsNothing);

    change(() => leaving = null);
    await tester.pumpAndSettle();
    expect(find.text('Buy stamps'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(place));
    expect(tester.testTextInput.hasAnyClients, isTrue);
    Navigator.of(page).pop();
    await tester.pumpAndSettle();
    await sheet;
  });
}
