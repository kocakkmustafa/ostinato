// OST-158: at large text (2.0 and 3.0) on a 360x640 phone the stage body must
// not overflow, in no state the stage can be in, and Play must be reachable:
// after a scroll its centre is inside the screen and a tap on it is delivered
// (the run starts). No layout report is set aside here.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/pump_until.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

const _phone = Size(360, 640);

final class _Seeded implements V1PracticeProgress {
  _Seeded(this.records);
  final Map<String, V1PracticeRecord> records;
  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return Map.of(records);
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async => records[id] = (records[id] ?? V1PracticeRecord(lessonId: id))
      .withRun(s, DateTime.utc(2026, 11, 1));
}

Map<String, V1PracticeRecord> _level1Done(V1CourseCatalog catalog) {
  final firstPaid = catalog.lessons.firstWhere(
    (l) =>
        l.availability == V1LessonAvailability.measured &&
        !isFreeV1Lesson(l.id, paidFeaturesAvailable: true),
  );
  final upTo = catalog.lessons.indexOf(firstPaid);
  return {
    for (final l in catalog.lessons.take(upTo))
      l.id: V1PracticeRecord(
        lessonId: l.id,
        runs: 1,
        passedAt: DateTime.utc(2026, 11, 1),
        passedBpm: 50,
        completedAt: DateTime.utc(2026, 11, 1),
        completedBpm: 60,
      ),
  };
}

Future<void> _boot(
  WidgetTester t,
  Rig05f rig,
  V1CourseCatalog catalog, {
  required double scale,
  PermissionStatus mic = PermissionStatus.granted,
  V1PracticeProgress? progress,
  bool paid = false,
  Future<bool> Function(BuildContext)? guard,
}) async {
  t.view.physicalSize = _phone;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final stage = StageHomeScreen(
    catalog: catalog,
    progressFactory: (_) => progress ?? Mem05f(),
    checksFactory: (_) => Checks05f(),
    controllerFactory: rig.factory,
    seed: 1,
    paidFeaturesAvailable: paid,
    paidAccessCheck: () async => true,
    setupStore: MemorySetupProfileStore(),
    listeningOffStore: MemoryListeningOffStore(),
    micStatus: () async => mic,
    weeklyGoalLoader: () async => null,
    appSettingsOpener: () async => true,
    setupOpener: (_) async {},
    settingsOpener: (_) async {},
    accountOpener: (_) async {},
    tunerOpener: (_) async {},
    earScreenBuilder: (_) => const Scaffold(body: Text('ear-screen')),
  );
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag('en'),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: guard == null
          ? stage
          : AccountScope(
              currentUserId: 'u1',
              connection: AccountConnection(
                userId: ValueNotifier<String?>('u1'),
                pageBuilder: (_) => const SizedBox(),
                hasPaidAccess: () async => true,
                requirePaidAccess: guard,
              ),
              child: stage,
            ),
    ),
  );
  await waitForLocalizedFixture(
    t,
    languageTag: 'en',
    anchor: find.byType(StageHomeScreen),
    reason: 'en',
  );
  await pumpUntilTrue(
    t,
    () => find
        .byKey(const Key('practice-start'), skipOffstage: false)
        .evaluate()
        .isNotEmpty,
    'the practice screen is on the stage',
  );
}

Future<void> _tapPlay(WidgetTester t) async {
  final play = find.byKey(const Key('practice-start'));
  await t.ensureVisible(play);
  await t.pump();
  _expectReachable(t, 'Play after a scroll');
  await t.tap(play);
  await t.pump();
  await t.pump();
}

/// Play's centre is inside the screen.
void _expectReachable(WidgetTester t, String why) {
  final c = t.getCenter(find.byKey(const Key('practice-start')));
  expect(c.dx, inInclusiveRange(0, _phone.width), reason: '$why: x');
  expect(c.dy, inInclusiveRange(0, _phone.height), reason: '$why: y');
}

Future<void> _openShelf(WidgetTester t) async {
  final toggle = find.byKey(const Key('stage-shelf-toggle'));
  await t.ensureVisible(toggle);
  await t.pump();
  await t.tap(toggle);
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  expect(
    find.byIcon(Icons.expand_more),
    findsOneWidget,
    reason: 'the shelf is open',
  );
}

void main() {
  late final catalog = catalog05f();
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  final states = <String, Future<Rig05f> Function(WidgetTester, double)>{
    'plain': (t, s) async {
      final rig = Rig05f();
      await _boot(t, rig, catalog, scale: s);
      return rig;
    },
    'microphone off banner': (t, s) async {
      final rig = Rig05f(permission: PermissionStatus.denied);
      await _boot(t, rig, catalog, scale: s, mic: PermissionStatus.denied);
      await _tapPlay(t);
      await pumpUntilTrue(
        t,
        () =>
            find.byKey(const Key('stage-listening-off')).evaluate().isNotEmpty,
        'the microphone off banner',
      );
      return rig;
    },
    'run not completed notice': (t, s) async {
      final rig = Rig05f();
      await _boot(t, rig, catalog, scale: s);
      await _tapPlay(t);
      await t.binding.handlePopRoute();
      await pumpUntilTrue(
        t,
        () => find
            .byKey(const Key('stage-run-not-completed'))
            .evaluate()
            .isNotEmpty,
        'the run not completed notice',
      );
      return rig;
    },
    'start not verified notice': (t, s) async {
      final rig = Rig05f();
      var asked = 0;
      await _boot(
        t,
        rig,
        catalog,
        scale: s,
        progress: _Seeded(_level1Done(catalog)),
        paid: true,
        guard: (_) async {
          if (asked++ == 0) throw StateError('boom');
          return true;
        },
      );
      await _tapPlay(t);
      await pumpUntilTrue(
        t,
        () => find
            .byKey(const Key('stage-start-unverified'))
            .evaluate()
            .isNotEmpty,
        'the start not verified notice',
      );
      return rig;
    },
    'tool shelf open': (t, s) async {
      final rig = Rig05f();
      await _boot(t, rig, catalog, scale: s);
      await _openShelf(t);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      return rig;
    },
    'tool shelf open with the microphone off': (t, s) async {
      final rig = Rig05f(permission: PermissionStatus.denied);
      await _boot(t, rig, catalog, scale: s, mic: PermissionStatus.denied);
      await _tapPlay(t);
      await pumpUntilTrue(
        t,
        () =>
            find.byKey(const Key('stage-listening-off')).evaluate().isNotEmpty,
        'the microphone off banner',
      );
      await _openShelf(t);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      return rig;
    },
  };

  for (final scale in const [2.0, 3.0]) {
    for (final entry in states.entries) {
      testWidgets('x$scale, ${entry.key}: no layout report, Play reachable and '
          'a tap on it is delivered', (t) async {
        final seen = <FlutterErrorDetails>[];
        final old = FlutterError.onError;
        FlutterError.onError = seen.add;
        late Rig05f rig;
        try {
          rig = await entry.value(t, scale);
          final why = 'x$scale ${entry.key}';
          final before = rig.permissionCalls;
          await _tapPlay(t);
          // A delivered tap on Play asks for the microphone.
          await pumpUntilTrue(
            t,
            () => rig.permissionCalls > before,
            '$why: the tap on Play was delivered',
          );
        } finally {
          FlutterError.onError = old;
        }
        expect(
          [for (final d in seen) d.exceptionAsString()],
          isEmpty,
          reason: 'no layout report, nothing set aside',
        );
        await t.pumpWidget(const SizedBox());
        await t.runAsync(rig.audio.dispose);
      });
    }
  }
}
