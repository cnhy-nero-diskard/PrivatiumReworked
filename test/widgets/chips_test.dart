import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/chips.dart';
import 'package:privatium/widgets/journal_theme.dart';

void main() {
  const icon = Icon(Icons.folder);

  /// One of each kind, with a long name in it.
  List<Widget> chips(String name) => [
    FilterChip(label: ChipText(name), onSelected: (_) {}),
    ActionChip(avatar: icon, label: ChipText(name, icons: 1), onPressed: () {}),
    InputChip(avatar: icon, label: ChipText(name, icons: 2), onDeleted: () {}),
  ];

  Future<void> show(
    WidgetTester tester,
    List<Widget> chips, {
    required double width,
    required double textScale,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: journalTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: SizedBox(
            width: width,
            child: Chips(children: chips),
          ),
        ),
      ),
    ),
  );

  for (final (textScale, name) in [
    (1.0, 'Letters from the coast'),
    (2.0, 'Letters from the coast'),
    (2.0, 'Wed, Sep 30, 2026'),
  ]) {
    testWidgets('"$name" is never cut off in text of $textScale', (
      tester,
    ) async {
      // Also where it only just fits, or only just doesn't.
      for (var width = 200.0 * textScale; width < 460 * textScale; width += 7) {
        await show(tester, chips(name), width: width, textScale: textScale);
        for (final text in find.text(name).evaluate()) {
          final words = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byWidget(text.widget),
              matching: find.byType(RichText),
            ),
          );
          final reason = '$width wide, in ${words.size}';
          expect(words.didExceedMaxLines, isFalse, reason: reason);
          expect(
            words.size.height,
            greaterThanOrEqualTo(
              words.getMaxIntrinsicHeight(words.constraints.maxWidth) - 0.01,
            ),
            reason: reason,
          );
        }
      }
    });
  }

  testWidgets('a name without an end stops after three lines', (tester) async {
    await show(tester, chips('word ' * 60), width: 300, textScale: 1);
    for (final type in [FilterChip, ActionChip, InputChip]) {
      expect(tester.getSize(find.byType(type)).height, lessThan(90));
    }
  });
}
