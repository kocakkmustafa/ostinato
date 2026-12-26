// OST-099 (DEN-AE-09, 20, 22): kök ekran × 360×640 × {2,0; 3,0} × dil matrisi.
// Üretim teması + gerçek yazı tipleri + gerçek içerik/katalog (support/overflow_rig).
// Bekçiler (yapısal; piksel golden YOK: CI Linux, golden macOS'ta üretilirdi):
//   (a) taşma istisnası yok (`takeException` boş: RenderFlex overflow vb.),
//   (b) metin kırpılmıyor (`RenderParagraph.didExceedMaxLines` yok).
// Test adı: `<ekran> [<dil>]/<ölçek>x`.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_removal/account_removal.dart';
import 'package:ostinato/app/account_removal/account_removal_dialogs.dart';
import 'package:ostinato/app/account_removal/removal_receipt.dart';
import 'package:ostinato/app/account_removal/removal_receipt_view.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/crash_report/crash_report_copy.dart';
import 'package:ostinato/app/crash_report/crash_report_setting_card.dart';
import 'package:ostinato/app/crash_report/stored_crash_report_consent.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_bluetooth_port.dart';
import 'package:ostinato/app/midi/midi_keyboard_screen.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/piano/piano_staff.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/piano/piano_tuning_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/progress_export.dart';
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/lesson_demo_screen.dart';
import 'package:ostinato/app/screens/lesson_locked_screen.dart';
import 'package:ostinato/app/screens/lesson_scored_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/screens/progress_export_card.dart';
import 'package:ostinato/app/screens/progress_sync_card.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/next_day_repeat_screen.dart';
import 'package:ostinato/app/stage/stage_intro_screen.dart';
import 'package:ostinato/app/sync/progress_sync.dart';
import 'package:ostinato/main.dart' show OstinatoHome;
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:ostinato/app/usage_events/usage_event_copy.dart';
import 'package:ostinato/app/voice/voice_line.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_task_screen.dart';

import 'support/fake_midi_bluetooth.dart';
import 'support/localized_widget_ready.dart';
import 'support/largest_text.dart';
import 'support/overflow_rig.dart';
import 'support/piano_rig.dart';
import 'support/piano_tuning_rig.dart';
import 'support/voice_screen_rig.dart';
import 'support/shown_progress_sync.dart';
import 'support/stage_root.dart';

/// Bilinen taşmalar: 'ekran [dil]/ölçek' -> açıklama. Boş tutulur; bulgu
/// çıkarsa ayrı bilete bağlanır, burada literal gerekçeyle yazılır.
const Map<String, String> _findings = <String, String>{};

typedef _Build = Widget Function(_Ctx c);

/// O2-079: on the day itself (both tries, the example) and on a later day
/// after an unclear try (the longest text, every button).
Widget _repeat({required bool due}) {
  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  return NextDayRepeatScreen(
    lesson: lesson,
    score: V1PracticeCatalog.scoreOf(lesson)!,
    state: RepeatState(
      item: NextDayRepeat(
        lessonId: lesson.id,
        bar: 0,
        bpm: 50,
        day: due ? '2026-12-22' : '2026-12-23',
        tries: const [RepeatResult.notYet, RepeatResult.onMyOwn],
        answer: due ? RepeatResult.unclear : null,
      ),
    ),
    onChanged: (_) {},
    progress: V1PracticeProgressStore(
      directoryProvider: () async => Directory.systemTemp,
    ),
    openSetup: (_) async {},
    referencePort: (_) => null,
    now: () => DateTime(2026, 12, 23, 9),
  );
}

class _Ctx {
  _Ctx(this.repo, this.cue);
  final ContentRepository repo;
  final CueTextResolver cue;

