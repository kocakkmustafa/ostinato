// O2-168: the practised lesson of the decision, without a hand: the real
// practice page plays one line over and over on the made-up microphone until
// enough notes were heard, then once to its end for a picture of the result.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

/// Not the tag of the judges' own lines: `report.py` and `decide.py` must not
/// read these.
const lessonTag = 'OSTINATO_LESSON';

/// A timed line of single notes, level 1.
const judgeLessonId = 'gtr-s1-m02-02';

/// `decide.py` asks for 40; the mixed player leaves one note in eight silent.
const heardWanted = 48;

class JudgeLesson {
  const JudgeLesson({
    required this.wait,
    required this.log,
    this.heard = heardWanted,
    this.limit = const Duration(minutes: 15),
    this.controllerFactory,
  });

  /// Lets real time pass (a test pumps instead).
  final Future<void> Function(Duration) wait;
  final void Function(String line) log;
  final int heard;
  final Duration limit;

  /// Null on a device: the page then builds its own, with the judge of the
  /// product and the made-up microphone of the build.
  final PracticeSessionController Function(
    PracticeScore score,
    PracticeTempo tempo,
    PassCriteria criteria,
  )?
  controllerFactory;

  static const _tick = Duration(milliseconds: 50);

  void _say(Map<String, Object?> r) => log('$lessonTag ${jsonEncode(r)}');

  Future<void> _until(bool Function() ready, String what, Duration most) async {
    for (var gone = Duration.zero; !ready(); gone += _tick) {
      if (gone > most) throw StateError('not reached: $what');
      await wait(_tick);
    }
  }

  /// [fallbacks]: notes the Dart judge had to answer in the new way.
  Future<void> run(
    NavigatorState navigator, {
    int Function()? fallbacks,
  }) async {
    final lesson = (await V1CourseCatalog.load()).lesson(judgeLessonId)!;
    PracticeSessionController? made;
    // ignore: unawaited_futures, the route stays for the picture
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeLoopScreen(
          lesson: lesson.lesson,
          progress: _NoProgress(),
          tuningCardSeen: true,
          controllerFactory: controllerFactory,
          onController: (c) => made = c,
        ),
      ),
    );
    const soon = Duration(seconds: 60);
    await _until(() => made != null, 'the practice page', soon);
    final c = made!;
    await wait(const Duration(seconds: 2));

    try {
      await _play(c, fallbacks);
    } on Object {
      await c.stopForSetup();
      rethrow;
    }
  }

  Future<void> _play(
    PracticeSessionController c,
    int Function()? fallbacks,
  ) async {
    const soon = Duration(seconds: 60);
    int heardNotes() =>
        c.countOf(PracticeMark.correct) + c.countOf(PracticeMark.differentNote);
    c.loopBars = (first: 0, last: c.score.barCount - 1);
    await c.start();
    await _until(() => c.phase == PracticePhase.running, 'the run', soon);
    await _until(
      () => heardNotes() >= heard || c.phase != PracticePhase.running,
      '$heard heard notes',
      limit,
    );
    if (heardNotes() < heard) {
      throw StateError('practice ended early: ${c.phase.name}');
    }
    _say({
      'k': 'notes',
      for (final m in PracticeMark.values) m.name: c.countOf(m),
      'fallbacks': ?fallbacks?.call(),
    });
    // Without a result page, which would lie over the next run. The last
    // question to the Rust judge gets its answer meanwhile.
    await c.stopForSetup();
    await wait(const Duration(seconds: 3));
    c.loopBars = null;
    await c.start();
    await _until(() => c.phase == PracticePhase.running, 'the last run', soon);
    await _until(
      () => c.phase != PracticePhase.running,
      'the end of the line',
      const Duration(minutes: 5),
    );
    await wait(const Duration(seconds: 3));
    _say({
      'k': 'result',
      'phase': c.phase.name,
      'heard': heardNotes(),
      'fallbacks': ?fallbacks?.call(),
    });
    // The desk script takes the picture now; it also catches lines that come
    // late in the device log.
    await wait(const Duration(seconds: 20));
    _say({'k': 'end'});
  }
}

/// Nothing of the measurement is kept as the learner's practice.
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
