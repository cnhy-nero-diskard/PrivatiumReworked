import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/widgets/action_state.dart';
import 'package:privatium/widgets/app_mark.dart';
import 'package:privatium/widgets/callout.dart';
import 'package:privatium/widgets/choices.dart';
import 'package:privatium/widgets/dialogs.dart';
import 'package:privatium/widgets/folder_colors.dart';
import 'package:privatium/widgets/group.dart';
import 'package:privatium/widgets/journal_theme.dart';
import 'package:privatium/widgets/list_page.dart';
import 'package:privatium/widgets/moods.dart';
import 'package:privatium/widgets/motion.dart';
import 'package:privatium/widgets/narrow_page.dart';
import 'package:privatium/widgets/notice_card.dart';
import 'package:privatium/widgets/progress.dart';
import 'package:privatium/widgets/section.dart';
import 'package:privatium/widgets/status_card.dart';
import 'package:privatium/widgets/step_bar.dart';

import '../support/colors.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Brightness brightness = Brightness.light,
    bool reducesMotion = false,
    double textScale = 1,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: journalTheme(brightness),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reducesMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: page!,
      ),
      home: page,
    ),
  );

  Widget body(List<Widget> children) => Scaffold(
    body: ListView(padding: const EdgeInsets.all(16), children: children),
  );

  /// Every shared part, on the two kinds of pages.
  final notices = [
    NoticeCard.button(
      title: 'Not saved',
      text: 'Tap to try again.',
      isUrgent: true,
      icon: Icons.refresh,
      onTap: () {},
    ),
    NoticeCard.button(title: 'Sync', text: 'It has stopped.', onTap: () {}),
    NoticeCard(
      title: 'A new version',
      actions: [
        FilledButton.tonal(onPressed: () {}, child: const Text('Update')),
        TextButton(onPressed: () {}, child: const Text('Later')),
      ],
      children: const [Text('It has more colors.')],
    ),
  ];
  final list = ListPage(
    title: 'A list',
    children: [
      const Section(title: 'Part', children: [Text('What it is about')]),
      ...notices,
    ],
  );
  final groups = ListPage(
    title: 'Groups',
    children: [
      Group(
        title: 'Security',
        children: [
          OpenRow(icon: Icons.key, title: 'Password', onOpen: () {}),
          OpenRow(icon: Icons.sync, title: 'Sync', text: 'Off', onOpen: () {}),
        ],
      ),
    ],
  );
  Widget card(Status status) => ListPage(
    title: 'How it is',
    children: [
      StatusCard(
        status: status,
        icon: Icons.sync,
        title: 'It is ${status.name}',
        actions: [
          FilledButton(onPressed: () {}, child: const Text('Do it')),
          TextButton(onPressed: () {}, child: const Text('Leave it')),
        ],
        children: const [
          Text('More about that.'),
          ProblemText('What is wrong with it.'),
          WorkingBar(label: 'Doing it', value: 0.5),
        ],
      ),
    ],
  );
  final form = NarrowPage(
    steps: const StepBar(setupSteps, current: 1),
    picture: const AppMark(),
    title: 'A form',
    text: 'What it asks for',
    children: [
      const Callout('Something to know.'),
      const Callout('Something to lose.', isWarning: true),
      const ProblemText("That isn't right."),
      ActionButton(label: 'Go on', busy: false, onPressed: () {}),
    ],
  );

  for (final brightness in Brightness.values) {
    testWidgets('all can be read and pressed in the ${brightness.name} theme', (
      tester,
    ) async {
      for (final page in [
        list,
        groups,
        for (final status in Status.values) card(status),
        form,
      ]) {
        await show(tester, page, brightness: brightness);
        for (final guideline in [
          textContrastGuideline,
          labeledTapTargetGuideline,
          androidTapTargetGuideline,
        ]) {
          await expectLater(tester, meetsGuideline(guideline));
        }
      }
    });

    testWidgets(
      'a pointer and the focus show in the ${brightness.name} theme',
      (tester) async {
        await show(
          tester,
          body([ListTile(title: const Text('A row'), onTap: () {})]),
          brightness: brightness,
        );
        final theme = Theme.of(tester.element(find.text('A row')));
        RenderObject ink() => tester.allRenderObjects.firstWhere(
          (each) => '${each.runtimeType}' == '_RenderInkFeatures',
        );
        // After the background of the row itself.
        PaintPattern shows(Color color) => paints
          ..rect()
          ..rect(color: color);
        expect(ink(), isNot(shows(theme.hoverColor)));

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(find.text('A row')));
        await tester.pumpAndSettle();
        expect(ink(), shows(theme.hoverColor));
        await mouse.moveTo(const Offset(0, 590));
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(ink(), shows(theme.focusColor));
        // The words are still there to read.
        final colors = theme.colorScheme;
        final paper = Color.alphaBlend(theme.focusColor, colors.surface);
        expect(contrast(colors.onSurface, paper), greaterThanOrEqualTo(4.5));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }

  testWidgets('screen readers find the headings and the news', (tester) async {
    await show(tester, list);
    for (final heading in ['Part', 'A new version']) {
      expect(
        tester.getSemantics(find.text(heading)),
        isSemantics(label: heading, isHeader: true),
      );
    }
    // One button with all of it, which is said at once.
    expect(
      tester.getSemantics(find.text('Not saved')),
      isSemantics(
        label: 'Not saved\nTap to try again.',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Sync')),
      isSemantics(
        label: 'Sync\nIt has stopped.',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: false,
      ),
    );
    // Not only another color.
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    await show(tester, form);
    expect(
      tester.getSemantics(find.text('A form')),
      isSemantics(label: 'A form', isHeader: true),
    );
    expect(
      tester.getSemantics(find.text("That isn't right.")),
      isSemantics(isLiveRegion: true),
    );
    // How far someone is can be heard, and not only seen.
    expect(find.text('Step 2 of 3: Recovery code'), findsOneWidget);

    await show(tester, groups);
    expect(
      tester.getSemantics(find.text('Security')),
      isSemantics(label: 'Security', isHeader: true),
    );
    expect(
      tester.getSemantics(find.text('Sync')),
      isSemantics(label: 'Sync\nOff', isButton: true, hasTapAction: true),
    );

    // It is said again when it changes, but not for every step of the way.
    await show(tester, card(Status.working));
    expect(
      tester.getSemantics(find.text('It is working')),
      isSemantics(label: 'It is working', isHeader: true, isLiveRegion: true),
    );
  });

  group('a question', () {
    Future<Future<bool>> ask(
      WidgetTester tester, {
      bool isDestructive = true,
      double textScale = 1,
    }) async {
      await show(tester, body(const [Text('Page')]), textScale: textScale);
      final answer = confirm(
        tester.element(find.text('Page')),
        title: 'Delete this entry?',
        text: "It can't be brought back.",
        yes: 'Delete',
        isDestructive: isDestructive,
      );
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('shows which answer loses something', (tester) async {
      Color? ink(String answer) =>
          DefaultTextStyle.of(tester.element(find.text(answer))).style.color;
      final answer = await ask(tester);
      final colors = Theme.of(tester.element(find.text('Page'))).colorScheme;
      expect(ink('Delete'), colors.error);
      expect(ink('Cancel'), colors.primary);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);

      final harmless = await ask(tester, isDestructive: false);
      expect(ink('Delete'), colors.primary);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await harmless, isFalse);
    });

    testWidgets('is no wider than it can be read', (tester) async {
      tester.view
        ..physicalSize = const Size(1600, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await show(tester, body(const [Text('Page')]));
      unawaited(
        confirm(
          tester.element(find.text('Page')),
          title: 'Delete this entry?',
          text: "It can't be brought back. " * 9,
          yes: 'Delete',
        ),
      );
      await tester.pumpAndSettle();
      final dialog = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(Material),
      );
      expect(tester.getSize(dialog.first).width, PageWidth.list);
    });

    testWidgets('has its answers in reach in large text', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final answer = await ask(tester, textScale: 2);
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Delete').hitTestable());
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });
  });

  testWidgets('a sheet in large text has room for all of it', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, body(const [Text('Page')]), textScale: 2);
    unawaited(
      showSheet<void>(
        tester.element(find.text('Page')),
        builder: (_) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final name in ['One', 'Two', 'Three'])
              ListTile(title: Text(name), onTap: () {}),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Three').hitTestable(), findsOneWidget);
    expect(
      tester.getSize(find.byType(BottomSheet)).height,
      greaterThan(400 * 9 / 16),
    );
  });

  group('with less motion', () {
    testWidgets('nothing turns or goes back and forth', (tester) async {
      Widget page() => body([
        const WorkingIcon(label: 'Syncing'),
        const WorkingBar(label: 'Joining'),
        const WorkingBar(label: 'Sending', value: 0.5),
        ActionButton(label: 'Go on', busy: true, onPressed: () {}),
      ]);
      await show(tester, page());
      expect(find.byType(CircularProgressIndicator), findsNWidgets(2));
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      expect(tester.hasRunningAnimations, isTrue);

      await show(tester, page(), reducesMotion: true);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // How far something is only moves when it gets on.
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      for (final label in ['Syncing', 'Joining', 'Sending', 'Working']) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });

    /// Stands in for the native half of motion.dart.
    void answer(WidgetTester tester, Object? Function() setting) {
      const channel = MethodChannel('privatium/motion');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => setting());
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        macReducesMotion.value = false;
      });
    }

    testWidgets('a Mac says so, now and later', (tester) async {
      answer(tester, () => true);
      await followMotionSetting();
      expect(macReducesMotion.value, isTrue);

      // Someone changes the setting.
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'privatium/motion',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('reducesMotion', false),
        ),
        (_) {},
      );
      expect(macReducesMotion.value, isFalse);

      answer(tester, () => throw PlatformException(code: 'error'));
      await followMotionSetting();
      expect(macReducesMotion.value, isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('nobody asks a phone, as Flutter does', (tester) async {
      answer(tester, () => fail('was asked'));
      await followMotionSetting();
      expect(macReducesMotion.value, isFalse);
    });
  });

  group('a choice', () {
    late List<Object?> felt;

    /// Stands in for the system, which is where [felt] would end up.
    void listen(WidgetTester tester, {bool isRefused = false}) {
      felt = [];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'HapticFeedback.vibrate') return null;
        felt.add(call.arguments);
        if (isRefused) throw PlatformException(code: 'off');
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
    }

    /// Something to choose of each kind.
    Future<void> choose(
      WidgetTester tester, {
      bool reducesMotion = false,
    }) async {
      Mood? mood;
      var color = folderColors.values.first;
      var word = 'One';
      await show(
        tester,
        StatefulBuilder(
          builder: (context, setState) => body([
            MoodPicker(
              mood: mood,
              onChanged: (next) => setState(() => mood = next),
            ),
            FolderColorPicker(
              color: color,
              onChanged: (next) => setState(() => color = next),
            ),
            Choices(
              choices: const {'One': 'One', 'Two': 'Two'},
              chosen: word,
              onChosen: (next) => setState(() => word = next),
            ),
          ]),
        ),
        reducesMotion: reducesMotion,
      );
      await tester.tap(find.byTooltip('Happy'));
      await tester.tap(find.byTooltip(folderColors.keys.last));
      await tester.tap(find.text('Two'));
      // Without waiting for anything to move.
      await tester.pump();
      expect(mood, Mood.happy);
      expect(color, folderColors.values.last);
      expect(word, 'Two');
      // It can be seen, and not only by its color.
      expect(find.text('Happy'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      for (final chosen in ['Happy', folderColors.keys.last]) {
        expect(
          tester.getSemantics(find.byTooltip(chosen)),
          isSemantics(isSelected: true),
        );
      }
    }

    testWidgets('can be felt on a phone', (tester) async {
      listen(tester);
      await choose(tester);
      expect(felt, List.filled(3, 'HapticFeedbackType.selectionClick'));
    });

    testWidgets('shows just as well without that, and at once', (tester) async {
      listen(tester, isRefused: true);
      await choose(tester, reducesMotion: true);
      await tester.pumpAndSettle();
    });

    testWidgets('cannot be felt on a Mac', (tester) async {
      listen(tester);
      await choose(tester);
      expect(felt, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });
}
