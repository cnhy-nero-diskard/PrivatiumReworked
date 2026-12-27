import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/imports/diaro_csv.dart';

import '../support/import_files.dart';

const _header = 'Date,Title,Text,Folder,Tag,Mood,Location,Weather';

ImportedEntry _only(String row, {String header = _header}) {
  final imported = readDiaroCsv('$header\n$row');
  expect(toldLeftOut(imported), isEmpty);
  return imported.entries.single;
}

void main() {
  test("the old app's sample file", () {
    final imported = readDiaroCsv(
      File('test/imports/old_sample.csv').readAsStringSync(),
    );
    expect(imported.source, EntrySource.diaro);
    expect(imported.leftOut, isEmpty);
    expect(
      [
        for (final entry in imported.entries)
          told(entry)..update('text', (text) => (text! as String).length),
      ],
      [
        {
          'when': '2025-06-08 21:00',
          'title': 'Morning Reflection',
          'text': 102,
          'mood': 'happy',
          'folder': 'Personal',
          'tags': ['gratitude', 'mindfulness'],
          'extras': {'mood': 'happy'},
        },
        {
          'when': '2024-11-19 08:03',
          'title': 'Work Progress',
          'text': 111,
          'mood': 'neutral',
          'folder': 'Work',
          'tags': ['project', 'productivity'],
          'extras': {'mood': 'neutral'},
        },
        {
          'when': '2024-11-07 11:07',
          'title': 'Evening Walk',
          'text': 101,
          'mood': 'happy',
          'folder': 'Personal',
          'tags': ['exercise', 'nature'],
          'extras': {'mood': 'calm'},
        },
        {
          'when': '2024-11-07 01:10',
          'title': 'Stressful Day',
          'text': 86,
          'mood': 'sad',
          'folder': 'Work',
          'tags': ['stress', 'deadline'],
          'extras': {'mood': 'anxious'},
        },
        {
          'when': '2024-11-05 11:35',
          'title': 'Family Time',
          'text': 120,
          'mood': 'happy',
          'folder': 'Personal',
          'tags': ['family', 'joy'],
          'extras': {'mood': 'happy'},
        },
      ],
    );
  });

  group('the date', () {
    const read = {
      '8 JUNE 2025, 09:00 PM': '2025-06-08 21:00',
      '08 June 2025, 9:05 am': '2025-06-08 09:05',
      '1 JANUARY 2025, 12:00 AM': '2025-01-01 00:00',
      '31 DEC 2024, 12:30 PM': '2024-12-31 12:30',
      '5 Sept 2024 23:59': '2024-09-05 23:59',
      '29 February 2024': '2024-02-29',
      // Newer systems put spaces in it that aren't the usual ones.
      ' 8\u00a0JUNE  2025, 09:00\u202fPM ': '2025-06-08 21:00',
      '2025-06-08': '2025-06-08',
      '2025-06-08 21:00': '2025-06-08 21:00',
      '2025-06-08T21:00:59.123': '2025-06-08 21:00',
      // What is written is what counts, whatever the zone.
      '2025-06-08T00:30:00Z': '2025-06-08 00:30',
      '2025-06-08T23:30:00+08:00': '2025-06-08 23:30',
    };
    for (final MapEntry(key: text, value: moment) in read.entries) {
      test('"$text" is $moment', () {
        final (day, time) = momentIn(text)!;
        expect([day, ?time].join(' '), moment);
      });
    }

    const leftOut = [
      '',
      'yesterday',
      '08/06/2025',
      '30 FEBRUARY 2025, 09:00 PM',
      '31 JUNE 2025',
      '0 JUNE 2025',
      '8 JUN 25',
      '8 JUNIO 2025',
      '8 JU 2025',
      '8 JUNE 2025, 13:00 PM',
      '8 JUNE 2025, 00:30 AM',
      '8 JUNE 2025, 24:00',
      '8 JUNE 2025, 09:60 PM',
      '2025-13-01',
      '2025-06-08 25:00',
    ];
    for (final text in leftOut) {
      test('"$text" is none', () => expect(momentIn(text), isNull));
    }
  });

  test('what is around the texts goes, and what is in them stays', () {
    final entry = _only(
      '8 JUNE 2025," A\n walk ","  First.\r\n\r\nSecond\x02.\n\n ",,,,,',
    );
    expect(entry.title, 'A  walk');
    expect(entry.text, '  First.\n\nSecond.');
  });

  test('an entry can have nothing but a date', () {
    expect(told(_only('8 JUNE 2025,,,,,,,')), {'when': '2025-06-08'});
    // And its other cells can be missing.
    expect(told(_only('8 JUNE 2025')), {'when': '2025-06-08'});
  });

  test('a mood that has no number here is kept as a word', () {
    final entry = _only('8 JUNE 2025,,x,,,Grumpy,,');
    expect(entry.mood, isNull);
    expect(entry.extras, {'mood': 'Grumpy'});
  });

  test('a place, the weather and other columns are kept', () {
    final entry = _only(
      '8 JUNE 2025,x,Manila,"28°, sunny",7,',
      header: 'Date,Text,Location,Weather,Steps,Empty',
    );
    expect(entry.extras, {
      'location': {'title': 'Manila'},
      'weather': {'description': '28°, sunny'},
      'other': {'steps': '7'},
    });
  });

  test('tags are split, and empty ones left out', () {
    final entry = _only('8 JUNE 2025,,x,,"a, b ,,  ,c d",,,');
    expect(entry.tags, ['a', 'b', 'c d']);
  });

  test('the columns can be in any order and any case', () {
    final entry = _only(
      'home,The text,8 june 2025',
      header: '\n\nFOLDER, content ,date',
    );
    expect(told(entry), {
      'when': '2025-06-08',
      'text': 'The text',
      'folder': 'home',
    });
  });

  test('a row that has something wrong is left out, with its number', () {
    final imported = readDiaroCsv(
      '$_header\n'
      '8 JUNE 2025,one,"two\nlines",,,,,\n'
      '\n'
      ',secret title,secret text,,,,,\n'
      'someday,secret title,secret text,,,,,\n'
      '9 JUNE 2025,secret,text,with,too,many,commas,in,it\n'
      '10 JUNE 2025,fine,,,,,,,,\n',
    );
    expect(
      [for (final entry in imported.entries) entry.title],
      ['one', 'fine'],
    );
    expect(toldLeftOut(imported), [
      'Row 4: It has no date.',
      "Row 5: Its date can't be read.",
      'Row 6: It has more cells than the first row has names.',
    ]);
  });

  test('a file of something else is refused', () {
    for (final text in [
      '',
      '\n\n',
      'Hello, world',
      'Date,Title\n8 JUNE 2025,x',
      // What the old Privatium saves itself, with the text under Location.
      'Date,Title,Folder,Tag,Mood,Location,weather\n8 JUNE 2025,,,,,x,',
    ]) {
      expect(() => readDiaroCsv(text), throwsA(isA<ImportException>()));
    }
  });

  test('a row is known by its day, time and words, and nothing else', () {
    String ref(String row) => _only(row).ref;
    final first = ref('"8 JUNE 2025, 09:00 PM",a,b,Home,x,happy,,');
    expect(first, startsWith('csv:'));
    expect(ref('"8 June 2025, 9:00 pm", a ,"b\n",Work,,sad,here,'), first);
    expect({
      first,
      ref('"8 JUNE 2025, 09:01 PM",a,b,,,,,'),
      ref('"9 JUNE 2025, 09:00 PM",a,b,,,,,'),
      ref('8 JUNE 2025,a,b,,,,,'),
      ref('"8 JUNE 2025, 09:00 PM",b,a,,,,,'),
      ref('"8 JUNE 2025, 09:00 PM",ab,,,,,,'),
    }, hasLength(6));
    // Written out, as another version of the app must know it too.
    expect(
      _only('"8 JUNE 2025, 09:00 PM",A walk,By the river.,,,,,').ref,
      'csv:3b4ba3c52c8317c7de358d451f71c5a0a2f8e6d26867de9d5c91219110b2624f',
    );
  });

  test('without any words, all that is in the row counts', () {
    String ref(String row) => _only(row).ref;
    final first = ref('8 JUNE 2025,,,,,happy,,');
    expect(ref('8 JUNE 2025, ,,,, happy ,,'), first);
    expect({
      first,
      ref('8 JUNE 2025,,,,,sad,,'),
      ref('8 JUNE 2025,,,,,,Manila,'),
      ref('8 JUNE 2025,,,Home,,happy,,'),
      ref('8 JUNE 2025,,,,cold,happy,,'),
      ref('9 JUNE 2025,,,,,happy,,'),
    }, hasLength(6));
  });
}
