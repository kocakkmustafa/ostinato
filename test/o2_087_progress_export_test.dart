// O2-087: the learner's copy of their progress. Reading the copy back gives the
// same progress; only the pinned fields can appear; a newer app's file is never
// presented as "no progress".
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/piano/piano_tuning.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_record_parts.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/screens/progress_export_card.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';

import 'support/practice_host.dart';

const _account = '00000000-0000-4000-8000-000000000001';
final _day = DateTime.utc(2026, 12, 22, 9);

/// The whole allow-list, spelled out: a new field must be added here by hand.
const _allowed = {
  'schema', 'schemaVersion', 'createdAt', 'practice', 'checks', 'testParts', //
  'lessonId', 'runs', 'bestAccuracy', 'bestHeard', 'bestBpm', 'lastRunAt',
  'passedAt', 'passedBpm', 'passedCriteria', 'evidence',
  'completedAt', 'completedBpm', 'completedCriteria',
  'at', 'index', 'passed',
  // O2-085-T2: the real attempts, note counts only.
  'bests', 'criteria', 'bpm', 'correct', 'different', 'unheard',
  // O2-164: how far the piano is from standard pitch, in cents.
  'pianoTuning', 'cents', 'keyCents', 'measuredAt',
};

V1PracticeRecord _practice(String id, {bool completed = true}) =>
    V1PracticeRecord(
      lessonId: id,
      runs: 3,
      bestAccuracy: 14 / 15,
      bestHeard: 13 / 15,
      bestBpm: 72,
      bests: [
        BestAttempt(
          criteria: 1,
          passed: true,
          bpm: 72,
          correct: 12,
          different: 1,
          unheard: 2,
          at: _day,
        ),
      ],
      lastRunAt: _day,
      passedAt: _day,
      passedBpm: 60,
      passedCriteria: 1,
      completedAt: completed ? _day : null,
      completedBpm: completed ? 72 : null,
      completedCriteria: completed ? 1 : null,
    );

ProgressExport _export({Map<String, V1PracticeRecord>? practice}) =>
    ProgressExport(
      createdAt: _day,
      practice: practice ?? {'gtr-s1-m02-02': _practice('gtr-s1-m02-02')},
    );

