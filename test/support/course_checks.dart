// What a new course folder must hold before its lessons count as done
// (docs/course-factory.md). Returns every problem; empty means done.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:ostinato/app/app_message_id.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

final _placeholder = RegExp(r'\{[A-Za-z]\w*\}');

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// Every {en, tr} pair of [value].
Iterable<(String, String)> _pairs(Object? value) sync* {
  if (value is Map<String, dynamic>) {
    if (value case {'en': final String en, 'tr': final String tr}) {
      yield (en, tr);
    }
    for (final child in value.values) {
      yield* _pairs(child);
    }
  } else if (value is List<dynamic>) {
    for (final child in value) {
      yield* _pairs(child);
    }
  }
}

List<String> courseProblems(String course, {String root = '.'}) {
  final problems = <String>[];
  final folder = Directory('$root/content/v1/$course');
  final files =
      folder
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final lessons = <V1Lesson>[];
  final pairs = <(String, String)>{};
  final stamps = <String, String>{};
  for (final file in files) {
    final name = file.uri.pathSegments.last.replaceAll('.json', '');
    final bytes = file.readAsBytesSync();
    try {
      final lesson = V1Lesson.decode(bytes);
      if (lesson.id != name || lesson.course != course) {
        problems.add('$name: id or course differs from the file');
      }
      lessons.add(lesson);
      pairs.addAll(_pairs(jsonDecode(utf8.decode(bytes))));
      stamps[lesson.id] = sha256.convert(bytes).toString().substring(0, 12);
    } on Object catch (error) {
      problems.add('$name: $error');
    }
  }
  if (lessons.isEmpty) return [...problems, '$course: no lesson'];

  // One shape for level tests: `<course>-sN-test`, passed part by part; the
  // level view reads the result of those parts. Stage 0, the entry, has none.
  final ids = {for (final l in lessons) l.id};
  final catalog = V1CourseCatalog(lessons, course: course);
  for (var level = 1; level <= 4; level++) {
    final test = catalog.lesson('$course-s$level-test');
    if (test == null) {
      problems.add('stage $level: no level test');
    } else if (!test.hasTestFlow) {
      problems.add('${test.id}: a level test is taken in parts');
    }
  }
  for (var stage = 0; stage <= 4; stage++) {
    if (!lessons.any((l) => l.programme?.stage == stage)) {
      problems.add('stage $stage: no lesson');
    }
  }
  for (final l in lessons) {
    for (final other in l.prerequisites.where((p) => !ids.contains(p))) {
      problems.add('${l.id}: prerequisite $other does not exist');
    }
  }

  // A stored pass names a part only by its place, so the places are written
  // down: a part moved, replaced or inserted shows here.
  final parts = {
    for (final l in lessons)
      if (l.practice.sections.isNotEmpty)
        l.id: [
          for (final s in l.practice.sections)
            '${s.kind.name}${s.required ? '' : '?'} ${s.title.en}',
        ],
  };
  final pinned = File('${folder.path}/review/PARTS.md');
  final written = <String, List<String>>{};
  if (pinned.existsSync()) {
    for (final m in RegExp(
      r'^- (\S+): (.+)$',
      multiLine: true,
    ).allMatches(pinned.readAsStringSync())) {
      written.putIfAbsent(m.group(1)!, () => []).add(m.group(2)!.trimRight());
    }
  }
  for (final id in {...parts.keys, ...written.keys}) {
    if (jsonEncode(parts[id]) != jsonEncode(written[id])) {
      problems.add('$id: parts differ from review/PARTS.md');
    }
  }

  // Everything that walks `content/v1` takes a JSON file there for a lesson.
  for (final file in folder.listSync(recursive: true).whereType<File>()) {
    if (file.path.endsWith('.json') && file.parent.path != folder.path) {
      problems.add(
        '${file.uri.pathSegments.last}: only lessons are .json files',
      );
    }
  }

  // The reading record: one line per lesson, naming the text that was read.
  final reading = File('${folder.path}/review/READING.md');
  final read = <String, String>{
    if (reading.existsSync())
      for (final m in RegExp(
        r'^- (\S+) ([0-9a-f]{12})',
        multiLine: true,
      ).allMatches(reading.readAsStringSync()))
        m.group(1)!: m.group(2)!,
  };
  for (final MapEntry(key: id, value: stamp) in stamps.entries) {
    if (read[id] != stamp) problems.add('$id: not read as it stands');
  }
  final founder = File('${folder.path}/review/FOUNDER-LIST.md');
  if (!founder.existsSync() ||
      !founder.readAsStringSync().contains('NOT APPROVED')) {
    problems.add('$course: no founder list marked NOT APPROVED');
  }

  // 12 languages beside the English and Turkish of the lesson files.
  for (final tag in supportedLanguageTags) {
    if (AppTranslationsDelegate.wholeCatalogTags.contains(tag)) continue;
    final main = _json('$root/assets/l10n/$tag.json')['messages'] as Map;
    final path = '$root/assets/l10n/$tag.$course.json';
    if (!File(path).existsSync()) {
      problems.add('$tag: no language file');
      continue;
    }
    final own = _json(path)['messages'] as Map;
    for (final (en, tr) in pairs) {
      final id = appMessageId(en, tr);
      final text = main[id] ?? own[id];
      if (text is! String || text.trim().isEmpty) {
        if (text is! Map) problems.add('$tag: no translation for "$en"');
        continue;
      }
      List<String> holes(String s) =>
          _placeholder.allMatches(s).map((m) => m[0]!).toList()..sort();
      if (holes(text).join() != holes(en).join()) {
        problems.add('$tag: placeholders differ for "$en"');
      }
    }
    final wanted = {for (final (en, tr) in pairs) appMessageId(en, tr)};
    for (final id in own.keys.where((id) => !wanted.contains(id))) {
      problems.add('$tag: $id belongs to no lesson of $course');
    }
  }
  return problems;
}
