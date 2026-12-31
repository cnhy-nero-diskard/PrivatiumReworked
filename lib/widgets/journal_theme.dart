import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance/appearance.dart';
import 'chips.dart';

/// The gaps between things, in logical pixels.
abstract final class Gap {
  static const tiny = 4.0;
  static const small = 8.0;
  static const medium = 16.0;
  static const large = 24.0;
}

/// How wide a page gets on a large screen, by what it is for.
abstract final class PageWidth {
  static const form = 400.0;
  static const list = 560.0;
  static const reading = 720.0;
}

const _pine = Color(0xFF123238);
const _warmWhite = Color(0xFFF4EEE2);
const _teal = Color(0xFF1F5F63);
const _amber = Color(0xFFF0A63C);

/// Ivory paper with pine ink. What isn't named here follows from the teal.
final _light = ColorScheme.fromSeed(
  seedColor: _teal,
  surface: const Color(0xFFFCF8F0),
  surfaceContainerLowest: const Color(0xFFFFFFFF),
  surfaceContainerLow: const Color(0xFFF7F2E7),
  surfaceContainer: const Color(0xFFF2ECDF),
  surfaceContainerHigh: const Color(0xFFECE6D8),
  surfaceContainerHighest: const Color(0xFFE6E0D1),
  onSurface: _pine,
  onSurfaceVariant: const Color(0xFF465C60),
  outline: const Color(0xFF6B7F82),
  outlineVariant: const Color(0xFFCDD2C6),
  primary: _teal,
  onPrimary: const Color(0xFFFFFFFF),
  primaryContainer: const Color(0xFFCBE2DA),
  onPrimaryContainer: const Color(0xFF0E3A3D),
  secondaryContainer: const Color(0xFFD8E5D9),
  onSecondaryContainer: _pine,
  tertiary: const Color(0xFF8A5A00),
  onTertiary: const Color(0xFFFFFFFF),
  tertiaryContainer: const Color(0xFFF7E6C4),
  onTertiaryContainer: const Color(0xFF3F2A00),
  error: const Color(0xFFA8261C),
  onError: const Color(0xFFFFFFFF),
  errorContainer: const Color(0xFFF8DDD3),
  onErrorContainer: const Color(0xFF6B1710),
);

/// The same journal at night: midnight teal with warm white ink.
final _dark = ColorScheme.fromSeed(
  seedColor: _teal,
  brightness: Brightness.dark,
  surface: const Color(0xFF081E20),
  surfaceContainerLowest: const Color(0xFF041517),
  surfaceContainerLow: const Color(0xFF0D2628),
  surfaceContainer: const Color(0xFF122D2F),
  surfaceContainerHigh: const Color(0xFF1A3638),
  surfaceContainerHighest: const Color(0xFF234143),
  onSurface: _warmWhite,
  onSurfaceVariant: const Color(0xFFB9C7C3),
  outline: const Color(0xFF849794),
  outlineVariant: const Color(0xFF35504F),
  primary: const Color(0xFF9ADBC4),
  onPrimary: const Color(0xFF06302B),
  primaryContainer: const Color(0xFF1E4E4C),
  onPrimaryContainer: const Color(0xFFC9F0E1),
  secondaryContainer: const Color(0xFF24504F),
  onSecondaryContainer: _warmWhite,
  tertiary: _amber,
  onTertiary: const Color(0xFF3A2500),
  tertiaryContainer: const Color(0xFF4A3A14),
  onTertiaryContainer: const Color(0xFFFBE3B4),
  error: const Color(0xFFFFB4A9),
  onError: const Color(0xFF5F120B),
  errorContainer: const Color(0xFF55231E),
  onErrorContainer: const Color(0xFFFFDDD6),
);

/// What the journal needs next to the colors and text styles that Material has a
/// place for.
@immutable
class JournalStyle extends ThemeExtension<JournalStyle> {
  const JournalStyle({
    required this.note,
    required this.noteEdge,
    required this.searchHit,
    required this.onSearchHit,
    required this.prose,
    required this.plain,
  });

  /// The style of the pages around [context].
  static JournalStyle of(BuildContext context) =>
      Theme.of(context).extension<JournalStyle>()!;

  /// The paper of a quick note, and the rule along its edge.
  final Color note;
  final Color noteEdge;

  /// What a search has found.
  final Color searchHit;
  final Color onSearchHit;

  /// The text of an entry, in the font and the size that were chosen for it.
  final TextStyle prose;

