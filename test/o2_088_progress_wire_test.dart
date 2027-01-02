// O2-088: what goes over the wire is the format the service agreed to. The
// fixture is the same file as in core (O2-083).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_content/motion_content.dart' show computeSha256Hex;
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/sync/progress_wire.dart';

/// Absent and null mean the same.
Object? _dense(Object? v) => switch (v) {
  final Map<dynamic, dynamic> m => {
    for (final e in m.entries)
      if (e.value != null) e.key: _dense(e.value),
  },
  final List<dynamic> l => [for (final x in l) _dense(x)],
  _ => v,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final file = File('test/fixtures/ostinato_progress_format2.v1.json');
  final operations =
      ((jsonDecode(file.readAsStringSync()) as Map)['operations'] as List)
          .cast<Map<String, dynamic>>();

  test('the fixture is the file of core', () {
    expect(
      computeSha256Hex(file.readAsBytesSync()),
      'a850f8d56ab63650218688b6e504cefa1194c53624790c72ff73e61b208b4535',
    );
    expect(operations, isNotEmpty);
  });

  test('every operation is read and written back equal', () {
    for (final op in operations) {
      final read = ServerRecord.fromJson({...op, 'versionTag': 'v1'});
      expect(read.record, isNotNull, reason: '${op['lessonId']}');
      final written = operationOf(
        read.record!,
        operationId: op['operationId'] as String,
        deviceId: op['deviceId'] as String,
        baseTag: op['baseTag'] as String?,
      );
      expect(
        _dense(jsonDecode(jsonEncode(written))),
        _dense(op),
        reason: '${op['lessonId']}',
      );
      expect(written.keys.toSet(), op.keys.toSet());
    }
  });

  test('equal records have equal prints, whatever the order', () {
    final op = operations.first;
    final payload = op['payload'] as Map<String, dynamic>;
    ServerRecord read(Map<String, dynamic> p) =>
        ServerRecord.fromJson({...op, 'payload': p, 'versionTag': 'v1'});
    final runs = payload['runsByDevice'] as Map<String, dynamic>;
    final turned = read({
      ...payload,
      'updatedAt': 5,
      'runsByDevice': {
        for (final e in runs.entries.toList().reversed) e.key: e.value,
      },
      'parts': [...(payload['parts'] as List).reversed],
    });
    final same = printOf(read(payload).record!);
    expect(printOf(turned.record!), same);
    expect(printOf(read({...payload, 'runsBase': 5}).record!), isNot(same));
  });

  test('a record of another format or shape is left alone, not dropped', () {
    final op = operations.first;
    for (final other in <Map<String, dynamic>>[
      {...op, 'format': 3},
      {
        ...op,
        'payload': {'runsBase': 'many'},
      },
      {...op, 'payload': null},
    ]) {
      final read = ServerRecord.fromJson({...other, 'versionTag': 'v1'});
      expect(read.record, isNull);
      expect(read.lessonId, op['lessonId']);
    }
  });

  test('a wrong head makes the whole answer unusable', () {
    final good = {...operations.first, 'versionTag': 'v1'};
    for (final bad in <Map<String, dynamic>>[
      {...good, 'lessonId': '../x'},
      {...good, 'courseId': 'ear'},
      {...good, 'generation': -1},
      {...good, 'deleted': null},
      {...good, 'versionTag': null},
    ]) {
      expect(
        () => ServerRecord.fromJson(bad),
        throwsA(anyOf(isA<FormatException>(), isA<TypeError>())),
      );
    }
  });

  test('every lesson of the catalogs can be synced; other ids not', () async {
    for (final course in ['gtr', 'ear', 'voc', 'pno']) {
      final lessons = (await V1CourseCatalog.load(course: course)).lessons;
      expect(lessons, isNotEmpty);
      for (final l in lessons) {
        expect(isSyncedLesson(l.id), isTrue, reason: l.id);
        expect(courseOfLesson(l.id), course);
      }
    }
    for (final id in [
      '',
      'gtr',
      'gtr-s1',
      'GTR-s1-m02-02',
      'gtr-s1-m02-02 ',
      'gtr-s1-m02-02\n',
      'gtr-s1-m02-02-03-04',
      'gtr-s1-${'a' * 9}',
      '../gtr-s1-m02',
      "gtr-s1-m02';",
    ]) {
      expect(isSyncedLesson(id), isFalse, reason: id);
    }
  });
}
