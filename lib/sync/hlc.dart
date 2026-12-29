import 'dart:math';

/// When a record was last changed: a hybrid logical clock stamp.
///
/// It is made of the wall clock's milliseconds, a counter and an id, and is
/// compared in that order. As text, such as `001766710800000-0003-<id>`, stamps
/// sort the same way. The id is the one of the device that made the change, if
/// the time is straight from its clock. For the others, see [Hlc.next].
final class Hlc implements Comparable<Hlc> {
  const Hlc(this.milliseconds, this.counter, this.deviceId);

  /// The stamp for a change that this device makes [now]: the larger of [now]
  /// and [last] plus one tick. So it always sorts after [last], also when the
  /// clock was set back or two changes share a millisecond.
  ///
  /// A journal can be copied, and then two devices go by the same [deviceId]
  /// until they sync. While their clock is behind [last], both would go on from
  /// there in the same way, and give two changes the same stamp. So such a stamp
  /// has [writerId] instead, which no copy has.
  factory Hlc.next({
    required Hlc? last,
    required DateTime now,
    required String deviceId,
    required String writerId,
  }) {
    final wall = max(0, now.millisecondsSinceEpoch);
    if (last == null || wall > last.milliseconds) return Hlc(wall, 0, deviceId);
    final tick = last.tick;
    return Hlc(tick.milliseconds, tick.counter, writerId);
  }

  /// Throws a [FormatException] unless [text] is exactly how a stamp is written.
  factory Hlc.parse(String text) {
    final match = _written.firstMatch(text);
    if (match == null) throw const FormatException('Not an HLC stamp');
    return Hlc(
      int.parse(match[1]!),
      int.parse(match[2]!, radix: 16),
      match[3]!,
    );
  }

  static final _written = RegExp(
    r'^(\d{15})-([0-9a-f]{4})-'
    r'([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$',
  );
  static const _maxCounter = 0xffff;

  /// A clock that is further ahead than this is wrong.
  static const mostAhead = Duration(minutes: 5);

  final int milliseconds;
  final int counter;
  final String deviceId;

  /// The first stamp after this one, with the same id.
  Hlc get tick => counter < _maxCounter
      ? Hlc(milliseconds, counter + 1, deviceId)
      : Hlc(milliseconds + 1, 0, deviceId);

  /// How far the clock that this stamp is from was ahead of one that says [now].
  /// It is less than nothing for a stamp of the past.
  Duration aheadOf(DateTime now) =>
      Duration(milliseconds: milliseconds - now.millisecondsSinceEpoch);

  @override
  int compareTo(Hlc other) => '$this'.compareTo('$other');

  @override
  bool operator ==(Object other) => other is Hlc && '$this' == '$other';

  @override
  int get hashCode => Object.hash(milliseconds, counter, deviceId);

  @override
  String toString() =>
      '${'$milliseconds'.padLeft(15, '0')}-'
      '${counter.toRadixString(16).padLeft(4, '0')}-$deviceId';
}
