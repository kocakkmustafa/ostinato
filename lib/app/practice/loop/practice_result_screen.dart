import 'package:flutter/material.dart';

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../bidi_notation.dart';
import '../../curriculum/v1_lesson.dart';
import '../../design/large_text.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../drill/drill_copy.dart';
import '../../design/widgets.dart';
import '../display/practice_display_copy.dart';
import '../../ui_copy.dart';
import '../own_recording/own_recording.dart';
import '../own_recording/own_take_player.dart';
import 'heard_cause.dart';
import 'listen_try_fix.dart';
import 'listen_try_fix_card.dart';
import 'practice_marks.dart';
import 'practice_outcome.dart';
import 'practice_rhythm_copy.dart';
import 'practice_score.dart';
import 'practice_tempo_ladder.dart';
import 'practice_visual_theme.dart';
import 'result_layer_copy.dart';
import 'shown_best.dart';
import 'tempo_ladder_copy.dart';
import 'v1_course_copy.dart';
import 'way_back.dart';

/// What the learner chose on the result screen.
sealed class ResultAction {
  const ResultAction();
}

final class ResultActionNextLesson extends ResultAction {
  const ResultActionNextLesson();
}

final class ResultActionRetry extends ResultAction {
  const ResultActionRetry();
}

/// Open the setup wizard (heard rate too low: the microphone, not the player).
final class ResultActionCheckSetup extends ResultAction {
  const ResultActionCheckSetup();
}

final class ResultActionRaiseTempo extends ResultAction {
  const ResultActionRaiseTempo();
}

final class ResultActionPerformance extends ResultAction {
  const ResultActionPerformance();
}

/// OST-P0-06: repeat the same part at [bpm]; [first]/[last] set = only that
/// bar range, null = the full line.
final class ResultActionRepeat extends ResultAction {
  const ResultActionRepeat(this.bpm, {this.first, this.last});
  final int bpm;
  final int? first, last;
}

final class ResultActionLoop extends ResultAction {
  const ResultActionLoop(this.first, this.last, {this.slower = false});
  final int first, last;
  final bool slower;
}

/// F2.5 result (`4-rakip-arayuzleri` §6.6 "Sonuç ekranı"): three big
/// counters, accuracy and heard rates, the measured gate with its thresholds
/// written out, an error map whose bars can be looped, and one suggested next
/// step. Never the word "wrong"; a low heard rate is the microphone's problem.
class PracticeResultScreen extends StatelessWidget {
  const PracticeResultScreen({
    super.key,
    required this.lesson,
    required this.score,
    required this.summary,
    this.progressSaved = true,
    this.moduleOpened = false,
    this.hasNextLesson = false,
    this.ownRecorder,
    this.ladder,
    this.fix,
    this.stage = false,
    this.wayBack,
    this.correction,
  });

  final V1Lesson lesson;
  final PracticeScore score;
  final PracticeRunSummary summary;
  final bool progressSaved;

  /// This pass opened a module that was closed.
  final bool moduleOpened;
  final bool hasNextLesson;

  /// FK2: the run's own recording, when the setting is on.
  final OwnRecorder? ownRecorder;

  /// FK6: what the tempo ladder set for the next run; null when it is off
  /// or the lesson has none.
  final TempoLadderOutcome? ladder;

  /// OST-P0-06: the one correction card (flag `ostinatoListenTryFixRepeatOpen`);
  /// null = the result is exactly as before.
  final ListenTryFixResult? fix;

  /// OST-UX-05e: the stage's honest result layer (reasons for "could not
  /// hear", "not measured" label). False = the screen exactly as before.
  final bool stage;

  /// O2-096: opens a lesson the checkpoint names (`goBack`); null = no way.
  final WayBack? wayBack;

  /// OS-38: the correction of this take (flag `ostinatoCorrectionAvailable`);
  /// null = the result is exactly as before.
  final Widget? correction;

