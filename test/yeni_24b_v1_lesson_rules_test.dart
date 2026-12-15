import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_content/motion_content.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';

/// YENİ-24b: documents behaviour that already holds after YENİ-24 (no
/// behaviour change).
///
/// - File name equals lesson id for every content file (read through
///   `V1Lesson.decode`).
/// - A file that breaks a Core envelope rule throws `ContentException`.
/// - An explicit `null` on an optional key (`repertoire`, `legacy`) differs
///   between the two paths: `decode` rejects it, the plain `fromJson` path
///   accepts it and reads it as absent.
void main() {
  final files =
      Directory('content/v1')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  Map<String, Object?> source() =>
      jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
          as Map<String, Object?>;

  Uint8List bytes(Object? json) =>
      Uint8List.fromList(utf8.encode(jsonEncode(json)));

  test('every content file name equals its lesson id', () {
    expect(files, isNotEmpty);
    for (final file in files) {
      final lesson = V1Lesson.decode(file.readAsBytesSync());
      expect(
        file.uri.pathSegments.last,
        '${lesson.id}.json',
        reason: file.path,
      );
    }
  });

  test('a file that breaks a Core envelope rule throws ContentException', () {
    expect(
      () => V1Lesson.decode(bytes({...source(), 'note': 'x'})),
      throwsA(
        isA<ContentException>().having(
          (e) => e.error.code,
          'code',
          ContentErrorCode.schema,
        ),
      ),
    );
  });

  group('explicit null on an optional key', () {
    for (final key in ['repertoire', 'legacy']) {
      test('decode rejects it, fromJson accepts it as absent: $key', () {
        final json = {...source(), key: null};
        // Core envelope path: the strict decoder refuses it.
        expect(
          () => V1Lesson.decode(bytes(json)),
          throwsA(
            isA<ContentException>().having(
              (e) => e.error.code,
              'code',
              ContentErrorCode.schema,
            ),
          ),
        );
        // Plain path: null is read as "not set".
        final lesson = V1Lesson.fromJson(json);
        expect(key == 'repertoire' ? lesson.repertoire : lesson.legacy, isNull);
      });
    }
  });
}
