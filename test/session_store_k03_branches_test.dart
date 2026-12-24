import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/session_store.dart';

// K03/K07 remaining branches. Product SessionStore, AccountDataOperations and
// their reset run against a synthetic local
// directory with real File IO. Nothing here mocks persistence.
void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('ostinato_k03_branches_');
  });
  tearDown(() {
    root.deleteSync(recursive: true);
  });

  PersistedSession session(String lessonId) => PersistedSession(
    schemaVersion: PersistedSession.currentSchemaVersion,
    disciplineId: 'guitar',
    lessonId: lessonId,
    completedAt: DateTime.utc(2026, 10, 21, 12),
    elapsedSeconds: 120,
    sampleCount: 40,
    outCount: 3,
  );
  SessionStore reopen() => SessionStore(directoryProvider: () async => root);
  File journal() =>
      File('${root.path}/camera_summaries/local.jsonl')
        ..parent.createSync();
  List<int> line(PersistedSession s) =>
      utf8.encode('${jsonEncode(s.toJson())}\n');

  // "ü" is 0xC3 0xBC. A write torn after its first byte leaves invalid UTF-8.
  final List<int> tornMultibyteTail = <int>[
    ...utf8.encode('{"v":1,"disciplineId":"guitar","lessonId":"g'),
    0xc3,
  ];

  test('half multibyte UTF-8 tail: last readable record survives', () async {
    final damaged = <int>[
      ...line(session('committed-çalış')),
      ...tornMultibyteTail,
    ];
    await journal().writeAsBytes(damaged, flush: true);

    expect((await reopen().lastSession())?.lessonId, 'committed-çalış');
  });

  test(
    'half multibyte UTF-8 tail: next save lands and damaged bytes are kept',
    () async {
      final damaged = <int>[
        ...line(session('committed-before')),
        ...tornMultibyteTail,
      ];
      await journal().writeAsBytes(damaged, flush: true);

      await reopen().save(session('committed-after'));

      final bytes = await journal().readAsBytes();
      expect(bytes.sublist(0, damaged.length), damaged);
      expect(bytes[damaged.length], 0x0a);
      expect((await reopen().lastSession())?.lessonId, 'committed-after');
    },
  );

  test('invalid UTF-8 in a middle line does not hide later records', () async {
    final damaged = <int>[
      ...line(session('oldest')),
      0xff,
      0xfe,
      0x0a,
      ...line(session('newest')),
    ];
    await journal().writeAsBytes(damaged, flush: true);

    expect((await reopen().lastSession())?.lessonId, 'newest');
    expect(await journal().readAsBytes(), damaged);
  });

  test(
    'journal made only of invalid bytes reads as empty, then accepts a save',
    () async {
      final damaged = <int>[0xc3, 0x0a, 0xe2, 0x82];
      await journal().writeAsBytes(damaged, flush: true);

      expect(await reopen().lastSession(), isNull);
      await reopen().save(session('first-readable'));

      final bytes = await journal().readAsBytes();
      expect(bytes.sublist(0, damaged.length), damaged);
      expect((await reopen().lastSession())?.lessonId, 'first-readable');
    },
  );

  test('existing zero-byte journal: save adds no leading separator', () async {
    await journal().writeAsBytes(const <int>[], flush: true);
    expect(await journal().length(), 0);
    expect(await reopen().lastSession(), isNull);

    await reopen().save(session('first'));

    final text = await journal().readAsString();
    expect(text, '${jsonEncode(session('first').toJson())}\n');
    expect((await reopen().lastSession())?.lessonId, 'first');
  });
}
