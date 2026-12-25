import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/debug/debug_fake_mic_channel.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/rust_first_judge.dart';

import '../tool/judge_compare/lesson_run.dart';
import '../tool/navigator.dart';
import 'integration_host/support/host_platform.dart';

/// O2-168: the lesson of the measuring round plays itself in the real page.
void main() {
  test('without a define the entry file is the normal start', () {
    expect(
      File('tool/judge_compare/lesson.dart').readAsStringSync(),
      contains(
        'if (!kJudgeCompare && !kRustJudgeTrial) return production.main();',
      ),
    );
    expect(rustFirstFallbacks, 0);
  });

  group('in the real app', () {
    useFreshInstall();

    Future<List<Map<String, dynamic>>> play(
      WidgetTester t, {
      required int heard,
      Duration limit = const Duration(minutes: 5),
    }) async {
      final lines = <String>[];
      Future<void> wait(Duration d) async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
        await t.pump(d);
      }

      await t.runAsync(() => const FileOnboardingStore().markComplete());
      await t.runAsync(bootOnHost);
      late final PracticeSessionController c;
      await JudgeLesson(
        heard: heard,
        limit: limit,
        wait: wait,
        log: lines.add,
        controllerFactory: (score, tempo, criteria) =>
            c = PracticeSessionController(
              score: score,
              tempo: tempo,
              criteria: criteria,
              audio: debugFakeMicInput(
                mode: FakeMicMode.mixed,
                performance: () => FakeMicPerformance(
                  score: score,
                  countInBeats: score.beatsPerBar,
                  loop: c.loopRange,
                ),
              ),
            ),
      ).run(await appNavigator(wait: wait), fallbacks: () => 0);
      return [
        for (final l in lines)
          jsonDecode(l.substring(lessonTag.length + 1)) as Map<String, dynamic>,
      ];
    }

    testWidgets('it hears the notes and ends with a result', (t) async {
      final said = await play(t, heard: 12);
      expect([for (final r in said) r['k']], ['notes', 'result', 'end']);
      expect(
        (said[0]['correct'] as int) + (said[0]['differentNote'] as int),
        greaterThanOrEqualTo(12),
      );
      expect(said[1]['phase'], 'finished');
      expect(said[1]['heard'], greaterThan(0));
      expect(said[1]['fallbacks'], 0);
      expect(t.takeException(), isNull);
    });

    testWidgets('too few notes is no result', (t) async {
      await expectLater(
        play(t, heard: 100000, limit: const Duration(seconds: 20)),
        throwsA(isA<StateError>()),
      );
    });
  });
}
