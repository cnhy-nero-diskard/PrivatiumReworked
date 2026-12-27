import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/imports/csv.dart';

void main() {
  test('rows and cells', () {
    expect(parseCsv('a,b\nc,d'), [
      ['a', 'b'],
      ['c', 'd'],
    ]);
  });

  test('every kind of line break, and none or one at the end', () {
    const rows = [
      ['a'],
      ['b'],
    ];
    for (final text in ['a\nb', 'a\nb\n', 'a\r\nb\r\n', 'a\rb\r']) {
      expect(parseCsv(text), rows, reason: text);
    }
  });

  test('empty cells and empty lines count', () {
    expect(parseCsv(',a,\n\nb'), [
      ['', 'a', ''],
      [''],
      ['b'],
    ]);
    expect(parseCsv(''), isEmpty);
  });

  test('in quotes, a cell can have anything', () {
    expect(parseCsv('"a, b","He said ""hi"".","one\ntwo\r\nthree",""\nc'), [
      ['a, b', 'He said "hi".', 'one\ntwo\r\nthree', ''],
      ['c'],
    ]);
  });

  test('a quote inside of a cell is only a quote', () {
    expect(parseCsv('5" wide,a "b" c,"a"b'), [
      ['5" wide', 'a "b" c', 'ab'],
    ]);
  });

  test('a quote that never ends is an error, which says where it starts', () {
    expect(
      () => parseCsv('a\n\n"b\nc\nd'),
      throwsA(
        isA<ImportException>().having(
          (error) => error.message,
          'message',
          allOf(contains('row 3'), isNot(contains('b\nc'))),
        ),
      ),
    );
  });
}
