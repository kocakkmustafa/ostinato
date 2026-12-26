// OST-131 — v1 ilerleme dosyaları bozulursa kurs listesi açılmalı: bozuk
// biçim/şema/yinelenen kayıt fırlatmaz, dosya `.corrupt-<tarih>` adıyla
// cihazda karantinaya alınır (ağa gitmez, içerik günlüğe yazılmaz), en yeni 3
// kopya tutulur. Sıfırlama kurs dosyalarını siler, karantina kopyalarına
// dokunmaz. İki depo (ilerleme + ders işaretleri) aynı davranışı taşır.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

const _alice = '00000000-0000-4000-8000-000000000001';
const _bob = '00000000-0000-4000-8000-000000000002';
final _day = DateTime.utc(2026, 12, 3, 9);
const _marker = 'SECRET-MARKER-131';

typedef _Make = _Store Function(Directory root, {String? account});

abstract interface class _Store {
  Future<Object> load();
  Future<void> reset();
}

final class _Progress implements _Store {
  _Progress(this._s);
  final V1PracticeProgressStore _s;
  @override
  Future<Object> load() => _s.load();
  @override
  Future<void> reset() => _s.reset();
}

final class _Checks implements _Store {
  _Checks(this._s);
  final V1LessonCheckStore _s;
  @override
  Future<Object> load() => _s.load();
  @override
  Future<void> reset() => _s.reset();
}

class _Spec {
  const _Spec(this.name, this.file, this.make, this.good);
  final String name;
  final String file;
  final _Make make;

  /// One valid record body (without the envelope).
  final Map<String, Object?> good;
}

final _specs = <_Spec>[
  _Spec(
    'practice progress',
    'v1_practice_progress.v1.json',
    (root, {account}) => _Progress(
      V1PracticeProgressStore(
        directoryProvider: () async => root,
        accountUserId: account,
        now: () => _day,
      ),
    ),
    const {'lessonId': 'a', 'runs': 1, 'evidence': 'measured_practice'},
  ),
  _Spec(
    'lesson checks',
    'v1_lesson_checks.v1.json',
    (root, {account}) => _Checks(
      V1LessonCheckStore(
        directoryProvider: () async => root,
        accountUserId: account,
        now: () => _day,
      ),
    ),
    const {
      'lessonId': 'a',
      'evidence': 'self_report',
      'at': '2026-12-01T00:00:00.000Z',
    },
  ),
];

String _envelope(List<Object?> records, {Object? schema = 1}) =>
    jsonEncode({'schemaVersion': schema, 'records': records});

