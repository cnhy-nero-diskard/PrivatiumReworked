import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/sync/hlc.dart';

const _here = '0f8fad5b-d9cb-469f-a165-70867728950e';
const _there = '7c9e6679-7425-40de-944b-e07fc1f90ae7';
const _writer = '3d813cbb-47fb-42ba-91df-831e1593ac29';

DateTime _at(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds);

void main() {
  String next(String? last, int now, {String writerId = _writer}) {
    final stamp = Hlc.next(
      last: last == null ? null : Hlc.parse(last),
      now: _at(now),
      deviceId: _here,
      writerId: writerId,
    );
    return '$stamp';
  }

  test("is written as in the plan's example", () {
    const written = '001766710800000-0003-$_here';

    expect('${const Hlc(1766710800000, 3, _here)}', written);
    expect(Hlc.parse(written), const Hlc(1766710800000, 3, _here));
    // 2025-12-26 at 9 in the morning, in the Philippines.
    expect(
      _at(Hlc.parse(written).milliseconds).toUtc(),
      DateTime.utc(2025, 12, 26, 1),
    );
  });

  group('on a local change', () {
    test('is the time now', () {
      expect(next(null, 1766710800000), '001766710800000-0000-$_here');
      expect(
        next('001766710799999-0007-$_here', 1766710800000),
        '001766710800000-0000-$_here',
      );
    });

    test('is one tick later within the same millisecond', () {
      expect(
        next('001766710800000-0003-$_here', 1766710800000),
        '001766710800000-0004-$_writer',
      );
      expect(
        next('001766710800000-000f-$_here', 1766710800000),
        '001766710800000-0010-$_writer',
      );
    });

    test('is one tick later when the clock was set back', () {
      expect(
        next('001766710800000-0003-$_here', 1766707200000),
        '001766710800000-0004-$_writer',
      );
    });

    test('goes on to the next millisecond when the counter is full', () {
      expect(
        next('001766710800000-ffff-$_here', 1766710800000),
        '001766710800001-0000-$_writer',
      );
    });

    test('names this device or writer, whoever made the last one', () {
      expect(
        next('001766710800000-0003-$_there', 1766710800000),
        '001766710800000-0004-$_writer',
      );
      expect(
        next('001766710800000-0003-$_there', 1766710800001),
        '001766710800001-0000-$_here',
      );
    });

    test('is never the same on two copies of a device', () {
      // Both go on from the same one, while their clocks are behind it.
      const last = '001766710800000-0003-$_here';
      final one = next(last, 1766707200000);
      final other = next(last, 1766707200000, writerId: _there);
      expect(one, isNot(other));
      expect(one.compareTo(last), isPositive);
      expect(other.compareTo(last), isPositive);
    });

    test('can be written when the clock is before 1970', () {
      expect(next(null, -5), '000000000000000-0000-$_here');
    });

    test('sorts after every one before it, whatever the clock does', () {
      const clock = [5, 5, 9, 2, 2, 2, 10, 11, 3, 1000000000000, 4, 4];
      final stamps = <String>[];
      for (final now in clock) {
        stamps.add(next(stamps.lastOrNull, now));
      }

      expect(stamps.toSet(), hasLength(clock.length));
      expect([...stamps]..sort(), stamps);
    });
  });

  group('one tick later', () {
    String tick(String stamp) => '${Hlc.parse(stamp).tick}';

    test('is the next stamp with the same id', () {
      expect(
        tick('001766710800000-0003-$_here'),
        '001766710800000-0004-$_here',
      );
      expect(
        tick('001766710800000-ffff-$_here'),
        '001766710800001-0000-$_here',
      );
    });

    test('sorts after what either device had at the time', () {
      expect(
        Hlc.parse(tick('001766710800000-0003-$_here'))
            .compareTo(Hlc.parse('001766710800000-0003-$_there')),
        greaterThan(0),
      );
    });
  });

  test('says how far a clock is ahead', () {
    final stamp = Hlc.parse('001766710800000-0003-$_there');

    expect(stamp.aheadOf(_at(1766710800000)), Duration.zero);
    expect(
      stamp.aheadOf(_at(1766710800000 - 7200000)),
      const Duration(hours: 2),
    );
    expect(
      stamp.aheadOf(_at(1766710800000 + 60000)),
      const Duration(minutes: -1),
    );
  });

  test('is compared by time, then counter, then device', () {
    const inOrder = [
      '000000000000999-ffff-$_there',
      '000000000001000-0000-$_here',
      '000000000001000-0000-$_there',
      '000000000001000-0009-$_there',
      '000000000001000-000a-$_here',
      '000000000001000-0010-$_here',
      '000000000010000-0000-$_here',
    ];

    final stamps = [...inOrder.reversed.map(Hlc.parse)]..sort();
    expect([for (final stamp in stamps) '$stamp'], inOrder);
    // SQLite and Drive only see the text.
    expect([...inOrder.reversed]..sort(), inOrder);
  });

  test('refuses anything written another way', () {
    for (final text in [
      '',
      '1766710800000-0003-$_here',
      '001766710800000-3-$_here',
      '001766710800000-000A-$_here',
      '001766710800000-0003-',
      '001766710800000-0003-my-phone',
      '001766710800000-0003-$_here ',
      ' 001766710800000-0003-$_here',
      '001766710800000-0003-$_here\n',
    ]) {
      expect(() => Hlc.parse(text), throwsFormatException, reason: text);
    }
  });
}
