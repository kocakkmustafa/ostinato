import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/practice_audio_input.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../support/journey.dart';

void firstStartJourneys() {
  journey('first start: welcome, first minutes, stage', (j) async {
    await j.start();
    await j.until(find.byType(OnboardingScreen), 'the welcome page');
    await j.picture('first-start-1-welcome');
    await j.tap(find.byKey(const Key('onboarding-primary')), 'welcome button');
    final skip = find.byKey(const Key('fm-skip'));
    await j.until(skip, 'the first minutes follow once');
    await j.picture('first-start-2-first-minutes');
    await j.tap(skip, 'the first minutes can be skipped');
    await j.until(find.byType(StageHomeScreen), 'the stage opens');
    await j.settle(20);
    await j.picture('first-start-3-stage');
  });

  journey('one lesson: a practice run on the stage', (j) async {
    await j.start(welcomed: true);
    final start = find.byKey(const Key('practice-start'));
    await j.until(start, 'the stage offers a lesson to play');
    await j.picture('lesson-1-ready');
    // Playing needs the made-up microphone of a debug build with
    // --dart-define=OSTINATO_FAKE_MIC: the emulator and simulator runs have
    // it, the run without it ends here.
    if (!kFakeMicEnabled) return;
    await j.tap(start, 'play');
    // The made-up microphone plays the lesson: marks must appear.
    await j.until(find.text('✓4'), 'four notes are marked');
    await j.picture('lesson-2-playing');
    await j.tap(find.byKey(const Key('practice-stop')), 'stop');
    await j.settle(40);
    await j.until(find.byKey(const Key('result-count-correct')), 'the result');
    await j.picture('lesson-3-result');
  });
}
