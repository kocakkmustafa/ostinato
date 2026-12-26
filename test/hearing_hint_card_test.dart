// OST-078: the hint on the real practice screen. The live card names the
// cause in neutral words. It has an action button only on the two hints that
// say "stop here and check the setup" (OST-150: the button stops the run and
// opens the setup), none on the others (it would be dead); the permission
// hint (run failed) has the one button that works. Real screen, fake capture
// channel (test/support/ux_05f_rig.dart).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/hearing_hint_copy.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/ux_05f_rig.dart';

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

/// Loads `assets/l10n/<tag>.json` synchronously (like the real catalog).
final class _Catalog extends LocalizationsDelegate<AppTranslations> {
  const _Catalog(this.tag);
  final String tag;
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppTranslations> load(Locale locale) => SynchronousFuture(
    AppTranslations.fromJson(
      locale,
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync()),
    ),
  );
  @override
  bool shouldReload(_Catalog old) => old.tag != tag;
}

Widget _host(
  Rig05f rig, {
  String tag = 'en',
  double scale = 1,
  bool stage = false,
}) {
  final locale = localeForLanguageTag(tag);
  return MaterialApp(
    theme: ostinatoTheme(),
    locale: locale,
    supportedLocales: [locale],
    localizationsDelegates: [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      _Catalog(tag),
    ],
    builder: (c, child) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: PracticeLoopScreen(
      lesson: _lesson(),
      progress: Mem05f(),
      seed: 1,
      stageMode: stage,
      controllerFactory: rig.factory,
    ),
  );
}

/// The translated text of [copy] in catalog [tag].
String _in(String tag, UiCopy copy) {
  final messages =
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  return messages[appMessageIds[copy]] as String;
}

/// Tall screen: the Play button is on screen without scrolling.
const _tall = Size(420, 2400);

