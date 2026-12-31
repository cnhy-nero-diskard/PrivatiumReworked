import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/appearance/appearance.dart';
import 'package:privatium/widgets/journal_theme.dart';

import '../support/colors.dart';

void main() {
  /// A page with [child] in the look of the app.
  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    Appearance appearance = const Appearance(),
  }) => tester.pumpWidget(
    MaterialApp(
      theme: journalTheme(brightness, appearance),
      home: Scaffold(body: Center(child: child)),
    ),
  );

  for (final brightness in Brightness.values) {
    group('in the ${brightness.name} theme', () {
      final theme = journalTheme(brightness);
      final colors = theme.colorScheme;
      final style = theme.extension<JournalStyle>()!;

      test('the page has the colors of the design', () {
        final isDark = brightness == Brightness.dark;
        expect(theme.brightness, brightness);
        expect(theme.scaffoldBackgroundColor, colors.surface);
        expect(colors.surface, Color(isDark ? 0xFF081E20 : 0xFFFCF8F0));
        expect(colors.onSurface, Color(isDark ? 0xFFF4EEE2 : 0xFF123238));
      });

      test('all words can be read', () {
        final papers = [
          colors.surface,
          colors.surfaceContainerLow,
          colors.surfaceContainer,
          colors.surfaceContainerHigh,
          colors.surfaceContainerHighest,
        ];
        for (final (ink, papers) in [
          (colors.onSurface, [...papers, colors.secondaryContainer]),
          (colors.onSurfaceVariant, papers),
          (colors.primary, papers),
          (colors.error, papers),
          (colors.onPrimary, [colors.primary]),
          (colors.onPrimaryContainer, [colors.primaryContainer]),
          (colors.onSecondaryContainer, [colors.secondaryContainer]),
          (colors.onTertiaryContainer, [colors.tertiaryContainer]),
          (colors.onError, [colors.error]),
          (colors.onErrorContainer, [colors.errorContainer]),
          (colors.onInverseSurface, [colors.inverseSurface]),
          // On a quick note, and what a search has found.
          (colors.onSurface, [style.note]),
          (colors.onSurfaceVariant, [style.note]),
          (style.onSearchHit, [style.searchHit]),
        ]) {
          for (final paper in papers) {
            expect(
              contrast(ink, paper),
              greaterThanOrEqualTo(4.5),
              reason: '$ink on $paper',
            );
          }
        }
      });

      test('edges and icons can be seen', () {
        for (final (line, paper) in [
          (colors.outline, colors.surface),
          (colors.outline, colors.surfaceContainerHigh),
          (style.noteEdge, colors.surface),
          (style.noteEdge, style.note),
          // An icon that is on.
          (colors.primary, colors.secondaryContainer),
        ]) {
          expect(
            contrast(line, paper),
            greaterThanOrEqualTo(3),
            reason: '$line on $paper',
          );
        }
      });

      testWidgets('what is selected has a shape of its own', (tester) async {
        await show(
          tester,
          brightness: brightness,
          Column(
            children: [
              for (final isOn in [true, false])
                IconButton(
                  tooltip: isOn ? 'On' : 'Off',
                  isSelected: isOn,
                  icon: const Icon(Icons.format_bold),
                  onPressed: () {},
                ),
            ],
          ),
        );
        Color? behind(String name) => tester
            .widget<Material>(
              find
                  .ancestor(
                    of: find.byTooltip(name),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color;
        expect(behind('On'), colors.secondaryContainer);
        expect(behind('Off')?.a, 0);
      });

      testWidgets('the bar at the top has a color of the page', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              appBar: AppBar(title: const Text('Page')),
              body: ListView(
                children: const [SizedBox(height: 5000, child: Text('Words'))],
              ),
            ),
          ),
        );
        Material bar() => tester.widget<Material>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(bar().color, colors.surface);
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(bar().color, colors.surfaceContainer);
        // Which would be on top of that.
        expect(bar().surfaceTintColor?.a, 0);
      });

      testWidgets('a ring shows what has the focus', (tester) async {
        await show(
          tester,
          brightness: brightness,
          Column(
            children: [
              FilledButton(onPressed: () {}, child: const Text('Filled')),
              OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
              TextButton(onPressed: () {}, child: const Text('Text')),
              IconButton(onPressed: () {}, icon: const Icon(Icons.lock)),
              ActionChip(onPressed: () {}, label: const Text('Chip')),
            ],
          ),
        );
        for (final type in [
          FilledButton,
          OutlinedButton,
          TextButton,
          IconButton,
          ActionChip,
        ]) {
          BorderSide edge() =>
              (tester
                          .widget<Material>(
                            find
                                .descendant(
                                  of: find.byType(type),
                                  matching: find.byType(Material),
                                )
                                .first,
                          )
                          .shape!
                      as OutlinedBorder)
                  .side;
          expect(edge().width, lessThan(2), reason: '$type before');
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          expect(edge().color, colors.onSurface, reason: '$type');
          expect(edge().width, 2);
          expect(edge().strokeAlign, BorderSide.strokeAlignOutside);
        }
        expect(
          contrast(colors.onSurface, colors.surface),
          greaterThanOrEqualTo(3),
        );
      });
    });
  }

  testWidgets('the segment with the focus is underlined', (tester) async {
    await show(
      tester,
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 1, label: Text('One')),
          ButtonSegment(value: 2, label: Text('Two')),
        ],
        selected: const {1},
        onSelectionChanged: (_) {},
      ),
    );
    TextDecoration? line(String words) =>
        DefaultTextStyle.of(tester.element(find.text(words))).style.decoration;
    expect(line('Two'), isNot(TextDecoration.underline));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(line('One'), isNot(TextDecoration.underline));
    expect(line('Two'), TextDecoration.underline);
  });

  testWidgets('nothing is ringed on a screen to tap on', (tester) async {
    await show(
      tester,
      TextButton(autofocus: true, onPressed: () {}, child: const Text('Text')),
    );
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    final shape = tester
        .widget<Material>(
          find.descendant(
            of: find.byType(TextButton),
            matching: find.byType(Material),
          ),
        )
        .shape!;
    expect((shape as OutlinedBorder).side, BorderSide.none);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  group('the letters', () {
    late BuildContext context;
    Future<(TextTheme, JournalStyle)> styles(
      WidgetTester tester, [
      Appearance appearance = const Appearance(),
    ]) async {
      await show(
        tester,
        appearance: appearance,
        Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox.shrink();
          },
        ),
      );
      await tester.pumpAndSettle();
      return (Theme.of(context).textTheme, JournalStyle.of(context));
    }

    testWidgets('are serif for headings and prose, and not for controls', (
      tester,
    ) async {
      final (words, style) = await styles(tester);
      for (final heading in [words.headlineMedium!, words.headlineSmall!]) {
        expect(heading.fontFamily, 'serif');
        // For macOS, which has no font by that name.
        expect(heading.fontFamilyFallback, contains('Charter'));
      }
      expect(style.prose.fontFamily, 'serif');
      expect(style.title.fontFamily, 'serif');
      for (final control in [
        words.titleLarge!,
        words.titleMedium!,
        words.bodyLarge!,
        words.bodyMedium!,
        words.labelLarge!,
      ]) {
        expect(control.fontFamily, isNot('serif'));
        expect(control.fontFamily, isNotNull);
      }
      expect(style.code.fontFamily, 'monospace');
      expect(style.code.fontFamilyFallback, ['Menlo']);
    });

    testWidgets('of prose are what someone has chosen', (tester) async {
      final (standard, _) = await styles(tester);
      final (words, style) = await styles(
        tester,
        const Appearance(
          font: ReadingFont.sansSerif,
          size: ReadingSize.largest,
        ),
      );
      expect(style.prose.fontFamily, words.bodyLarge!.fontFamily);
      expect(style.prose.fontSize, 24);
      expect(style.title.fontSize, 36);
      expect(style.heading(21).fontSize, 31.5);
      expect(style.code.fontSize, 21);
      expect(style.code.fontFamily, 'monospace');
      // Nothing else gets larger, and headings of the app stay as they are.
      expect(words.bodyLarge!.fontSize, standard.bodyLarge!.fontSize);
      expect(words.headlineSmall, standard.headlineSmall);
    });
  });

  testWidgets('a page can go from one theme to the other', (tester) async {
    final page = Wrap(
      children: [
        ActionChip(onPressed: () {}, label: const Text('Chip')),
        InputChip(onPressed: () {}, label: const Text('Tag')),
        ChoiceChip(selected: true, onSelected: (_) {}, label: const Text('On')),
        FilledButton(onPressed: () {}, child: const Text('Filled')),
        OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
      ],
    );
    await show(tester, page);
    await show(tester, page, brightness: Brightness.dark);
    // On the way, and once it is there.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Chip'))).colorScheme.surface,
      journalTheme(Brightness.dark).colorScheme.surface,
    );
  });

  test('the bars of the system go with the page', () {
    for (final (brightness, icons) in [
      (Brightness.light, Brightness.dark),
      (Brightness.dark, Brightness.light),
    ]) {
      final bars = systemBars(journalTheme(brightness));
      expect(bars.statusBarIconBrightness, icons);
      expect(bars.systemNavigationBarIconBrightness, icons);
    }
  });
}
