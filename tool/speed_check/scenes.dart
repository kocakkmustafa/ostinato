// O2-113: what the speed check does in the real screens. Rules, runs and
// limits: README.md. Used by app.dart (device) and test/speed_check_test.dart.
import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:ostinato/app/practice/debug/debug_fake_mic_channel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';

const speedTag = 'OSTINATO_SPEED';

/// The timed single-note lesson of the `practice` scene.
const speedLessonId = 'gtr-s1-m02-02';

/// One frame in ms: build, raster, and its start since the scene began.
typedef SpeedFrame = (double build, double raster, double at);

/// A record as log lines. A device log cuts long lines, so a long record goes
/// out in parts, which run.py joins; a missing part makes the log incomplete.
List<String> speedLines(Map<String, Object?> record, {int limit = 700}) {
  final text = jsonEncode(record);
  if (text.length <= limit) return ['$speedTag $text'];
  final count = (text.length / limit).ceil();
  final id = '${record['k']}-${record['run']}';
  return [
    for (var i = 0; i < count; i++)
      '$speedTag ${jsonEncode({'k': 'part', 'of': id, 'i': i, 'n': count, 'd': text.substring(i * limit, i + 1 == count ? text.length : (i + 1) * limit)})}',
  ];
}

/// Collects Flutter's own frame timings between [begin] and [end].
base class SpeedFrames {
  final _seen = <FrameTiming>[];
  int _from = 0;

  void _take(List<FrameTiming> timings) => _seen.addAll(timings);

  void begin() {
    _seen.clear();
    _from = Timeline.now;
    SchedulerBinding.instance.addTimingsCallback(_take);
  }

  /// [settle] waits until the engine has handed over its last batch (about
  /// one second); frames after the scene's end do not count.
  Future<List<SpeedFrame>> end(Future<void> Function() settle) async {
    final to = Timeline.now;
    await settle();
    SchedulerBinding.instance.removeTimingsCallback(_take);
    return [
      for (final t in _seen)
        if (t.timestampInMicroseconds(FramePhase.buildStart) >= _from &&
            t.timestampInMicroseconds(FramePhase.buildStart) <= to)
          (
            _ms(t.buildDuration),
            _ms(t.rasterDuration),
            _ms(
              Duration(
                microseconds:
                    t.timestampInMicroseconds(FramePhase.buildStart) - _from,
              ),
            ),
          ),
    ];
  }
}

double _ms(Duration d) => (d.inMicroseconds / 10).round() / 100;

final class SpeedScenes {
  SpeedScenes({required this.wait, required this.log, SpeedFrames? frames})
    : frames = frames ?? SpeedFrames();

  /// Lets real time pass (a test pumps instead).
  final Future<void> Function(Duration) wait;
  final Future<void> Function(Map<String, Object?> record) log;
  final SpeedFrames frames;

  static const _tick = Duration(milliseconds: 4);

  Iterable<Element> _all(bool Function(Widget) fits) sync* {
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return;
    final open = <Element>[root];
    while (open.isNotEmpty) {
      final e = open.removeLast();
      if (fits(e.widget)) yield e;
      e.visitChildren(open.add);
    }
  }

  Element? _first(bool Function(Widget) fits) => _all(fits).firstOrNull;

  Future<void> _until(
    bool Function() ready,
    String what, {
    Duration limit = const Duration(seconds: 60),
  }) async {
    final watch = Stopwatch()..start();
    while (!ready()) {
      if (watch.elapsed > limit) throw StateError('not reached: $what');
      await wait(_tick);
    }
  }

  NavigatorState get _navigator =>
      (_first((w) => w is Navigator)! as StatefulElement).state
          as NavigatorState;

  /// The stage stands with its lesson on it.
  Future<void> stageShown() => _until(
    () => _first((w) => w is PracticeLoopScreen && w.stageMode) != null,
    'the stage with its lesson',
  );

  static bool _isModuleHeader(Widget w) {
    if (w is! ListTile) return false;
    final key = w.title?.key;
    return key is ValueKey<String> && key.value.startsWith('v1-course-unit-');
  }

  /// Opens the real guitar list; ms until its first module stands.
  Future<double> _openList() async {
    final watch = Stopwatch()..start();
    // ignore: unawaited_futures, the route ends when the scene closes it
    _navigator.push(
      MaterialPageRoute<void>(builder: (_) => const V1PracticeListScreen()),
    );
    await _until(() => _first(_isModuleHeader) != null, 'the course list');
    return watch.elapsedMicroseconds / 1000;
  }

  Future<void> closeList() async {
    _navigator.pop();
    await wait(const Duration(milliseconds: 700));
    // A list still on its way out would end the next opening at once.
    await _until(
      () => _first((w) => w is V1PracticeListScreen) == null,
      'the course list is gone',
    );
  }

  Future<void> listFirst({required int run, required bool warmup}) async {
    final ms = await _openList();
    await log({'k': 'list_first', 'run': run, 'warmup': warmup, 'ms': ms});
  }

