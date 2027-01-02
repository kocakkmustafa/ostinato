// A made-up course of the new shape: one lesson and one level test per stage
// 0 to 4 (stage 0 is module `m00` of level 1). It is written into a temporary folder by the tests and is no part of
// the app.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:ostinato/app/app_message_id.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

Map<String, String> _t(String en) => {'en': en, 'tr': '$en (tr)'};

Map<String, Object> _lesson(
  String id,
  Map<String, Object> practice, {
  required String fallback,
  required int stage,
  List<Map<String, String>> selfCheck = const [],
}) => {
  'id': id,
  'title': _t('Sample $id'),
  'goal': _t('Plays four notes with the click.'),
  'explanation': [_t('Hold the instrument and play each note once.')],
  'referenceAudio': {'kinds': <String>[]},
  'practice': {
    ...practice,
    'programme': {
      'stage': stage,
      'week': 1,
      'session': 1,
      'sessionsPerWeek': 3,
      'sessionMinutes': [10, 15],
    },
  },
  'fallback': fallback,
  'safety': ['Ç'],
  'prerequisites': <String>[],
  'selfCheck': selfCheck,
  'commonErrors': <Object>[],
  'adaptation': _t('Play it slower.'),
  'minutes': 10,
  'expertPending': true,
};

Map<String, Object> _play(String id, int stage) => _lesson(
  id,
  {
    'measurement': ['M'],
    'engineSteps': ['A2', 'A3'],
    'task': _t('Play one note for each click.'),
    'sequence': 'C4 D4 E4 G4 | G4 E4 D4 C4',
    'tempo': {'open': 50, 'target': 60},
    'pass': {'levelDefault': true},
  },
  fallback: 'selfCheck',
  stage: stage,
);

Map<String, Object> _test(String id, int stage) => _lesson(
  id,
  {
    'measurement': ['M!'],
    'engineSteps': ['A3'],
    'task': _t('Clap the line.'),
    'pass': {'levelDefault': true},
    'sections': [
      {
        'title': _t('Eight claps'),
        'kind': 'clap',
        'sequence': '4/4: q q q q | q q q q',
        'tempo': {'open': 60, 'target': 80},
        'source': 'sample',
      },
    ],
  },
  fallback: 'held',
  stage: stage,
);

/// Lesson id to file content, in course order.
Map<String, Map<String, Object>> sampleCourse(String course) => {
  '$course-s1-m00-01': _play('$course-s1-m00-01', 0),
  for (var level = 1; level <= 4; level++) ...{
    '$course-s$level-m01-01': _play('$course-s$level-m01-01', level),
    '$course-s$level-test': _test('$course-s$level-test', level),
  },
};

Set<String> _english(Object? value) => switch (value) {
  {'en': final String en, 'tr': String()} => {en},
  Map<String, dynamic>() => {for (final v in value.values) ..._english(v)},
  List<dynamic>() => {for (final v in value) ..._english(v)},
  _ => const {},
};

/// Writes the course below [root] with everything `courseProblems` asks for.
void writeSampleCourse(Directory root, String course) {
  File out(String path) =>
      File('${root.path}/$path')..createSync(recursive: true);
  final lessons = sampleCourse(course);
  final reading = StringBuffer('# Reading of the sample course\n\n');
  final pairs = <(String, String)>{};
  for (final MapEntry(key: id, value: lesson) in lessons.entries) {
    final text = '${jsonEncode(lesson)}\n';
    out('content/v1/$course/$id.json').writeAsStringSync(text);
    final stamp = sha256.convert(utf8.encode(text)).toString().substring(0, 12);
    reading.writeln('- $id $stamp ok');
    for (final en in _english(jsonDecode(text))) {
      pairs.add((en, '$en (tr)'));
    }
  }
  out('content/v1/$course/review/READING.md').writeAsStringSync('$reading');
  out(
    'content/v1/$course/review/FOUNDER-LIST.md',
  ).writeAsStringSync('NOT APPROVED\n');
  for (final tag in supportedLanguageTags) {
    if (AppTranslationsDelegate.wholeCatalogTags.contains(tag)) continue;
    out('assets/l10n/$tag.json').writeAsStringSync(
      jsonEncode({'schemaVersion': 1, 'locale': tag, 'messages': {}}),
    );
    out('assets/l10n/$tag.$course.json').writeAsStringSync(
      jsonEncode({
        'schemaVersion': 1,
        'locale': tag,
        'messages': {
          for (final (en, tr) in pairs) appMessageId(en, tr): '[$tag] $en',
        },
      }),
    );
  }
}
