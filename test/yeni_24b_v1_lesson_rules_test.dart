import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_content/motion_content.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';

/// YENİ-24b: documents behaviour that already holds after YENİ-24 (no
/// behaviour change): file name equals lesson id for every content file, an
/// explicit `null` on an optional key is rejected, and a file that breaks a
/// Core envelope rule throws `ContentException`.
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

  group('rejects', () {
    for (final key in ['repertoire', 'legacy']) {
      test('an explicit null on the optional key $key', () {
        expect(
          () => V1Lesson.decode(bytes({...source(), key: null})),
          throwsA(anything),
        );
        expect(
          () => V1Lesson.fromJson({...source(), key: null}),
          throwsFormatException,
        );
      });
    }

    test('a file that breaks a Core envelope rule with ContentException', () {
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
  });
}
