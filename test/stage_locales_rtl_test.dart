// OST-072: the stage package in all 14 presentation locales at 360x640 and
// text scale 1.3, and in Arabic RTL. Surfaces per locale: the idle stage, the
// three layers (My path with history, Another practice, Setup), the tool shelf
// and the Help (Ghost) surface, and the three first-three-minutes screens
// (choice, "Tap the rhythm", microphone denied). `ux_05h1_a11y_test.dart` D
// already covers the idle stage, shelf, Help, listening-off band and Setup
// layer in 14 locales (with Play/safety-line geometry); this file ADDS "My
// path" and "Another practice", the three first-three-minutes screens, the
// empty-text / raw-id / unfilled-slot sweep and the Arabic direction claims.
// Arabic coverage here is direction + handle order only (layer text
// alignment and notation isolation: OST-096 / OST-097 tests).
//
// The first-three-minutes screens are hosted directly (the way
// `first_three_minutes_screen_test.dart` does): the root only reaches them
// after the welcome, which is not under test here.
//
// Layer geometry: MEASURED and printed (`debugPrint`, "LAYER-EDGE"). The
// layer is a bottom layer (stage_home_test: layer <= 60% height), so there is
// no side edge to lock; the left/right extent is reported for the H1 shot.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/localized_widget_ready.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

const _tags = <String>[
  'ar',
  'de',
  'en',
  'es-419',
  'fr',
  'hi',
  'id',
  'it',
  'ja',
  'ko',
  'pl',
  'pt-BR',
  'tr',
  'zh-Hans',
];

/// Two stored runs, so "My path" shows a history (a layer with no stored run
/// shows the empty line instead).
final class _Seeded implements V1PracticeProgress {
  _Seeded(this.ids);
  final List<String> ids;

  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return {
      for (final id in ids)
        id: V1PracticeRecord(
          lessonId: id,
          runs: 2,
          bestHeard: .9,
          bestAccuracy: .85,
          bestBpm: 60,
          lastRunAt: DateTime.utc(2026, 11, 1),
          passedAt: DateTime.utc(2026, 11, 1),
          passedBpm: 50,
        ),
    };
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async =>
      V1PracticeRecord(lessonId: id).withRun(s, DateTime.utc(2026, 11, 1));
}

final class _Port implements ReferencePlaybackPort {
  _Port(this.lease);
  final PracticeAudioLease lease;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async => 'ref-1';

  @override
  Future<PracticeAudioTicket?> open(String assetId) async =>
      (await lease.acquire(
        PracticeAudioSide.output,
        context: lease.captureContext(),
        assetId: assetId,
      )).ticket;

  @override
  Future<void> release(PracticeAudioTicket ticket) => lease.release(ticket);
}

final RegExp _rawId = RegExp(r'^[0-9a-f]{16}$');

/// Every visible Text: not empty, no raw message id, no unfilled `{v…}` slot.
void _expectTextsSound(WidgetTester t, String why) {
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    final s = w.data ?? w.textSpan?.toPlainText() ?? '';
    expect(s, isNotEmpty, reason: '$why: empty Text');
    expect(_rawId.hasMatch(s), isFalse, reason: '$why: raw id "$s"');
    expect(s.contains('{v'), isFalse, reason: '$why: unfilled slot "$s"');
  }
}

