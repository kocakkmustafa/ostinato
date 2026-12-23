import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/crash_report/account_crash_report_consent.dart';
import 'package:ostinato/app/crash_report/crash_report.dart';
import 'package:ostinato/app/crash_report/crash_report_setting_card.dart';
import 'package:ostinato/app/crash_report/stored_crash_report_consent.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/usage_events/usage_event.dart';
import 'package:ostinato/app/usage_events/usage_event_copy.dart';
import 'package:ostinato/app/usage_events/usage_event_release.dart';
import 'package:ostinato/app/usage_events/usage_moment.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'support/account_delete_fixture.dart';
import 'support/o2_059_rig.dart';

// O2-131: four usage events, only for a signed-in adult who said yes to them,
// sent once or not at all. No network: the sender is a fake.

final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

PracticeRunSummary _passing() => PracticeRunSummary.of(
  score: _score,
  outcomes: [
    for (var i = 0; i < 8; i++)
      NoteOutcome(
        eventIndex: i,
        bar: _score.events[i].bar,
        pass: 0,
        mark: PracticeMark.correct,
        expectedMidi: _score.events[i].midi,
      ),
  ],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: true,
  loopUsed: false,
  waitUsed: false,
  criteria: const PassCriteria(minAccuracy: .8),
);

class _Account {
  final userId = ValueNotifier<String?>(null);
  final phase = ValueNotifier(MotionIdentityPhase.signedOut);
  String? session;
  String? birth = '1990-01';
  MotionParentalConsent approval = MotionParentalConsent.none;
  bool offline = false;

  Future<MotionAgeStatus> ageStatus() async {
    if (offline) throw const SocketException('offline');
    return MotionAgeStatus(
      declaration: MotionAgeDeclaration.fromJson({
        'birth_year_month': birth,
        'country': 'TR',
        'policy_version': 'x',
      }),
      consent: approval,
    );
  }

  void signIn(String id) {
    session = id;
    userId.value = null;
    phase.value = MotionIdentityPhase.verifying;
    userId.value = id;
    phase.value = MotionIdentityPhase.verified;
  }

  void signOut() {
    session = null;
    userId.value = null;
    phase.value = MotionIdentityPhase.signedOut;
  }
}

class _Sender implements CrashReportSender {
  final bodies = <String>[];
  final headers = <Map<String, String>>[];
  final endpoints = <Uri>[];
  bool offline = false;

  /// Runs while the message is on its way.
  FutureOr<void> Function()? during;

  List<String> get names => [
    for (final b in bodies) (jsonDecode(b) as Map)['counterName'] as String,
  ];

  @override
  Future<void> send(Uri e, Map<String, String> h, String body) async {
    if (offline) throw const SocketException('offline');
    await during?.call();
    endpoints.add(e);
    headers.add(h);
    bodies.add(body);
  }
}

