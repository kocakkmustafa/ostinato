// O2-166: every work in the piano lessons names its source, and no lesson is
// left with an open one. The list is docs/legal/piano-works.v1.json.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _list = 'docs/legal/piano-works.v1.json';

/// Wordings of a work that is still being looked for.
final _open = RegExp(
  r'\bLOCKED\b|NEEDS TRANSCRIPTION|selection pending|review pending|'
  r'check pending|[Nn]ot yet (compared|recorded)|scan id not yet|'
  r'[Nn]eeds transcription|to be (confirmed|transcribed|cleared)',
);

Map<String, Map<String, dynamic>> _lessons() => {
  for (final file in Directory(
    'content/v1/pno',
  ).listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
    file.uri.pathSegments.last.replaceAll('.json', ''):
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
};

/// What is wrong with the list, one line per fault.
List<String> _faults(
  Map<String, dynamic> works,
  Map<String, Map<String, dynamic>> lessons,
) {
  final faults = <String>[];
  for (final MapEntry(key: id, value: lesson) in lessons.entries) {
    if (lesson['repertoire'] != null && !works.containsKey(id)) {
      faults.add('$id: names a work without an entry');
    }
    if (_open.hasMatch(jsonEncode(lesson))) {
      faults.add('$id: the lesson still looks for its source');
    }
  }
  for (final MapEntry(key: id, :value) in works.entries) {
    final entry = value as Map<String, dynamic>;
    final lesson = lessons[id];
    if (lesson == null) {
      faults.add('$id: no such lesson');
      continue;
    }
    switch (entry['kind']) {
      case 'source':
        final text = lesson['repertoire'] as String?;
        if ((lesson['practice'] as Map)['hands'] == null) {
          faults.add('$id: no line to play');
        }
        if (text == null || !text.contains(entry['scan'] as String)) {
          faults.add('$id: the lesson does not name the scan');
        }
        // Everything up to 1930; people whose work is in the notes died
        // before 1926.
        for (final key in ['firstPrint', 'editionYear']) {
          if ((entry[key] as int) > 1930) faults.add('$id: $key too late');
        }
        if (text != null && !text.contains('${entry['editionYear']}')) {
          faults.add('$id: the lesson names another edition');
        }
        for (final person in (entry['people'] as List).cast<Map>()) {
          if ((person['died'] as int) > 1925) {
            faults.add('$id: ${person['name']} died too late');
          }
        }
        // What an editor added is left out; the edition itself is old enough
        // in the countries that count 70 years from a death.
        if (entry['editorNotUsed'] case final Map editor) {
          if ((editor['died'] as int) > 1955) {
            faults.add('$id: ${editor['name']} died too late');
          }
        }
      case 'pool':
        final members = (entry['members'] as List).cast<String>();
        if (members.isEmpty) faults.add('$id: empty pool');
        for (final member in members) {
          if ((works[member] as Map?)?['kind'] != 'source') {
            faults.add('$id: $member has no entry of its own');
          }
        }
      default:
        faults.add('$id: kind ${entry['kind']} is not allowed');
    }
  }
  return faults;
}

void main() {
  final works =
      (jsonDecode(File(_list).readAsStringSync()) as Map)['works']
          as Map<String, dynamic>;
  final piano = _lessons();
  Map<String, dynamic> copy() =>
      jsonDecode(jsonEncode(works)) as Map<String, dynamic>;

  test('every work in the piano lessons has a source', () {
    expect(works, hasLength(19));
    expect(_faults(works, piano), isEmpty);
  });

  test('the exact count of the course: 157 lessons and 3 level tests', () {
    expect(piano, hasLength(160));
    expect(
      piano.keys.where((id) => id.endsWith('-test')),
      unorderedEquals(['pno-s1-test', 'pno-s2-test', 'pno-s3-test']),
    );
    expect(
      piano.values.where((l) => l['expertPending'] != true),
      isEmpty,
      reason: 'no teacher has checked a piano lesson yet',
    );
  });

  // What an open piano course could say about itself. A lesson that changes its
  // group changes this table in the same commit.
  test('how each lesson is judged, counted', () {
    final groups = <String, List<String>>{};
    for (final MapEntry(key: id, value: lesson) in piano.entries) {
      final practice = lesson['practice'] as Map;
      final group = practice.containsKey('sections')
          ? 'test in parts'
          : practice.containsKey('hands')
          ? 'line played on the keys'
          : practice.containsKey('line')
          ? 'new lines, one after another'
          : practice.containsKey('drill')
          ? 'questions on the screen'
          : practice.containsKey('sequence')
          ? 'three single notes heard'
          : lesson['fallback'] as String;
      (groups[group] ??= []).add(id.substring(4));
    }
    expect(groups['line played on the keys'], hasLength(136));
    expect(
      groups['test in parts'],
      unorderedEquals([
        's1-test',
        's2-test',
        's3-test',
        // Two checkpoints, each one new line.
        's2-m09-11',
        's3-m13-12',
      ]),
    );
    expect(groups['questions on the screen'], hasLength(5));
    expect(groups['three single notes heard'], ['s1-m01-06']);
    expect(groups['camera'], unorderedEquals(['s1-m01-01', 's1-m01-02']));
    expect(groups['noEngine'], unorderedEquals(['s1-m01-08', 's2-m09-10']));
    expect(
      groups['new lines, one after another'],
      unorderedEquals([
        's1-m04-09',
        's2-m09-03',
        's2-m09-04',
        's2-m09-05',
        's2-m09-08',
        's2-m09-09',
        's3-m13-11',
      ]),
    );
    expect(groups['selfCheck'], ['s1-m01-04']);
    expect(groups['held'], ['s3-m14-16']);
    expect(groups, hasLength(9));
  });

  test('the pieces of the repertoire module are all in the pool', () {
    expect((works['pno-s3-m14-16'] as Map)['members'], [
      for (var n = 4; n <= 13; n++) 'pno-s3-m14-${'$n'.padLeft(2, '0')}',
    ]);
  });

  test('the Gurlitt line has 16 bars of 6/8 in both hands', () {
    const beats = {'w': 4.0, 'h': 2.0, 'q': 1.0, 'e': 0.5, 's': 0.25};
    double length(String token) => token
        .split(':')
        .last
        .split('~')
        .map((part) {
          final value = beats[part.replaceAll('r', '')[0]]!;
          return part.contains('.') ? value * 1.5 : value;
        })
        .fold(0, (a, b) => a + b);
    final practice = piano['pno-s3-m11-11']!['practice'] as Map;
    for (final line in [
      ...(practice['hands'] as Map).values.cast<String>(),
      practice['sequence'] as String,
    ]) {
      // Bars 6-7 and 14-15 are one group each: a note is held over the line.
      final bars = line.replaceFirst('3/4: ', '').split(' | ');
      expect(
        [
          for (final bar in bars)
            bar.split(' ').map(length).fold(0.0, (a, b) => a + b),
        ],
        [for (var i = 0; i < 14; i++) i == 5 || i == 12 ? 6.0 : 3.0],
      );
    }
  });

  group('the check finds', () {
    test('a work without an entry', () {
      expect(
        _faults(copy()..remove('pno-s3-m11-11'), piano),
        contains('pno-s3-m11-11: names a work without an entry'),
      );
    });
    test('a lesson that names another scan', () {
      final list = copy();
      (list['pno-s3-m14-14'] as Map)['scan'] = 'https://example.org/other';
      expect(
        _faults(list, piano),
        contains('pno-s3-m14-14: the lesson does not name the scan'),
      );
    });
    test('a person who died too late', () {
      final list = copy();
      ((list['pno-s3-m14-12'] as Map)['people'] as List).add({
        'name': 'X',
        'died': 1938,
      });
      expect(_faults(list, piano), contains('pno-s3-m14-12: X died too late'));
    });
    test('a pool piece without an entry of its own', () {
      expect(
        _faults(copy()..remove('pno-s3-m14-13'), piano),
        contains('pno-s3-m14-16: pno-s3-m14-13 has no entry of its own'),
      );
    });
    test('a lesson that still looks for its source', () {
      final lessons = {
        ...piano,
        'pno-s3-m14-14': {
          ...piano['pno-s3-m14-14']!,
          'repertoire': 'Public domain, legal review pending.',
        },
      };
      expect(
        _faults(copy(), lessons),
        contains('pno-s3-m14-14: the lesson still looks for its source'),
      );
    });
  });
}
