// OST-068 R6 (O2-140): the Dart lesson reader must give the expected answer on
// every case of the ONE shared vector file that the Rust port
// (`rust/parity/tests/r6_lesson.rs`) is also tested against, and both must
// read every lesson of `content/v1/`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/lesson_parse_eval.dart';
import 'support/listening_vectors.dart'
    show Json, writeVectorFile, writeVectors;

const _file = 'rust/parity/fixtures/lesson_parse.v1.json';

void main() {
  if (writeVectors) {
    test('write', () {
      final bases = lessonBases();
      writeVectorFile(_file, {
        'note':
            'O2-140: v1 lesson files and the answer of each reader, written '
            'by the Dart code (test/lesson_parse_vectors_test.dart, '
            'WRITE_VECTORS).',
        'bases': bases,
      }, buildLessonCases(bases));
    });
    return;
  }

  final doc = jsonDecode(File(_file).readAsStringSync()) as Json;
  final bases = doc['bases'] as Json;
  final cases = (doc['cases'] as List).cast<Json>();

  test('case ids are unique', () {
    expect({for (final c in cases) c['id']}, hasLength(cases.length));
  });

  test('every reason in the source has a case', () {
    final seen = {for (final c in cases) ...(c['expect'] as Json).values};
    expect(
      seen,
      containsAll([
        'ok', 'argument nothing', 'type', 'content parse', 'content schema', //
        'content duplicateJsonKey', 'content resourceLimit',
      ]),
    );
    final source = File('lib/app/curriculum/v1_lesson.dart').readAsStringSync();
    final messages = [
      for (final m in RegExp(
        r"FormatException\(\s*'([^']*)'",
      ).allMatches(source))
        m[1]!,
    ];
    expect(messages, hasLength(greaterThan(35)));
    for (final message in messages) {
      final pattern = RegExp(
        '^format ${message.split(RegExp(r'\$\{?[\w.]+\}?')).map(RegExp.escape).join('.*')}\$',
      );
      expect(seen.any((s) => pattern.hasMatch('$s')), isTrue, reason: message);
    }
  });

  for (final c in cases) {
    test('${c['id']}', () {
      final bytes = caseBytes(bases, c);
      for (final MapEntry(key: reader, value: want)
          in (c['expect'] as Json).entries) {
        expect(outcome(reader, bytes), want, reason: reader);
        if (want == 'ok') {
          final source = jsonDecode(utf8.decode(bytes)) as Json;
          expect(
            lessonJson(readLesson(reader, bytes)),
            withDefaults(reader == 'envelope' ? toFlat(source) : source),
            reason: reader,
          );
        }
      }
    });
  }

  test('every lesson file, today\'s form and envelope form', () {
    final files = Directory('content/v1')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'));
    expect(files, isNotEmpty);
    for (final file in files) {
      final bytes = file.readAsBytesSync();
      final source = jsonDecode(utf8.decode(bytes)) as Json;
      final want = withDefaults(source);
      final envelope = utf8.encode(jsonEncode(toEnvelope(source)));
      expect(lessonJson(readLesson('flat', bytes)), want, reason: file.path);
      expect(lessonJson(readLesson('old', bytes)), want, reason: file.path);
      expect(
        lessonJson(readLesson('envelope', envelope)),
        want,
        reason: file.path,
      );
    }
  });
}