  /// The playing itself was judged and missed the bar. Too slow a tempo, a
  /// part run or a run hardly heard sends nobody back.
  bool get _missed =>
      !_withheld &&
      summary.gate.eligible &&
      summary.gate.checks.any((c) => c.judgesPlaying && !c.ok);

  /// A lesson without a tempo of its own names none, unless that is what the
  /// run missed.
  bool _named(GateCheck c) =>
      c.kind != GateCheckKind.tempo ||
      lesson.practice.practiceTempo != null ||
      !c.ok;

  /// Rhythm-only line: "different" means early or late (A3 onset timing).
  bool get _rhythm => summary.gate.criteria.rhythm;

  /// O2-070: too little was heard, so no number that judges the playing is
  /// shown; only what was heard and the tempo stay.
  bool get _withheld => summary.verdictWithheld;

  /// O2-096: what is known about why it was too little.
  HeardCause? get _cause => HeardCause.of(summary);

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final s = summary;
    final gate = s.gate;
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.lg,
            OstinatoSpace.smPlus,
            OstinatoSpace.lg,
            OstinatoSpace.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextRow(
                children: [
                  GlassIconButton(
                    icon: '‹',
                    semanticLabel: localized(context, 'Back', 'Geri'),
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: OstinatoSpace.md),
                  Expanded(
                    child: Text(
                      lesson.title.of(context),
                      style: hankenText(
                        size: OstinatoType.leadPlus,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              _counters(context),
              if (correction != null) ...[
                const SizedBox(height: OstinatoSpace.md),
                correction!,
              ],
              if (_fixShown) ...[
                const SizedBox(height: OstinatoSpace.md),
                ListenTryFixCard(
                  result: fix!,
                  barNumber: score.barNumber,
                  tempoSign: lesson.tempoSign,
                ),
              ],
              const SizedBox(height: OstinatoSpace.md),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _line(
                      context,
                      _rhythm
                          ? uiText(context, RhythmCopy.onTime)
                          : localized(context, 'Accuracy', 'Doğruluk'),
                      _withheld
                          ? uiText(context, ResultLayerCopy.notMeasured)
                          : s.accuracy == null
                          ? '—'
                          : appPercent(context, s.accuracy!),
                      key: const Key('result-accuracy'),
                    ),
                    _line(
                      context,
                      localized(context, 'Heard', 'Duyulma'),
                      // Under the bar it never rounds up to the bar.
                      appPercent(
                        context,
                        _withheld
                            ? ShownBest.heardPercent(s.heard) / 100
                            : s.heard,
                      ),
                      key: const Key('result-heard'),
                    ),
                    if (s.notJudged > 0)
                      _line(
                        context,
                        localized(context, 'Not measured', 'Ölçülmedi'),
                        '${s.notJudged}',
                        key: const Key('result-not-judged'),
                      ),
                    // Free tempo: no click, so neither tempo nor timing exists.
                    if (lesson.practice.tempo != null) ...[
                      _line(
                        context,
                        localized(context, 'Tempo', 'Tempo'),
                        ltrNotation(
                          context,
                          lesson.tempoSign('♩=${s.bpm} / ${s.targetBpm}'),
                        ),
                      ),
                      _line(
                        context,
                        localized(context, 'Timing', 'Zamanlama'),
                        _withheld
                            ? uiText(context, ResultLayerCopy.notMeasured)
                            : s.medianTimingMs == null
                            ? localized(
                                context,
                                'calibrate first',
                                'önce kalibrasyon',
                              )
                            : _rhythm && !s.timingCalibrated
                            ? uiText(
                                context,
                                RhythmCopy.timingRelative,
                                values: {'v0': s.medianTimingMs!.round()},
                              )
                            : '${s.medianTimingMs!.round()} ms',
                      ),
                    ],
                    const SizedBox(height: OstinatoSpace.xs),
                    Text(
                      _rhythm
                          ? uiText(context, RhythmCopy.onTimeNote)
                          : localized(
                              context,
                              "Accuracy counts only the notes I could decide; \"couldn't hear\" is reported apart.",
                              'Doğruluk yalnız karar verebildiğim notaları sayar; "duyamadım" ayrı raporlanır.',
                            ),
                      style: hankenText(
                        size: OstinatoType.caption,
                        color: palette.textMuted,
                      ),
                    ),
                    if (_rhythm &&
                        !_withheld &&
                        !s.timingCalibrated &&
                        lesson.practice.tempo != null)
                      Padding(
                        padding: const EdgeInsets.only(top: OstinatoSpace.xs),
                        child: Text(
                          uiText(context, RhythmCopy.relativeNote),
                          key: const Key('result-relative-timing'),
                          style: hankenText(
                            size: OstinatoType.caption,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              _gate(context, gate),
              if (_missed)
                WayBackCard(
                  wayBack: wayBack,
                  ids: lesson.practice.goBack,
                  heading: V1CourseCopy.wayBackFailed,
                ),
              ..._reasonsSection(context),
              if (ladder != null) ...[
                const SizedBox(height: OstinatoSpace.md),
                _ladder(context, ladder!),
              ],
              const SizedBox(height: OstinatoSpace.md),
              _errorMap(context),
              if (ownRecorder != null) OwnTakeSection(recorder: ownRecorder!),
              const SizedBox(height: OstinatoSpace.lg),
              _nextStep(context),
              const SizedBox(height: OstinatoSpace.sm),
              // The card's own repeat button owns the next tempo; the ladder's
              // play button would offer a second, different one.
              if (ladder case TempoLadderStepped(
                :final nextBpm,
              ) when _step != NextStep.raiseTempo && !_cardRepeatShown)
                Padding(
                  padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
                  child: OutlinedButton(
                    key: const Key('result-ladder-play'),
                    onPressed: () =>
                        Navigator.of(context).pop(const ResultActionRetry()),
                    child: Text(
                      lesson.tempoSign(
                        uiText(
                          context,
                          TempoLadderCopy.playAt,
                          values: {'v0': nextBpm},
                        ),
                      ),
                    ),
                  ),
                ),
              if (gate.passed && !gate.completed)
                OutlinedButton(
                  key: const Key('result-target-run'),
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(const ResultActionPerformance()),
                  child: Text(
                    localized(
                      context,
                      'Play it at the target tempo',
                      'Hedef tempoda çal',
                    ),
                  ),
                )
              else if (!_nextStepIsTryAgain)
                OutlinedButton(
                  key: const Key('result-retry'),
                  onPressed: () =>
                      Navigator.of(context).pop(const ResultActionRetry()),
                  child: Text(localized(context, 'Try again', 'Tekrar dene')),
                ),
              if (!progressSaved)
                Padding(
                  padding: const EdgeInsets.only(top: OstinatoSpace.sm),
                  child: Text(
                    localized(
                      context,
                      'This result could not be saved on the device.',
                      'Bu sonuç cihaza kaydedilemedi.',
                    ),
                    style: hankenText(
                      size: OstinatoType.caption,
                      color: palette.warnInk,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _counters(BuildContext context) {
    final theme = PracticeVisualThemeScope.of(context);
    Widget cell(PracticeMark m, int n, String name) {
      final st = theme.style(m);
      return Expanded(
        child: Semantics(
          label: '$name $n',
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: hugeText(context)
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                Text(
                  '${st.symbol} $n',
                  key: Key('result-count-${m.name}'),
                  // Glyph before number in every locale (RTL put it after).
                  textDirection: TextDirection.ltr,
                  style: hankenText(
                    size: OstinatoType.headingPlus,
                    weight: FontWeight.w600,
                    color: st.color,
                  ),
                ),
                Text(name, style: hankenText(size: OstinatoType.caption)),
              ],
            ),
          ),
        ),
      );
    }

    return GlassCard(
      child: TextRow(
        children: [
          cell(
            PracticeMark.correct,
            summary.correct,
            localized(context, 'Correct', 'Doğru'),
          ),
          cell(
            PracticeMark.differentNote,
            summary.different,
            _rhythm
                ? uiText(context, RhythmCopy.earlyOrLate)
                : localized(context, 'Different note', 'Farklı nota'),
          ),
          cell(
            PracticeMark.couldNotHear,
            summary.unheard,
            localized(context, "Couldn't hear", 'Duyulamadı'),
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, String name, String value, {Key? key}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.hairPlus),
        // Deger her zaman satirin sonunda; 2x yazida adin altinda (O2-080).
        child: hugeText(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [_name(name), _value(value, key)],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: _name(name)),
                  const SizedBox(width: OstinatoSpace.sm),
                  Flexible(child: _value(value, key)),
                ],
              ),
      );

  Widget _name(String name) =>
      Text(name, style: hankenText(size: OstinatoType.body));

  Widget _value(String value, Key? key) => Text(
    value,
    key: key,
    textAlign: TextAlign.end,
    style: monoText(size: OstinatoType.small, letterSpacing: .3),
  );

  Widget _gate(BuildContext context, PassGate gate) {
    final palette = OstinatoPalette.of(context);
    bool withheld(GateCheck c) => _withheld && c.judgesPlaying;
    String check(GateCheck c) => switch (c.kind) {
      GateCheckKind.accuracy => localized(
        context,
        'Accuracy ≥ {v0}',
        'Doğruluk ≥ {v0}',
        values: {'v0': appPercent(context, c.threshold)},
      ),
      GateCheckKind.onTime => uiText(
        context,
        RhythmCopy.gateOnTime,
        values: {
          'v0': appPercent(context, c.threshold),
          'v1': gate.criteria.onTimeMs ?? 0,
        },
      ),
      GateCheckKind.heard => localized(
        context,
        'Heard ≥ {v0}',
        'Duyulma ≥ {v0}',
        values: {'v0': appPercent(context, c.threshold)},
      ),
      GateCheckKind.tempo
          when gate.criteria.tempoGate == TempoGate.targetOnly =>
        lesson.tempoSign(
          localized(
            context,
            'Target tempo ♩={v0}',
            'Hedef tempo ♩={v0}',
            values: {'v0': c.threshold.round()},
          ),
        ),
      GateCheckKind.tempo => lesson.tempoSign(
        localized(
          context,
          'Opening tempo ♩={v0} or faster',
          'Açılış temposu ♩={v0} ya da üstü',
          values: {'v0': c.threshold.round()},
        ),
      ),
      GateCheckKind.minCorrect => localized(
        context,
        'At least {v0} correct',
        'En az {v0} doğru',
        values: {'v0': c.threshold.round()},
      ),
    };
    final title = gate.completed && lesson.practice.testPart
        ? uiText(context, DrillCopy.passedPart)
        : gate.completed
        ? localized(
            context,
            'Completed at the target tempo',
            'Hedef tempoda tamamlandı',
          )
        : gate.passed
        ? localized(
            context,
            'Passed at the opening tempo',
            'Açılış temposunda geçtin',
          )
        : !gate.eligible
        ? (stage || gate.ineligible.contains(GateIneligible.notMeasured)
              ? uiText(context, ResultLayerCopy.notMeasured)
              : localized(
                  context,
                  'Practice round: a full run decides the pass',
                  'Çalışma turu: geçişe tam tur karar verir',
                ))
        : gate.heardTooLow
        ? uiText(context, ResultLayerCopy.notMeasured)
        : localized(context, 'Not passed this run', 'Bu turda geçilmedi');
    return GlassCard(
      key: const Key('result-gate'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            key: stage && !gate.passed && !gate.eligible
                ? const Key('result-not-measured')
                : const Key('result-gate-title'),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
          if (_cause case final cause?)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xs),
              child: Text(
                uiText(context, ResultLayerCopy.forCause(cause)),
                key: const Key('result-heard-cause'),
                style: hankenText(size: OstinatoType.small, height: 1.4),
              ),
            ),
          const SizedBox(height: OstinatoSpace.xsPlus),
          for (final c in gate.checks.where(_named))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.hair),
              child: Row(
                children: [
                  Icon(
                    withheld(c)
                        ? Icons.help_outline
                        : c.ok
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 16,
                    color: palette.ink,
                    semanticLabel: withheld(c)
                        ? uiText(context, ResultLayerCopy.notMeasured)
                        : c.ok
                        ? localized(context, 'met', 'sağlandı')
                        : localized(context, 'not met', 'sağlanmadı'),
                  ),
                  const SizedBox(width: OstinatoSpace.sm),
                  Expanded(
                    child: Text(
                      check(c),
                      style: hankenText(size: OstinatoType.small),
                    ),
                  ),
                ],
              ),
            ),
          if (gate.criteria.tempoGate == TempoGate.openingOpensNext &&
              summary.openBpm < summary.targetBpm)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.hair),
              child: Row(
                children: [
                  Icon(
                    _withheld
                        ? Icons.help_outline
                        : gate.completed
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 16,
                    color: palette.ink,
                    semanticLabel: _withheld
                        ? uiText(context, ResultLayerCopy.notMeasured)
                        : gate.completed
                        ? localized(context, 'met', 'sağlandı')
                        : localized(context, 'not met', 'sağlanmadı'),
                  ),
                  const SizedBox(width: OstinatoSpace.sm),
                  Expanded(
                    child: Text(
                      lesson.tempoSign(
                        localized(
                          context,
                          'Target tempo ♩={v0} marks the lesson completed',
                          'Hedef tempo ♩={v0} dersi "tamamlandı" yapar',
                          values: {'v0': summary.targetBpm},
                        ),
                      ),
                      key: const Key('result-completion-rule'),
                      style: hankenText(size: OstinatoType.small),
                    ),
                  ),
                ],
              ),
            ),
          if (gate.passed && !gate.completed)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
              child: Text(
                lesson.tempoSign(
                  localized(
                    context,
                    'You passed below the target tempo. Pass at ♩={v0} to mark this lesson completed.',
                    'Hedef temponun altında geçtin. Dersi tamamlamak için ♩={v0} temposunda geç.',
                    values: {'v0': summary.targetBpm},
                  ),
                ),
                key: const Key('result-opening-pass'),
                style: hankenText(size: OstinatoType.captionPlus),
              ),
            ),
          // With a cause sentence above, "not measured" would only repeat that the
          // run could not be judged.
          for (final reason in gate.ineligible.where(
            (r) => _cause == null || r != GateIneligible.notMeasured,
          ))
            Text(
              switch (reason) {
                GateIneligible.stoppedEarly => localized(
                  context,
                  'The run was stopped before the end.',
                  'Tur sonuna kadar çalınmadı.',
                ),
                GateIneligible.notMeasured => localized(
                  context,
                  'Could not measure',
                  'Ölçemedim',
                ),
                GateIneligible.loopUsed => localized(
                  context,
                  'Loop was on.',
                  'Döngü açıktı.',
                ),
                GateIneligible.waitUsed => localized(
                  context,
                  '"Wait for me" was on.',
                  '"Beni bekle" açıktı.',
                ),
              },
              style: hankenText(
                size: OstinatoType.captionPlus,
                color: palette.textMuted,
              ),
            ),
          if (gate.criteria.customText != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
              child: Text(
                localized(
                  context,
                  'The app checked only the lines above. Judge the rest of this rule yourself:',
                  'Uygulama yalnız yukarıdaki satırları denetledi. Bu kuralın kalanını kendin değerlendir:',
                ),
                key: const Key('result-rule-unchecked'),
                style: hankenText(
                  size: OstinatoType.captionPlus,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
              child: Text(
                localized(
                  context,
                  gate.criteria.customText!.en,
                  gate.criteria.customText!.tr,
                ),
                style: hankenText(size: OstinatoType.captionPlus),
              ),
            ),
          ],
          if (gate.criteria.expertPending)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
              child: Text(
                localized(
                  context,
                  'The values needed to pass are defaults.',
                  'Geçmek için gereken değerler varsayılandır.',
                ),
                style: hankenText(
                  size: OstinatoType.caption,
                  color: palette.textMuted,
                ),
              ),
            ),
          if (moduleOpened)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.sm),
              child: Text(
                uiText(context, V1CourseCopy.readerModuleOpen),
                key: const Key('result-next-opened'),
                style: hankenText(
                  size: OstinatoType.body,
                  weight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// FK6: the next run's tempo, said plainly (contract §6.3: only the
  /// target tempo completes the lesson).
  Widget _ladder(BuildContext context, TempoLadderOutcome outcome) {
    final palette = OstinatoPalette.of(context);
    final line = switch (outcome) {
      TempoLadderStepped(:final nextBpm) when nextBpm >= summary.targetBpm =>
        lesson.tempoSign(
          uiText(
            context,
            TempoLadderCopy.nextRunTarget,
            values: {'v0': nextBpm},
          ),
        ),
      TempoLadderStepped(:final nextBpm) => lesson.tempoSign(
        uiText(context, TempoLadderCopy.nextRun, values: {'v0': nextBpm}),
      ),
      TempoLadderHeld(:final bpm) => lesson.tempoSign(
        uiText(context, TempoLadderCopy.held, values: {'v0': bpm}),
      ),
      TempoLadderAtTarget() when summary.gate.eligible && !_withheld => uiText(
        context,
        TempoLadderCopy.targetReached,
      ),
      TempoLadderAtTarget() => uiText(
        context,
        TempoLadderCopy.targetReachedNeedsFullRun,
      ),
    };
    return GlassCard(
      key: const Key('result-ladder'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            uiText(context, TempoLadderCopy.resultTitle),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: OstinatoSpace.xs),
          Text(
            line,
            key: const Key('result-ladder-line'),
            style: hankenText(size: OstinatoType.smallPlus),
          ),
          if (outcome is! TempoLadderAtTarget)
            Padding(
              padding: const EdgeInsets.only(top: OstinatoSpace.xs),
              child: Text(
                lesson.tempoSign(
                  uiText(
                    context,
                    TempoLadderCopy.onlyTargetCompletes,
                    values: {'v0': summary.targetBpm},
                  ),
                ),
                style: hankenText(
                  size: OstinatoType.caption,
                  color: palette.textMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// OST-UX-05e (stage): why the "could not hear" notes were not heard. Same
  /// scope as the counter above (every pass of the run), so the rows add up
  /// to it. One neutral line per reason with the note count; never a verdict.
  /// Empty (no gap) when no reason is known.
  List<Widget> _reasonsSection(BuildContext context) {
    if (!stage || summary.unheard == 0) return const [];
    final counts = <HearingReason, int>{};
    for (final o in summary.outcomes) {
      final r = o.reason;
      if (o.mark == PracticeMark.couldNotHear && r != null) {
        counts[r] = (counts[r] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return const [];
    final theme = PracticeVisualThemeScope.of(context);
    final st = theme.style(PracticeMark.couldNotHear);
    final unheardName = localized(context, "Couldn't hear", 'Duyulamadı');
    return [
      const SizedBox(height: OstinatoSpace.md),
      GlassCard(
        key: const Key('result-reasons'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in HearingReason.values)
              if (counts[r] != null)
                Padding(
                  key: Key('result-reason-${r.name}'),
                  padding: const EdgeInsets.symmetric(
                    vertical: OstinatoSpace.hairPlus,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The glyph alone is unclear to a screen reader: it
                      // reads the counter's own label.
                      Semantics(
                        label: '$unheardName ${counts[r]}',
                        child: ExcludeSemantics(
                          child: Text(
                            '${st.symbol} ${counts[r]}',
                            textDirection: TextDirection.ltr,
                            style: hankenText(
                              size: OstinatoType.body,
                              weight: FontWeight.w600,
                              color: st.color,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: OstinatoSpace.smPlus),
                      Expanded(
                        child: Text(
                          uiText(context, ResultLayerCopy.forReason(r)),
                          style: hankenText(size: OstinatoType.small),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ];
  }

  Widget _errorMap(BuildContext context) {
    final theme = PracticeVisualThemeScope.of(context);
    final palette = OstinatoPalette.of(context);
    // Notes never reached (a stopped run) show as a plain dot.
    MarkStyle styleOf(PracticeEvent e) {
      final st = theme.style(
        summary.lastMarks[e.index]?.mark ?? PracticeMark.pending,
      );
      return st.symbol.isEmpty ? MarkStyle(st.shape, st.color, '·') : st;
    }

    final byBar = <int, List<PracticeEvent>>{};
    for (final e in score.events) {
      (byBar[e.bar] ??= []).add(e);
    }
    return GlassCard(
      key: const Key('result-error-map'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            localized(context, 'Where it happened', 'Nerede oldu'),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
          Text(
            localized(
              context,
              'Tap a bar to loop it.',
              'Döngülemek için bir ölçüye dokun.',
            ),
            style: hankenText(
              size: OstinatoType.caption,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: OstinatoSpace.sm),
          Wrap(
            spacing: OstinatoSpace.xsPlus,
            runSpacing: OstinatoSpace.xsPlus,
            children: [
              for (final bar in byBar.keys)
                FocusRing(
                  borderRadius: BorderRadius.circular(OstinatoRadius.sm),
                  child: InkWell(
                    key: Key('result-bar-$bar'),
                    onTap: () =>
                        Navigator.of(context).pop(ResultActionLoop(bar, bar)),
                    borderRadius: BorderRadius.circular(OstinatoRadius.sm),
                    child: Container(
                      // Dokunma hedefi en az 48x48 (Android/iOS rehberi).
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: OstinatoSpace.sm,
                        vertical: OstinatoSpace.xsPlus,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(OstinatoRadius.sm),
                        border: Border.all(color: palette.outline),
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Semantics(
                          label: score.barNumber(bar) == 0
                              ? uiText(context, PracticeStaffCopy.pickup)
                              : localized(
                                  context,
                                  'Bar {v0}',
                                  '{v0}. ölçü',
                                  values: {'v0': score.barNumber(bar)},
                                ),
                          // FK4: each note's state in words, in playing order.
                          value: [
                            for (final e in byBar[bar]!)
                              if (summary.lastMarks[e.index] == null &&
                                  summary.notJudgedEvents.contains(e.index))
                                localized(context, 'Not measured', 'Ölçülmedi')
                              else
                                practiceMarkLabel(
                                  context,
                                  summary.lastMarks[e.index]?.mark ??
                                      PracticeMark.pending,
                                ),
                          ].join(', '),
                          button: true,
                          excludeSemantics: true,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${score.barNumber(bar)} ',
                                style: monoText(
                                  size: OstinatoType.caption,
                                  letterSpacing: .2,
                                ),
                              ),
                              for (final e in byBar[bar]!)
                                Text(
                                  styleOf(e).symbol,
                                  style: hankenText(
                                    size: OstinatoType.bodyPlus,
                                    color: styleOf(e).color,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_rhythm && !_withheld) _earlyLate(context),
          for (final o in summary.lastMarks.values)
            if (!_withheld &&
                o.mark == PracticeMark.differentNote &&
                o.observedMidi != null &&
                o.expectedMidi != null)
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.xs),
                child: Text(
                  localized(
                    context,
                    'Bar {v0}: heard {v1} · {v2} was expected {v3}',
                    '{v0}. ölçü: {v1} duydum · {v2} bekleniyordu {v3}',
                    values: {
                      'v0': score.barNumber(o.bar),
                      'v1': musicPitch(context, midiName(o.observedMidi!)),
                      'v2': musicPitch(
                        context,
                        // As the lesson writes it: B♭, not A♯.
                        score.events[o.eventIndex].pitchName ??
                            midiName(o.expectedMidi!),
                      ),
                      'v3': o.observedMidi! < o.expectedMidi! ? '↑' : '↓',
                    },
                  ),
                  style: hankenText(size: OstinatoType.captionPlus),
                ),
              ),
        ],
      ),
    );
  }

  /// Rhythm line: how many off-window beats came early and how many late.
  Widget _earlyLate(BuildContext context) {
    var early = 0, late = 0;
    for (final o in summary.lastMarks.values) {
      final t = o.timingMs;
      if (o.mark != PracticeMark.differentNote || t == null) continue;
      t < 0 ? early++ : late++;
    }
    if (early + late == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.xsPlus),
      child: Text(
        uiText(
          context,
          RhythmCopy.earlyLate,
          values: {'v0': early, 'v1': late},
        ),
        key: const Key('result-early-late'),
        style: hankenText(size: OstinatoType.captionPlus),
      ),
    );
  }

  /// OST-UX-05e2: the shown step (see [PracticeRunSummary.shownStep]).
  /// Without a result the step follows from what is known (O2-096).
  NextStep get _step => _cause?.step ?? summary.shownStep;

  /// Without a result the sentence at the gate is the only explanation; the
  /// card would give a second one that may not be true.
  bool get _fixShown =>
      fix != null && !_withheld && ListenTryFixCard.shown(fix!);

  /// OST-P0-06: the card shows its repeat button.
  bool get _cardRepeatShown =>
      _fixShown && ListenTryFixCard.repeatBpm(fix!) != null;

  /// The main button already reads "Try again" (and retries): a second
  /// button with the same label would only repeat it.
  bool get _nextStepIsTryAgain =>
      _step == NextStep.tryAgain ||
      (_step == NextStep.loopSlower && summary.loopSuggestion == null);

  Widget _nextStep(BuildContext context) {
    final s = summary;
    final loop = s.loopSuggestion;
    final (String label, ResultAction action) = switch (_step) {
      NextStep.nextLesson when hasNextLesson => (
        localized(context, 'Go to the next lesson', 'Sonraki derse geç'),
        const ResultActionNextLesson(),
      ),
      NextStep.nextLesson => (
        localized(context, 'Play it again', 'Bir kez daha çal'),
        const ResultActionRetry(),
      ),
      NextStep.checkSetup => (
        localized(context, 'Check the setup', 'Kurulumu kontrol et'),
        const ResultActionCheckSetup(),
      ),
      NextStep.loopSlower when loop != null => (
        localized(
          context,
          'Loop these bars at 70 % tempo',
          'Bu ölçüleri %70 tempoda döngüle',
        ),
        ResultActionLoop(loop.first, loop.last, slower: true),
      ),
      NextStep.loopSlower => (
        localized(context, 'Try again', 'Tekrar dene'),
        const ResultActionRetry(),
      ),
      // FK6: the ladder already set the faster tempo for the next run.
      NextStep.raiseTempo when ladder is TempoLadderStepped => (
        lesson.tempoSign(
          uiText(
            context,
            TempoLadderCopy.playAt,
            values: {'v0': (ladder! as TempoLadderStepped).nextBpm},
          ),
        ),
        const ResultActionRetry(),
      ),
      NextStep.raiseTempo => (
        localized(context, 'Raise the tempo by 5', 'Tempoyu 5 artır'),
        const ResultActionRaiseTempo(),
      ),
      NextStep.performanceRun => (
        localized(
          context,
          'Play the full line at the target tempo',
          'Tüm diziyi hedef tempoda çal',
        ),
        const ResultActionPerformance(),
      ),
      NextStep.tryAgain => (
        localized(context, 'Try again', 'Tekrar dene'),
        const ResultActionRetry(),
      ),
    };
    return FilledButton(
      key: const Key('result-next-step'),
      onPressed: () => Navigator.of(context).pop(action),
      child: Text(label),
    );
  }
}
