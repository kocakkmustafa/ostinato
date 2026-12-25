// O2-070: one lesson played by the made-up guitar twice in the real practice
// page, first with every second note missing, then whole. What the result page
// then shows is read off the page itself.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:ostinato/app/practice/debug/debug_fake_mic_channel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

import '../navigator.dart';

const heardTag = 'OSTINATO_HEARD';

/// A timed line of single notes, level 1.
const heardLessonId = 'gtr-s1-m02-02';

class HeardCheck {
  const HeardCheck({required this.wait, required this.log});

  /// Lets real time pass (a test pumps instead).
  final Future<void> Function(Duration) wait;
  final void Function(String line) log;

  static const _tick = Duration(milliseconds: 50);

  void _say(Map<String, Object?> r) => log('$heardTag ${jsonEncode(r)}');

  Future<void> _until(bool Function() ready, String what, Duration most) async {
    for (var gone = Duration.zero; !ready(); gone += _tick) {
      if (gone > most) throw StateError('not reached: $what');
      await wait(_tick);
    }
  }

  Future<void> run(NavigatorState navigator) async {
    final lesson = (await V1CourseCatalog.load()).lesson(heardLessonId)!;
    for (final mode in [FakeMicMode.half, FakeMicMode.clean]) {
      PracticeSessionController? made;
      // ignore: unawaited_futures, the page is closed below
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PracticeLoopScreen(
            lesson: lesson.lesson,
            progress: _NoProgress(),
            tuningCardSeen: true,
            controllerFactory: (score, tempo, criteria) =>
                PracticeSessionController(
                  score: score,
                  tempo: tempo,
                  criteria: criteria,
                  audio: debugFakeMicInput(
                    mode: mode,
                    performance: () => FakeMicPerformance(
                      score: score,
                      countInBeats:
                          made?.plan?.countInBeats ?? score.beatsPerBar,
                      loop: made?.loopRange,
                    ),
                  ),
                ),
            onController: (c) => made = c,
          ),
        ),
      );
      const soon = Duration(seconds: 60);
      await _until(() => made != null, 'the practice page', soon);
      final c = made!;
      await wait(const Duration(seconds: 2));
      await c.start();
      await _until(() => c.phase == PracticePhase.running, 'the run', soon);
      await _until(
        () => c.phase != PracticePhase.running,
        'the end of the line',
        const Duration(minutes: 5),
      );
      await _until(() => _page() != null, 'the result page', soon);
      await wait(const Duration(seconds: 2));
      final page = _page()!;
      _say({
        'k': mode.name,
        'phase': c.phase.name,
        for (final m in PracticeMark.values) m.name: c.countOf(m),
        'accuracy': _text(page, 'result-accuracy'),
        'why': _text(page, 'result-heard-cause'),
        'corrections': [
          for (final k in ['result-early-late', 'listen-try-fix-card'])
            if (_find(page, k) != null) k,
        ],
      });
      // The desk script takes the picture now.
      await wait(const Duration(seconds: 15));
      navigator
        ..pop()
        ..pop();
      await wait(const Duration(seconds: 2));
      // Both audio inputs may not be open at once.
      await _until(() => _page() == null, 'the result page closed', soon);
    }
    _say({'k': 'end'});
  }

  static Element? _page() => elementUnder(
    WidgetsBinding.instance.rootElement,
    (e) => e.widget is PracticeResultScreen,
  );

  static Element? _find(Element page, String key) =>
      elementUnder(page, (e) => e.widget.key == Key(key));

  /// Every word under [key], or null where the page does not have it.
  static String? _text(Element page, String key) {
    final at = _find(page, key);
    if (at == null) return null;
    final words = <String>[];
    void visit(Element e) {
      if (e.widget case Text(:final data?)) words.add(data);
      e.visitChildren(visit);
    }

    visit(at);
    return words.join(' ');
  }
}

/// Nothing of the check is kept as the learner's practice.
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
