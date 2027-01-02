import 'dart:async';
import 'package:flutter/material.dart';
import '../../correction/correction_panel.dart';
import '../setup/setup_wizard_screen.dart';
import 'ghost_screen.dart';
import 'listen_try_fix.dart';
import 'practice_outcome.dart';
import 'practice_progress_store.dart';
import 'practice_result_screen.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_tempo_ladder.dart';
import 'practice_transport.dart';
import 'practice_loop_screen.dart';

/// O2-072: what the stage does around a result. There is no list under it, so
/// it finds the next lesson and moves on itself.
class PracticeResultHost {
  const PracticeResultHost({required this.findNext, required this.onClosed});

  /// Asked after a run of a passed lesson was stored: is there a next lesson?
  final Future<bool> Function() findNext;

  /// The result is closed with this action (null: closed without one).
  final ValueChanged<ResultAction?> onClosed;
}

/// What happens when a run finishes: record it, open the result screen and
/// apply the action the player chose. Moved out of the screen state
/// unchanged; the screen's mutable pieces come in as callbacks.
class PracticeResultFlow {
  PracticeResultFlow({
    required this.c,
    required this.screen,
    required this.score,
    required this.tempoLadder,
    required this.freeTempo,
    required this.ghostOn,
    required this.ghost,
    required this.onGhost,
    required this.fixAnchor,
    required this.onFixAnchor,
    required this.openSetup,
  });

  final PracticeSessionController c;
  final PracticeLoopScreen screen;
  final PracticeScore score;
  final TempoLadder tempoLadder;
  final bool freeTempo;
  final bool Function() ghostOn;
  final GhostState Function() ghost;
  final ValueChanged<GhostState> onGhost;
  final int? Function() fixAnchor;
  final ValueChanged<int?> onFixAnchor;
  final Future<void> Function(SetupStep step) openSetup;

  Future<void> run(BuildContext context) async {
    final summary = c.summary;
    if (summary == null) return;
    screen.onSessionFinished?.call(
      PracticeSessionFinished(
        lessonId: screen.lesson.id,
        course: screen.lesson.course == 'ear' ? 'ear' : 'guitar',
        activeDuration: c.activeDuration,
        heardEvents: summary.correct + summary.different,
        summary: summary,
      ),
    );
    V1PracticeRecord? record;
    var newlyPassed = false;
    try {
      final before = (await screen.progress.load())[screen.lesson.id];
      record = await screen.progress.recordRun(screen.lesson.id, summary);
      newlyPassed = record.passed && !(before?.passed ?? false);
    } on Object {
      record = null;
    }
    screen.onRunRecorded?.call();
    final host = screen.resultHost;
    // O2-079: the result page names the notes; the host shows its own words.
    if (c.fromMemory) {
      if (context.mounted) host?.onClosed(null);
      return;
    }
    final hasNext = host == null
        ? screen.hasNextLesson
        : (record?.passed ?? false) && await host.findNext();
    if (!context.mounted) return;
    // FK6: the next run's tempo is set before the result opens, so the
    // result screen states exactly what the next run will be.
    final ladder = tempoLadder.afterRun(summary);
    c.tempo = TempoLadder.apply(ladder, c.tempo);
    if (ghostOn()) {
      // A pure read of the run; the anchor and pool are not used here.
      final read = ListenTryFix.of(
        summary,
        lesson: screen.lesson,
        freeTempo: freeTempo,
      );
      onGhost(
        GhostScreenPolicy.afterAttempt(
          ghost(),
          GhostScreenPolicy.classifyRun(summary, read),
        ),
      );
    }
    ListenTryFixResult? fix;
    if (screen.listenTryFixRepeat) {
      // O2-070: the card names no difference where the result gives none.
      fix = summary.verdictWithheld
          ? const FixUnmeasured(CouldNotMeasure.weakSignal)
          : ListenTryFix.of(
              summary,
              lesson: screen.lesson,
              freeTempo: freeTempo,
              anchorBpm: fixAnchor(),
              pool: screen.suggestionPool,
            );
      final anchor = fixAnchor();
      onFixAnchor(switch (fix) {
        FixCorrection() => anchor ?? summary.bpm,
        FixClear(:final nextBpm) => nextBpm == null ? null : anchor,
        FixUnmeasured() || FixNoClearDifference() => anchor,
      });
    }
    final action = await Navigator.of(context).push<ResultAction>(
      MaterialPageRoute(
        builder: (_) => PracticeResultScreen(
          lesson: screen.lesson,
          score: score,
          summary: summary,
          progressSaved: record != null,
          moduleOpened: newlyPassed && screen.opensModule,
          hasNextLesson: hasNext,
          ownRecorder: c.ownRecorder,
          ladder: ladder,
          fix: fix,
          stage: screen.stageMode,
          wayBack: screen.wayBack,
          correction: screen.correction.enabled
              ? CorrectionPanel(
                  summary: summary,
                  score: score,
                  lesson: screen.lesson,
                  freeTempo: freeTempo,
                  output: screen.correction.speech,
                )
              : null,
        ),
      ),
    );
    host?.onClosed(action);
    if (!context.mounted) return;
    switch (action) {
      case ResultActionNextLesson() when host != null:
        break;
      case ResultActionNextLesson():
        Navigator.of(context).pop(PracticeExit.openNextLesson);
      case ResultActionLoop(:final first, :final last, :final slower):
        c.loopBars = (first: first, last: last);
        if (slower) {
          c.tempo = c.tempo.withBpm(
            (c.tempo.targetBpm * .7).round().clamp(
              PracticeTempo.minBpm(c.tempo.targetBpm),
              c.tempo.bpm,
            ),
          );
        }
      case ResultActionRepeat(:final bpm, :final first, :final last):
        c.loopBars = first == null || last == null
            ? null
            : (first: first, last: last);
        c.waitMode = false;
        c.tempo = c.tempo.withBpm(bpm);
      case ResultActionRaiseTempo():
        // The ladder already raised it: never two steps for one run.
        if (ladder is! TempoLadderStepped) c.tempo = c.tempo.stepped(5);
      case ResultActionCheckSetup():
        await openSetup(SetupStep.placement);
      case ResultActionPerformance():
        c.loopBars = null;
        c.waitMode = false;
        c.tempo = c.tempo.withBpm(c.tempo.targetBpm);
      case ResultActionRetry() || null:
        break;
    }
  }

  /// OST-159: "Continue" (from the start of the interrupted bar) or "Start
  /// over" after the run paused in the background. The capture start goes
}
