import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/ids.dart';

/// Gives out [_bytes], one by one.
final class _FixedRandom implements Random {
  _FixedRandom(this._bytes);

  final List<int> _bytes;
  var _at = 0;

  @override
  int nextInt(int max) => _bytes[_at++];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test("a record's id is a UUIDv7", () {
    // The example in RFC 9562, appendix A.6. The first six bytes are the time.
    // The top bits of bytes 6 and 8 are set to something else here, as they
    // have to be replaced by the version and the variant.
    final random = _FixedRandom([
      ...[1, 2, 3, 4, 5, 6],
      ...[0xfc, 0xc3, 0xd8, 0xc4, 0xdc, 0x0c, 0x0c, 0x07, 0x39, 0x8f],
    ]);

    expect(
      newRecordId(now: DateTime.utc(2022, 2, 22, 19, 22, 22), random: random),
      '017f22e2-79b0-7cc3-98c4-dc0c0c07398f',
    );
  });

  test("records' ids sort by when they were made", () {
    final ids = [
      for (final second in [1, 2, 3, 40, 500])
        newRecordId(now: DateTime.utc(2026, 12, 26, 9, 0, second)),
    ];

    expect([...ids.reversed]..sort(), ids);
  });

  test("a device's id is a UUIDv4", () {
    // The example in RFC 9562, appendix A.3, again with other bits where the
    // version and the variant go.
    final random = _FixedRandom([
      ...[0x91, 0x91, 0x08, 0xf7, 0x52, 0xd1, 0xf3, 0x20],
      ...[0x5b, 0xac, 0xf8, 0x47, 0xdb, 0x41, 0x48, 0xa8],
    ]);

    expect(newDeviceId(random: random), '919108f7-52d1-4320-9bac-f847db4148a8');
  });

  test('ids are different every time', () {
    final now = DateTime.utc(2026, 12, 26);
    final ids = {
      for (var i = 0; i < 1000; i++) ...[newRecordId(now: now), newDeviceId()],
    };

    expect(ids, hasLength(2000));
  });
}
