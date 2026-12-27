import 'package:flutter_test/flutter_test.dart';
import 'package:privatium/data/columns.dart';
import 'package:privatium/data/day.dart';
import 'package:privatium/data/imported.dart';
import 'package:privatium/imports/diaro_backup.dart';

import '../support/import_files.dart';

/// 9 pm on June 8, 2025 in Manila, which is 1 pm in UTC.
final _evening = '${DateTime.utc(2025, 6, 8, 13).millisecondsSinceEpoch}';

const _moods = [
  {'uid': '1', 'title': 'Awesome', 'weight': '5'},
  {'uid': '2', 'title': 'Happy', 'weight': '4'},
  {'uid': '3', 'title': 'Neutral', 'weight': '3'},
  {'uid': '4', 'title': 'Bad', 'weight': '2'},
  {'uid': '5', 'title': 'Awful', 'weight': '1'},
];

Map<String, String> _row([Map<String, String> columns = const {}]) => {
  'uid': 'e1',
  'date': _evening,
  'tz_offset': '+08:00',
  'title': 'A walk',
  'text': 'By the river.',
  'folder_uid': '',
  'location_uid': '',
  'tags': '',
  'primary_photo_uid': '',
  'weather_temperature': '0.0',
  'weather_icon': '',
  'weather_description': '',
  'mood': '0',
  ...columns,
};

ImportedJournal _import(
  List<Map<String, String>> entries, {
  Map<String, List<Map<String, String>>> tables = const {},
}) => readDiaroBackup(
  diaroXml({'diaro_moods': _moods, ...tables, 'diaro_entries': entries}),
);

ImportedEntry _only(
  Map<String, String> columns, {
  Map<String, List<Map<String, String>>> tables = const {},
}) {
  final imported = _import([_row(columns)], tables: tables);
  expect(toldLeftOut(imported), isEmpty);
  return imported.entries.single;
}

