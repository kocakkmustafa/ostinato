// The runs of `app.dart` beside it: one line played over and over by nobody.
// Only whether the practice goes on is looked at, never what was heard.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/practice_audio_input.dart';

import '../navigator.dart';

const runsTag = 'OSTINATO_RUNS';
const runsLessonId = 'gtr-s1-m02-02';

class PracticeRuns {
  const PracticeRuns({
    required this.wait,
    required this.log,
    this.count = 3,
    this.length = const Duration(seconds: 60),
    this.controllerFactory,
    this.madeUpMicrophone = kFakeMicEnabled,
    this.away,
  });

  /// Lets real time pass (a test pumps instead).
  final Future<void> Function(Duration) wait;
  final void Function(String line) log;
  final int count;
  final Duration length;

  /// Null on a device: the page builds its own microphone, the real one or,
  /// in a package built with OSTINATO_FAKE_MIC=1, the made-up one.
  final PracticeSessionController Function(
    PracticeScore score,
    PracticeTempo tempo,
    PassCriteria criteria,
  )?
  controllerFactory;

  /// Written down first: what these runs may be taken for depends on it.
  final bool madeUpMicrophone;

  /// Null on a device, where the desk script takes the app away and back.
  final Future<void> Function()? away;

  static const _tick = Duration(milliseconds: 100);
  static const _soon = Duration(seconds: 60);

  void _say(Map<String, Object?> r) => log('$runsTag ${jsonEncode(r)}');

  /// [seen]: where it stood instead, for the log.
  Future<void> _until(
    bool Function() ready,
    String what,
    Duration most, {
    String Function()? seen,
  }) async {
    for (var gone = Duration.zero; !ready(); gone += _tick) {
      if (gone > most) {
        throw StateError(
          'not reached: $what${seen == null ? '' : '; ${seen()}'}',
        );
      }
      await wait(_tick);
    }
  }

  /// The page's own button, so the way through the permission is the real one.
  /// Only under [page]: the home it covers is a practice page as well, with
  /// a button of the same key.
  Future<void> _press(GlobalKey page, String key) async {
    VoidCallback? press;
    await _until(
      () {
        final at = elementUnder(
          page.currentContext as Element?,
          (e) => e.widget.key == Key(key),
        );
        press = switch (at?.widget) {
          ButtonStyleButton(:final onPressed) => onPressed,
          _ => null,
        };
        return press != null;
      },
      'the button $key',
      _soon,
    );
    press!();
  }

  /// A start that is refused is a result; one that is never answered is none.
  Future<void> _started(PracticeSessionController c) => _until(
    () => c.phase == PracticePhase.running || c.phase == PracticePhase.failed,
    'the run after a tap on Start',
    _soon,
    seen: () => _state(c),
  );

  String _state(PracticeSessionController c) =>
      'the practice is ${c.phase.name}'
      '${c.failure == null ? '' : ' (${c.failure})'}, the app is '
      '${WidgetsBinding.instance.lifecycleState?.name}';

  /// [length] of practice: the seconds it held, and why it ended if it did.
  Future<Map<String, Object?>> _hold(PracticeSessionController c) async {
    await _started(c);
    final clock = Stopwatch()..start();
    var held = Duration.zero;
    while (held < length && c.phase == PracticePhase.running) {
      await wait(_tick);
      held = away == null ? clock.elapsed : held + _tick;
    }
    return {
      'held': held.inSeconds,
      'phase': c.phase.name,
      'why': c.failure,
      'notJudged': c.notJudged.length,
    };
  }

  Future<void> run(NavigatorState navigator) async {
    _say({'k': 'microphone', 'madeUp': madeUpMicrophone});
    final lesson = (await V1CourseCatalog.load()).lesson(runsLessonId)!;
    final page = GlobalKey();
    PracticeSessionController? made;
    // ignore: unawaited_futures, the page stays
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeLoopScreen(
          key: page,
          lesson: lesson.lesson,
          progress: _NoProgress(),
          tuningCardSeen: true,
          controllerFactory: controllerFactory,
          onController: (c) => made = c,
        ),
      ),
    );
    await _until(() => made != null, 'the practice page', _soon);
    final c = made!;
    await wait(const Duration(seconds: 2));
    c.loopBars = (first: 0, last: c.score.barCount - 1);
    for (var n = 1; n <= count; n++) {
      await _press(page, 'practice-start');
      _say({'k': 'run', 'n': n, ...await _hold(c)});
      await c.stopForSetup();
      await wait(const Duration(seconds: 3));
      // A run that failed keeps its phase; the page offers Start again.
    }

    await _press(page, 'practice-start');
    await _started(c);
    await wait(const Duration(seconds: 10));
    // The desk script takes the app away for ten seconds at this line.
    _say({'k': 'leave', 'phase': c.phase.name});
    await away?.call();
    await _until(
      () => c.phase != PracticePhase.running,
      'the pause',
      const Duration(minutes: 2),
      seen: () => _state(c),
    );
    await _until(
      () => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      'the return',
      const Duration(minutes: 2),
    );
    // Time enough to start by itself, which it must not do.
    await wait(const Duration(seconds: 5));
    _say({'k': 'back', 'phase': c.phase.name, 'why': c.failure});
    if (c.phase == PracticePhase.paused) await _press(page, 'practice-resume');
    _say({'k': 'on', ...await _hold(c)});
    await c.stopForSetup();
    _say({'k': 'end'});
  }
}

/// Nothing of the runs is kept as the learner's practice.
final class _NoProgress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => const {};

  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) async => V1PracticeRecord(lessonId: lessonId, runs: 1);
}
