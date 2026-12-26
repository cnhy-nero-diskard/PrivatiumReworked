import 'dart:math';

/// When a record was last changed: a hybrid logical clock stamp.
///
/// It is made of the wall clock's milliseconds, a counter and the device that
/// made the change, and is compared in that order. As text, such as
/// `001766710800000-0003-<deviceId>`, stamps sort the same way.
final class Hlc implements Comparable<Hlc> {
  const Hlc(this.milliseconds, this.counter, this.deviceId);

  /// The stamp for a change that this device makes [now]: the larger of [now]
  /// and [last] plus one tick. So it always sorts after [last], also when the
  /// clock was set back or two changes share a millisecond.
  factory Hlc.next({
    required Hlc? last,
    required DateTime now,
    required String deviceId,
  }) {
    final wall = max(0, now.millisecondsSinceEpoch);
    if (last == null || wall > last.milliseconds) return Hlc(wall, 0, deviceId);
    return last.counter < _maxCounter
        ? Hlc(last.milliseconds, last.counter + 1, deviceId)
        : Hlc(last.milliseconds + 1, 0, deviceId);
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

  final int milliseconds;
  final int counter;
  final String deviceId;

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
