import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}