  /// What [prose] is before anyone chooses, in the font of the buttons.
  final TextStyle plain;

  /// The same for quick notes, which always look like that.
  JournalStyle get forNotes => copyWith(prose: plain);

  /// The title of an entry.
  TextStyle get title => _sized(24, height: 1.33);

  /// The title of an entry in the list, in the font that was chosen. The size is
  /// only for what is open.
  TextStyle get listTitle =>
      listText.copyWith(fontSize: 18, fontWeight: FontWeight.w600);

  /// The same for the text of one without a title.
  TextStyle get listText => plain.copyWith(
    height: 1.35,
    fontFamily: prose.fontFamily,
    fontFamilyFallback: prose.fontFamilyFallback,
  );

  /// A heading in the text, by its size next to a [prose] of 16.
  TextStyle heading(double size) =>
      _sized(size, height: 1.3).copyWith(fontWeight: FontWeight.w600);

  /// Always monospaced, whatever the prose is.
  TextStyle get code => _sized(14).copyWith(
    letterSpacing: 0,
    // On Android and on macOS.
    fontFamily: 'monospace',
    fontFamilyFallback: const ['Menlo'],
  );

  /// Prose of another size, so that it still fits when the reader wants all of it
  /// larger or smaller.
  TextStyle _sized(double size, {double? height}) =>
      prose.copyWith(fontSize: sizeOf(size), height: height);

  /// What [size] is in the size that was chosen, if it goes with a prose of 16.
  double sizeOf(double size) => prose.fontSize! / _proseSize * size;

  static const _proseSize = 16.0;

  @override
  JournalStyle copyWith({
    Color? note,
    Color? noteEdge,
    Color? searchHit,
    Color? onSearchHit,
    TextStyle? prose,
    TextStyle? plain,
  }) => JournalStyle(
    note: note ?? this.note,
    noteEdge: noteEdge ?? this.noteEdge,
    searchHit: searchHit ?? this.searchHit,
    onSearchHit: onSearchHit ?? this.onSearchHit,
    prose: prose ?? this.prose,
    plain: plain ?? this.plain,
  );

  @override
  JournalStyle lerp(JournalStyle? other, double t) => other == null
      ? this
      : JournalStyle(
          note: Color.lerp(note, other.note, t)!,
          noteEdge: Color.lerp(noteEdge, other.noteEdge, t)!,
          searchHit: Color.lerp(searchHit, other.searchHit, t)!,
          onSearchHit: Color.lerp(onSearchHit, other.onSearchHit, t)!,
          prose: TextStyle.lerp(prose, other.prose, t)!,
          plain: TextStyle.lerp(plain, other.plain, t)!,
        );
}

/// The serif of the device. Android knows it by this name. macOS doesn't, and
/// takes the next one that it has.
const _serif = 'serif';
const _serifOnMac = ['Charter', 'Georgia'];
const _heading = TextStyle(fontFamily: _serif, fontFamilyFallback: _serifOnMac);

