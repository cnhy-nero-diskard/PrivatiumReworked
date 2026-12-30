import 'package:material_ui/material_ui.dart' show ThemeMode, immutable;

/// The letters that journal prose is set in.
enum ReadingFont { serif, sansSerif }

/// How large journal prose is, next to the text size that the device asks for.
enum ReadingSize {
  small(0.875),
  standard(1),
  large(1.125),
  larger(1.25),
  largest(1.5);

  const ReadingSize(this.scale);

  final double scale;
}

/// How the journal looks on this device. It has nothing to do with what is in
/// the journal, and is never synced.
@immutable
final class Appearance {
  const Appearance({
    this.theme = ThemeMode.system,
    this.font = ReadingFont.serif,
    this.size = ReadingSize.standard,
  });

  /// Takes what it can use of [json], whatever that is. The rest is as if it had
  /// never been chosen.
  factory Appearance.fromJson(Object? json) {
    final fields = json is Map<String, Object?> ? json : const {};
    const standard = Appearance();
    return Appearance(
      theme: _named(ThemeMode.values, fields['theme']) ?? standard.theme,
      font: _named(ReadingFont.values, fields['font']) ?? standard.font,
      size: _named(ReadingSize.values, fields['size']) ?? standard.size,
    );
  }

  static T? _named<T extends Enum>(List<T> all, Object? name) =>
      all.where((each) => each.name == name).firstOrNull;

  final ThemeMode theme;
  final ReadingFont font;
  final ReadingSize size;

  Appearance copyWith({
    ThemeMode? theme,
    ReadingFont? font,
    ReadingSize? size,
  }) => Appearance(
    theme: theme ?? this.theme,
    font: font ?? this.font,
    size: size ?? this.size,
  );

  Map<String, Object?> toJson() => {
    'theme': theme.name,
    'font': font.name,
    'size': size.name,
  };

  @override
  bool operator ==(Object other) =>
      other is Appearance &&
      other.theme == theme &&
      other.font == font &&
      other.size == size;

  @override
  int get hashCode => Object.hash(theme, font, size);
}
