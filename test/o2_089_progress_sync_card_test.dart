// O2-089: what the learner sees of syncing between two phones: each state has
// its sentence and its buttons, a deletion is confirmed, in 14 languages.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/screens/progress_export_card.dart';
import 'package:ostinato/app/screens/progress_sync_card.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/stage_suggestion.dart';
import 'package:ostinato/app/sync/progress_sync.dart';
import 'package:ostinato/app/sync/progress_sync_copy.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/shown_progress_sync.dart';

const _account = '00000000-0000-4000-8000-000000000001';
final _at = DateTime(2026, 12, 22, 9, 5);

typedef _Phase = ProgressSyncPhase;

ProgressSyncStatus _on(_Phase phase, {DateTime? last}) =>
    ProgressSyncStatus(phase: phase, on: true, lastSuccessAt: last);

Widget _card(ProgressSync sync) => Scaffold(
  body: SingleChildScrollView(
    child: ProgressSyncCard(
      sync: sync,
      accountPage: (_) => const Scaffold(body: Text('ACCOUNT PAGE')),
    ),
  ),
);

Future<void> _show(WidgetTester t, ProgressSync sync) async {
  t.view.physicalSize = const Size(420, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(practiceHost(_card(sync)));
  await t.pumpAndSettle();
}

Finder _button(String key) => find.byKey(Key('progress-sync-$key'));

Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(_button(key));
  await t.tap(_button(key));
  await t.pumpAndSettle();
}

/// The keys of the buttons on the card.
Set<String> _buttons(WidgetTester t) => {
  for (final b in t.widgetList<OutlinedButton>(find.byType(OutlinedButton)))
    (b.key! as ValueKey<String>).value.replaceFirst('progress-sync-', ''),
};

