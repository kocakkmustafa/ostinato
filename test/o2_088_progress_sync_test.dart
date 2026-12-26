// O2-088: lesson progress between two phones, with the real files, the real
// merge (Rust) and a service that does what core's does. Design:
// docs/sync/O2-088-D-phone-sync.md.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/screens/settings_screen.dart'
    show ProgressResetSettingCard;
import 'package:ostinato/app/sync/progress_sync.dart';
import 'package:ostinato/app/sync/progress_sync_state.dart';

import 'support/progress_sync_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadRustForSync);

  late FakeProgressService service;
  setUp(() => service = FakeProgressService());

  /// Two phones of the same person, both syncing.
  Future<(Phone, Phone)> pair() async {
    final a = Phone(service), b = Phone(service);
    await a.sync.setOn(true);
    await b.sync.setOn(true);
    return (a, b);
  }

  group('two phones', () {
    test('both keep every run, and a second pass sends nothing', () async {
      final (a, b) = await pair();
      await a.play(lesson1, correct: 10);
      await b.play(lesson1);
      await b.play(lesson2);
      await a.sync.sync();
      await b.sync.sync();
      await a.sync.sync();
      for (final phone in [a, b]) {
        expect(await phone.runs(lesson1), 2);
        expect(await phone.runs(lesson2), 1);
        expect((await phone.practice().load())[lesson1]!.passed, isTrue);
        expect(phone.sync.status.phase, ProgressSyncPhase.upToDate);
        expect(phone.sync.status.lastSuccessAt, syncDay);
        expect(phone.sync.status.pending, 0);
      }
      expect(service.runs(anna, lesson1), 2);
      // Phone B found work of the other phone where it had its own.
      expect(b.sync.status.joined, 1);
      expect(a.sync.status.joined, 0);
      // The same lesson on the next day is still one lesson.
      await a.play(lesson1);
      await b.play(lesson1, at: syncDay.add(const Duration(days: 1)));
      await a.sync.sync();
      await b.sync.sync();
      await a.sync.sync();
      expect(b.sync.status.joined, 1);
      final pushes = service.pushes;
      await a.sync.sync();
      await b.sync.sync();
      expect(service.pushes, pushes);
    });

    test('a write between reading and sending is joined, not lost', () async {
      final (a, b) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await a.play(lesson1);
      await b.play(lesson1);
      var once = false;
      service.before = (_, request) async {
        if (!once && request['action'] == 'push') {
          once = true;
          await b.sync.sync();
        }
        return null;
      };
      await a.sync.sync();
      expect(service.runs(anna, lesson1), 3);
      expect(await a.runs(lesson1), 3);
      expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
    });

    test('a record that keeps changing is left for the next pass', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await a.play(lesson1);
      service.before = (user, request) {
        if (request['action'] == 'push') {
          final row = service.of(user)[lesson1]!;
          row['versionTag'] = '${row['versionTag']}x';
        }
        return null;
      };
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.waiting);
      expect(a.sync.status.pending, 1);
      service.before = null;
      await a.sync.sync();
      expect(service.runs(anna, lesson1), 2);
    });

    test('parts passed on two phones complete the test on both', () async {
      final (a, b) = await pair();
      await a.parts.record(testLesson, 0, passed: true, at: syncDay);
      await b.parts.record(testLesson, 1, passed: true, at: syncDay);
      await a.sync.sync();
      await b.sync.sync();
      await a.sync.sync();
      for (final phone in [a, b]) {
        final check = (await phone.checks.load())[testLesson];
        expect(check?.evidence, V1CheckEvidence.testPass);
        expect(await phone.parts.load(testLesson), hasLength(2));
      }
    });

    test(
      'own checks on two phones complete the test as a self-report',
      () async {
        final (a, b) = await pair();
        Future<void> own(Phone phone, int part) => phone.parts.record(
          ownTestLesson,
          part,
          passed: true,
          criteria: null,
          at: syncDay.add(Duration(hours: part)),
        );
        await own(a, 0);
        await a.sync.sync();
        expect(await a.checks.load(), isEmpty);
        await own(b, 1);
        await b.sync.sync();
        await a.sync.sync();
        for (final phone in [a, b]) {
          final check = (await phone.checks.load())[ownTestLesson];
          expect(check?.evidence, V1CheckEvidence.selfReport);
          expect(check?.measured, isFalse);
          expect(check?.criteria, isNull);
          expect(check?.at.toUtc(), syncDay.add(const Duration(hours: 1)));
        }
      },
    );

    test(
      'own checks on two phones leave an older self-report as it is',
      () async {
        final (a, b) = await pair();
        final before = syncDay.subtract(const Duration(days: 30));
        await a.checks.record(
          ownTestLesson,
          V1CheckEvidence.selfReport,
          at: before,
        );
        await a.sync.sync();
        for (final (part, phone) in [a, b].indexed) {
          await phone.parts.record(
            ownTestLesson,
            part,
            passed: true,
            criteria: null,
            at: syncDay,
          );
          await phone.sync.sync();
        }
        await a.sync.sync();
        for (final phone in [a, b]) {
          final check = (await phone.checks.load())[ownTestLesson];
          expect(check?.evidence, V1CheckEvidence.selfReport);
          expect(check?.at.toUtc(), before);
          expect(await phone.parts.load(ownTestLesson), hasLength(2));
        }
      },
    );

    test('a phone set up from a backup counts for itself', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      final copy = Phone(service, copyOf: a.directory);
      await copy.sync.sync();
      await a.play(lesson1);
      await a.play(lesson1);
      await a.sync.sync();
      await copy.sync.sync();
      await copy.play(lesson1);
      await copy.sync.sync();
      expect(service.runs(anna, lesson1), 4);
      await a.sync.sync();
      expect(await a.runs(lesson1), 4);
    });

    test('two phones of one backup do not hide each other for long', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      final copy = Phone(service, copyOf: a.directory);
      for (var i = 0; i < 2; i++) {
        await a.play(lesson1);
        await copy.play(lesson1, at: syncDay.add(const Duration(hours: 1)));
        await a.sync.sync();
        await copy.sync.sync();
      }
      // The first two runs look like one: nothing tells them apart. After
      // that the copy counts under a name of its own.
      expect(service.runs(anna, lesson1), 4);
    });
  });

  group('connection', () {
    test(
      'offline work waits, longer each time, and survives a restart',
      () async {
        final (a, _) = await pair();
        a.offline = true;
        await a.play(lesson1);
        await a.checks.record(lesson2, V1CheckEvidence.selfReport, at: syncDay);
        await a.sync.sync();
        expect(a.sync.status.phase, ProgressSyncPhase.waiting);
        expect(a.sync.status.pending, 2);
        final waits = <int>[];
        for (var i = 0; i < 9; i++) {
          waits.add(a.timer!.delay.inSeconds);
          a.timer!.fire();
          await a.sync.sync();
        }
        expect(waits.first, 30);
        expect(waits.last, 3600);
        for (var i = 1; i < waits.length; i++) {
          expect(waits[i], greaterThanOrEqualTo(waits[i - 1]));
        }
        expect(service.of(anna), isEmpty);
        await a.restart();
        expect(a.sync.status.pending, 2);
        a.offline = false;
        a.timer!.fire();
        await a.sync.sync();
        expect(service.of(anna).keys, {lesson1, lesson2});
        expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
        expect(a.timer, isNull);
      },
    );

    group('a cut at any request gives the same result', () {
      // The whole story, with request number [cut] failing: before it reaches
      // the service, or after the service has already stored it.
      Future<String> story(int cut, {required bool stored}) async {
        service = FakeProgressService()..pageSize = 1;
        var n = 0;
        var broke = false;
        service.before = (_, _) {
          if (++n != cut || stored) return null;
          broke = true;
          throw const SocketException('cut');
        };
        service.after = (_, answer) {
          if (n != cut || !stored) return answer;
          broke = true;
          throw const SocketException('cut');
        };
        final (a, b) = await pair();
        await a.play(lesson1, correct: 12);
        await a.play(lesson2);
        await a.sync.sync();
        await b.play(lesson1);
        await b.sync.sync();
        await a.reset();
        await a.sync.sync();
        await a.play(lesson2);
        for (var i = 0; i < 3; i++) {
          await a.sync.sync();
          await b.sync.sync();
        }
        // A cut can leave phone B with work that the account never confirmed
        // when the deletion arrives: it is kept and asked about.
        if (b.sync.status.older > 0) {
          expect(await b.runs(lesson1), greaterThan(0));
          await b.answerOlder(keep: false);
        }
        expect(broke || cut == 0, isTrue, reason: 'request $cut never came');
        final result = [
          for (final id in [lesson1, lesson2])
            [
              service.of(anna)[id]!['generation'],
              service.of(anna)[id]!['deleted'],
              await a.runs(id),
              await b.runs(id),
              if (service.of(anna)[id]!['deleted'] == false)
                service.runs(anna, id),
            ],
        ];
        return jsonEncode(result);
      }

      const whole = '[[1,true,0,0],[2,false,1,1,1]]';
      test('no cut', () async {
        expect(await story(0, stored: false), whole);
      });
      // One test each: one long test runs into the time limit on a busy
      // machine, and its teardown then deletes the files under the story.
      for (var cut = 1; cut <= 14; cut++) {
        test('request $cut never arrives', () async {
          expect(await story(cut, stored: false), whole);
        });
        test('the answer to request $cut is lost', () async {
          expect(await story(cut, stored: true), whole);
        });
      }
    });

    // What the learner does while a pass waits for the service. The settings
    // write the files themselves, so the pass is not told about it.
    group('during a pass, at any request', () {
      /// Phone A has new work and so has the account; [act] runs while request
      /// number [at] of A's pass is on its way, or after it was stored.
      Future<(Phone, Phone, int)> during(
        int at,
        Future<void> Function(Phone a) act, {
        required bool stored,
      }) async {
        service.pageSize = 1;
        final (a, b) = await pair();
        await a.play(lesson1);
        await a.sync.sync();
        await b.sync.sync();
        await b.play(lesson1);
        await b.play(lesson2);
        await b.sync.sync();
        await a.play(lesson1);
        await a.play(testLesson);
        var n = 0;
        service
          ..before = (_, _) async {
            if (++n == at && !stored) await act(a);
            return null;
          }
          ..after = (_, answer) async {
            if (n == at && stored) await act(a);
            return answer;
          };
        await a.sync.sync();
        service
          ..before = null
          ..after = null;
        for (var i = 0; i < 2; i++) {
          await a.sync.sync();
          await b.sync.sync();
        }
        return (a, b, n);
      }

      for (var at = 1; at <= 3; at++) {
        for (final stored in [false, true]) {
          final when = 'request $at${stored ? ', answered' : ''}';
          test('a reset deletes everywhere ($when)', () async {
            final (a, b, n) = await during(
              at,
              (a) => a.resetFiles(),
              stored: stored,
            );
            expect(n, greaterThanOrEqualTo(at));
            for (final id in [lesson1, lesson2, testLesson]) {
              expect(await a.runs(id), 0, reason: 'A $id');
              expect(await b.runs(id), 0, reason: 'B $id');
              expect(service.of(anna)[id]?['deleted'] ?? true, isTrue);
            }
            expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
            expect(b.sync.status.older, 0);
          });

          test('a new result is counted once ($when)', () async {
            final (a, b, n) = await during(at, (a) async {
              await a.play(lesson1);
              await a.play(lesson2);
            }, stored: stored);
            expect(n, greaterThanOrEqualTo(at));
            for (final (id, runs) in [
              (lesson1, 4),
              (lesson2, 2),
              (testLesson, 1),
            ]) {
              expect(await a.runs(id), runs, reason: 'A $id');
              expect(await b.runs(id), runs, reason: 'B $id');
              expect(service.runs(anna, id), runs, reason: 'account $id');
            }
          });
        }
      }
    });

    test('pages follow the cursor; a half answer is not used', () async {
      final (a, b) = await pair();
      for (var i = 10; i < 35; i++) {
        await a.play('gtr-s1-m$i-01');
      }
      await a.sync.sync();
      service
        ..pageSize = 10
        ..requests.clear();
      var pages = 0;
      service.before = (_, _) =>
          ++pages == 3 ? (status: 503, body: {'error': 'x'}) : null;
      await b.sync.sync();
      expect(await b.practice().load(), isEmpty);
      expect(b.sync.status.phase, ProgressSyncPhase.waiting);
      service
        ..before = null
        ..requests.clear();
      await b.sync.sync();
      expect(await b.practice().load(), hasLength(25));
      expect(
        [
          for (final r in service.requests)
            (r.request['after'] as Map?)?['lessonId'],
        ],
        [null, 'gtr-s1-m19-01', 'gtr-s1-m29-01'],
      );
    });

    test('a cursor that does not move ends the pass', () async {
      final (a, _) = await pair();
      service.after = (request, answer) => request['action'] == 'pull'
          ? (
              status: 200,
              body: <String, dynamic>{
                'records': <dynamic>[],
                'next': <String, dynamic>{
                  'courseId': 'gtr',
                  'lessonId': lesson1,
                },
              },
            )
          : answer;
      service.requests.clear();
      await a.sync.sync();
      expect(service.requests, hasLength(2));
      expect(a.sync.status.phase, ProgressSyncPhase.waiting);
    });

    test('an answer that is not the agreed one changes nothing', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      final before = a.file('v1_practice_progress.v1.json').readAsStringSync();
      for (final Object? body in [
        null,
        'text',
        <String, dynamic>{},
        <String, dynamic>{'records': 3, 'next': null},
        <String, dynamic>{
          'records': [
            {'lessonId': '../x', 'courseId': 'gtr'},
          ],
          'next': null,
        },
      ]) {
        service.before = (_, _) => (status: 200, body: body);
        await a.sync.sync();
        expect(a.sync.status.phase, ProgressSyncPhase.waiting, reason: '$body');
      }
      expect(a.file('v1_practice_progress.v1.json').readAsStringSync(), before);
      // The same for the answer to a change: without a result it stays unsent.
      await a.play(lesson1);
      for (final Object? body in [
        <String, dynamic>{'results': <dynamic>[]},
        <String, dynamic>{
          'results': [
            {'operationId': 'other', 'outcome': 'applied', 'versionTag': 'x'},
          ],
        },
      ]) {
        service.before = (_, r) =>
            r['action'] == 'push' ? (status: 200, body: body) : null;
        await a.sync.sync();
        expect(a.sync.status.pending, 1);
      }
    });
  });

  group('account', () {
    test('an old request never goes out for the next account', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      service.requests.clear();
      service.after = (request, answer) {
        // The sign-in changes while the first answer is on its way.
        if (request['expectedUserId'] == anna) a.signIn(ben);
        return answer;
      };
      await a.sync.sync();
      await a.sync.sync();
      expect(
        service.requests.where((r) => r.request['expectedUserId'] == anna),
        hasLength(1),
      );
      expect(service.pushes, 0);
      expect(service.of(ben), isEmpty);
      expect(await a.runs(lesson1), 0, reason: 'files of the other account');
      // Ben has not turned syncing on.
      expect(service.requests.where((r) => r.user == ben), isEmpty);
      expect(a.sync.status.on, isFalse);
      service.after = null;
      a.signIn(anna);
      await a.sync.sync();
      expect(service.runs(anna, lesson1), 1);
    });

    test(
      'a request held back during a switch is refused by its name',
      () async {
        final (a, _) = await pair();
        await a.play(lesson1);
        // The transport reads the session late: the service sees Ben's session
        // with Anna's name in the request.
        service.before = (_, request) {
          expect(request['expectedUserId'], anna);
          return (status: 409, body: {'error': 'account_changed'});
        };
        await a.sync.sync();
        expect(a.sync.status.phase, ProgressSyncPhase.waiting);
        expect(service.of(anna), isEmpty);
        expect(await a.runs(lesson1), 1);
      },
    );

    test('the same person again starts a new pass, not the old one', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      var first = true;
      service.after = (request, answer) {
        if (first) {
          first = false;
          a.signIn(anna);
        }
        return answer;
      };
      service.requests.clear();
      await a.sync.sync();
      expect(
        [for (final r in service.requests) r.request['action']],
        ['pull', 'pull', 'push'],
      );
    });

    test('signed out, nothing is read or sent', () async {
      final (a, _) = await pair();
      a.signIn(null);
      service.requests.clear();
      await a.sync.sync();
      expect(service.requests, isEmpty);
      expect(a.sync.status.phase, ProgressSyncPhase.loading);
      await expectLater(a.sync.setOn(true), throwsStateError);
    });
  });

  group('switch', () {
    test('off by default: no request, also after a saved result', () async {
      final a = Phone(service);
      await a.play(lesson1);
      await a.sync.sync();
      a.sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.off);
      expect(a.timer, isNull);
      expect(service.requests, isEmpty);
    });

    test('turned off during a pass: nothing more is sent', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      service.requests.clear();
      Future<void>? off;
      service.after = (_, answer) {
        off ??= a.sync.setOn(false);
        return answer;
      };
      await a.sync.sync();
      await off;
      expect(service.requests, hasLength(1));
      expect(a.sync.status.phase, ProgressSyncPhase.off);
      expect(await a.runs(lesson1), 1);
    });

    test('shown as on from the first request, so it can be stopped', () async {
      final a = Phone(service);
      await a.play(lesson1);
      ProgressSyncStatus? during;
      Future<void>? off;
      service.before = (_, _) {
        if (during != null) return null;
        during = a.sync.status;
        off = a.sync.setOn(false);
        return null;
      };
      await a.sync.setOn(true);
      await off;
      expect(during!.phase, ProgressSyncPhase.syncing);
      expect(during!.on, isTrue);
      expect(service.requests, hasLength(1));
      expect(a.sync.status.on, isFalse);
      expect(await a.runs(lesson1), 1);
    });

    test('after an app start the last success shows during the pass', () async {
      final (a, _) = await pair();
      final last = a.sync.status.lastSuccessAt;
      expect(last, isNotNull);
      a.sync.dispose();
      ProgressSyncStatus? during;
      service.before = (_, _) {
        during ??= a.sync.status;
        return null;
      };
      a.start();
      await a.sync.sync();
      expect(during!.on, isTrue);
      expect(during!.lastSuccessAt, last);
    });

    test(
      'a saved result is sent after a pause, or when the app closes',
      () async {
        final (a, _) = await pair();
        await a.play(lesson1);
        expect(a.timer!.delay, ProgressSync.afterSave);
        a.timer!.fire();
        await a.sync.sync();
        expect(service.runs(anna, lesson1), 1);
        await a.play(lesson1);
        a.sync.didChangeAppLifecycleState(AppLifecycleState.paused);
        await a.sync.sync();
        expect(service.runs(anna, lesson1), 2);
        expect(a.timer, isNull);
      },
    );
  });

  group('deleting', () {
    test(
      'with syncing on it reaches the account and the other phone',
      () async {
        final (a, b) = await pair();
        await a.play(lesson1);
        await a.sync.sync();
        await b.sync.sync();
        a.offline = true;
        await a.reset();
        await a.sync.sync();
        expect(await a.runs(lesson1), 0);
        expect(a.sync.status.deletionPending, isTrue);
        expect(service.of(anna)[lesson1]!['deleted'], isFalse);
        a.offline = false;
        await a.sync.sync();
        expect(a.sync.status.deletionPending, isFalse);
        expect(service.of(anna)[lesson1]!['generation'], 1);
        expect(service.of(anna)[lesson1]!['deleted'], isTrue);
        // A second reset has nothing to say.
        final pushes = service.pushes;
        await a.reset();
        await a.sync.sync();
        expect(service.pushes, pushes);
        await b.sync.sync();
        expect(await b.runs(lesson1), 0);
        expect(b.sync.status.deletedElsewhere, 1);
        await b.sync.dismissNotes();
        expect(b.sync.status.deletedElsewhere, 0);
        // The first run after it is a restart, and comes back to both.
        await b.play(lesson1);
        await b.sync.sync();
        await a.sync.sync();
        expect(service.of(anna)[lesson1]!['generation'], 2);
        expect(await a.runs(lesson1), 1);
      },
    );

    test('before the account was ever read, the next pass does it', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      final b = Phone(service)..offline = true;
      await b.sync.setOn(true);
      await b.reset();
      await b.play(lesson2);
      b.offline = false;
      await b.sync.sync();
      expect(service.of(anna)[lesson1]!['deleted'], isTrue);
      expect(service.runs(anna, lesson2), 1);
    });

    test('while syncing is off, the learner decides later', () async {
      for (final inAccount in [true, false]) {
        service = FakeProgressService();
        final (a, _) = await pair();
        await a.play(lesson1);
        await a.sync.sync();
        await a.sync.setOn(false);
        await a.reset();
        expect(await a.runs(lesson1), 0);
        await a.sync.setOn(true);
        expect(a.sync.status.phase, ProgressSyncPhase.question);
        expect(a.sync.status.resetQuestion, isTrue);
        expect(await a.runs(lesson1), 0);
        expect(service.of(anna)[lesson1]!['deleted'], isFalse);
        await a.sync.answerReset(inAccount: inAccount);
        expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
        expect(service.of(anna)[lesson1]!['deleted'], inAccount);
        expect(await a.runs(lesson1), inAccount ? 0 : 1);
      }
    });

    test('an account that never synced: only the files go', () async {
      final a = Phone(service);
      await a.play(lesson1);
      await a.reset();
      expect(a.files.listSync(), isEmpty);
    });

    test(
      'work that never reached the account is not deleted with it',
      () async {
        for (final keep in [true, false]) {
          service = FakeProgressService();
          final (a, b) = await pair();
          await a.play(lesson1);
          await a.sync.sync();
          await b.sync.sync();
          b.offline = true;
          await b.play(lesson1);
          await a.reset();
          await a.sync.sync();
          b.offline = false;
          await b.sync.sync();
          expect(b.sync.status.older, 1);
          expect(await b.runs(lesson1), 2);
          expect(service.of(anna)[lesson1]!['deleted'], isTrue);
          // It stays a question over a restart and more passes.
          await b.restart();
          expect(b.sync.status.older, 1);
          await b.answerOlder(keep: keep);
          expect(b.sync.status.older, 0);
          expect(await b.runs(lesson1), keep ? 2 : 0);
          expect(service.of(anna)[lesson1]!['deleted'], !keep);
          await a.sync.sync();
          expect(await a.runs(lesson1), keep ? 2 : 0);
        }
      },
    );

    test('rows from before syncing do not undo a deletion', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await a.reset();
      await a.play(lesson1);
      await a.sync.sync();
      final b = Phone(service);
      await b.play(lesson1);
      await b.play(lesson1);
      await b.sync.setOn(true);
      expect(b.sync.status.older, 1);
      expect(service.runs(anna, lesson1), 1);
      await b.answerOlder(keep: true);
      expect(service.runs(anna, lesson1), 3);
      expect(await b.runs(lesson1), 3);
    });

    test('an answer is only for the lessons that were shown', () async {
      final (a, b) = await pair();
      await a.play(lesson1);
      await a.play(lesson2);
      await a.sync.sync();
      await b.sync.sync();
      await b.play(lesson1);
      await b.play(lesson2);
      // Phone A deletes lesson 1; the question on phone B is open.
      service.of(anna)[lesson1]!.addAll({
        'generation': 1,
        'deleted': true,
        'payload': null,
        'versionTag': 'x',
      });
      await b.sync.sync();
      final shown = b.sync.status.olderLessons;
      expect(shown, {lesson1});
      // Behind it a pass finds that lesson 2 is deleted too.
      service.of(anna)[lesson2]!.addAll({
        'generation': 1,
        'deleted': true,
        'payload': null,
        'versionTag': 'y',
      });
      await b.play(lesson2);
      await b.sync.sync();
      expect(b.sync.status.older, 2);
      await b.sync.answerOlder(keep: false, lessons: shown);
      expect(await b.runs(lesson1), 0);
      expect(await b.runs(lesson2), greaterThan(1));
      expect(b.sync.status.olderLessons, {lesson2});
    });

    test('a reset that named only this phone deletes only here', () async {
      final (a, b) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await b.sync.sync();
      // The sign-in is being checked: nobody is verified at this moment, but
      // the switch of this account is still on.
      a.signIn(null);
      expect(await a.sync.isOnFor(anna), isTrue);
      a.signIn(anna);
      await a.sync.sync();
      // Whatever the dialog said is what is done.
      await ProgressResetSettingCard.resetDevice(
        anna,
        directoryProvider: () async => a.directory,
      );
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.question);
      expect(await a.runs(lesson1), 0);
      expect(service.of(anna)[lesson1]!['deleted'], isFalse);
      await b.sync.sync();
      expect(await b.runs(lesson1), 1);
    });

    test('work replaced by a restart elsewhere is said', () async {
      final (a, b) = await pair();
      await b.play(lesson1);
      await b.play(lesson1);
      await b.sync.sync();
      await a.sync.sync();
      await a.reset();
      await a.play(lesson1);
      await a.sync.sync();
      await b.sync.sync();
      expect(await b.runs(lesson1), 1);
      expect(b.sync.status.deletedElsewhere, 1);
      expect(b.sync.status.joined, 0);
    });

    test('turned off before it was sent: it still says so', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      a.offline = true;
      await a.reset();
      await a.sync.setOn(false);
      expect(a.sync.status.phase, ProgressSyncPhase.off);
      expect(a.sync.status.deletionPending, isTrue);
      expect(a.sync.status.pending, 0);
    });

    test('nothing sent yet, switched off, on and off: it says so', () async {
      final b = Phone(service);
      await b.play(lesson1);
      await b.sync.setOn(true);
      final a = Phone(service);
      service.before = (_, request) =>
          request['action'] == 'push' ? (status: 503, body: null) : null;
      await a.play(lesson2);
      await a.sync.setOn(true);
      expect(await a.runs(lesson1), 1);
      await a.reset();
      expect(a.sync.status.lastSuccessAt, isNull);
      a.offline = true;
      for (final on in [false, true, false]) {
        await a.sync.setOn(on);
      }
      expect(a.sync.status.deletionPending, isTrue);
    });

    test('it does not reach work of another phone made later', () async {
      final (a, b) = await pair();
      a.offline = true;
      await a.play(lesson1);
      await a.reset();
      a.offline = false;
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
      // Days later, on the other phone, which knows nothing of it.
      for (var i = 0; i < 2; i++) {
        await b.play(lesson1);
        await b.sync.sync();
        // Played before it heard of the deletion: asked, not deleted.
        expect(b.sync.status.older, i == 0 ? 1 : 0);
        await b.answerOlder(keep: true);
        await a.sync.sync();
        await b.sync.sync();
        expect(await b.runs(lesson1), i + 1);
        expect(await a.runs(lesson1), i + 1);
      }
      // The same after a restart that nobody else has seen.
      await a.reset();
      await b.sync.sync();
      a.offline = true;
      await a.play(lesson1);
      await a.reset();
      a.offline = false;
      await a.sync.sync();
      await b.sync.sync();
      await b.play(lesson1);
      await b.sync.sync();
      await a.sync.sync();
      await b.sync.sync();
      expect(await b.runs(lesson1), 1);
      expect(await a.runs(lesson1), 1);
    });

    test('a cut while the files go leaves all of it, not a part', () async {
      final (a, b) = await pair();
      a.offline = true;
      await a.play(lesson1);
      await a.checks.record(lesson1, V1CheckEvidence.selfReport, at: syncDay);
      await expectLater(
        IOOverrides.runZoned(
          a.resetFiles,
          createFile: (path) => path.endsWith(V1LessonCheckStore.fileName)
              ? _CutFile(path)
              : _plainFile(path),
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await a.runs(lesson1), 1);
      expect(await a.checks.load(), contains(lesson1));
      await a.reset();
      a.offline = false;
      await a.sync.sync();
      await b.sync.sync();
      for (final phone in [a, b]) {
        expect(await phone.runs(lesson1), 0);
        expect(await phone.checks.load(), isEmpty);
      }
    });

    test('a cut at the restart does not hide it from the account', () async {
      final (a, b) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await b.sync.sync();
      a.offline = true;
      await a.reset();
      // The number of the restart is written, then the app is closed.
      expect(await numberForNewRow(a.files, lesson1), 2);
      a.offline = false;
      await a.restart();
      await b.sync.sync();
      expect(service.of(anna)[lesson1]!['deleted'], isTrue);
      expect(await b.runs(lesson1), 0);
      // Work after that is the restart, on either phone.
      await b.play(lesson1);
      await b.sync.sync();
      await a.sync.sync();
      expect(await a.runs(lesson1), 1);
      expect(await b.runs(lesson1), 1);
    });

    test('while the account is read, what came before it goes too', () async {
      service.pageSize = 1;
      final (a, b) = await pair();
      await a.play(lesson2);
      await a.play(testLesson);
      await a.sync.sync();
      await b.sync.sync();
      var n = 0;
      service.before = (_, _) async {
        if (++n == 2) {
          // Sorts before the page that A has read already.
          await b.play(lesson1);
          await b.sync.sync();
          await a.resetFiles();
        }
        return null;
      };
      await a.sync.sync();
      service.before = null;
      await a.sync.sync();
      await b.sync.sync();
      for (final id in [lesson1, lesson2, testLesson]) {
        expect(service.of(anna)[id]!['deleted'], isTrue, reason: id);
        expect(await a.runs(id), 0, reason: id);
        expect(await b.runs(id), 0, reason: id);
      }
    });

    test('while an answer with a restart is on its way', () async {
      final (a, b) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await b.sync.sync();
      await a.play(lesson1);
      var once = false;
      service.before = (_, request) async {
        if (!once && request['action'] == 'push') {
          once = true;
          await b.reset();
          await b.play(lesson1);
          await b.sync.sync();
          service.after = (_, answer) async {
            service.after = null;
            await a.resetFiles();
            return answer;
          };
        }
        return null;
      };
      await a.sync.sync();
      service.before = null;
      await a.sync.sync();
      await b.sync.sync();
      expect(service.of(anna)[lesson1]!['deleted'], isTrue);
      expect(await a.runs(lesson1), 0);
      expect(await b.runs(lesson1), 0);
    });
  });

  group('progress without an account', () {
    test('goes to the account only after a yes, and only once', () async {
      final a = Phone(service);
      await a.practice().load();
      await V1PracticeProgressStore(
        directoryProvider: () async => a.directory,
      ).recordRun(lesson1, runOf(20), at: syncDay);
      await a.sync.setOn(true);
      expect(a.sync.status.guestOffer, isTrue);
      expect(service.of(anna), isEmpty);
      await a.sync.answerGuest(add: false);
      expect(a.sync.status.guestOffer, isFalse);
      expect(service.of(anna), isEmpty);
      // It is offered again when there is more of it.
      final guest = V1PracticeProgressStore(
        directoryProvider: () async => a.directory,
      );
      await guest.recordRun(lesson1, runOf(20), at: syncDay);
      await a.sync.sync();
      expect(a.sync.status.guestOffer, isTrue);
      await a.play(lesson1);
      await a.sync.answerGuest(add: true);
      await a.sync.answerGuest(add: true);
      expect(a.sync.status.guestOffer, isFalse);
      expect(service.runs(anna, lesson1), 3);
      expect(await a.runs(lesson1), 3);
      expect((await guest.load())[lesson1]!.runs, 2);
    });

    // O2-116 (Y12): what waits to be sent again holds each lesson once.
    for (final stored in [false, true]) {
      test('a yes whose ${stored ? 'answer' : 'request'} is lost: sent again, '
          'each run counts once', () async {
        final (a, b) = await pair();
        await a.play(lesson1);
        await a.sync.sync();
        final guest = V1PracticeProgressStore(
          directoryProvider: () async => a.directory,
        );
        await guest.recordRun(lesson1, runOf(20), at: syncDay);
        await guest.recordRun(lesson1, runOf(20), at: syncDay);
        await guest.recordRun(lesson2, runOf(20), at: syncDay);
        await a.sync.sync();
        expect(a.sync.status.guestOffer, isTrue);

        var lost = 0;
        Never lose() {
          lost++;
          throw const SocketException('lost');
        }

        bool push(Map<String, dynamic> r) => r['action'] == 'push';
        if (stored) {
          service.after = (r, answer) => push(r) ? lose() : answer;
        } else {
          service.before = (_, r) => push(r) ? lose() : null;
        }
        service.requests.clear();
        await a.sync.answerGuest(add: true);
        expect(lost, 1);
        expect(a.sync.status.phase, ProgressSyncPhase.waiting);
        expect(a.sync.status.pending, 2);
        // The learner taps again and plays on, then the app starts again.
        await a.sync.answerGuest(add: true);
        expect((await a.runs(lesson1), await a.runs(lesson2)), (3, 1));
        await a.play(lesson1);
        await a.restart();
        service
          ..before = null
          ..after = null;
        await a.sync.sync();

        final sent = [
          for (final r in service.requests)
            if (push(r.request))
              (r.request['operations'] as List).cast<Map<String, dynamic>>(),
        ];
        int runs(Map<String, dynamic> operation) {
          final payload = operation['payload'] as Map<String, dynamic>;
          return (payload['runsByDevice'] as Map<String, dynamic>).values.fold(
            payload['runsBase'] as int,
            (sum, n) => sum + (n as int),
          );
        }

        for (final operations in sent) {
          final lessons = [for (final o in operations) o['lessonId']];
          expect(lessons.toSet(), hasLength(lessons.length));
        }
        Map<Object?, int> counts(List<Map<String, dynamic>> operations) => {
          for (final o in operations) o['lessonId']: runs(o),
        };
        expect(counts(sent.first), {lesson1: 3, lesson2: 1});
        // What the account has stored is not sent a second time.
        expect(counts(sent.last), {lesson1: 4, if (!stored) lesson2: 1});
        expect(a.sync.status.pending, 0);
        expect(a.sync.status.guestOffer, isFalse);
        final pushes = service.pushes;
        await a.sync.sync();
        expect(service.pushes, pushes);
        await b.sync.sync();
        for (final phone in [a, b]) {
          expect(await phone.runs(lesson1), 4);
          expect(await phone.runs(lesson2), 1);
        }
        expect(service.runs(anna, lesson1), 4);
        expect(service.runs(anna, lesson2), 1);
        expect((await guest.load())[lesson1]!.runs, 2);
      });
    }

    test('a yes for one account never adds it to the next', () async {
      final a = Phone(service);
      await V1PracticeProgressStore(
        directoryProvider: () async => a.directory,
      ).recordRun(lesson1, runOf(20), at: syncDay);
      await a.sync.setOn(true);
      expect(a.sync.status.guestOffer, isTrue);
      a.beforeMerge = () {
        a.beforeMerge = null;
        a.signIn(ben);
      };
      await expectLater(a.sync.answerGuest(add: true), throwsStateError);
      await a.sync.sync();
      expect(await a.runs(lesson1), 0);
      expect(service.of(ben), isEmpty);
      expect(service.of(anna), isEmpty);
    });
  });

  group('answers of the service', () {
    Future<ProgressSyncStatus> answer(int status, String error) async {
      final (a, _) = await pair();
      await a.play(lesson1);
      service.before = (_, _) => (status: status, body: {'error': error});
      await a.sync.sync();
      expect(await a.runs(lesson1), 1);
      expect(a.sync.status.pending, 1);
      return a.sync.status;
    }

    test('each has its own state', () async {
      for (final (status, error, phase) in [
        (401, 'invalid_token', ProgressSyncPhase.signInAgain),
        (403, 'age_required', ProgressSyncPhase.ageRequired),
        (403, 'sync_closed', ProgressSyncPhase.closed),
        (429, 'rate_limited', ProgressSyncPhase.waiting),
        (503, 'sync_off', ProgressSyncPhase.waiting),
      ]) {
        service = FakeProgressService();
        expect((await answer(status, error)).phase, phase, reason: error);
      }
    });

    test(
      'a closed account is asked again after a day, or on request',
      () async {
        final (a, _) = await pair();
        service.before = (_, _) =>
            (status: 403, body: {'error': 'sync_closed'});
        await a.sync.sync();
        service.requests.clear();
        await a.restart();
        expect(service.requests, isEmpty);
        expect(a.sync.status.phase, ProgressSyncPhase.closed);
        await a.sync.sync(asked: true);
        expect(service.requests, hasLength(1));
        service.before = null;
        a.now = syncDay.add(const Duration(days: 1, minutes: 1));
        await a.sync.sync();
        expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
      },
    );

    test('a refused lesson does not hold up the others', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.play(lesson2);
      final sizes = <int>[];
      service.before = (_, r) {
        if (r['action'] != 'push') return null;
        final operations = (r['operations'] as List)
            .cast<Map<String, dynamic>>();
        sizes.add(operations.length);
        return operations.any((o) => o['lessonId'] == lesson1)
            ? (status: 400, body: {'error': 'invalid_request'})
            : null;
      };
      await a.sync.sync();
      expect(sizes, [2, 1, 1]);
      expect(service.of(anna).keys, [lesson2]);
      expect(a.sync.status.refused, 1);
      expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
      // Not again as it is, but again when it has changed.
      service.requests.clear();
      await a.sync.sync();
      expect(service.pushes, 0);
      service.before = null;
      await a.play(lesson1);
      await a.sync.sync();
      expect(service.runs(anna, lesson1), 2);
      expect(a.sync.status.refused, 0);
    });

    test('a wrong clock does not keep a closed service closed', () async {
      final (a, _) = await pair();
      a.now = syncDay.add(const Duration(days: 365));
      service.before = (_, _) => (status: 403, body: {'error': 'sync_closed'});
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.closed);
      service.before = null;
      a.now = syncDay;
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.upToDate);
    });

    test('too much at once is halved; a full account is named', () async {
      final (a, _) = await pair();
      for (var i = 10; i < 40; i++) {
        await a.play('gtr-s1-m$i-01');
      }
      final sizes = <int>[];
      service.before = (_, r) {
        if (r['action'] != 'push') return null;
        final n = (r['operations'] as List).length;
        sizes.add(n);
        return n > 10 ? (status: 413, body: {'error': 'too_large'}) : null;
      };
      await a.sync.sync();
      expect(sizes.first, ProgressSync.maxOperations);
      expect(service.of(anna), hasLength(30));
      service.before = (_, r) => r['action'] != 'push'
          ? null
          : (
              status: 200,
              body: <String, dynamic>{
                'results': [
                  for (final o in r['operations'] as List)
                    <String, dynamic>{
                      'operationId': (o as Map)['operationId'],
                      'outcome': 'refused',
                      'reason': 'account_full',
                    },
                ],
              },
            );
      await a.play(lesson1);
      await a.sync.sync();
      expect(a.sync.status.accountFull, isTrue);
    });

    test('a record of a newer app is left alone, and can be deleted', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      service.of(anna)[lesson1]!
        ..['format'] = 3
        ..['versionTag'] = 'newer';
      await a.play(lesson1);
      await a.sync.sync();
      expect(a.sync.status.newerRecords, 1);
      expect(service.of(anna)[lesson1]!['versionTag'], 'newer');
      expect(await a.runs(lesson1), 2);
      await a.reset();
      await a.sync.sync();
      expect(service.of(anna)[lesson1]!['deleted'], isTrue);
    });

    test('a record the account lost is sent as a new one', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      await a.play(lesson1);
      service.before = (user, r) {
        if (r['action'] == 'push') service.of(user).remove(lesson1);
        service.before = r['action'] == 'push' ? null : service.before;
        return null;
      };
      await a.sync.sync();
      expect(service.runs(anna, lesson1), 2);
    });
  });

  group('files', () {
    test('a newer app\'s file stops everything and stays as it is', () async {
      final (a, _) = await pair();
      final file = a.file('v1_lesson_checks.v1.json')
        ..writeAsStringSync('{"schemaVersion":3}');
      service.requests.clear();
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.updateApp);
      expect(service.requests, isEmpty);
      expect(file.readAsStringSync(), '{"schemaVersion":3}');
      expect(a.sync.status.on, isTrue);
    });

    test('a damaged sync file only turns syncing off', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      final file = a.file(ProgressSyncState.fileName);
      for (final text in ['', '{', '[]', '{"schemaVersion":1,"on":"yes"}']) {
        file.writeAsStringSync(text);
        await a.sync.sync();
        expect(a.sync.status.phase, ProgressSyncPhase.off, reason: text);
      }
      // What the account knew is lost with the file: no word on deletions.
      await a.sync.setOn(true);
      await a.reset();
      expect(a.sync.status.deletionPending, isFalse);
      file.writeAsStringSync('{');
      await a.sync.sync();
      expect(a.sync.status.deletionPending, isFalse);
      await a.play(lesson1);
      file.writeAsStringSync('{"schemaVersion":2}');
      await a.sync.sync();
      expect(a.sync.status.phase, ProgressSyncPhase.updateApp);
      expect(await a.runs(lesson1), 1);
    });

    test('a folder that cannot be written is said, not hidden', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      final file = a.file(ProgressSyncState.fileName);
      final state = file.readAsStringSync();
      file.deleteSync();
      Directory(file.path).createSync();
      await a.sync.sync();
      expect(a.sync.status.phase, isNot(ProgressSyncPhase.upToDate));
      Directory(file.path).deleteSync();
      file.writeAsStringSync(state);
      await a.sync.sync();
      expect(service.runs(anna, lesson1), 1);
    });

    test('the state reads back as it was written', () {
      final state = ProgressSyncState()
        ..on = true
        ..lastSuccessAt = syncDay
        ..pulled = true
        ..reset = PendingReset.ask
        ..closedUntil = syncDay
        ..guestPrint = 'p'
        ..resets = 4
        ..joined.add(lesson1)
        ..deletedElsewhere.addAll([lesson1, lesson2])
        ..known[lesson1] = (number: 1, deleted: false, print: 'a')
        ..older[lesson2] = (number: 2, deleted: true)
        ..aside[lesson2] = (reason: 'invalid', print: 'b', format: 2);
      final text = jsonEncode(state.toJson());
      expect(
        jsonEncode(ProgressSyncState.fromJson(jsonDecode(text)).toJson()),
        text,
      );
    });

    test('a deleted account writes nothing any more', () async {
      final (a, _) = await pair();
      await a.play(lesson1);
      await a.sync.sync();
      service.requests.clear();
      await deleteAccountData(a.directory, anna);
      await a.sync.sync();
      expect(service.requests, isEmpty);
      expect(a.files.existsSync(), isFalse);
      expect(a.sync.status.phase, ProgressSyncPhase.phoneFailed);
    });
  });
}

File _plainFile(String path) => Zone.root.run(() => File(path));

/// The app is closed when this file is to be deleted.
final class _CutFile implements File {
  _CutFile(this.path);
  @override
  final String path;
  late final File _file = _plainFile(path);
  @override
  Future<bool> exists() => _file.exists();
  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      throw FileSystemException('cut', path);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