/// The one look of the app, for every page, menu and dialog.
ThemeData journalTheme(
  Brightness brightness, [
  Appearance appearance = const Appearance(),
]) {
  final isDark = brightness == Brightness.dark;
  final colors = isDark ? _dark : _light;
  final focusable = ButtonStyle(side: _whileFocused(colors));
  final theme = ThemeData(
    colorScheme: colors,
    textTheme: const TextTheme(
      displayLarge: _heading,
      displayMedium: _heading,
      displaySmall: _heading,
      headlineLarge: _heading,
      headlineMedium: _heading,
      headlineSmall: _heading,
    ),
    // Or they are black or white, as Material has them without a color.
    iconTheme: IconThemeData(color: colors.onSurfaceVariant),
    // Without this, the bar at the top turns green once a page scrolls below it.
    appBarTheme: const AppBarTheme(surfaceTintColor: Color(0x00000000)),
    // A line of words that is any longer is hard to read.
    dialogTheme: const DialogThemeData(
      constraints: BoxConstraints(minWidth: 280, maxWidth: PageWidth.list),
    ),
    // For a row in a list, which has no edge to draw a ring along.
    focusColor: colors.primary.withValues(alpha: 0.24),
    hoverColor: colors.onSurface.withValues(alpha: 0.06),
    iconButtonTheme: IconButtonThemeData(
      style: focusable.copyWith(
        // Without this, a button that is on only has a slightly different color.
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.secondaryContainer
              : null,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: focusable),
    outlinedButtonTheme: OutlinedButtonThemeData(style: focusable),
    textButtonTheme: TextButtonThemeData(style: focusable),
    // Without this, a number is as red as an error.
    badgeTheme: BadgeThemeData(
      backgroundColor: colors.primary,
      textColor: colors.onPrimary,
    ),
    chipTheme: ChipThemeData(
      side: _chipEdge(colors),
      avatarBoxConstraints: Chips.iconBox,
      deleteIconBoxConstraints: Chips.iconBox,
    ),
    sliderTheme: SliderThemeData(
      inactiveTrackColor: colors.outline,
      inactiveTickMarkColor: colors.surface,
      // Around the thumb, which has no edge either.
      overlayColor: WidgetStateColor.resolveWith(
        (states) =>
            colors.primary.withValues(alpha: _showsFocus(states) ? 0.32 : 0.12),
      ),
    ),
  );
  // The sizes are only in there once a page asks for its theme.
  final words = theme.typography.englishLike.merge(theme.textTheme);
  final plain = words.bodyLarge!.copyWith(
    color: colors.onSurface,
    letterSpacing: 0.2,
  );
  return theme.copyWith(
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: _segments(colors, words.labelLarge!),
    ),
    extensions: [
      JournalStyle(
        note: isDark ? const Color(0xFF26301C) : const Color(0xFFF8EDD3),
        noteEdge: isDark ? _amber : const Color(0xFFB0700C),
        searchHit: isDark ? colors.primary : const Color(0xFFA9E2CB),
        onSearchHit: isDark ? const Color(0xFF06282B) : const Color(0xFF0B2A2E),
        plain: plain,
        prose: plain.copyWith(
          fontSize: plain.fontSize! * appearance.size.scale,
          fontFamily: appearance.font == ReadingFont.serif ? _serif : null,
          fontFamilyFallback: appearance.font == ReadingFont.serif
              ? _serifOnMac
              : null,
        ),
      ),
    ],
  );
}

/// Whether to show what has the focus. Nobody looks for that while they tap on a
/// screen.
bool _showsFocus(Set<WidgetState> states) =>
    states.contains(WidgetState.focused) &&
    FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

/// A ring around what has the focus, on the outside, so that it can be seen on a
/// button of any color.
WidgetStateBorderSide _whileFocused(ColorScheme colors) =>
    WidgetStateBorderSide.resolveWith(
      (states) => _showsFocus(states)
          ? BorderSide(
              color: colors.onSurface,
              width: 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            )
          : null,
    );

/// Like the one that Material gives a chip, with the ring of [_whileFocused]. It
/// has to say something for every state: Material can't go from one theme to
/// another with an edge that isn't there.
WidgetStateBorderSide _chipEdge(ColorScheme colors) =>
    WidgetStateBorderSide.resolveWith(
      (states) =>
          _whileFocused(colors).resolve(states) ??
          BorderSide(
            color: switch (states) {
              _ when states.contains(WidgetState.selected) => const Color(
                0x00000000,
              ),
              _ when states.contains(WidgetState.disabled) =>
                colors.onSurface.withValues(alpha: 0.12),
              _ => colors.outlineVariant,
            },
          ),
    );

/// The segments of a button share one edge, so the one with the focus has its
/// words underlined.
ButtonStyle _segments(ColorScheme colors, TextStyle words) => ButtonStyle(
  overlayColor: WidgetStateProperty.resolveWith(
    (states) => _showsFocus(states)
        ? colors.onSurface.withValues(alpha: 0.16)
        : states.contains(WidgetState.hovered)
        ? colors.onSurface.withValues(alpha: 0.08)
        : null,
  ),
  textStyle: WidgetStateProperty.resolveWith(
    (states) => _showsFocus(states)
        ? words.copyWith(
            decoration: TextDecoration.underline,
            decorationThickness: 2,
          )
        : words,
  ),
);

/// The bars of the system on a phone, for pages with this [theme]. Without this,
/// their icons go with the theme of the phone, and can't be seen if another one
/// was chosen here.
SystemUiOverlayStyle systemBars(ThemeData theme) {
  final isDark = theme.brightness == Brightness.dark;
  final icons = isDark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: const Color(0x00000000),
    statusBarIconBrightness: icons,
    systemNavigationBarColor: theme.colorScheme.surface,
    systemNavigationBarIconBrightness: icons,
  );
}