void _keys(Object? node, Set<String> into) {
  if (node is Map) {
    into.addAll(node.keys.cast());
    for (final v in node.values) {
      _keys(v, into);
    }
  } else if (node is List) {
    for (final v in node) {
      _keys(v, into);
    }
  }
}

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('o2087x');
    V1ProgressQuarantineNotice.resetForTest();
    V1ProgressNewerSchemaNotice.resetForTest();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Directory> root() async => dir;
  Future<ProgressExport> collect([String? account]) =>
      ProgressExport.collect(account, directoryProvider: root, now: () => _day);
  File file(String name, [String? account]) =>
      File('${dir.path}/${account == null ? '' : 'accounts/$account/'}$name')
        ..createSync(recursive: true);

  /// Real files, with fields a newer or careless build might have added.
  void seed([String? account]) {
    const foreign = {'email': 'a@b.example', 'token': 'T0KEN', 'audio': 'UklG'};
    file('v1_practice_progress.v1.json', account).writeAsStringSync(
      jsonEncode({
        'schemaVersion': 2,
        'records': [
          {..._practice('gtr-s1-m02-02').toJson(), ...foreign},
          // Passed at the opening tempo, not completed.
          _practice('gtr-s1-m02-03', completed: false).toJson(),
        ],
        ...foreign,
      }),
    );
    file(V1LessonCheckStore.fileName, account).writeAsStringSync(
      jsonEncode({
        'schemaVersion': 2,
        'records': [
          for (final (i, e) in V1CheckEvidence.values.indexed)
            {
              ...V1LessonCheck(
                lessonId: 'ear-s1-m01-0${i + 1}',
                evidence: e,
                at: _day,
              ).toJson(),
              ...foreign,
            },
        ],
      }),
    );
    file(TestFlowStore.fileName, account).writeAsStringSync(
      jsonEncode({
        'schemaVersion': 2,
        'lessons': {
          'ear-s1-test': [
            for (final (i, passed) in [true, false].indexed)
              {
                ...TestSectionResult(
                  index: i,
                  passed: passed,
                  at: _day,
                ).toJson(),
                ...foreign,
              },
          ],
        },
      }),
    );
  }

  test('round trip: export, read again, same progress', () async {
    seed();
    final out = await collect();
    final back = ProgressExport.decode(out.encode());
    expect(back.createdAt, _day);
    // The copy holds the pinned fields; what it leaves out is not compared.
    Object practice(ProgressExport e) => [
      for (final r in e.practice.values)
        {
          for (final f in ProgressExport.practiceFields)
            f: switch (f == 'runs' ? r.runs : r.toJson()[f]) {
              // As exact as the account keeps a share.
              final double share => (share * 1000000).round() / 1000000,
              final value => value,
            },
        },
    ];
    Object checks(ProgressExport e) => [
      for (final c in e.checks.values) c.toJson(),
    ];
    Object parts(ProgressExport e) => {
      for (final t in e.testParts.entries)
        t.key: [for (final p in t.value.values) p.toJson()],
    };
    expect(practice(back), practice(out));
    expect(checks(back), checks(out));
    expect(parts(back), parts(out));
    expect(out.practice, hasLength(2));
    expect(out.checks, hasLength(V1CheckEvidence.values.length));
    expect(out.testParts['ear-s1-test'], hasLength(2));
    expect(back.practice['gtr-s1-m02-03']!.passed, isTrue);
    expect(
      back.practice['gtr-s1-m02-03']!.completed,
      isFalse,
      reason: 'a pass must not come back as a completion',
    );
  });

  // O2-090: the phone that made a run has more digits than the account.
  test('the copy is the same on the phone that made the run and on one that '
      'got it from the account', () {
    String copy(DateTime at, double share, {required bool turned}) {
      final ids = ['gtr-s1-m02-02', 'gtr-s1-m02-03'];
      final order = turned ? ids.reversed : ids;
      return ProgressExport(
        createdAt: _day,
        practice: {
          for (final id in order)
            id: V1PracticeRecord(
              lessonId: id,
              runs: 1,
              bestAccuracy: share,
              bestHeard: share,
              bests: [
                BestAttempt(
                  criteria: 1,
                  passed: false,
                  bpm: 60,
                  correct: 13,
                  different: 4,
                  unheard: 0,
                  at: at,
                ),
              ],
              lastRunAt: at,
              passedAt: at,
              completedAt: at,
            ),
        },
        checks: {
          for (final id in order)
            id: V1LessonCheck(
              lessonId: id,
              evidence: V1CheckEvidence.selfReport,
              at: at,
            ),
        },
        testParts: {
          'gtr-s1-test': {
            for (final i in turned ? [1, 0] : [0, 1])
              i: TestSectionResult(index: i, passed: true, at: at),
          },
        },
      ).encode();
    }

    final made = copy(
      DateTime.utc(2026, 12, 22, 9, 0, 0, 123, 456),
      13 / 17,
      turned: true,
    );
    final synced = copy(
      DateTime.utc(2026, 12, 22, 9, 0, 0, 123),
      0.764706,
      turned: false,
    );
    expect(made, synced);
    expect(made, contains('"lastRunAt":"2026-12-22T09:00:00.123Z"'));
  });

  test('versioned, and only allow-listed fields, also signed in', () async {
    seed(_account);
    await FileSetupProfileStore(directoryProvider: root).update(
      (p) => p.withPianoTuning(
        PianoTuning(
          cents: -12.5,
          keyCents: const [-12, -12.5, -14],
          measuredAt: _day,
        ),
      ),
    );
    final text = (await collect(_account)).encode();
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['schema'], 'ostinato.progress-export');
    expect(json['schemaVersion'], 1);
    expect(json['createdAt'], '2026-12-22T09:00:00.000Z');
    final keys = <String>{};
    _keys(json, keys);
    expect(keys, _allowed);
    for (final secret in [_account, 'a@b.example', 'T0KEN', 'UklG', '@']) {
      expect(text, isNot(contains(secret)));
    }
    final other = await collect();
    expect(
      [other.practice, other.checks, other.testParts],
      everyElement(isEmpty),
      reason: 'other account unseen',
    );
    expect(other.pianoTuning?.cents, -12.5, reason: 'of the phone');
  });

  test('an id that is not a lesson id is refused', () {
    for (final id in ['a@b.example', _account, 'gtr-s1', 'x y', '']) {
      expect(
        () => _export(practice: {id: _practice(id)}).encode(),
        throwsFormatException,
        reason: id,
      );
    }
  });

  // Android hands the clipboard over in one piece of at most 1 MB, two bytes a
  // character: 400,000 characters leave a fifth of it free.
  test('every bundled lesson fits, full records, under 400k characters', () {
    final ids = [
      for (final course in ['gtr', 'ear', 'voc', 'pno'])
        for (final f in Directory('content/v1/$course').listSync())
          f.uri.pathSegments.last.replaceFirst('.json', ''),
    ];
    expect(ids.length, greaterThan(300));
    final text = _export(
      practice: {for (final id in ids) id: _practice(id)},
    ).encode();
    expect(text.length, lessThan(400000));
  });

  // ORD-OSTINATO-067: ten courses do not fit with named fields.
  test('ten courses, full records: short rows, and the same progress back', () {
    final ids = [
      for (final course in ['gtr', 'ear', 'voc', 'pno'])
        for (final f in Directory('content/v1/$course').listSync())
          f.uri.pathSegments.last.replaceFirst('.json', ''),
      for (final course in ['uke', 'bas', 'vln', 'flt', 'rhy', 'rth'])
        for (var i = 0; i < 165; i++)
          '$course-s${i ~/ 40 + 1}-m${(i % 40 ~/ 10 + 1).toString().padLeft(2, '0')}'
              '-${(i % 10 + 1).toString().padLeft(2, '0')}',
    ];
    expect(ids.length, greaterThan(1700));
    final export = _export(
      practice: {
        for (final (i, id) in ids.indexed)
          id: _practice(id, completed: i.isEven),
      },
    );
    final text = export.encode();
    expect(text.length, lessThan(ProgressExport.longFormLimit));
    expect(text, contains('"practiceColumns"'));
    final back = ProgressExport.decode(text);
    expect(back.encode(), text);
    expect(back.practice, hasLength(ids.length));
    for (final id in ids) {
      expect(
        back.practice[id]!.completed,
        export.practice[id]!.completed,
        reason: id,
      );
    }
  });

  test('read back: other schema, damaged and newer are told apart', () {
    final text = _export().encode();
    final newer = text.replaceFirst('"schemaVersion": 1', '"schemaVersion": 2');
    expect(() => ProgressExport.decode(newer), throwsA(isA<NewerSchemaFile>()));
    for (final bad in [
      '{}',
      '{',
      text.replaceFirst('progress-export', 'other'),
      text.replaceFirst('"schemaVersion": 1', '"schemaVersion": 0'),
    ]) {
      expect(() => ProgressExport.decode(bad), throwsFormatException);
    }
  });

  for (final name in [
    'v1_practice_progress.v1.json',
    V1LessonCheckStore.fileName,
    TestFlowStore.fileName,
  ]) {
    test('newer $name: no copy that reads as "no progress"', () async {
      final f = file(name)..writeAsStringSync('{"schemaVersion":3}');
      await expectLater(collect(), throwsA(isA<NewerSchemaFile>()));
      expect(f.readAsStringSync(), '{"schemaVersion":3}');
    });
  }

  group('card', () {
    Future<List<String>> tap(
      WidgetTester t,
      Future<ProgressExport> Function() collect, {
      bool clipboardFails = false,
      ProgressExportStores? stores,
    }) async {
      final copied = <String>[];
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.setData') return null;
        if (clipboardFails) throw PlatformException(code: 'too-large');
        copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await t.pumpWidget(
        practiceHost(
          Scaffold(
            body: ProgressExportCard(
              collect: (_) => collect(),
              storesFor: stores == null ? null : (_) => stores,
            ),
          ),
        ),
      );
      expect(copied, isEmpty, reason: 'nothing is copied before the press');
      await t.tap(find.byKey(const Key('settings-progress-copy')));
      await t.pumpAndSettle();
      return copied;
    }

    testWidgets('copies the text and says so', (t) async {
      final copied = await tap(t, () async => _export());
      expect(copied, [_export().encode()]);
      expect(find.text(SettingsCopy.progressCopyDone.$1), findsOneWidget);
    });

    testWidgets('reads the signed-in account\'s files', (t) async {
      final asked = <String?>[];
      await t.pumpWidget(
        practiceHost(
          AccountScope(
            connection: null,
            currentUserId: _account,
            child: Scaffold(
              body: ProgressExportCard(
                collect: (id) async {
                  asked.add(id);
                  return _export(practice: {});
                },
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('settings-progress-copy')));
      await t.pumpAndSettle();
      expect(asked, [_account]);
    });

    testWidgets('nothing saved: says so, clipboard untouched', (t) async {
      final copied = await tap(t, () async => _export(practice: {}));
      expect(copied, isEmpty);
      expect(find.text(SettingsCopy.progressCopyNothing.$1), findsOneWidget);
    });

    testWidgets('newer file: update message, clipboard untouched', (t) async {
      final copied = await tap(t, () async => throw const NewerSchemaFile());
      expect(copied, isEmpty);
      // No "try again" before "update the app": retrying cannot help.
      expect(find.text(SettingsCopy.progressCopyFailed.$1), findsNothing);
      expect(find.textContaining('Try again'), findsNothing);
      expect(find.text(SettingsCopy.progressNewerVersion.$1), findsOneWidget);
      expect(find.text(SettingsCopy.progressUpdateToSee.$1), findsOneWidget);
    });

    testWidgets('clipboard refuses: failure text', (t) async {
      await tap(t, () async => _export(), clipboardFails: true);
      expect(find.text(SettingsCopy.progressCopyFailed.$1), findsOneWidget);
      expect(find.text(SettingsCopy.progressCopyDone.$1), findsNothing);
    });

    testWidgets('damaged files: the copy says what is missing', (t) async {
      seed();
      file('v1_practice_progress.v1.json').writeAsStringSync('{');
      file(TestFlowStore.fileName).writeAsStringSync('{');
      final stores = ProgressExportStores(
        null,
        directoryProvider: root,
        now: () => _day,
      );
      final export = await t.runAsync(stores.read);
      final copied = await tap(t, () async => export!, stores: stores);
      expect(copied.single, contains('ear-s1-m01-01'));
      for (final copy in [
        SettingsCopy.progressCopyDone,
        SettingsCopy.progressQuarantined,
        TestFlowCopy.partsQuarantined,
      ]) {
        expect(find.text(copy.$1), findsOneWidget);
      }
    });
  });
}