/// Like `play05f` but scrolls Play into view first (short screens).
Future<void> _play(WidgetTester t) async {
  final start = find.byKey(const Key('practice-start'));
  await t.ensureVisible(start);
  await t.pump();
  await t.tap(start);
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

Future<PracticeSessionController> _live(WidgetTester t, Rig05f rig) async {
  await _play(t);
  await listen05f(t, rig);
  final c = rig.controller!;
  expect(c.phase, PracticePhase.running);
  return c;
}

void _feed(
  PracticeSessionController c,
  HearingReason r, {
  int n = 3,
  bool short = false,
}) {
  for (var i = 0; i < n; i++) {
    c.hearing.observe(
      NoteJudgement(PracticeMark.couldNotHear, reason: r),
      1000 + i,
      short: short,
    );
  }
}

Future<void> _refresh(WidgetTester t, PracticeSessionController c) async {
  c.tick();
  await t.pump(const Duration(milliseconds: 50));
}

final _card = find.byKey(const Key('practice-setup-card'));
final _text = find.byKey(const Key('practice-hint-text'));

/// One live-card scenario: how the run looks and what the card must say.
typedef _Scenario = ({
  HearingHint hint,
  void Function(PracticeSessionController c) arrange,
});

void _quiet(PracticeSessionController c) {
  c.hearing.roomFloorDb = -80;
  c.hearing.peakLevelDb = c.hearing.loudestInLineDb = -20;
}

final List<_Scenario> _cardScenarios = [
  (
    hint: HearingHint.headsetMic,
    arrange: (c) {
      _quiet(c);
      c.inputRoute = AudioRoute.wiredHeadset;
      _feed(c, HearingReason.noAttack);
    },
  ),
  (
    hint: HearingHint.micSilent,
    arrange: (c) {
      // Nothing arrived in the line.
      c.hearing.roomFloorDb = c.hearing.peakLevelDb = -160;
      c.hearing.loudestInLineDb = -160;
      _feed(c, HearingReason.noAttack);
    },
  ),
  (
    hint: HearingHint.tooClose,
    arrange: (c) {
      _quiet(c);
      _feed(c, HearingReason.tooLoud);
    },
  ),
  (
    hint: HearingHint.appSound,
    arrange: (c) {
      _quiet(c);
      _feed(c, HearingReason.appPlayback);
    },
  ),
  (
    hint: HearingHint.noisyRoom,
    arrange: (c) {
      c.hearing.roomFloorDb = -40;
      c.hearing.peakLevelDb = -20;
      _feed(c, HearingReason.unclear);
    },
  ),
  (
    hint: HearingHint.shortNotes,
    arrange: (c) {
      _quiet(c);
      _feed(c, HearingReason.unclear, short: true);
    },
  ),
  (
    hint: HearingHint.tooFar,
    arrange: (c) {
      _quiet(c);
      _feed(c, HearingReason.noAttack);
    },
  ),
  (
    hint: HearingHint.general,
    arrange: (c) {
      _quiet(c);
      _feed(c, HearingReason.unclear);
    },
  ),
];

void main() {
  setUp(resetAudioCaptureCoordinatorForTest);

  group('live card: the cause, in neutral words', () {
    for (final s in _cardScenarios) {
      testWidgets('${s.hint.name}: text (en, tr) and only its own button', (
        t,
      ) async {
        for (final tag in ['en', 'tr']) {
          final rig = Rig05f();
          await boot05f(t, _host(rig, tag: tag), size: _tall);
          final c = await _live(t, rig);
          expect(_card, findsNothing, reason: 'nothing unheard yet');
          s.arrange(c);
          await _refresh(t, c);
          final copy = HearingHintCopy.forHint(s.hint);
          expect(_card, findsOneWidget, reason: '$tag ${s.hint}');
          expect(
            t.widget<Text>(_text).data,
            tag == 'en' ? copy.$1 : copy.$2,
            reason: '$tag ${s.hint}',
          );
          // No dead button: "close" and the way to own practice always
          // (O2-116 S14); OST-150's button only on the two hints the setup
          // helps with (it stops the run and opens the setup; see
          // ost_150_ses_kontrolu_eylemi_test.dart). No other kind of button.
          expect(
            find.descendant(of: _card, matching: find.byType(IconButton)),
            findsOneWidget,
          );
          final withSetup =
              hearingHintAction(s.hint) == HearingHintAction.openSetup;
          expect(
            find.descendant(of: _card, matching: find.byType(TextButton)),
            withSetup ? findsNWidgets(2) : findsOneWidget,
            reason: '$tag ${s.hint}',
          );
          expect(find.byKey(const Key('practice-hint-own')), findsOneWidget);
          expect(
            find.descendant(
              of: _card,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is OutlinedButton ||
                    w is ElevatedButton ||
                    w is FilledButton,
              ),
            ),
            findsNothing,
          );
          expect(find.byKey(const Key('practice-hint-action')), findsNothing);
          expect(t.takeException(), isNull);
          await dispose05f(t, rig);
        }
      });
    }

    testWidgets('close works and the card stays away for the snooze', (
      t,
    ) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig), size: _tall);
      final c = await _live(t, rig);
      _cardScenarios.first.arrange(c);
      await _refresh(t, c);
      expect(_card, findsOneWidget);
      await t.tap(find.byKey(const Key('practice-setup-card-close')));
      await t.pump();
      expect(_card, findsNothing);
      _feed(c, HearingReason.noAttack);
      await _refresh(t, c);
      expect(_card, findsNothing, reason: 'snoozed (erteleme sürüyor)');
      await dispose05f(t, rig);
    });

    testWidgets('everything heard: no card (no false alarm)', (t) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig), size: _tall);
      final c = await _live(t, rig);
      for (var i = 0; i < 12; i++) {
        c.hearing.observe(const NoteJudgement(PracticeMark.correct), 1000 + i);
      }
      await _refresh(t, c);
      expect(_card, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('skipped notes never bring the card', (t) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig), size: _tall);
      final c = await _live(t, rig);
      _feed(c, HearingReason.skipped, n: 6);
      await _refresh(t, c);
      expect(_card, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('no room floor yet: neither the room nor the far hint', (
      t,
    ) async {
      for (final r in [HearingReason.unclear, HearingReason.noAttack]) {
        final rig = Rig05f();
        await boot05f(t, _host(rig), size: _tall);
        final c = await _live(t, rig);
        c.hearing.roomFloorDb = null;
        c.hearing.peakLevelDb = -20;
        _feed(c, r);
        await _refresh(t, c);
        expect(
          t.widget<Text>(_text).data,
          HearingHintCopy.general.$1,
          reason: '$r',
        );
        await dispose05f(t, rig);
      }
    });

    testWidgets('the card keeps its hint while it is open', (t) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig), size: _tall);
      final c = await _live(t, rig);
      _quiet(c);
      _feed(c, HearingReason.tooLoud);
      await _refresh(t, c);
      expect(t.widget<Text>(_text).data, HearingHintCopy.tooClose.$1);
      // Eight app-sound notes now fill the whole window and would win a fresh
      // choice, yet the open card must not flip under the learner.
      _feed(c, HearingReason.appPlayback, n: 8);
      await _refresh(t, c);
      expect(
        c.hearing.recentUnheard.every(
          (o) => o.reason == HearingReason.appPlayback,
        ),
        isTrue,
      );
      expect(t.widget<Text>(_text).data, HearingHintCopy.tooClose.$1);
      await dispose05f(t, rig);
    });

    testWidgets('a card from the count-in follows a silent line', (t) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig), size: _tall);
      final c = await _live(t, rig);
      c.hearing.roomFloorDb = c.hearing.peakLevelDb = null;
      c.hearing.loudestInLineDb = null;
      _feed(c, HearingReason.unclear, n: 2);
      await _refresh(t, c);
      expect(t.widget<Text>(_text).data, HearingHintCopy.general.$1);
      c.hearing.loudestInLineDb = -160;
      await _refresh(t, c);
      expect(t.widget<Text>(_text).data, HearingHintCopy.micSilent.$1);
      await dispose05f(t, rig);
    });

    testWidgets('"no sound" goes from the open card when sound arrives', (
      t,
    ) async {
      final rig = Rig05f();
      await boot05f(t, _host(rig), size: _tall);
      final c = await _live(t, rig);
      c.hearing.roomFloorDb = c.hearing.peakLevelDb = -160;
      c.hearing.loudestInLineDb = -160;
      _feed(c, HearingReason.noAttack);
      await _refresh(t, c);
      final setup = find.byKey(const Key('practice-hint-setup'));
      expect(t.widget<Text>(_text).data, HearingHintCopy.micSilent.$1);
      expect(setup, findsOneWidget);
      // Faint noise: the result will say that sound reached the microphone.
      c.hearing.peakLevelDb = c.hearing.loudestInLineDb = -85;
      await _refresh(t, c);
      expect(t.widget<Text>(_text).data, HearingHintCopy.tooFar.$1);
      expect(setup, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('only a headset or Bluetooth input gives the headset hint', (
      t,
    ) async {
      for (final route in AudioRoute.values) {
        final rig = Rig05f();
        await boot05f(t, _host(rig), size: _tall);
        final c = await _live(t, rig);
        _quiet(c);
        c.inputRoute = route;
        _feed(c, HearingReason.noAttack);
        await _refresh(t, c);
        final headset =
            route == AudioRoute.wiredHeadset || route == AudioRoute.bluetooth;
        expect(
          t.widget<Text>(_text).data == HearingHintCopy.headsetMic.$1,
          headset,
          reason: '$route',
        );
        await dispose05f(t, rig);
      }
    });

    testWidgets('the room floor is read in learner words (quiet / noisy)', (
      t,
    ) async {
      // roomNoiseFor: up to -55 quiet, up to -45 "a little noisy", above loud.
      final cases = <(double, HearingReason, HearingHint)>[
        (-70, HearingReason.noAttack, HearingHint.tooFar),
        (-50, HearingReason.noAttack, HearingHint.general),
        (-50, HearingReason.unclear, HearingHint.noisyRoom),
        (-40, HearingReason.unclear, HearingHint.noisyRoom),
        (-70, HearingReason.unclear, HearingHint.general),
      ];
      for (final (floor, reason, hint) in cases) {
        final rig = Rig05f();
        await boot05f(t, _host(rig), size: _tall);
        final c = await _live(t, rig);
        c.hearing.roomFloorDb = floor;
        c.hearing.peakLevelDb = floor + 30;
        _feed(c, reason);
        await _refresh(t, c);
        expect(
          t.widget<Text>(_text).data,
          HearingHintCopy.forHint(hint).$1,
          reason: 'floor $floor, $reason',
        );
        await dispose05f(t, rig);
      }
    });

    testWidgets('stage mode: the card is one live-region node', (t) async {
      final sem = t.ensureSemantics();
      final rig = Rig05f();
      await boot05f(t, _host(rig, stage: true), size: _tall);
      final c = await _live(t, rig);
      _cardScenarios[2].arrange(c); // too close
      await _refresh(t, c);
      expect(_card, findsOneWidget);
      final live = find.byKey(const Key('practice-hint-live'));
      expect(live, findsOneWidget);
      final node = t.getSemantics(live);
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, HearingHintCopy.tooClose.$1);
      sem.dispose();
      await dispose05f(t, rig);
    });
  });

  group('live card: 14 languages, Arabic, large text', () {
    testWidgets('every language shows its own catalog text, no fallback', (
      t,
    ) async {
      for (final tag in supportedLanguageTags) {
        final rig = Rig05f();
        await boot05f(t, _host(rig, tag: tag), size: _tall);
        final c = await _live(t, rig);
        _cardScenarios.last.arrange(c); // general
        await _refresh(t, c);
        final shown = t.widget<Text>(_text).data;
        expect(shown, _in(tag, HearingHintCopy.general), reason: tag);
        if (tag != 'en' && tag != 'tr') {
          expect(shown, isNot(HearingHintCopy.general.$1), reason: tag);
        }
        await dispose05f(t, rig);
      }
    });

    for (final tag in ['ar', 'de']) {
      testWidgets('$tag, text 2.0, 360x640: every hint fits, no overflow', (
        t,
      ) async {
        for (final s in _cardScenarios) {
          final rig = Rig05f();
          await boot05f(
            t,
            _host(rig, tag: tag, scale: 2),
            size: const Size(360, 640),
          );
          final c = await _live(t, rig);
          s.arrange(c);
          await _refresh(t, c);
          expect(_card, findsOneWidget, reason: '$tag ${s.hint}');
          expect(t.takeException(), isNull, reason: '$tag ${s.hint}');
          await dispose05f(t, rig);
        }
      });
    }
  });

  group('permission hint: the one button, and it works', () {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    late int opened;

    setUp(() {
      opened = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'openAppSettings') opened++;
            return true;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final failure = find.byKey(const Key('practice-failure'));
    final action = find.byKey(const Key('practice-failure-action'));

    testWidgets('plain page: the stop message is spoken by itself', (t) async {
      final semantics = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.denied);
      await boot05f(t, _host(rig), size: _tall);
      await _play(t);
      final node = t.getSemantics(failure);
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, HearingHintCopy.permission.$1);
      expect(
        t.getSemantics(action).flagsCollection.isLiveRegion,
        isFalse,
        reason: 'the button stays its own element',
      );
      await dispose05f(t, rig);
      semantics.dispose();
    });

    testWidgets(
      'denied: neutral text + Open phone settings really opens settings',
      (t) async {
        final rig = Rig05f(permission: PermissionStatus.denied);
        await boot05f(t, _host(rig), size: _tall);
        await _play(t);
        expect(rig.controller!.failure, 'permission');
        expect(t.widget<Text>(failure).data, HearingHintCopy.permission.$1);
        expect(action, findsOneWidget);
        expect(
          t.widget<TextButton>(action).child is Text,
          isTrue,
          reason: 'the label is plain text',
        );
        expect(find.text(HearingHintCopy.openSettings.$1), findsOneWidget);
        await t.tap(action);
        await t.pump();
        expect(opened, 1, reason: 'the button reaches the platform');
        expect(t.takeException(), isNull);
        await dispose05f(t, rig);
      },
    );

    testWidgets('another failure keeps its own text and has no button', (
      t,
    ) async {
      final rig = Rig05f();
      rig.rates.clear(); // the start fails, but not for the permission
      await boot05f(t, _host(rig), size: _tall);
      await _play(t);
      await t.pump(const Duration(milliseconds: 100));
      expect(rig.controller!.failure, isNot('permission'));
      expect(failure, findsOneWidget);
      expect(
        t.widget<Text>(failure).data,
        isNot(HearingHintCopy.permission.$1),
      );
      expect(action, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('stage mode: same text; the stage band owns the button', (
      t,
    ) async {
      final rig = Rig05f(permission: PermissionStatus.denied);
      await boot05f(t, _host(rig, stage: true), size: _tall);
      await _play(t);
      expect(t.widget<Text>(failure).data, HearingHintCopy.permission.$1);
      expect(action, findsNothing);
      await dispose05f(t, rig);
    });

    testWidgets('14 languages: the text and the label come from the catalog', (
      t,
    ) async {
      for (final tag in supportedLanguageTags) {
        final rig = Rig05f(permission: PermissionStatus.denied);
        await boot05f(t, _host(rig, tag: tag), size: _tall);
        await _play(t);
        expect(
          t.widget<Text>(failure).data,
          _in(tag, HearingHintCopy.permission),
          reason: tag,
        );
        expect(
          find.text(_in(tag, HearingHintCopy.openSettings)),
          findsOneWidget,
          reason: tag,
        );
        await dispose05f(t, rig);
      }
    });

    for (final tag in ['ar', 'de']) {
      testWidgets('$tag, text 2.0, 360x640: no overflow, button reachable '
          'and at least 48 x 48', (t) async {
        final rig = Rig05f(permission: PermissionStatus.denied);
        await boot05f(
          t,
          _host(rig, tag: tag, scale: 2),
          size: const Size(360, 640),
        );
        await _play(t);
        expect(action, findsOneWidget);
        await t.ensureVisible(action);
        await t.pump();
        final rect = t.getRect(action);
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(640));
        expect(t.takeException(), isNull);
        await dispose05f(t, rig);
      });
    }
  });
}
