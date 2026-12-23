// O2-080: the last layout values outside the design system moved onto the
// scales of `ostinato_tokens.dart`. The screens with a changed size of their
// own are drawn here with the real fonts, theme and content on a small phone
// and on a tablet, at normal and at double text size: nothing overflows and no
// text is cut. The setup check is not among them:
// `a11y_overflow_scale_setup_check_test.dart` draws it on one phone size, at
// double and triple text size. Screens that only carry the shared button
// (first minutes, stage welcome) are not here either. The number itself is
// held at 0 by `tools/validate_layout_tokens.py`.
//
// UX_RENDER=<folder> also writes one PNG per case (for a before/after look):
//   UX_RENDER=/tmp/x flutter test test/o2_080_design_values_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/lesson_demo_screen.dart';
import 'package:ostinato/app/screens/lesson_locked_screen.dart';
import 'package:ostinato/app/screens/lesson_scored_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/practice/camera/camera_hold_screen.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:ostinato_posture/ostinato_posture.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

const Map<String, Size> _devices = <String, Size>{
  'small': Size(320, 568),
  'large': Size(1024, 1366),
};

final String? _out = Platform.environment['UX_RENDER'];

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);

PracticeRunSummary _summary(PracticeScore score) => PracticeRunSummary.of(
  score: score,
  outcomes: <NoteOutcome>[
    for (var i = 0; i < 8; i++)
      NoteOutcome(
        eventIndex: i,
        bar: score.events[i].bar,
        pass: 0,
        mark: i == 5 ? PracticeMark.differentNote : PracticeMark.correct,
        reason: null,
        expectedMidi: score.events[i].midi,
        observedMidi: i == 5 ? 45 : null,
      ),
  ],
  bpm: 60,
  openBpm: 50,
  targetBpm: 60,
  completed: true,
  loopUsed: false,
  waitUsed: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cue;
  late Discipline guitar;
  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
    guitar = repo.disciplines.firstWhere((d) => d.id == 'guitar');
  });

  final InstrumentHue hue = InstrumentHues.of('guitar');
  Lesson lesson(LessonKind kind) =>
      guitar.courses.expand((c) => c.lessons).firstWhere((l) => l.kind == kind);

  final Map<String, Widget Function()> screens = <String, Widget Function()>{
    'library': () => LibraryScreen(repo: repo, cueText: cue),
    'instrument': () => InstrumentScreenRoute(discipline: guitar),
    'course': () =>
        CourseScreenRoute(discipline: guitar, course: guitar.courses.first),
    'scored': () => LessonScoredScreenRoute(
      discipline: guitar,
      lesson: lesson(LessonKind.scored),
      hue: hue,
    ),
    'demo': () => LessonDemoScreenRoute(
      discipline: guitar,
      lesson: lesson(LessonKind.demoOnly),
      hue: hue,
    ),
    'locked': () => LessonLockedScreenRoute(
      discipline: guitar,
      lesson: lesson(LessonKind.locked),
      hue: hue,
    ),
    'review': () => ReviewScreenRoute(
      disciplineId: guitar.id,
      disciplineName: guitar.displayName,
      lessonId: lesson(LessonKind.scored).id,
      lessonName: lesson(LessonKind.scored).displayName,
      instrumentGap: guitar.instrumentSpecificGap,
      onDone: () {},
      summary: const SessionSummary(
        elapsedSeconds: 30,
        sampleCount: 100,
        outCount: 10,
      ),
    ),
    'onboarding': () => OnboardingScreen(
      repo: repo,
      store: InMemoryOnboardingStore(),
      onFinished: () {},
    ),
    'live': () => CameraHoldScreen(
      title: 'A comfortable sitting position',
      holdSeconds: 60,
      lessonId: kSittingLessonId,
      source: () => FakePoseSource(<double?>[3.0]),
      contract: Future.value(repo.contractOrNull('guitar')!),
    ),
    'drill-hand': () => DrillScreen(
      drill: _lesson('gtr-s1-m01-03').practice.drill!,
      title: 'Drill',
      seed: 11,
    ),
    'note': () => const GuitarNoteObservationScreen(),
    'tuner': () {
      final source = FakeAudioSource();
      final controller = TunerController(source: source);
      addTearDown(() async {
        controller.dispose();
        await source.dispose();
      });
      return TunerScreen(controller: controller);
    },
    'result': () {
      final score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');
      return PracticeResultScreen(
        lesson: _lesson('gtr-s1-m02-02'),
        score: score,
        summary: _summary(score),
      );
    },
  };

  for (final s in screens.entries) {
    for (final d in _devices.entries) {
      for (final lang in <String>['en', 'de', 'ar']) {
        for (final scale in <double>[1, 2]) {
          final id = '${s.key}-${d.key}-$lang-${scale.toInt()}x';
          testWidgets(id, (t) async {
            t.view.physicalSize = d.value;
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            final shot = GlobalKey();
            await pumpOverflowScreen(
              t,
              screen: RepaintBoundary(key: shot, child: s.value()),
              repo: repo,
              cue: cue,
              language: lang,
              scale: scale,
            );
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await t.pump(const Duration(milliseconds: 100));
            final error = t.takeException();
            final clipped = clippedParagraphs(t);
            if (_out case final folder?) {
              await t.runAsync(() async {
                final image =
                    await (shot.currentContext!.findRenderObject()!
                            as RenderRepaintBoundary)
                        .toImage();
                final png = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                File('$folder/$id.png')
                  ..createSync(recursive: true)
                  ..writeAsBytesSync(png!.buffer.asUint8List());
              });
            }
            await t.pumpWidget(const SizedBox());
            await t.pump(const Duration(seconds: 1));
            expect(error, isNull, reason: id);
            expect(clipped, isEmpty, reason: id);
          });
        }
      }
    }
  }
}
