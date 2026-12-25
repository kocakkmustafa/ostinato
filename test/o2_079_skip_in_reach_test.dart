// O2-079: "Play from memory" with "Listen to my own recording" on. The pinned
// privacy line is at its longest there; the card "I couldn't hear this note"
// and its Skip must still be in sight on a small phone at normal text size.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_strip_area.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

const _skip = Key('practice-wait-skip');

void main() {
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  for (final size in const [Size(360, 640), Size(375, 667), Size(390, 844)]) {
    for (final locale in const ['en', 'tr', 'de']) {
      testWidgets('Skip is in sight, $locale at $size', (t) async {
        final rig = Rig05f();
        final recorder = OwnRecorder();
        final store = MemoryGhostStore()
          ..state = const GhostState(
            repeats: RepeatState(
              item: NextDayRepeat(
                lessonId: 'gtr-s1-m02-02',
                bar: 0,
                bpm: 50,
                day: '2026-12-22',
                tries: [RepeatResult.notYet],
              ),
            ),
          );
        await boot05f(
          t,
          practiceHost(
            locale: locale,
            StageHomeScreen(
              catalog: catalog05f(),
              progressFactory: (_) => Mem05f(),
              checksFactory: (_) => Checks05f(),
              controllerFactory: (score, tempo, criteria) =>
                  rig.controller = PracticeSessionController(
                    score: score,
                    tempo: tempo,
                    audio: rig.audio,
                    criteria: criteria,
                    ownRecorder: recorder,
                    localClockUs: () => rig.local,
                    analyzer: (r) async => judgeNote(r),
                  ),
              ghostStore: store,
              weeklyGoalLoader: () async => null,
              now: () => DateTime(2026, 12, 23, 9),
            ),
          ),
          size: size,
        );
        Future<void> tap(String key) async {
          await t.ensureVisible(find.byKey(Key(key)));
          await t.pump();
          await t.tap(find.byKey(Key(key)));
          for (var i = 0; i < 8; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        await tap('stage-repeat-due');
        await tap('repeat-play-memory');
        final c = rig.controller!;
        recorder.enabled = true;
        Future<void> held(int? event, WaitStage stage, {int steps = 8}) async {
          c
            ..phase = PracticePhase.running
            ..heldEvent = event
            ..waitStage = stage;
          // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          c.notifyListeners();
          await t.pump();
          for (var i = 0; i < steps; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        await held(0, WaitStage.listening);
        final page = Scrollable.of(
          t.element(find.byType(PracticeStripArea)),
        ).position;
        final before = page.pixels;
        await held(0, WaitStage.hint);
        await held(0, WaitStage.actions);

        final skip = find.byKey(_skip);
        expect(skip, findsOneWidget);
        final window = t.getRect(
          find.ancestor(of: skip, matching: find.byType(Scrollable)).first,
        );
        final button = t.getRect(skip);
        final note = t.getRect(find.byKey(const Key('practice-safety-line')));
        final place = 'Skip $button, window $window, note $note';
        expect(button.bottom, lessThanOrEqualTo(window.bottom), reason: place);
        expect(button.top, greaterThanOrEqualTo(window.top), reason: place);
        expect(skip.hitTestable(), findsOneWidget, reason: place);

        // The next note: the page is where it was.
        await held(1, WaitStage.listening);
        expect(page.pixels, before);

        // Unless the learner has scrolled meanwhile (told apart where the page
        // had to move by more than a few points).
        if (size.height > 800) return dispose05f(t, rig);
        await held(1, WaitStage.actions);
        page.jumpTo(page.pixels == 0 ? 1 : page.pixels / 2);
        final own = page.pixels;
        await held(null, WaitStage.listening);
        expect(
          page.pixels,
          own.clamp(page.minScrollExtent, page.maxScrollExtent),
        );
        expect(find.byKey(const Key('practice-wait-hint')), findsNothing);

        // Scrolled between the hint and Skip: back to the learner's place.
        page.jumpTo(0);
        await held(2, WaitStage.hint);
        page.jumpTo(1);
        await held(2, WaitStage.actions);
        await held(null, WaitStage.listening);
        expect(page.pixels, 1);

        // At once, there and back: nothing moves on the practice page, and a
        // card that closes in the next frame leaves the page where it was.
        page.jumpTo(0);
        await held(3, WaitStage.actions, steps: 0);
        final there = page.pixels;
        expect(there, greaterThan(0));
        expect(page.isScrollingNotifier.value, isFalse);
        await t.pump();
        expect(skip.hitTestable(), findsOneWidget);
        expect(page.pixels, there);
        await held(null, WaitStage.listening, steps: 0);
        expect(page.pixels, 0);
        await dispose05f(t, rig);
      });
    }
  }
}
