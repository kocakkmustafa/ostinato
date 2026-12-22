// O2-153: every work in the voice and guitar lessons names its source, and no
// lesson is left with an open one. The voice list is
// docs/legal/voice-works.v1.json, the guitar record CONTENT-RIGHTS-2.0.md.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

const _list = 'docs/legal/voice-works.v1.json';

/// The only lessons whose line is our own; every other one follows a source.
const _own = {'voc-s4-m19-14', 'voc-s4-m19-15', 'voc-s4-m19-16'};

/// The pieces of the repertoire module, named in their titles.
final _pieces = [
  for (var n = 2; n <= 17; n++) 'voc-s4-m19-${'$n'.padLeft(2, '0')}',
];

/// Wordings of a work that is still being looked for. Capital letters count:
/// "a locked jaw" is a singing tip.
final _open = RegExp(
  r'\bLOCKED\b|not chosen|is not written yet|selection pending|'
  r'to be (confirmed|transcribed|cleared)|needs transcription|'
  r'[Uu]ntil (such|approval|the source)|scan id not yet',
);

Map<String, Map<String, dynamic>> _lessons(String course) => {
  for (final file in Directory(
    'content/v1/$course',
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
  for (final id in _pieces) {
    if (!works.containsKey(id)) faults.add('$id: a piece without an entry');
  }
  for (final MapEntry(key: id, :value) in works.entries) {
    final entry = value as Map<String, dynamic>;
    final lesson = lessons[id];
    if (lesson == null) {
      faults.add('$id: no such lesson');
      continue;
    }
    final text = lesson['repertoire'] as String?;
    final sequence = (lesson['practice'] as Map)['sequence'] as String?;
    switch (entry['kind']) {
      case 'source':
        if (sequence == null) faults.add('$id: no line to sing');
        if (text == null || !text.contains(entry['scan'] as String)) {
          faults.add('$id: the lesson does not name the scan');
        }
        // Everything up to 1930; people whose work could be in the notes
        // died before 1926.
        for (final key in ['firstPrint', 'editionYear']) {
          if ((entry[key] as int) > 1930) faults.add('$id: $key too late');
        }
        for (final person in (entry['people'] as List).cast<Map>()) {
          if ((person['died'] as int) > 1925) {
            faults.add('$id: ${person['name']} died too late');
          }
        }
      case 'own':
        if (sequence == null) faults.add('$id: no line to sing');
        if (text != null) faults.add('$id: own exercise names a work');
        if (!_own.contains(id)) faults.add('$id: is not our own exercise');
      case 'pool':
        final members = (entry['members'] as List).cast<String>();
        if (members.isEmpty) faults.add('$id: empty pool');
        for (final member in members) {
          final kind = (works[member] as Map?)?['kind'];
          if (kind != 'source' && kind != 'own') {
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
  final voice = _lessons('voc');

  test('every work in the voice lessons has a source or is our own', () {
    expect(works, hasLength(37));
    expect(_faults(works, voice), isEmpty);
  });

  test('every line of the list can be read by the practice screen', () {
    for (final id in works.keys) {
      final sequence = (voice[id]!['practice'] as Map)['sequence'] as String?;
      if (sequence == null) continue;
      expect(PracticeScore.parse(sequence).events, isNotEmpty, reason: id);
    }
  });

  test('the bars of the lines written for this list are full', () {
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
    const meter = {
      'voc-s4-m19-02': (3.0, 11),
      'voc-s4-m19-08': (3.0, 17),
      'voc-s4-m19-14': (4.0, 16),
      'voc-s4-m19-15': (2.0, 8),
      'voc-s4-m19-16': (4.0, 16),
    };
    for (final MapEntry(key: id, value: (perBar, count)) in meter.entries) {
      final line = (voice[id]!['practice'] as Map)['sequence'] as String;
      final bars = line.replaceFirst(RegExp(r'^\d/\d: '), '').split(' | ');
      expect(bars, hasLength(count), reason: id);
      for (final bar in bars) {
        expect(
          bar.split(' ').map(length).fold(0.0, (a, b) => a + b),
          perBar,
          reason: '$id: $bar',
        );
      }
    }
  });

  test('every guitar lesson with a work stands in the guitar record', () {
    final record = File('docs/legal/CONTENT-RIGHTS-2.0.md').readAsStringSync();
    for (final MapEntry(key: id, value: lesson) in _lessons('gtr').entries) {
      final text = lesson['repertoire'] as String?;
      if (text == null) continue;
      expect(record, contains('`$id`'));
      expect(_open.hasMatch(text), isFalse, reason: id);
    }
  });

  group('the check finds', () {
    Map<String, dynamic> copy() =>
        jsonDecode(jsonEncode(works)) as Map<String, dynamic>;

    test('a work without an entry', () {
      expect(
        _faults(copy()..remove('voc-s4-m19-06'), voice),
        contains('voc-s4-m19-06: names a work without an entry'),
      );
    });
    test('an entry marked unclear', () {
      final list = copy();
      (list['voc-s4-m19-06'] as Map)['kind'] = 'unclear';
      expect(
        _faults(list, voice),
        contains('voc-s4-m19-06: kind unclear is not allowed'),
      );
    });
    test('a piece that is named in its title only', () {
      final lessons = {
        ...voice,
        'voc-s4-m19-06': {...voice['voc-s4-m19-06']!}..remove('repertoire'),
      };
      expect(
        _faults(copy()..remove('voc-s4-m19-06'), lessons),
        contains('voc-s4-m19-06: a piece without an entry'),
      );
    });
    test('a work that is passed off as our own', () {
      final list = copy();
      (list['voc-s4-m19-06'] as Map)['kind'] = 'own';
      final lessons = {
        ...voice,
        'voc-s4-m19-06': {...voice['voc-s4-m19-06']!}..remove('repertoire'),
      };
      expect(
        _faults(list, lessons),
        contains('voc-s4-m19-06: is not our own exercise'),
      );
    });
    test('an editor who died too late', () {
      final list = copy();
      ((list['voc-s4-m19-06'] as Map)['people'] as List).add({
        'name': 'X',
        'died': 1938,
      });
      expect(_faults(list, voice), contains('voc-s4-m19-06: X died too late'));
    });
    test('a lesson that still looks for its source', () {
      final lessons = {
        ...voice,
        'voc-s4-m19-06': {
          ...voice['voc-s4-m19-06']!,
          'repertoire': 'LOCKED pending legal review',
        },
      };
      expect(
        _faults(copy(), lessons),
        contains('voc-s4-m19-06: the lesson still looks for its source'),
      );
    });
  });
}