void main() {
  late Directory root;
  late _Account account;
  late _Sender sender;
  late DateTime now;

  setUp(() {
    root = Directory.systemTemp.createTempSync('o2131_');
    account = _Account();
    sender = _Sender();
    now = DateTime(2026, 12, 24, 21, 30);
  });
  tearDown(() {
    usageListener = null;
    root.deleteSync(recursive: true);
  });

  /// A start of the app with the events open.
  AccountCrashReportConsent start() => startUsageEvents(
    available: true,
    url: 'https://service.test',
    publishableKey: 'publishable',
    userId: account.userId,
    phase: account.phase,
    sessionUserId: () => account.session,
    ageStatus: account.ageStatus,
    sender: sender,
    directory: root,
    today: () => now,
    now: () => now,
  )!;

  /// Real files: give them real time.
  Future<void> settled() async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  Future<void> note(UsageMoment moment) async {
    noteUsage(moment);
    await settled();
  }

  File file(String id) => File(
    '${accountDataDirectory(root, id).path}/'
    '${UsageEventReporter.consentFileName}',
  );

  Future<void> finish(String id, String lesson) async {
    await V1LessonCheckStore(
      directoryProvider: () async => root,
      accountUserId: id,
    ).record(lesson, V1CheckEvidence.selfReport);
    await settled();
  }

  /// The main way: a measured run that passes.
  Future<void> pass(String id, String lesson) async {
    final record = await V1PracticeProgressStore(
      directoryProvider: () async => root,
      accountUserId: id,
    ).recordRun(lesson, _passing());
    expect(record.passed, isTrue);
    await settled();
  }

  Future<AccountCrashReportConsent> adultWithYes() async {
    account.signIn(aliceUuid);
    final consent = start();
    await consent.write(true);
    return consent;
  }

  TestWidgetsFlutterBinding.ensureInitialized();

  test('closed: nothing starts, nobody listens, nothing is kept', () async {
    expect(ostinatoUsageEventsAvailable, isFalse);
    expect(ostinatoUsageEventsInBuild, isTrue, reason: 'a test build has it');
    account.signIn(aliceUuid);
    for (final (available, url, key) in [
      (false, 'https://service.test', 'k'),
      (true, 'http://service.test', 'k'),
      (true, '', 'k'),
      (true, 'https://service.test', ''),
    ]) {
      final consent = startUsageEvents(
        available: available,
        url: url,
        publishableKey: key,
        userId: account.userId,
        phase: account.phase,
        sessionUserId: () => account.session,
        ageStatus: account.ageStatus,
        sender: sender,
        directory: root,
      );
      expect(consent, isNull);
      expect(usageListener, isNull);
    }
    UsageMoment.values.forEach(noteUsage);
    await settled();
    expect(sender.bodies, isEmpty);
    expect(root.listSync(), isEmpty);
  });

  test('exactly the fields the server takes, without the session', () async {
    await adultWithYes();
    await note(UsageMoment.subscriptionStarted);
    await note(UsageMoment.restored);
    expect(sender.names, ['subscription_started', 'restore']);
    final body = jsonDecode(sender.bodies.first) as Map<String, dynamic>;
    expect(body.keys.toSet(), {
      'deviceToken',
      'appId',
      'appVersion',
      'platform',
      'kind',
      'permission',
      'counterName',
    });
    expect(body['kind'], 'counter');
    expect(body['permission'], 'adult_usage_v1');
    expect(body['appId'], 'ostinato');
    expect(body['deviceToken'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(sender.headers.first, {
      'content-type': 'application/json',
      'apikey': 'publishable',
    });
    expect(
      '${sender.endpoints.first}',
      'https://service.test/functions/v1/motion-observe',
    );
    for (final sent in [...sender.bodies, '${sender.headers}']) {
      expect(sent, isNot(contains(aliceUuid)));
    }
    expect(
      [for (final e in UsageEvent.values) e.wire],
      ['first_lesson_done', 'day7_return', 'subscription_started', 'restore'],
    );
  });

  group('nothing is sent and nothing is kept for later', () {
    Future<void> allMoments() async {
      await finish(aliceUuid, 'gtr-s1-m01-01');
      UsageMoment.values.forEach(noteUsage);
      await settled();
      expect(sender.bodies, isEmpty);
      expect(file(aliceUuid).existsSync(), isFalse);
    }

    test('without a yes; a later yes sends nothing afterwards', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await allMoments();
      await consent.write(true);
      await note(UsageMoment.appOpened);
      now = now.add(const Duration(days: 7));
      await note(UsageMoment.appOpened);
      expect(sender.bodies, isEmpty);
      expect(jsonDecode(file(aliceUuid).readAsStringSync()), {
        'schemaVersion': 1,
        'granted': true,
      });
    });

    test('with a yes to crash reports only', () async {
      account.signIn(aliceUuid);
      final crash = AccountCrashReportConsent(directory: root)
        ..follow(
          userId: account.userId,
          phase: account.phase,
          sessionUserId: () => account.session,
          ageStatus: account.ageStatus,
        );
      final usage = start();
      await crash.write(true);
      expect(await usage.granted(), isFalse);
      await allMoments();
      // And the other way round.
      await crash.write(false);
      await usage.write(true);
      expect(await crash.granted(), isFalse);
      expect(
        File(
          '${accountDataDirectory(root, aliceUuid).path}/'
          '${FileCrashReportConsent.fileName}',
        ).existsSync(),
        isFalse,
      );
    });

    test('when nobody is signed in', () async {
      final consent = start();
      await expectLater(consent.write(true), throwsStateError);
      UsageMoment.values.forEach(noteUsage);
      await settled();
      expect(sender.bodies, isEmpty);
    });

    for (final (name, change) in <(String, void Function(_Account))>[
      ('under 18', (a) => a.birth = '2012-01'),
      ('an unknown age', (a) => a.birth = null),
      ('an age that cannot be read', (a) => a.offline = true),
      (
        'an approval that waits',
        (a) => a.approval = MotionParentalConsent.pending,
      ),
    ]) {
      test('$name: no yes, and a yes of before sends nothing', () async {
        final consent = await adultWithYes();
        change(account);
        await finish(aliceUuid, 'gtr-s1-m01-01');
        for (final moment in UsageMoment.values) {
          await note(moment);
        }
        expect(sender.bodies, isEmpty);
        expect(file(aliceUuid).readAsStringSync(), isNot(contains('day')));
        await consent.write(false);
        await expectLater(consent.write(true), throwsStateError);
      });
    }

    test('on a device with an age limit', () async {
      await adultWithYes();
      await AgeGateStore(directory: root).markBlocked();
      await note(UsageMoment.subscriptionStarted);
      expect(sender.bodies, isEmpty);
    });

    test('for another account, and after signing in again', () async {
      final consent = await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      expect(sender.names, ['first_lesson_done']);
      account.signOut();
      await note(UsageMoment.subscriptionStarted);
      account.signIn(bobUuid);
      await note(UsageMoment.subscriptionStarted);
      expect(file(aliceUuid).existsSync(), isFalse, reason: 'the day is gone');
      account.signOut();
      account.signIn(aliceUuid);
      now = now.add(const Duration(days: 7));
      await note(UsageMoment.appOpened);
      expect(await consent.granted(), isFalse);
      expect(sender.names, ['first_lesson_done']);
    });

    test('what happened under A is not sent under B, who said yes', () async {
      final consent = await adultWithYes();
      noteUsage(UsageMoment.subscriptionStarted);
      account.signIn(bobUuid);
      await consent.write(true);
      await settled();
      expect(sender.bodies, isEmpty);
      await note(UsageMoment.restored);
      expect(sender.names, ['restore'], reason: 'control: B counts');
    });

    test('without a connection: not repeated in this start', () async {
      await adultWithYes();
      sender.offline = true;
      await note(UsageMoment.restored);
      await finish(aliceUuid, 'gtr-s1-m01-01');
      sender.offline = false;
      await note(UsageMoment.restored);
      await finish(aliceUuid, 'gtr-s1-m01-02');
      expect(sender.bodies, isEmpty);
      expect(file(aliceUuid).readAsStringSync(), isNot(contains('day')));
    });
  });

  group('the first lesson and the seventh day', () {
    test('only the first; the return on day 7 once, then the day is '
        'removed', () async {
      await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      expect(sender.names, ['first_lesson_done']);
      expect(jsonDecode(file(aliceUuid).readAsStringSync()), {
        'schemaVersion': 1,
        'granted': true,
        'day': '2026-12-24',
        'firstCounted': true,
      });
      await finish(aliceUuid, 'gtr-s1-m01-01');
      await finish(aliceUuid, 'gtr-s1-m01-02');
      // Eight and a half hours later is the next calendar day.
      for (final day in [DateTime(2026, 12, 25, 6), DateTime(2026, 12, 30)]) {
        now = day;
        await note(UsageMoment.appOpened);
      }
      expect(sender.names, ['first_lesson_done']);

      now = DateTime(2026, 12, 31, 0, 1);
      start(); // A new start asks by itself.
      await settled();
      expect(sender.names, ['first_lesson_done', 'day7_return']);
      expect(file(aliceUuid).readAsStringSync(), isNot(contains('day"')));
      start();
      await settled();
      expect(sender.names, hasLength(2));
    });

    test('day 7 without a connection: asked again only on that day', () async {
      await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      now = DateTime(2026, 12, 31, 8);
      sender.offline = true;
      start();
      await settled();
      sender.offline = false;
      start();
      await settled();
      expect(sender.names, ['first_lesson_done', 'day7_return']);
    });

    test('opened on day 8 only: no return, and the day is removed', () async {
      await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      now = DateTime(2027, 1, 1, 8);
      await note(UsageMoment.appOpened);
      expect(sender.names, ['first_lesson_done']);
      expect(file(aliceUuid).readAsStringSync(), isNot(contains('day')));
    });

    test('a damaged day, or one in the future, is removed', () async {
      final consent = await adultWithYes();
      for (final day in ['soon', '2027-06-01']) {
        await consent.writeDay(day, term: consent.term);
        expect((await consent.notes()).day, day);
        await note(UsageMoment.appOpened);
        expect((await consent.notes()).day, isNull);
      }
      expect(sender.bodies, isEmpty);
    });

    test('lessons finished before the yes: the next one is not the '
        'first', () async {
      account.signIn(aliceUuid);
      final consent = start();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      await consent.write(true);
      await finish(aliceUuid, 'gtr-s1-m01-02');
      expect(sender.bodies, isEmpty);
    });

    test('switched off while the message is on its way: no day is '
        'kept', () async {
      final consent = await adultWithYes();
      sender.during = () => unawaited(consent.write(false));
      await finish(aliceUuid, 'gtr-s1-m01-01');
      expect(sender.names, ['first_lesson_done']);
      expect(file(aliceUuid).existsSync(), isFalse);
      expect((await consent.notes()).day, isNull);
      await consent.writeDay('2026-12-24', term: consent.term);
      expect(file(aliceUuid).existsSync(), isFalse);
    });

    test(
      'a measured lesson counts, and once with a check of its own',
      () async {
        await adultWithYes();
        usageListener = null;
        await finish(aliceUuid, 'gtr-s1-m01-01');
        start();
        await pass(aliceUuid, 'gtr-s1-m01-01');
        expect(sender.names, ['first_lesson_done']);
        expect(await finishedLessonsOf(aliceUuid, directory: root), 1);
        await pass(aliceUuid, 'gtr-s1-m01-02');
        expect(await finishedLessonsOf(aliceUuid, directory: root), 2);
        expect(sender.names, hasLength(1));
      },
    );

    test('a file of a newer app is not counted as empty', () async {
      await adultWithYes();
      final checks = File(
        '${accountDataDirectory(root, aliceUuid).path}/'
        '${V1LessonCheckStore.fileName}',
      );
      checks.writeAsStringSync('{"schemaVersion": 999, "checks": []}');
      await pass(aliceUuid, 'gtr-s1-m01-01');
      expect(sender.bodies, isEmpty);
    });

    test('progress deleted: the day goes, and the next lesson is not a first '
        'one, also after a new start', () async {
      await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      await ProgressResetSettingCard.resetDevice(
        aliceUuid,
        directoryProvider: () async => root,
      );
      await settled();
      expect(jsonDecode(file(aliceUuid).readAsStringSync()), {
        'schemaVersion': 1,
        'granted': true,
        'firstCounted': true,
      });
      start();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      now = now.add(const Duration(days: 7));
      await note(UsageMoment.appOpened);
      expect(sender.names, ['first_lesson_done']);
    });

    test('opened a day "earlier" after flying west: the day stays', () async {
      await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      now = DateTime(2026, 12, 23, 23);
      await note(UsageMoment.appOpened);
      now = DateTime(2026, 12, 31, 8);
      await note(UsageMoment.appOpened);
      expect(sender.names, ['first_lesson_done', 'day7_return']);
    });

    test('off and on again while a message is on its way: what waits behind it '
        'is not sent, and no day is kept', () async {
      final consent = await adultWithYes();
      final hold = Completer<void>();
      sender.during = () => hold.future;
      await finish(aliceUuid, 'gtr-s1-m01-01');
      noteUsage(UsageMoment.restored);
      final ended = consent.ended;
      await consent.write(false);
      await ended;
      await consent.write(true);
      sender.during = null;
      hold.complete();
      await settled();
      expect(sender.names, ['first_lesson_done']);
      expect(jsonDecode(file(aliceUuid).readAsStringSync()), {
        'schemaVersion': 1,
        'granted': true,
      });
      await note(UsageMoment.restored);
      expect(sender.names, ['first_lesson_done', 'restore']);
    });

    test('the account changes while a message is on its way: no day of A '
        'beside the yes of B', () async {
      final consent = await adultWithYes();
      final hold = Completer<void>();
      sender.during = () => hold.future;
      await finish(aliceUuid, 'gtr-s1-m01-01');
      account.signIn(bobUuid);
      await consent.write(true);
      hold.complete();
      await settled();
      expect(file(bobUuid).readAsStringSync(), isNot(contains('day')));
    });

    test('signed out and in again: the same event is not sent twice in one '
        'start', () async {
      final consent = await adultWithYes();
      await note(UsageMoment.restored);
      account.signOut();
      account.signIn(aliceUuid);
      await consent.write(true);
      await note(UsageMoment.restored);
      expect(sender.names, ['restore']);
    });

    test('coming back to the app is an opening too', () async {
      await adultWithYes();
      await finish(aliceUuid, 'gtr-s1-m01-01');
      now = DateTime(2026, 12, 31, 8);
      final binding = TestWidgetsFlutterBinding.instance;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await settled();
      expect(sender.names, ['first_lesson_done', 'day7_return']);
    });
  });

  group('purchases', () {
    late SupabaseClient client;
    late FakeStore store;
    late FakeServer server;
    late MembershipPurchaseHub hub;
    late List<UsageMoment> noted;
    const plan = StoreProductRef(
      productId: 'p',
      platform: StorePlatform.ios,
      planId: 'monthly',
      localizedPrice: '1',
    );

    setUp(() async {
      client = await clientFor(alice);
      store = FakeStore();
      server = FakeServer();
      hub = MembershipPurchaseHub(
        account: FakeAccount(client),
        store: store,
        server: server,
      )..start();
      noted = [];
      usageListener = noted.add;
    });
    tearDown(() async {
      hub.dispose();
      await client.dispose();
      await store.controller.close();
    });
    Future<void> deliver(
      StorePurchaseKind kind, {
      String handle = 'local-1',
    }) async {
      store.controller.add(event(kind, handle: handle));
      await pumpEventQueue();
    }

    test('a chosen plan the server accepts has started, once', () async {
      await hub.startPurchase(plan);
      expect(noted, isEmpty);
      await deliver(StorePurchaseKind.pending);
      expect(noted, isEmpty);
      await deliver(StorePurchaseKind.purchased);
      expect(noted, [UsageMoment.subscriptionStarted]);
      await deliver(StorePurchaseKind.purchased, handle: 'local-2');
      expect(noted, hasLength(1), reason: 'a renewal');
    });

    test('a renewal, a cancelled choice and a refused purchase do not '
        'count', () async {
      await deliver(StorePurchaseKind.purchased);
      await hub.startPurchase(plan);
      await deliver(StorePurchaseKind.canceled);
      await deliver(StorePurchaseKind.purchased, handle: 'local-2');
      for (final (i, answer) in [
        Answer.refused,
        Answer.conflict,
        Answer.ended,
      ].indexed) {
        server.answer = answer;
        await hub.startPurchase(plan);
        await deliver(StorePurchaseKind.purchased, handle: 'refused-$i');
        server.answer = Answer.active;
        await deliver(StorePurchaseKind.purchased, handle: 'renewal-$i');
        expect(noted, isEmpty, reason: '$answer');
      }
    });

    test('a store that cannot start the payment: a later renewal does not '
        'count', () async {
      store.buyError = StateError('store');
      await expectLater(hub.startPurchase(plan), throwsStateError);
      await deliver(StorePurchaseKind.purchased);
      expect(noted, isEmpty);
    });

    test('a phone clock behind the server still counts', () async {
      hub.dispose();
      hub = MembershipPurchaseHub(
        account: FakeAccount(client),
        store: store,
        server: server,
        now: () => server.verifiedAt.subtract(const Duration(seconds: 5)),
      )..start();
      await hub.startPurchase(plan);
      await deliver(StorePurchaseKind.purchased);
      expect(noted, [UsageMoment.subscriptionStarted]);
    });

    test('approved while the app was away: the store hands it over as '
        'restored', () async {
      await hub.startPurchase(plan);
      await deliver(StorePurchaseKind.restored, handle: 'old');
      expect(noted, isEmpty, reason: 'nothing waited');
      await deliver(StorePurchaseKind.pending);
      await deliver(StorePurchaseKind.restored);
      expect(noted, [UsageMoment.subscriptionStarted]);
    });

    test('restore by somebody who is a member brings nothing back', () async {
      store.held = [event(StorePurchaseKind.restored)];
      await hub.restore(member: true);
      await pumpEventQueue();
      expect(noted, isEmpty);
      await hub.restore();
      await pumpEventQueue();
      expect(noted, [UsageMoment.restored]);
    });

    test('restore counts only when the person pressed it and a membership '
        'came back', () async {
      await deliver(StorePurchaseKind.restored);
      await hub.restore();
      await pumpEventQueue();
      expect(noted, isEmpty);
      store.held = [event(StorePurchaseKind.restored, handle: 'local-2')];
      await hub.restore();
      await pumpEventQueue();
      expect(noted, [UsageMoment.restored]);
    });
  });

  testWidgets('settings: a row of its own, only when it is open and the app '
      'hands over a choice', (t) async {
    final repo = (await t.runAsync(ContentRepository.load))!;
    final cues = (await t.runAsync(CueTextResolver.load))!;
    t.view.physicalSize = const Size(390, 4200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final crash = _Choice();
    final usage = _Choice();
    Widget app({bool visible = true, CrashReportChoice? usage}) =>
        ContentRepositoryScope(
          repo: repo,
          cueText: cues,
          child: CrashReportScope(
            choice: crash,
            usage: usage,
            child: MaterialApp(
              home: SettingsScreen(
                usageRowVisible: visible,
                crashReportRestricted: () async => false,
              ),
            ),
          ),
        );
    final row = find.byKey(const Key('settings-usage-events'));
    await t.pumpWidget(
      app(visible: ostinatoUsageEventsAvailable, usage: usage),
    );
    await t.pumpAndSettle();
    expect(row, findsNothing);
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(row, findsNothing);
    await t.pumpWidget(app(usage: usage));
    await t.pumpAndSettle();
    expect(row, findsOneWidget);
    expect(find.byKey(const Key('settings-crash-report')), findsNothing);
    expect(
      find.descendant(
        of: row,
        matching: find.text(
          localized(
            t.element(row),
            UsageEventCopy.settingBody.$1,
            UsageEventCopy.settingBody.$2,
          ),
        ),
      ),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('settings-usage-events-switch')));
    await t.pumpAndSettle();
    expect((crash.stored, usage.stored), (false, true));
  });
}

class _Choice implements CrashReportChoice {
  bool stored = false;
  @override
  Future<bool> granted() async => stored;
  @override
  Future<bool> mayGrant() async => true;
  @override
  Future<void> write(bool value) async => stored = value;
}
