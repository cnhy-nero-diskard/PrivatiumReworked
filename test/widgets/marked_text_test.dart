import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/widgets/journal_theme.dart';
import 'package:privatium/widgets/marked_text.dart';

void main() {
  /// Shows [text], in letters that are as wide as they are high.
  Future<RenderParagraph> show(
    WidgetTester tester,
    String text, {
    double width = 600,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: journalTheme(brightness),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: MarkedText(
                text,
                maxLines: 2,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
    return tester.renderObject(find.byType(RichText));
  }

  /// Whether all of [words] can be seen in [shown].
  bool canSee(String words, RenderParagraph shown) {
    final start = shown.text.toPlainText().indexOf(words);
    final boxes = shown.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + words.length),
    );
    return start >= 0 &&
        boxes.isNotEmpty &&
        boxes.every((box) => box.bottom <= shown.size.height + 0.1);
  }

  const near = 'We saw the \x02lighthouse\x03 from the ferry and waved.';
  final far = '${'and so on ' * 7}to the \x02lighthouse\x03 by the sea';

  testWidgets('marks what was found', (tester) async {
    final shown = await show(tester, 'a \x02light\x03 and \x02light');
    expect(shown.text.toPlainText(), 'a light and light');
    final marked = <String>[];
    shown.text.visitChildren((span) {
      if (span.style?.backgroundColor != null) marked.add(span.toPlainText());
      return true;
    });
    expect(marked, ['light', 'light']);
  });

  for (final brightness in Brightness.values) {
    testWidgets('marks it in the ${brightness.name} theme', (tester) async {
      final shown = await show(tester, '\x02light\x03', brightness: brightness);
      final style = JournalStyle.of(tester.element(find.byType(MarkedText)));
      shown.text.visitChildren((span) {
        if (span.toPlainText() != 'light') return true;
        expect(span.style?.backgroundColor, style.searchHit);
        expect(span.style?.color, style.onSearchHit);
        return false;
      });
    });
  }

  testWidgets('starts at the beginning if what was found is in sight', (
    tester,
  ) async {
    final shown = await show(tester, near);
    expect(shown.text.toPlainText(), startsWith('We saw the lighthouse'));
    expect(canSee('lighthouse', shown), isTrue);
  });

  testWidgets('starts later if what was found would be out of sight', (
    tester,
  ) async {
    for (final (width, scale) in [(600.0, 1.0), (400.0, 1.0), (600.0, 1.8)]) {
      final shown = await show(tester, far, width: width, scale: scale);
      expect(
        shown.text.toPlainText(),
        startsWith('…on and so on to the light'),
      );
      expect(canSee('lighthouse', shown), isTrue, reason: '$width, $scale');
    }
    // In a wider window there is room for all of it.
    final shown = await show(tester, far, width: 800);
    expect(shown.text.toPlainText(), startsWith('and so on and so on'));
  });

  testWidgets('leaves text alone in which nothing was found', (tester) async {
    final shown = await show(tester, 'and so on ' * 40);
    expect(shown.text.toPlainText(), startsWith('and so on and so on'));
  });
}