void main() {
  setUpAll(prepareRootTranslations);

  group('each state has its own sentence and buttons', () {
    const lastLine = 'Last synced: Tue, Dec 22 9:05 AM';
    const neverLine = 'Never synced on this phone.';
    // (name, status, sentences that are there, buttons)
    final states = <(String, ProgressSyncStatus, List<String>, Set<String>)>[
      (
        'off',
        const ProgressSyncStatus(phase: _Phase.off),
        [
          'Off. New results are saved on this phone and are not synced. Turning this off does not delete what is already in your account.',
        ],
        {},
      ),
      (
        'off, with a deletion that was not sent',
        const ProgressSyncStatus(phase: _Phase.off, deletionPending: true),
        [
          'Your deletion has not reached your account. It is carried out there the next time this phone syncs.',
        ],
        {},
      ),
      (
        'syncing for the first time',
        _on(_Phase.syncing),
        ['Syncing…', neverLine],
        {},
      ),
      (
        'up to date, with the time of the last success',
        _on(_Phase.upToDate, last: _at),
        ['This phone and your account are the same.', lastLine],
        {'now'},
      ),
      (
        'waiting: what is missing and when it last worked',
        ProgressSyncStatus(
          phase: _Phase.waiting,
          on: true,
          pending: 2,
          lastSuccessAt: _at,
        ),
        [
          'Waiting to sync. Your results are saved on this phone, and the app tries again by itself.',
          'Lessons waiting to sync: 2',
          lastLine,
        ],
        {'now'},
      ),
      (
        'a deletion waits',
        const ProgressSyncStatus(
          phase: _Phase.waiting,
          on: true,
          pending: 1,
          deletionPending: true,
        ),
        [
          'Your deletion has not reached your account. It is carried out there the next time this phone syncs.',
        ],
        {'now'},
      ),
      (
        'the account does not accept the sign-in',
        _on(_Phase.signInAgain),
        [
          'Your account did not accept the sign-in. Sign out and sign in again under Account to sync.',
        ],
        {'now', 'account'},
      ),
      (
        'no stated age',
        _on(_Phase.ageRequired),
        [
          'Syncing needs your birth month and year. You can enter them under Account. Until then your progress stays on this phone.',
        ],
        {'now', 'account'},
      ),
      (
        'closed for this account',
        _on(_Phase.closed),
        [
          'Syncing is not open for this account. Your progress stays on this phone, and everything else works as before.',
        ],
        {'now'},
      ),
      (
        'a newer app wrote the files',
        _on(_Phase.updateApp),
        [
          'The saved progress on this phone was written by a newer version of the app. Update the app to sync.',
        ],
        {},
      ),
      (
        'the phone cannot save',
        _on(_Phase.phoneFailed),
        [
          'The saved progress on this phone could not be read or saved, so nothing was synced. Check that the phone has free space and try again.',
        ],
        {'now'},
      ),
      (
        'conflict: both phones practised',
        const ProgressSyncStatus(phase: _Phase.upToDate, on: true, joined: 3),
        [
          'Lessons you practised on another phone too: 3. The results of both phones were kept and joined.',
        ],
        {'now', 'dismiss'},
      ),
      (
        'deleted on another phone',
        const ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          deletedElsewhere: 2,
        ),
        [
          'Lessons whose progress you deleted on another phone: 2. It was removed here too.',
        ],
        {'now', 'dismiss'},
      ),
      (
        'conflict: deleted there, new results here',
        const ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          olderLessons: {'a', 'b'},
        ),
        [
          'This phone has results that are not in your account, for lessons whose progress was deleted there. Lessons: 2. They are not sent until you decide.',
        ],
        {'now', 'older-keep', 'older-drop'},
      ),
      (
        'reset here while syncing was off',
        const ProgressSyncStatus(
          phase: _Phase.question,
          on: true,
          resetQuestion: true,
        ),
        [
          'Syncing waits for your answer below.',
          'You reset your lesson progress on this phone while syncing was off, but your account still has progress. What should happen to it?',
        ],
        {'reset-keep', 'reset-everywhere'},
      ),
      (
        'progress made without signing in',
        const ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          guestOffer: true,
        ),
        [
          'This phone has lesson progress made without signing in. It is not in your account.',
        ],
        {'now', 'guest-add', 'guest-leave'},
      ),
      (
        'the account did not accept a lesson',
        const ProgressSyncStatus(phase: _Phase.upToDate, on: true, refused: 1),
        [
          'Lessons your account did not accept: 1. Their results stay on this phone.',
        ],
        {'now'},
      ),
      (
        'the account is full',
        const ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          refused: 1,
          accountFull: true,
        ),
        [
          'Your account has no room for more progress. New results stay on this phone.',
        ],
        {'now'},
      ),
      (
        'a lesson of a newer app',
        const ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          newerRecords: 4,
        ),
        [
          'Lessons saved by a newer version of the app: 4. Update the app on this phone to sync them.',
        ],
        {'now'},
      ),
    ];
    for (final (name, status, lines, buttons) in states) {
      testWidgets(name, (t) async {
        await _show(t, ShownProgressSync(status));
        for (final line in lines) {
          expect(find.text(line), findsOneWidget, reason: line);
        }
        expect(_buttons(t), buttons);
        final toggle = t.widget<Switch>(_button('switch'));
        expect(toggle.value, status.on);
        expect(toggle.onChanged != null, status.phase != _Phase.updateApp);
      });
    }

    test('no phase is missing above, but the one before the first read', () {
      expect({
        for (final s in states) s.$2.phase,
        _Phase.loading,
      }, _Phase.values.toSet());
    });

    testWidgets('"the same" is not said while a lesson is missing', (t) async {
      for (final status in const [
        ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          olderLessons: {'a'},
        ),
        ProgressSyncStatus(phase: _Phase.upToDate, on: true, refused: 1),
        ProgressSyncStatus(phase: _Phase.upToDate, on: true, newerRecords: 1),
        ProgressSyncStatus(phase: _Phase.upToDate, on: true, pending: 1),
      ]) {
        await _show(t, ShownProgressSync(status));
        expect(find.text(ProgressSyncCopy.upToDate.$1), findsNothing);
      }
    });

    testWidgets('before the first read nothing can be switched', (t) async {
      await _show(t, ShownProgressSync());
      expect(t.widget<Switch>(_button('switch')).onChanged, isNull);
      expect(_buttons(t), isEmpty);
    });
  });

  group('answers', () {
    testWidgets('open, then the state follows, then close', (t) async {
      final sync = ShownProgressSync(
        const ProgressSyncStatus(phase: _Phase.off),
      );
      await _show(t, sync);
      expect(sync.calls, ['sync'], reason: 'opening the page looks once');
      await t.tap(_button('switch'));
      await t.pumpAndSettle();
      expect(sync.calls.last, 'on true');
      sync.status = _on(_Phase.syncing);
      await t.pumpAndSettle();
      expect(find.text('Syncing…'), findsOneWidget);
      sync.status = _on(_Phase.upToDate, last: _at);
      await t.pumpAndSettle();
      expect(find.text('Syncing…'), findsNothing);
      await t.tap(_button('switch'));
      await t.pumpAndSettle();
      expect(sync.calls.last, 'on false');
    });

    testWidgets('each button says what was chosen', (t) async {
      final sync = ShownProgressSync(fullProgressSyncStatus);
      await _show(t, sync);
      for (final (key, call) in const [
        ('now', 'sync asked'),
        ('dismiss', 'dismiss'),
        ('reset-keep', 'reset inAccount false'),
        ('older-keep', 'older keep true a b c'),
        ('guest-leave', 'guest add false'),
      ]) {
        sync.calls.clear();
        await _tap(t, key);
        expect(find.byType(AlertDialog), findsNothing, reason: key);
        expect(sync.calls, [call], reason: key);
      }
    });

    testWidgets('what cannot be undone is asked twice', (t) async {
      final sync = ShownProgressSync(fullProgressSyncStatus);
      await _show(t, sync);
      for (final (key, text, call) in const [
        (
          'reset-everywhere',
          'Deletes the lesson progress, self-checks and passed test parts in your account, also from your other phones that sync. What you practised on this phone after the reset stays. This cannot be undone. Your account itself stays.',
          'reset inAccount true',
        ),
        (
          'older-drop',
          'Deletes these results from this phone. They are not in your account, and this cannot be undone.',
          'older keep false a b c',
        ),
        (
          'guest-add',
          'Add it only if it is your own practice. Once it is joined with your account it cannot be separated again. It also stays on this phone for use without signing in.',
          'guest add true',
        ),
      ]) {
        sync.calls.clear();
        await _tap(t, key);
        expect(find.text(text), findsOneWidget, reason: key);
        await _tap(t, 'cancel');
        expect(sync.calls, isEmpty, reason: '$key cancelled');
        await _tap(t, key);
        await _tap(t, 'confirm');
        expect(sync.calls, [call], reason: key);
      }
    });

    testWidgets('one answer at a time; one that fails is said', (t) async {
      final gate = Completer<void>();
      final sync = ShownProgressSync(fullProgressSyncStatus);
      await _show(t, sync);
      sync.answer = () => gate.future;
      sync.calls.clear();
      await t.ensureVisible(_button('older-keep'));
      await t.tap(_button('older-keep'));
      await t.pump();
      expect(t.widget<OutlinedButton>(_button('reset-keep')).onPressed, isNull);
      expect(sync.calls, ['older keep true a b c']);
      gate.completeError(const FileSystemException('full'));
      await t.pumpAndSettle();
      const failed = 'That could not be saved. Try again.';
      expect(find.text(failed), findsOneWidget);
      sync.answer = null;
      await _tap(t, 'older-keep');
      expect(find.text(failed), findsNothing);
    });

    testWidgets('the question stays about what it showed', (t) async {
      final sync = ShownProgressSync(
        const ProgressSyncStatus(
          phase: _Phase.upToDate,
          on: true,
          olderLessons: {'a'},
        ),
      );
      await _show(t, sync);
      await _tap(t, 'older-drop');
      sync.status = const ProgressSyncStatus(
        phase: _Phase.upToDate,
        on: true,
        olderLessons: {'a', 'b'},
      );
      await t.pumpAndSettle();
      await _tap(t, 'confirm');
      expect(sync.calls.last, 'older keep false a');
    });

    testWidgets('it can be turned off while it is being turned on', (t) async {
      final gate = Completer<void>();
      final sync = ShownProgressSync(
        const ProgressSyncStatus(phase: _Phase.off),
      );
      await _show(t, sync);
      sync.answer = () => gate.future;
      await t.tap(_button('switch'));
      await t.pump();
      expect(t.widget<Switch>(_button('switch')).onChanged, isNull);
      sync.status = _on(_Phase.syncing);
      await t.pump();
      await t.tap(_button('switch'));
      await t.pump();
      expect(sync.calls.last, 'on false');
      gate.completeError(const FileSystemException('full'));
      await t.pumpAndSettle();
      expect(find.text('That could not be saved. Try again.'), findsOneWidget);
    });

    testWidgets('turning it off fails, turning it on does not: said', (
      t,
    ) async {
      final gate = Completer<void>();
      final sync = ShownProgressSync(
        const ProgressSyncStatus(phase: _Phase.off),
      );
      await _show(t, sync);
      sync.answer = () => sync.calls.last == 'on true'
          ? gate.future
          : throw const FileSystemException('full');
      await t.tap(_button('switch'));
      sync.status = _on(_Phase.syncing);
      await t.pump();
      await t.tap(_button('switch'));
      await t.pump();
      gate.complete();
      await t.pumpAndSettle();
      expect(find.text('That could not be saved. Try again.'), findsOneWidget);
    });

    testWidgets('files that cannot be read: no word on the last sync', (
      t,
    ) async {
      for (final phase in [_Phase.updateApp, _Phase.phoneFailed]) {
        await _show(t, ShownProgressSync(_on(phase)));
        expect(find.text('Never synced on this phone.'), findsNothing);
      }
    });

    testWidgets('Account opens, and coming back tries again', (t) async {
      final sync = ShownProgressSync(_on(_Phase.ageRequired));
      await _show(t, sync);
      sync.calls.clear();
      await _tap(t, 'account');
      expect(find.text('ACCOUNT PAGE'), findsOneWidget);
      expect(sync.calls, isEmpty);
      t.state<NavigatorState>(find.byType(Navigator)).pop();
      await t.pumpAndSettle();
      expect(sync.calls, ['sync asked']);
    });
  });

  group('settings', () {
    late ContentRepository repo;
    late CueTextResolver cues;
    setUpAll(() async {
      repo = await ContentRepository.load();
      cues = await CueTextResolver.load();
    });

    Future<void> open(
      WidgetTester t, {
      String tag = 'en',
      ProgressSync? sync,
      String? userId = _account,
      Future<void> Function(String?)? reset,
    }) async {
      t.view.physicalSize = const Size(420, 6000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final user = ValueNotifier<String?>(userId);
      addTearDown(user.dispose);
      await t.pumpWidget(
        AccountScope(
          connection: AccountConnection(
            userId: user,
            pageBuilder: (_) => const SizedBox(),
            progressSync: sync,
          ),
          currentUserId: userId,
          child: ContentRepositoryScope(
            repo: repo,
            cueText: cues,
            child: MaterialApp(
              theme: ostinatoTheme(),
              locale: localeForLanguageTag(tag),
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              home: SettingsScreen(resetProgress: reset),
            ),
          ),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: tag,
        anchor: find.byType(SettingsScreen),
        reason: tag,
      );
      await t.pump();
    }

    final card = find.byKey(const Key('settings-progress-sync'));

    testWidgets('no card while the release switch is off', (t) async {
      await open(t);
      expect(card, findsNothing);
    });

    testWidgets('no card without an account', (t) async {
      await open(t, sync: ShownProgressSync(), userId: null);
      expect(card, findsNothing);
    });

    for (final tag in supportedLanguageTags) {
      testWidgets('$tag: every line of the card is translated', (t) async {
        final sync = ShownProgressSync(fullProgressSyncStatus);
        await open(t, tag: tag, sync: sync);
        expect(card, findsOneWidget);
        final english = {for (final c in ProgressSyncCopy.all) c.$1};
        Set<String> shown() => {
          for (final text in t.widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          ))
            text.data!,
        };
        final all = <String>{};
        for (final status in [
          fullProgressSyncStatus,
          for (final phase in _Phase.values) _on(phase),
          const ProgressSyncStatus(phase: _Phase.off),
          const ProgressSyncStatus(
            phase: _Phase.upToDate,
            on: true,
            refused: 1,
            accountFull: true,
          ),
        ]) {
          sync.status = status;
          await t.pumpAndSettle();
          all.addAll(shown());
        }
        // 38 texts less 5 that are not on the card itself: three questions of
        // a dialog, the failed answer and the note of the copy.
        expect(all.length, greaterThanOrEqualTo(33));
        for (final line in all) {
          expect(line, isNot(contains('{v0}')), reason: '$tag $line');
          if (tag != 'en' && line != ProgressSyncCopy.dismiss.$1) {
            expect(english, isNot(contains(line)), reason: tag);
          }
        }
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('the reset says where it deletes, then syncs', (t) async {
      const body = Key('progress-reset-body');
      final order = <String>[];
      final sync = ShownProgressSync(_on(_Phase.upToDate))
        ..answer = () async => order.add('sync');
      await open(t, sync: sync, reset: (_) async => order.add('reset'));
      order.clear();
      final button = find.byKey(const Key('settings-progress-reset'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(find.byKey(body)).data,
        // The piano course is open: its line stands under the text (O2-164).
        '${ProgressSyncCopy.resetEverywhereBodyVoice.$1}\n\n'
        '${PianoTuningCopy.resetToo.$1}',
      );
      await t.tap(find.byKey(const Key('progress-reset-confirm')));
      await t.pumpAndSettle();
      expect(order, ['reset', 'sync']);

      sync.status = const ProgressSyncStatus(phase: _Phase.off);
      await t.pumpAndSettle(const Duration(seconds: 5));
      await t.tap(button);
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(find.byKey(body)).data,
        '${SettingsCopy.progressResetBodyVoice.$1}\n\n'
        '${PianoTuningCopy.resetToo.$1}',
        reason: 'off: only this phone',
      );
    });
  });

  group('the progress copy', () {
    Future<List<String>> copy(WidgetTester t, ShownProgressSync sync) async {
      final copied = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final user = ValueNotifier<String?>(_account);
      addTearDown(user.dispose);
      await t.pumpWidget(
        practiceHost(
          AccountScope(
            connection: AccountConnection(
              userId: user,
              pageBuilder: (_) => const SizedBox(),
              progressSync: sync,
            ),
            currentUserId: _account,
            child: Scaffold(
              body: ProgressExportCard(
                collect: (_) async => ProgressExport(
                  createdAt: _at.toUtc(),
                  practice: const {
                    'gtr-s1-m02-02': V1PracticeRecord(
                      lessonId: 'gtr-s1-m02-02',
                      runs: 1,
                    ),
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('settings-progress-copy')));
      await t.pumpAndSettle();
      return copied;
    }

    final note = find.text(ProgressSyncCopy.copyNotFresh.$1);

    testWidgets('takes in the other phones first', (t) async {
      final sync = ShownProgressSync(_on(_Phase.upToDate));
      expect(await copy(t, sync), hasLength(1));
      expect(sync.calls, ['sync']);
      expect(note, findsNothing);
    });

    testWidgets('says so when the account was not reached', (t) async {
      final sync = ShownProgressSync(_on(_Phase.waiting));
      expect(await copy(t, sync), hasLength(1));
      expect(find.text(SettingsCopy.progressCopyDone.$1), findsOneWidget);
      expect(note, findsOneWidget);
    });

    testWidgets('off: no request and no note', (t) async {
      final sync = ShownProgressSync(
        const ProgressSyncStatus(phase: _Phase.off),
      );
      expect(await copy(t, sync), hasLength(1));
      expect(sync.calls, isEmpty);
      expect(note, findsNothing);
    });
  });

  group('screens', () {
    testWidgets('an open lesson list reads again after a merge', (t) async {
      final skip = SetupStepRecord(
        SetupStepState.skipped,
        DateTime.utc(2026, 11, 1),
      );
      final records = _CountedRecords();
      await t.pumpWidget(
        practiceHost(
          V1PracticeListScreen(
            catalog: Future.value(
              V1CourseCatalog([
                V1Lesson.fromJson(
                  jsonDecode(
                        File(
                          'content/v1/gtr/gtr-s1-m02-02.json',
                        ).readAsStringSync(),
                      )
                      as Map<String, dynamic>,
                ),
              ]),
            ),
            progressFactory: (_) => records,
            checksFactory: (_) => _NoChecks(),
            setupStore: MemorySetupProfileStore(
              SetupProfile.empty.copyWith(
                placement: skip,
                roomStep: skip,
                latencyStep: skip,
                tuningStep: skip,
              ),
            ),
          ),
        ),
      );
      await t.pump();
      final before = records.loads;
      expect(before, greaterThan(0));
      progressMerged.value++;
      await t.pump();
      expect(records.loads, greaterThan(before));
      await t.pumpWidget(const SizedBox());
      final after = records.loads;
      progressMerged.value++;
      await t.pump();
      expect(records.loads, after, reason: 'a closed screen does not listen');
      expect(t.takeException(), isNull);
    });

    test('a run dated in the future does not stay the latest', () {
      final now = DateTime.utc(2026, 12, 22);
      V1PracticeRecord run(String id, DateTime at) =>
          V1PracticeRecord(lessonId: id, runs: 1, lastRunAt: at);
      final ahead = run('a', now.add(const Duration(days: 400)));
      final today = run('b', now);
      expect(lastRunRecord([ahead, today], now: now), today);
      expect(lastRunRecord([today, ahead], now: now), today);
      expect(lastRunRecord([ahead], now: now), ahead);
    });
  });
}

final class _CountedRecords implements V1PracticeProgress {
  int loads = 0;
  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    loads++;
    return {};
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}