  Discipline get guitar => repo.disciplines.firstWhere((d) => d.id == 'guitar');
  InstrumentHue get hue => InstrumentHues.of('guitar');
  Lesson lesson(LessonKind kind) =>
      guitar.courses.expand((c) => c.lessons).firstWhere((l) => l.kind == kind);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Ctx ctx;
  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    ctx = _Ctx(await ContentRepository.load(), await CueTextResolver.load());
    await loadHostKeyJudge();
  });
  tearDownAll(RustLib.dispose);

  setUp(() {
    pinViewport360x640();
    addTearDown(resetViewport);
  });

  final Map<String, _Build> screens = <String, _Build>{
    'kutuphane': (c) => LibraryScreen(repo: c.repo, cueText: c.cue),
    'ayarlar': (c) => const SettingsScreen(),
    'calgi-sayfasi': (c) => InstrumentScreenRoute(discipline: c.guitar),
    'kurs': (c) =>
        CourseScreenRoute(discipline: c.guitar, course: c.guitar.courses.first),
    'ders-puanli': (c) => LessonScoredScreenRoute(
      discipline: c.guitar,
      lesson: c.lesson(LessonKind.scored),
      hue: c.hue,
    ),
    'ders-demo': (c) => LessonDemoScreenRoute(
      discipline: c.guitar,
      lesson: c.lesson(LessonKind.demoOnly),
      hue: c.hue,
    ),
    'ders-kilitli': (c) => LessonLockedScreenRoute(
      discipline: c.guitar,
      lesson: c.lesson(LessonKind.locked),
      hue: c.hue,
    ),
    'degerlendirme': (c) => ReviewScreenRoute(
      disciplineId: c.guitar.id,
      disciplineName: c.guitar.displayName,
      lessonId: c.lesson(LessonKind.scored).id,
      lessonName: c.lesson(LessonKind.scored).displayName,
      instrumentGap: c.guitar.instrumentSpecificGap,
      onDone: () {},
      summary: const SessionSummary(
        elapsedSeconds: 30,
        sampleCount: 100,
        outCount: 10,
      ),
    ),
    'ana-kok-sahne': (c) => OstinatoHome(
      repo: c.repo,
      cueText: c.cue,
      store: InMemoryOnboardingStore(),
      alreadyOnboarded: true,
    ),
    'ana-kok-karsilama': (c) => OstinatoHome(
      repo: c.repo,
      cueText: c.cue,
      store: InMemoryOnboardingStore(),
      alreadyOnboarded: false,
    ),
    'yeni-ana-sayfa': (c) =>
        StageIntroScreen(onDone: () {}, onOpenLibrary: () {}),
    'tek-olcu-yardimla': (c) => _repeat(due: false),
    'tek-olcu-belirsiz': (c) => _repeat(due: true),
    'karsilama': (c) => OnboardingScreen(
      repo: c.repo,
      store: InMemoryOnboardingStore(),
      onFinished: () {},
    ),
    // O2-155: the first-time text with the doctor list, a task that is ready,
    // and a closed day.
    'ses-ilk': (c) => VoiceScreenRig(
      kVoiceFirstHum,
      state: const VoiceState(adult: true),
    ).screen,
    'ses-gorev': (c) => VoiceScreenRig('voc-s2-m08-01').screen,
    'ses-kapali': (c) => VoiceScreenRig(
      'voc-s1-m02-03',
      state: voiceReady.closedUntil(voiceNoon.add(kVoiceTightRest)),
    ).screen,
    'canli': (c) => CameraHoldScreen(
      title: 'A comfortable sitting position',
      holdSeconds: 60,
      lessonId: kSittingLessonId,
      source: () => FakePoseSource(<double?>[3.0]),
      contract: Future.value(c.repo.contractOrNull('guitar')!),
    ),
  };

  for (final s in screens.entries) {
    for (final lang in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        final id = '${s.key} [$lang]/${scale}x$width';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final stage = s.key == 'ana-kok-sahne';
          if (stage) useTemporaryAppFolder();
          await pumpOverflowScreen(
            t,
            screen: s.value(ctx),
            repo: ctx.repo,
            cue: ctx.cue,
            language: lang,
            scale: scale,
            width: width,
          );
          if (stage) {
            await settleStageRoot(t);
            expect(find.byKey(const Key('practice-start')), findsOneWidget);
          }
          if (s.key.startsWith('ses-')) {
            // The page is a lazy list: what is below the fold is built only
            // when it is scrolled to, so every part is looked at in turn.
            expect(find.byType(VoiceTaskScreen), findsOneWidget);
            final position = t
                .state<ScrollableState>(find.byType(Scrollable).first)
                .position;
            var line = false;
            while (true) {
              line |= find.byType(VoiceLine).evaluate().isNotEmpty;
              expect(clippedParagraphs(t), isEmpty, reason: id);
              if (position.extentAfter == 0) break;
              position.jumpTo(
                math.min(position.pixels + 300, position.maxScrollExtent),
              );
              await t.pump();
            }
            expect(line, s.key == 'ses-gorev', reason: '$id: pitch line');
          }
          // Canlı ekranın sahte kaynağı zamanlayıcı bırakmasın.
          if (s.key == 'canli') await t.pump(const Duration(milliseconds: 100));
          final clipped = clippedParagraphs(t)..addAll(await faultsToTheEnd(t));
          final error = t.takeException();
          if (s.key == 'canli') await t.pumpWidget(const SizedBox());
          if (stage) await dropStage(t);
          expect(error, isNull, reason: '$id: taşma/istisna: $error');
          expect(clipped, isEmpty, reason: '$id: kırpılan metin: $clipped');
        }, skip: _findings.containsKey(id));
      }
    }
  }

  // OST-007: the Settings matrix entry does not draw CrashReportSettingCard
  // while ostinatoCrashReportSenderConfigured is false, so the card is drawn
  // here itself, in both states, at every matrix scale and language.
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      // O2-131: the usage events are the same card with longer texts.
      for (final (on, usage) in [
        (false, false),
        (true, false),
        (false, true),
      ]) {
        final id =
            '${usage ? 'usage-events' : 'crash-report'}-card [$lang]/${scale}x$width/'
            '${on ? 'on' : 'off'}';
        testWidgets(id, (t) async {
          final choice = _CardChoice(on);
          await pumpOverflowScreen(
            t,
            screen: Scaffold(
              body: SingleChildScrollView(
                child: CrashReportSettingCard(
                  choice: choice,
                  isRestricted: () async => false,
                  title: usage
                      ? UsageEventCopy.settingTitle
                      : CrashReportCopy.settingTitle,
                  body: usage
                      ? UsageEventCopy.settingBody
                      : CrashReportCopy.settingBody,
                  who: usage
                      ? UsageEventCopy.settingWho
                      : CrashReportCopy.settingWho,
                ),
              ),
            ),
            repo: ctx.repo,
            cue: ctx.cue,
            language: lang,
            scale: scale,
            width: width,
          );
          await t.pumpAndSettle();
          final sw = find.byType(Switch);
          expect(sw, findsOneWidget, reason: '$id: anahtar yok');
          await t.ensureVisible(sw);
          await t.pumpAndSettle();
          expect(t.widget<Switch>(sw).value, on, reason: id);
          await t.tap(sw);
          await t.pumpAndSettle();
          expect(
            choice.stored,
            !on,
            reason: '$id: anahtar dokunuşa yanıt vermedi',
          );
          final error = t.takeException();
          final clipped = clippedParagraphs(t);
          expect(error, isNull, reason: '$id: taşma/istisna: $error');
          expect(clipped, isEmpty, reason: '$id: kırpılan metin: $clipped');
        });
      }
    }
  }

  // O2-162: the music keyboard page is not in the Settings list while its flag
  // is off, so it is drawn here with one keyboard: every Bluetooth answer, and
  // the measurement while it runs and without a microphone.
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      for (final access in MidiBluetoothAccess.values) {
        final id = 'midi-keyboard [$lang]/${scale}x$width/${access.name}';
        testWidgets(id, (t) async {
          final rig = MidiScreenRig()
            ..bluetooth!.access = access
            ..bluetooth!.paired = 1;
          await pumpOverflowScreen(
            t,
            screen: rig.screen,
            repo: ctx.repo,
            cue: ctx.cue,
            language: lang,
            scale: scale,
            width: width,
          );
          expect(find.byType(MidiKeyboardScreen), findsOneWidget);
          rig.port.appear('a');
          await t.pump();
          final connect = find.byKey(const Key('midi-bluetooth-connect'));
          await t.ensureVisible(connect);
          await t.pump();
          await t.tap(connect);
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          if (access == MidiBluetoothAccess.ready) {
            rig.bluetooth!.list!.complete(false);
            await t.pump();
            await t.pump();
          }
          expect(find.byKey(const Key('midi-timing')), findsOneWidget);
          final error = t.takeException();
          final clipped = clippedParagraphs(t);
          await t.pumpWidget(const SizedBox());
          await t.pump();
          rig.keyboard.dispose();
          expect(error, isNull, reason: '$id: $error');
          expect(clipped, isEmpty, reason: '$id: $clipped');
        });
      }
      for (final microphone in [true, false]) {
        final id = 'midi-keyboard [$lang]/${scale}x$width/measure $microphone';
        testWidgets(id, (t) async {
          MicPermissionGate.knownGranted = true;
          addTearDown(MicPermissionGate.resetForTest);
          final rig = MidiScreenRig(bluetooth: false);
          if (!microphone) rig.microphone = PermissionStatus.permanentlyDenied;
          await pumpOverflowScreen(
            t,
            screen: rig.screen,
            repo: ctx.repo,
            cue: ctx.cue,
            language: lang,
            scale: scale,
            width: width,
          );
          expect(find.byType(MidiKeyboardScreen), findsOneWidget);
          rig.port.appear('a');
          await t.pump();
          final measure = find.byKey(const Key('midi-measure'));
          await t.ensureVisible(measure);
          await t.pump();
          await t.tap(measure);
          for (var i = 0; i < 10; i++) {
            await t.pump(const Duration(milliseconds: 1));
          }
          expect(
            find.byKey(
              Key(microphone ? 'midi-keys-heard' : 'midi-microphone-settings'),
            ),
            findsOneWidget,
          );
          final error = t.takeException();
          final clipped = clippedParagraphs(t);
          await t.pumpWidget(const SizedBox());
          await t.pump();
          rig.keyboard.dispose();
          expect(error, isNull, reason: '$id: $error');
          expect(clipped, isEmpty, reason: '$id: $clipped');
        });
      }
    }
  }

  // O2-164: the piano page belongs to a closed course, so it is drawn here: the
  // choice of the input, a run, its result and a lost keyboard, to the end of
  // the page.
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      for (final (state, inTest) in const [
        ('choice', false),
        ('run', false),
        ('result', false),
        ('lost', false),
        // O2-166: the same page as one part of a level test.
        ('choice', true),
        ('result', true),
        // A made lead sheet to read, with its staff and its hint.
        ('sheet', false),
      ]) {
        final id =
            'piano-line [$lang]/${scale}x$width/$state${inTest ? '-test' : ''}';
        testWidgets(id, (t) async {
          final first = pianoLesson('pno-s1-test');
          final made = state == 'sheet' ? pianoSheet(1) : null;
          final rig = PianoRig(
            // Named keys: the part of a test that has no tempo, so it can be
            // ended here, with its rule in words under the verdict.
            inTest
                ? first.forKeys(
                    first.practice.sections.first,
                    hands: const V1Hands(right: 'E4 Bb3 C4 F#4 G4 D4 Ab3 C5'),
                    sequence: 'E4 Bb3 C4 F#4 G4 D4 Ab3 C5',
                  )
                : made?.lesson ?? pianoLesson('pno-s1-m02-02'),
            test: inTest
                ? PianoTestTry(hearFirst: true, onResult: (_) {})
                : null,
            task: made,
            reading: made == null
                ? null
                : PianoReading(
                    number: 1,
                    of: 3,
                    onNext:
                        ({required played, required input, required bpm}) {},
                  ),
          );
          expect(rig.screen, isA<PianoTaskScreen>());
          await pumpOverflowScreen(
            t,
            screen: rig.screen,
            repo: ctx.repo,
            cue: ctx.cue,
            language: lang,
            scale: scale,
            width: width,
          );
          if (state != 'choice' && state != 'sheet') {
            rig.phone.port.plug();
            await t.pump();
            final start = find.byKey(const Key('piano-start'));
            await t.scrollUntilVisible(start, 200, maxScrolls: 100);
            // Its middle too: a tall button counts as visible by its edge.
            await t.ensureVisible(start);
            await t.pump();
            await t.tap(start);
            for (var i = 0; i < 10; i++) {
              await t.pump(const Duration(milliseconds: 1));
            }
            rig.phone.port.press(64, 1000);
            if (state == 'lost') rig.phone.port.pullCable(2000);
            if (state == 'result') {
              final done = find.byKey(const Key('piano-done'));
              // Upwards the list only guesses its lengths: from the top down.
              t
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position
                  .jumpTo(0);
              await t.pump();
              await t.scrollUntilVisible(done, 100, maxScrolls: 100);
              await t.ensureVisible(done);
              await t.pump();
              await t.tap(done);
            }
            await t.pump();
          }
          // From the top to the last bar.
          final list = t
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          list.jumpTo(0);
          await t.pump();
          // The list builds only what is near the screen; with large letters the
          // result is further down.
          final shown = find.byKey(
            Key(switch (state) {
              'choice' => 'piano-input-microphone',
              'run' => 'piano-status',
              'sheet' => 'piano-chord-hint',
              'result' => inTest ? 'piano-back-to-test' : 'piano-result',
              _ => 'piano-failure',
            }),
            skipOffstage: false,
          );
          var seen = false, staff = false;
          final clipped = <String>{};
          while (true) {
            seen |= shown.evaluate().length == 1;
            staff |= find.byType(PianoStaff).evaluate().isNotEmpty;
            clipped.addAll(clippedParagraphs(t));
            if (list.pixels >= list.maxScrollExtent) break;
            list.jumpTo(math.min(list.pixels + 400, list.maxScrollExtent));
            await t.pump();
          }
          final error = t.takeException();
          await t.pumpWidget(const SizedBox());
          await t.pump();
          rig.phone.keyboard.dispose();
          expect(seen, isTrue, reason: id);
          expect(staff, made != null, reason: '$id: the staff');
          expect(error, isNull, reason: '$id: $error');
          expect(clipped, isEmpty, reason: '$id: $clipped');
        });
      }
    }
  }

  // O2-164: the tuning check, to the end of the page: before, while it
  // listens (its longest sentence), with a value, and with the longest refusal.
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      for (final (state, shownKey) in const [
        ('none', 'how'),
        ('other-key', 'step'),
        ('kept', 'value'),
        ('too-far', 'result'),
      ]) {
        final id = 'piano-tuning [$lang]/${scale}x$width/$state';
        testWidgets(id, (t) async {
          final check = TuningCheckRig();
          await pumpOverflowScreen(
            t,
            screen: PianoTuningScreen(
              lesson: pianoLesson('pno-s1-m01-06'),
              controller: check.controller,
              port: (_) => null,
            ),
            repo: ctx.repo,
            cue: ctx.cue,
            language: lang,
            scale: scale,
            width: width,
          );
          await t.pump();
          if (state != 'none') {
            await check.controller.start();
            await check.room(t);
            await check.looks(switch (state) {
              'kept' => threeKeys(-12, -10, -15),
              'too-far' => threeKeys(45, 46, 44),
              _ => [keyHeard(71, 0)],
            }, t);
            await t.pump();
          }
          final list = t
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position;
          final shown = find.byKey(
            Key('piano-tuning-$shownKey'),
            skipOffstage: false,
          );
          var seen = false;
          final clipped = <String>{};
          while (true) {
            seen |= shown.evaluate().length == 1;
            clipped.addAll(clippedParagraphs(t));
            if (list.pixels >= list.maxScrollExtent) break;
            list.jumpTo(math.min(list.pixels + 400, list.maxScrollExtent));
            await t.pump();
          }
          final error = t.takeException();
          await t.pumpWidget(const SizedBox());
          await t.pump();
          await t.runAsync(check.close);
          expect(seen, isTrue, reason: id);
          expect(error, isNull, reason: '$id: $error');
          expect(clipped, isEmpty, reason: '$id: $clipped');
        });
      }
    }
  }

  // O2-089: the sync card with everything it can say at once, and the longest
  // question it asks before a deletion.
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      final id = 'progress-sync-card [$lang]/${scale}x$width';
      testWidgets(id, (t) async {
        final sync = ShownProgressSync(fullProgressSyncStatus);
        await pumpOverflowScreen(
          t,
          screen: Scaffold(
            body: SingleChildScrollView(
              child: ProgressSyncCard(
                sync: sync,
                accountPage: (_) => const SizedBox(),
              ),
            ),
          ),
          repo: ctx.repo,
          cue: ctx.cue,
          language: lang,
          scale: scale,
          width: width,
        );
        await t.pumpAndSettle();
        expect(clippedParagraphs(t), isEmpty, reason: id);
        for (final phase in ProgressSyncPhase.values) {
          sync.status = ProgressSyncStatus(phase: phase, on: true);
          await t.pumpAndSettle();
          expect(clippedParagraphs(t), isEmpty, reason: '$id $phase');
        }
        sync.status = fullProgressSyncStatus;
        await t.pumpAndSettle();
        final everywhere = find.byKey(
          const Key('progress-sync-reset-everywhere'),
        );
        await t.ensureVisible(everywhere);
        await t.pumpAndSettle();
        await t.tap(everywhere);
        await t.pumpAndSettle();
        final confirm = find.byKey(const Key('progress-sync-confirm'));
        await t.ensureVisible(confirm);
        await t.tap(confirm);
        await t.pumpAndSettle();
        expect(sync.calls.last, 'reset inAccount true', reason: id);
        expect(t.takeException(), isNull, reason: id);
        expect(clippedParagraphs(t), isEmpty, reason: id);
      });

      final resetId = 'progress-reset-dialog [$lang]/${scale}x$width';
      testWidgets(resetId, (t) async {
        final userId = ValueNotifier<String?>('a');
        addTearDown(userId.dispose);
        String? reset;
        await pumpOverflowScreen(
          t,
          screen: AccountScope(
            connection: AccountConnection(
              userId: userId,
              pageBuilder: (_) => const SizedBox(),
              progressSync: ShownProgressSync(fullProgressSyncStatus),
            ),
            currentUserId: 'a',
            child: Scaffold(
              body: ProgressResetSettingCard(
                resetProgress: (id) async => reset = id,
              ),
            ),
          ),
          repo: ctx.repo,
          cue: ctx.cue,
          language: lang,
          scale: scale,
          width: width,
        );
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('settings-progress-reset')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: resetId);
        expect(clippedParagraphs(t), isEmpty, reason: resetId);
        // The whole warning can be read, down to its last line.
        final body = find.byKey(const Key('progress-reset-body'));
        expect(
          find.ancestor(of: body, matching: find.byType(Scrollable)),
          findsWidgets,
          reason: resetId,
        );
        final confirm = find.byKey(const Key('progress-reset-confirm'));
        await t.ensureVisible(confirm);
        await t.tap(confirm);
        await t.pumpAndSettle();
        expect(reset, 'a', reason: resetId);
      });
    }
  }

  // O2-087: the progress copy card with its longest message on screen
  // (copy failed + a newer app's file + damaged course file and test parts).
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      final id = 'progress-export-card [$lang]/${scale}x$width';
      testWidgets(id, (t) async {
        final dir = Directory.systemTemp.createTempSync('o2087a');
        addTearDown(() => dir.deleteSync(recursive: true));
        final stores = ProgressExportStores(
          null,
          directoryProvider: () async => dir,
        );
        Future<void> damageProgress() async => t.runAsync(() async {
          for (final name in ['v1_practice_progress', 'v1_test_flow']) {
            File('${dir.path}/$name.v1.json').writeAsStringSync('{');
          }
          await stores.read();
        });
        await pumpOverflowScreen(
          t,
          screen: Scaffold(
            body: SingleChildScrollView(
              child: ProgressExportCard(
                collect: (_) async => throw const NewerSchemaFile(),
                storesFor: (_) => stores,
              ),
            ),
          ),
          repo: ctx.repo,
          cue: ctx.cue,
          language: lang,
          scale: scale,
          width: width,
        );
        final button = find.byKey(const Key('settings-progress-copy'));
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await damageProgress();
        await t.tap(button);
        await t.pumpAndSettle();
        final lines = find.descendant(
          of: find.byType(SnackBar),
          matching: find.byType(Text),
        );
        // Newer-file lines (2) and the two damaged-file lines (2); no
        // "could not be copied, try again" line before "update the app".
        expect(lines, findsNWidgets(4), reason: id);
        expect(t.takeException(), isNull, reason: id);
        expect(clippedParagraphs(t), isEmpty, reason: id);
      });
    }
  }

  // O2-060: the question at a sign-out, the refusal of a password change and
  // the receipt with every line it can have. Each answer can be reached.
  for (final lang in overflowLanguages) {
    for (final (scale, width) in overflowCases) {
      final id = 'account-removal [$lang]/${scale}x$width';
      testWidgets(id, (t) async {
        final receipts = RemovalReceipts();
        addTearDown(receipts.dispose);
        late BuildContext page;
        await pumpOverflowScreen(
          t,
          screen: RemovalReceiptHost(
            receipts: receipts,
            child: Builder(
              builder: (context) {
                page = context;
                return const Scaffold();
              },
            ),
          ),
          repo: ctx.repo,
          cue: ctx.cue,
          language: lang,
          scale: scale,
          width: width,
        );
        Future<void> tap(String key) async {
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$id $key');
          expect(clippedParagraphs(t), isEmpty, reason: '$id $key');
          final button = find.byKey(Key(key));
          await t.ensureVisible(button);
          await t.pumpAndSettle();
          await t.tap(button);
          await t.pumpAndSettle();
        }

        for (final MapEntry(key: answer, value: choice) in {
          'sign-out-keep': SignOutChoice.keepData,
          'sign-out-remove': SignOutChoice.removeData,
          'sign-out-cancel': null,
        }.entries) {
          final asked = askSignOutChoice(page, syncOffered: true);
          await tap(answer);
          expect(await asked, choice, reason: id);
        }
        var signedOut = false;
        final told = showRecentSignInNeeded(
          page,
          signOut: () async => signedOut = true,
        );
        await tap('recent-sign-in-sign-out');
        await told;
        expect(signedOut, isTrue, reason: id);

        receipts.add(
          RemovalKind.accountDeleted,
          finished: false,
          accountUserId: 'a',
        );
        await tap('removal-receipt-copy');
        await tap('removal-receipt-close');
        expect(receipts.value, isNull, reason: id);
      });
    }
  }
}

final class _CardChoice implements CrashReportChoice {
  _CardChoice(this.stored);
  bool stored;
  @override
  Future<bool> granted() async => stored;
  @override
  Future<bool> mayGrant() async => true;
  @override
  Future<void> write(bool value) async => stored = value;
}