void main() {
  test('an entry with everything there is', () {
    final imported = _import(
      [
        _row({
          'uid': '0a1b2c',
          'title': 'Tom & Ann',
          'text': 'It was <cold>.\n\nVery cold 🥶.\n',
          'folder_uid': 'f1',
          'location_uid': 'l1',
          'tags': ',t2,t1,',
          'primary_photo_uid': 'a1',
          'weather_temperature': '28.6',
          'weather_icon': 'day-cloudy',
          'weather_description': 'scattered clouds',
          'mood': '2',
        }),
      ],
      tables: {
        'diaro_folders': [
          {'uid': 'f1', 'title': 'Trips', 'color': '#673AB7', 'pattern': ''},
        ],
        'diaro_tags': [
          {'uid': 't1', 'title': 'river'},
          {'uid': 't2', 'title': 'cold'},
        ],
        'diaro_locations': [
          {
            'uid': 'l1',
            'title': 'Baywalk',
            'address': 'Manila',
            'lat': '14.5',
            'lng': '120.9',
            'zoom': '11',
          },
        ],
        'diaro_attachments': [
          {'uid': 'a1', 'entry_uid': '0a1b2c', 'filename': 'one.jpg'},
          {'uid': 'a2', 'entry_uid': '0a1b2c', 'filename': 'two.jpg'},
        ],
        'diaro_templates': [
          {'uid': 'x', 'name': 'Not an entry'},
        ],
      },
    );

    expect(imported.source, EntrySource.diaro);
    expect(imported.leftOut, isEmpty);
    expect(imported.fileCount, 2);
    expect(imported.folderColors, {'Trips': 0x673ab7});
    final entry = imported.entries.single;
    expect(entry.ref, '0a1b2c');
    expect(entry.kind, EntryKind.entry);
    expect(entry.createdAt, isNull);
    expect(told(entry), {
      'when': '2025-06-08 21:00',
      'title': 'Tom & Ann',
      'text': 'It was <cold>.\n\nVery cold 🥶.',
      'mood': 'happy',
      'folder': 'Trips',
      'tags': ['cold', 'river'],
      'extras': {
        'mood': 'Happy',
        'location': {
          'title': 'Baywalk',
          'address': 'Manila',
          'lat': '14.5',
          'lng': '120.9',
        },
        'weather': {
          'temperature': '28.6',
          'icon': 'day-cloudy',
          'description': 'scattered clouds',
        },
        'time_zone': '+08:00',
        'files': ['one.jpg', 'two.jpg'],
      },
    });
  });

  group('the day and time are those of where it was written', () {
    String when(DateTime moment, String zone) =>
        told(
              _only({
                'date': '${moment.millisecondsSinceEpoch}',
                'tz_offset': zone,
              }),
            )['when']!
            as String;

    test('on either side of midnight in UTC', () {
      final late = DateTime.utc(2025, 6, 7, 17, 30, 59);
      expect(when(late, '+08:00'), '2025-06-08 01:30');
      expect(when(late, '+00:00'), '2025-06-07 17:30');
      expect(when(late, '-05:00'), '2025-06-07 12:30');
      expect(when(late, '+05:30'), '2025-06-07 23:00');
      expect(when(DateTime.utc(2025, 1, 1, 2), '-05:00'), '2024-12-31 21:00');
    });

    test('before 1970 too', () {
      expect(
        when(DateTime.utc(1969, 7, 20, 20, 17), '+00:00'),
        '1969-07-20 20:17',
      );
    });

    test('and of this device when it is not said', () {
      final moment = DateTime.utc(2025, 6, 8, 13);
      final here = moment.toLocal();
      for (final zone in ['', 'null', 'Manila']) {
        final entry = _only({
          'date': '${moment.millisecondsSinceEpoch}',
          'tz_offset': zone,
        });
        expect(entry.day, Day.of(here));
        expect(entry.time, ClockTime.of(here));
      }
    });
  });

  test('all moods, by how good they are', () {
    expect(
      [
        for (var uid = 0; uid <= 6; uid++) _only({'mood': '$uid'}).mood,
      ],
      [null, ...Mood.values.reversed, null],
    );
    expect(_only({'mood': ''}).mood, isNull);
    expect(_only({'mood': 'null'}).mood, isNull);
  });

  test('a mood that someone has made or renamed', () {
    final entry = _only(
      {'mood': '9'},
      tables: {
        'diaro_moods': [
          {'uid': '9', 'title': 'Müde', 'weight': '2'},
        ],
      },
    );
    expect(entry.mood, Mood.sad);
    expect(entry.extras['mood'], 'Müde');
  });

  test('moods from before there was a table of them', () {
    Mood? mood(String uid) => readDiaroBackup(
      diaroXml({
        'diaro_entries': [
          _row({'mood': uid}),
        ],
      }),
    ).entries.single.mood;
    expect(mood('1'), Mood.veryHappy);
    expect(mood('5'), Mood.verySad);
    expect(mood('0'), isNull);
    expect(mood(''), isNull);
  });

  test('no degrees and nothing else is no weather', () {
    for (final degrees in ['0', '0.0', '', 'null']) {
      expect(_only({'weather_temperature': degrees}).extras, {
        'time_zone': '+08:00',
      });
    }
    expect(
      _only({'weather_temperature': '0', 'weather_icon': 'snow'})
          .extras['weather'],
      {'temperature': '0', 'icon': 'snow'},
    );
    expect(_only({'weather_temperature': '21'}).extras['weather'], {
      'temperature': '21',
    });
  });

  test('a folder, tag or place that is gone is left out', () {
    final entry = _only(
      {'folder_uid': 'gone', 'location_uid': 'null', 'tags': ',gone,,t1,'},
      tables: {
        'diaro_tags': [
          {'uid': 't1', 'title': 'river'},
        ],
      },
    );
    expect(entry.folder, isNull);
    expect(entry.tags, ['river']);
    expect(entry.extras, {'time_zone': '+08:00'});
  });

  test('an entry without a title, a text or most columns is one too', () {
    final imported = readDiaroBackup(
      diaroXml({
        'diaro_entries': [
          {'uid': 'a', 'date': _evening, 'tz_offset': '+08:00'},
          _row({'uid': 'b', 'title': '', 'text': '', 'archived': '0'}),
        ],
      }),
    );
    expect(imported.leftOut, isEmpty);
    expect(imported.entries, hasLength(2));
    for (final entry in imported.entries) {
      expect((entry.title, entry.text), ('', ''));
    }
  });

  test('what looks like nothing stays, if someone wrote it', () {
    final entry = _only({'title': 'null', 'text': 'null'});
    expect((entry.title, entry.text), ('null', 'null'));
  });

  test('CDATA and numbers for characters are read like any text', () {
    final entry = readDiaroBackup(
      '<?xml version="1.0"?><data version="2"><table name="diaro_entries"><r>'
      '<uid>a</uid><date>$_evening</date><tz_offset>+08:00</tz_offset>'
      '<title/><text><![CDATA[a < b]]> &amp; &#99;&#x64;</text>'
      '</r></table></data>',
    ).entries.single;
    expect(entry.title, '');
    expect(entry.text, 'a < b & cd');
  });

  test('a row that can’t be read is left out, and nothing in it told', () {
    final imported = _import([
      _row({'uid': 'a'}),
      _row({'uid': ''}),
      _row({'uid': 'c', 'date': 'secret'}),
      _row({'uid': 'd', 'date': ''}),
      _row({'uid': 'e', 'date': '99999999999999999'}),
      _row({'uid': 'f', 'archived': '1'}),
      _row({'uid': 'g'}),
    ]);
    expect([for (final entry in imported.entries) entry.ref], ['a', 'g']);
    expect(toldLeftOut(imported), [
      'Entry 2 in the file: It has no id.',
      "Entry 3 in the file: Its date can't be read.",
      "Entry 4 in the file: Its date can't be read.",
      "Entry 5 in the file: Its date can't be read.",
      'Entry 6 in the file: It was archived or deleted in Diaro.',
    ]);
  });

  group('is refused', () {
    void refused(String what, String xml, String reason) => test(what, () {
      expect(
        () => readDiaroBackup(xml),
        throwsA(
          isA<ImportException>().having(
            (error) => error.message,
            'message',
            allOf(contains(reason), isNot(contains('secret'))),
          ),
        ),
      );
    });
    final whole = diaroXml({
      'diaro_entries': [
        _row({'text': 'secret'}),
      ],
    });

    refused('another version', whole.replaceFirst('"2"', '"3"'), 'version 3');
    refused('no version', whole.replaceFirst(' version="2"', ''), 'unknown');
    refused('other XML', '<html><p>secret</p></html>', "isn't a backup");
    refused('no entries', diaroXml({'diaro_tags': []}), "isn't a backup");
    refused('half a file', whole.substring(0, whole.length ~/ 2), 'damaged');
    refused('a missing end', whole.replaceFirst('</text>', ''), 'damaged');
    refused('no end', whole.replaceFirst('</data>', ''), 'damaged');
  });
}