Widget _host(String tag, Widget home, {double scale = 1.3}) => MaterialApp(
  theme: ostinatoTheme(),
  locale: localeForLanguageTag(tag),
  supportedLocales: appSupportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  builder: (c, child) => MediaQuery(
    data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: home,
);

void main() {
  late final catalog = catalog05f();
  late ContentRepository repo;
  late CueTextResolver cueText;

  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });
  setUp(resetAudioCaptureCoordinatorForTest);

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> bootStage(WidgetTester t, Rig05f rig, String tag) async {
    phone(t);
    await t.pumpWidget(
      _host(
        tag,
        ContentRepositoryScope(
          repo: repo,
          cueText: cueText,
          child: StageHomeScreen(
            catalog: catalog,
            progressFactory: (_) =>
                _Seeded([for (final l in catalog.lessons.take(2)) l.id]),
            checksFactory: (_) => Checks05f(),
            controllerFactory: rig.factory,
            seed: 1,
            setupStore: MemorySetupProfileStore(),
            listeningOffStore: MemoryListeningOffStore(),
            ghostOpen: true,
            ghostStore: MemoryGhostStore(),
            micStatus: () async => PermissionStatus.granted,
            weeklyGoalLoader: () async => null,
            appSettingsOpener: () async => true,
            setupOpener: (_) async {},
            settingsOpener: (_) async {},
            accountOpener: (_) async {},
            tunerOpener: (_) async {},
            earScreenBuilder: (_) => const Scaffold(body: Text('ear-screen')),
          ),
        ),
      ),
    );
    await waitForLocalizedFixture(
      t,
      languageTag: tag,
      anchor: find.byType(StageHomeScreen),
      reason: tag,
    );
    await settle(t);
  }

  Future<void> closeLayer(WidgetTester t) async {
    await t.tap(find.byKey(const Key('stage-layer-scrim')));
    await settle(t);
  }

  group('stage in 14 locales at 360x640, scale 1.3', () {
    for (final tag in _tags) {
      testWidgets('stage $tag', (t) async {
        final rig = Rig05f();
        await bootStage(t, rig, tag);

        // idle stage
        expect(
          find.byKey(const Key('stage-home')),
          findsOneWidget,
          reason: tag,
        );
        expect(find.byKey(const Key('practice-start')), findsOneWidget);
        for (final h in ['other', 'path', 'setup']) {
          expect(find.byKey(Key('stage-handle-$h')), findsOneWidget, reason: h);
        }
        expect(t.takeException(), isNull, reason: '$tag idle');
        _expectTextsSound(t, '$tag idle');

        // My path (with history)
        await t.tap(find.byKey(const Key('stage-handle-path')));
        await settle(t);
        expect(find.byKey(const Key('stage-path-layer')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag path');
        _expectTextsSound(t, '$tag path');
        final layer = t.getRect(find.byKey(const Key('stage-path-layer')));
        final screen = t.view.physicalSize;
        debugPrint(
          'LAYER-EDGE $tag path: left=${layer.left.toStringAsFixed(1)} '
          'right=${layer.right.toStringAsFixed(1)} of ${screen.width}',
        );
        await closeLayer(t);

        // Another practice
        await t.tap(find.byKey(const Key('stage-handle-other')));
        await settle(t);
        expect(find.byKey(const Key('stage-instr-guitar')), findsOneWidget);
        expect(find.byKey(const Key('stage-tuner-entry')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag other');
        _expectTextsSound(t, '$tag other');
        await closeLayer(t);

        // Setup
        await t.tap(find.byKey(const Key('stage-handle-setup')));
        await settle(t);
        expect(find.byKey(const Key('stage-device-layer')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag setup');
        _expectTextsSound(t, '$tag setup');
        await closeLayer(t);

        // Tool shelf + Help
        await t.tap(find.byKey(const Key('stage-shelf-toggle')));
        await settle(t);
        expect(find.byKey(const Key('stage-pin-metronome')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag shelf');
        _expectTextsSound(t, '$tag shelf');
        await t.ensureVisible(find.byKey(const Key('stage-help-row')));
        await t.pump();
        await t.tap(find.byKey(const Key('stage-help-row')));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$tag help');
        _expectTextsSound(t, '$tag help');

        await t.pumpWidget(const SizedBox());
        await t.runAsync(rig.audio.dispose);
      });
    }
  });

  group('Arabic RTL', () {
    testWidgets('ar: root direction is rtl, handles mirror', (t) async {
      final rig = Rig05f();
      await bootStage(t, rig, 'ar');
      expect(
        Directionality.of(t.element(find.byKey(const Key('stage-home')))),
        TextDirection.rtl,
      );
      final other = t.getCenter(find.byKey(const Key('stage-handle-other')));
      final setup = t.getCenter(find.byKey(const Key('stage-handle-setup')));
      expect(
        other.dx,
        greaterThan(setup.dx),
        reason: 'the first handle sits right of the last one in RTL',
      );
      await t.pumpWidget(const SizedBox());
      await t.runAsync(rig.audio.dispose);
    });

    testWidgets('en (control): the same handles are not mirrored', (t) async {
      final rig = Rig05f();
      await bootStage(t, rig, 'en');
      expect(
        Directionality.of(t.element(find.byKey(const Key('stage-home')))),
        TextDirection.ltr,
      );
      final other = t.getCenter(find.byKey(const Key('stage-handle-other')));
      final setup = t.getCenter(find.byKey(const Key('stage-handle-setup')));
      expect(other.dx, lessThan(setup.dx));
      await t.pumpWidget(const SizedBox());
      await t.runAsync(rig.audio.dispose);
    });
  });

  group('first three minutes in 14 locales at 360x640, scale 1.3', () {
    setUp(() {
      MicPermissionGate.status = () async => PermissionStatus.denied;
      MicPermissionGate.request = () async => PermissionStatus.denied;
      addTearDown(MicPermissionGate.resetForTest);
    });

    for (final tag in _tags) {
      testWidgets('fm $tag', (t) async {
        phone(t);
        final port = _Port(PracticeAudioLease(port: FakePracticeAudioPort()));
        Future<void> boot() async {
          await t.pumpWidget(
            _host(
              tag,
              FirstThreeMinutesScreen(
                onOpenLibrary: () {},
                portBuilder: (_) => port,
                nowUs: () => 0,
              ),
            ),
          );
          await waitForLocalizedFixture(
            t,
            languageTag: tag,
            anchor: find.byKey(const Key('fm-choice-title')),
            reason: 'first minutes $tag',
          );
        }

        // choice
        await boot();
        for (final k in ['tap', 'voice', 'instrument']) {
          final f = find.byKey(Key('fm-choice-$k'));
          expect(f, findsOneWidget, reason: k);
          // reachable: scrolled into view, the card lies inside the screen
          await t.ensureVisible(f);
          await t.pump();
          final r = t.getRect(f);
          expect(r.top, greaterThanOrEqualTo(-0.5), reason: '$tag $k top');
          expect(r.bottom, lessThanOrEqualTo(640.5), reason: '$tag $k bottom');
        }
        expect(t.takeException(), isNull, reason: '$tag choice');
        _expectTextsSound(t, '$tag choice');

        // Tap the rhythm (intro)
        await t.ensureVisible(find.byKey(const Key('fm-choice-tap')));
        await t.pump();
        await t.tap(find.byKey(const Key('fm-choice-tap')));
        await t.pump();
        await t.pump();
        expect(find.byKey(const Key('fm-rhythm-title')), findsOneWidget);
        expect(find.byKey(const Key('fm-start-beat')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag rhythm');
        _expectTextsSound(t, '$tag rhythm');

        // Microphone denied (a fresh screen: replace, do not update the old one)
        await t.pumpWidget(const SizedBox());
        await boot();
        await t.ensureVisible(find.byKey(const Key('fm-choice-voice')));
        await t.pump();
        await t.tap(find.byKey(const Key('fm-choice-voice')));
        await t.pump();
        await t.ensureVisible(find.byKey(const Key('fm-voice-allow')));
        await t.pump();
        await t.tap(find.byKey(const Key('fm-voice-allow')));
        await t.pump();
        await t.pump();
        expect(find.byKey(const Key('fm-voice-result')), findsOneWidget);
        expect(find.byKey(const Key('fm-voice-fallback')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag mic denied');
        _expectTextsSound(t, '$tag mic denied');
        await t.pumpWidget(const SizedBox());
      });
    }
  });
}