void main() {
  for (final spec in _specs) {
    group('${spec.name}: corrupt file', () {
      late Directory dir;
      late File file;
      setUp(() async {
        dir = await Directory.systemTemp.createTemp('ost131');
        file = File('${dir.path}/${spec.file}');
        V1ProgressQuarantineNotice.resetForTest();
      });
      tearDown(() async => dir.delete(recursive: true));

      Directory copies() => Directory('${dir.path}/device_only/damaged/local');
      List<String> corruptCopies() => copies().existsSync()
          ? ([
              for (final e in copies().listSync())
                // The mark beside them: test/o2_087_untold_notice_test.dart.
                if (!e.path.endsWith('/${spec.file}.untold'))
                  e.path.split('/').last,
            ]..sort())
          : [];

      Future<void> expectQuarantined(String content) async {
        file.writeAsStringSync(content);
        final store = spec.make(dir);
        expect(await store.load(), isEmpty, reason: 'course opens empty');
        expect(file.existsSync(), isFalse, reason: 'bad file moved away');
        expect(corruptCopies(), ['${spec.file}.corrupt-2026-12-03']);
        expect(
          File(
            '${copies().path}/${spec.file}.corrupt-2026-12-03',
          ).readAsStringSync(),
          content,
          reason: 'bytes kept untouched on the device',
        );
        expect(V1ProgressQuarantineNotice.takePending(), isTrue);
      }

      test('malformed JSON is quarantined, load does not throw', () async {
        await expectQuarantined('{');
      });

      test('top level is not an object', () async {
        await expectQuarantined('[1,2,3]');
      });

      // OST-227: an INT schemaVersion above 1 is a newer app's file and is
      // left untouched (test/practice_progress_newer_schema_test.dart). Every
      // other unsupported schemaVersion is still damage and still quarantined.
      for (final schema in <Object?>[0, -1, '2', 2.5, 2.0, true, null]) {
        test(
          'unsupported schemaVersion ${jsonEncode(schema)} is quarantined',
          () async {
            await expectQuarantined(_envelope([spec.good], schema: schema));
          },
        );
      }

      test('missing schemaVersion is quarantined', () async {
        await expectQuarantined(
          jsonEncode({
            'records': [spec.good],
          }),
        );
      });

      test('records is not a list', () async {
        await expectQuarantined(
          jsonEncode({'schemaVersion': 1, 'records': 'x'}),
        );
      });

      test('a record that is not an object / lacks lessonId', () async {
        await expectQuarantined(_envelope(['nope']));
        // Same day again: the second copy gets a suffix (see retention test);
        // here only the shape matters.
        file.writeAsStringSync(
          _envelope([
            {...spec.good}..remove('lessonId'),
          ]),
        );
        expect(await spec.make(dir).load(), isEmpty);
        expect(file.existsSync(), isFalse);
      });

      test('duplicate lessonId quarantines the whole file', () async {
        await expectQuarantined(_envelope([spec.good, spec.good]));
      });

      test(
        'a valid file is NOT quarantined and the notice stays off',
        () async {
          file.writeAsStringSync(_envelope([spec.good]));
          final loaded = await spec.make(dir).load();
          expect(loaded, isNotEmpty);
          expect(file.existsSync(), isTrue);
          expect(corruptCopies(), isEmpty);
          expect(V1ProgressQuarantineNotice.takePending(), isFalse);
        },
      );

      test('a missing file is an empty course, not a quarantine', () async {
        expect(await spec.make(dir).load(), isEmpty);
        expect(corruptCopies(), isEmpty);
        expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      });

      test('quarantined content never reaches logs or the notice', () async {
        final printed = <String>[];
        await runZoned(
          () async {
            file.writeAsStringSync(
              _envelope([
                {...spec.good, 'lessonId': _marker},
                {...spec.good, 'lessonId': _marker},
              ]),
            );
            expect(await spec.make(dir).load(), isEmpty);
          },
          zoneSpecification: ZoneSpecification(
            print: (self, parent, zone, line) => printed.add(line),
          ),
        );
        expect(printed.where((l) => l.contains(_marker)), isEmpty);
        expect(
          V1ProgressQuarantineNotice.takePending().toString(),
          isNot(contains(_marker)),
        );
      });

      test(
        'an unreadable file is an I/O failure: it throws, no quarantine',
        () async {
          file.writeAsStringSync(_envelope([spec.good]));
          await Process.run('chmod', ['000', file.path]);
          addTearDown(() => Process.run('chmod', ['644', file.path]));
          final store = spec.make(dir);
          await expectLater(store.load(), throwsA(isA<FileSystemException>()));
          expect(corruptCopies(), isEmpty);
          expect(V1ProgressQuarantineNotice.takePending(), isFalse);
        },
        skip: Platform.environment['USER'] == 'root' ? 'root reads 000' : false,
      );

      test(
        'retention: only the newest 3 copies are kept, names stay unique',
        () async {
          for (var i = 0; i < 4; i++) {
            file.writeAsStringSync('{ broken $i');
            expect(await spec.make(dir).load(), isEmpty);
          }
          expect(corruptCopies(), [
            '${spec.file}.corrupt-2026-12-03-2',
            '${spec.file}.corrupt-2026-12-03-3',
            '${spec.file}.corrupt-2026-12-03-4',
          ]);
          expect(
            File(
              '${copies().path}/${spec.file}.corrupt-2026-12-03-4',
            ).readAsStringSync(),
            '{ broken 3',
            reason: 'newest copy is the latest bad file',
          );
        },
      );

      test('reset deletes the course file and tmp leftovers only', () async {
        file.writeAsStringSync(_envelope([spec.good]));
        File('${file.path}.tmp').writeAsStringSync('half');
        File('${file.path}.corrupt-2026-11-01').writeAsStringSync('old');
        final aside = File('${copies().path}/${spec.file}.corrupt-2026-11-02')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('old');
        final other = File('${dir.path}/unrelated.txt')
          ..writeAsStringSync('keep');
        await spec.make(dir).reset();
        expect(aside.existsSync(), isTrue, reason: 'in their own folder too');
        expect(file.existsSync(), isFalse);
        expect(File('${file.path}.tmp').existsSync(), isFalse);
        expect(
          File('${file.path}.corrupt-2026-11-01').existsSync(),
          isTrue,
          reason: 'quarantine copies stay (retention keeps them bounded)',
        );
        expect(other.existsSync(), isTrue);
        expect(await spec.make(dir).load(), isEmpty);
      });

      test('a folder that cannot be made does not close the course', () async {
        // A plain file stands where the folder has to be.
        final blocked = File('${dir.path}/device_only')..writeAsStringSync('x');
        file.writeAsStringSync('{ broken');
        expect(await spec.make(dir).load(), isEmpty);
        final beside = File('${file.path}.corrupt-2026-12-03');
        expect(beside.readAsStringSync(), '{ broken');
        expect(file.existsSync(), isFalse);
        blocked.deleteSync();
        await settleDamagedCopies(dir);
        expect(beside.existsSync(), isFalse);
        expect(corruptCopies(), ['${spec.file}.corrupt-2026-12-03']);
      });

      test('reset on an empty directory is a no-op, not an error', () async {
        await spec.make(dir).reset();
      });

      test('reset touches only the signed-in account directory', () async {
        final a = Directory('${dir.path}/accounts/$_alice')
          ..createSync(recursive: true);
        final b = Directory('${dir.path}/accounts/$_bob')
          ..createSync(recursive: true);
        File(
          '${a.path}/${spec.file}',
        ).writeAsStringSync(_envelope([spec.good]));
        File(
          '${b.path}/${spec.file}',
        ).writeAsStringSync(_envelope([spec.good]));
        await spec.make(dir, account: _alice).reset();
        expect(File('${a.path}/${spec.file}').existsSync(), isFalse);
        expect(File('${b.path}/${spec.file}').existsSync(), isTrue);
      });
    });
  }

  group('practice progress: recordRun on a corrupt file', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ost131r');
      V1ProgressQuarantineNotice.resetForTest();
    });
    tearDown(() async => dir.delete(recursive: true));

    test('quarantines, then writes a fresh file with the new run', () async {
      File('${dir.path}/v1_practice_progress.v1.json').writeAsStringSync('{');
      final store = V1PracticeProgressStore(
        directoryProvider: () async => dir,
        now: () => _day,
      );
      final next = await store.recordRun('lesson-1', _summary());
      expect(next.runs, 1);
      expect(
        File(
          '${dir.path}/device_only/damaged/local/'
          'v1_practice_progress.v1.json.corrupt-2026-12-03',
        ).existsSync(),
        isTrue,
      );
      expect((await store.load()).keys, ['lesson-1']);
      expect(V1ProgressQuarantineNotice.takePending(), isTrue);
    });

    test('a fully populated record is read, not quarantined', () async {
      final record = V1PracticeRecord(
        lessonId: 'a',
        runs: 2,
        bestAccuracy: .9,
        bestHeard: .8,
        bestBpm: 70,
        lastRunAt: _day,
        passedAt: _day,
        passedBpm: 60,
        completedAt: _day,
        completedBpm: 70,
      );
      File(
        '${dir.path}/v1_practice_progress.v1.json',
      ).writeAsStringSync(_envelope([record.toJson()], schema: 2));
      final store = V1PracticeProgressStore(
        directoryProvider: () async => dir,
        now: () => _day,
      );
      expect((await store.load()).keys, ['a']);
      expect(V1ProgressQuarantineNotice.takePending(), isFalse);
      expect(
        dir
            .listSync(recursive: true)
            .where((e) => e.path.contains('.corrupt-')),
        isEmpty,
      );
    });
  });
}

PracticeRunSummary _summary() => PracticeRunSummary.of(
  score: _score,
  outcomes: const [],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: false,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);