  Future<void> listAgain({int warmups = 2, int runs = 20}) async {
    await _openList(); // the first opening of this process is `list_first`
    await closeList();
    for (var i = 0; i < warmups + runs; i++) {
      final ms = await _openList();
      await log({'k': 'list_again', 'run': i, 'warmup': i < warmups, 'ms': ms});
      await closeList();
    }
  }

  ScrollPosition get _listPosition {
    final list = _first((w) => w is V1PracticeListScreen)!;
    ScrollableState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        if (s.axisDirection == AxisDirection.down) {
          found = s;
          return;
        }
      }
      e.visitChildren(visit);
    }

    list.visitChildren(visit);
    return found!.position;
  }

  static const _stepTime = Duration(milliseconds: 250);

  /// Steps to the end; [each] runs at every stop.
  Future<void> _down(double step, [Future<void> Function()? each]) async {
    await each?.call();
    while (_listPosition.pixels < _listPosition.maxScrollExtent) {
      final p = _listPosition;
      p.jumpTo((p.pixels + step).clamp(0, p.maxScrollExtent));
      await wait(_stepTime);
      await each?.call();
    }
  }

  Future<void> _up(double step) async {
    while (_listPosition.pixels > 0) {
      final p = _listPosition;
      p.jumpTo((p.pixels - step).clamp(0, p.maxScrollExtent));
      await wait(_stepTime);
    }
  }

  /// Opens every closed module on the page; a module counts as open only
  /// when its arrow says so afterwards.
  Future<void> _openModules(Set<Key> open) async {
    var opened = 0;
    for (final e in _all(_isModuleHeader).toList()) {
      final tile = e.widget as ListTile;
      final arrow = tile.trailing;
      if (arrow is AnimatedRotation && arrow.turns == 0) {
        tile.onTap!();
        opened++;
      }
    }
    if (opened > 0) await wait(_stepTime);
    for (final e in _all(_isModuleHeader)) {
      final tile = e.widget as ListTile;
      final arrow = tile.trailing;
      if (arrow is AnimatedRotation && arrow.turns != 0) {
        open.add(tile.title!.key!);
      }
    }
  }

  static const _step = 400.0;

  /// [step] is 400 px in every measurement; only the test takes longer ones.
  Future<void> scroll({
    int warmups = 1,
    int runs = 5,
    double step = _step,
  }) async {
    await _openList();
    final open = <Key>{};
    await _down(_step, () => _openModules(open));
    final units = (await V1CourseCatalog.load()).units.length;
    if (open.length != units) {
      throw StateError('${open.length} of $units modules are open');
    }
    await _up(step);
    for (var i = 0; i < warmups + runs; i++) {
      frames.begin();
      await _down(step);
      await _up(step);
      await _logFrames('scroll', i, warmup: i < warmups);
    }
    await closeList();
  }

  Future<void> practice({
    int runs = 5,
    Duration warmup = const Duration(seconds: 10),
    Duration time = const Duration(seconds: 60),
  }) async {
    final lesson = (await V1CourseCatalog.load()).lesson(speedLessonId)!;
    for (var i = 0; i < 1 + runs; i++) {
      late final PracticeSessionController c;
      // ignore: unawaited_futures, the route ends when the scene closes it
      _navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PracticeLoopScreen(
            lesson: lesson.lesson,
            progress: _NoProgress(),
            tuningCardSeen: true,
            controllerFactory: (score, tempo, criteria) =>
                c = PracticeSessionController(
                  score: score,
                  tempo: tempo,
                  criteria: criteria,
                  audio: debugFakeMicInput(
                    mode: FakeMicMode.clean,
                    performance: () => FakeMicPerformance(
                      score: score,
                      countInBeats: score.beatsPerBar,
                      loop: c.loopRange,
                    ),
                  ),
                ),
          ),
        ),
      );
      await wait(const Duration(seconds: 2));
      // The whole line repeats, so that a run lasts as long as the rule says.
      final bars = c.score.barCount;
      c.loopBars = (first: 0, last: bars - 1);
      await c.start();
      await _until(() => c.phase == PracticePhase.running, 'practice runs');
      frames.begin();
      await wait(i == 0 ? warmup : time);
      if (c.phase != PracticePhase.running) {
        throw StateError('practice ended early: ${c.phase.name}');
      }
      await _logFrames('practice', i, warmup: i == 0);
      await c.stop();
      await wait(const Duration(seconds: 1));
      _navigator.popUntil(
        (route) => route.isFirst || route.settings.name == '/',
      );
      await wait(const Duration(seconds: 1));
    }
  }

  Future<void> _logFrames(String k, int run, {required bool warmup}) async {
    final all = await frames.end(() => wait(const Duration(seconds: 2)));
    await log({
      'k': k,
      'run': run,
      'warmup': warmup,
      'frames': [
        for (final (build, raster, at) in all) [build, raster, at],
      ],
    });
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
