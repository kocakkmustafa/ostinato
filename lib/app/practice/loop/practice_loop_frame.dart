import '../../design/large_text.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import 'practice_loop_chrome.dart';
import 'practice_session_controller.dart';
import 'package:flutter/material.dart';
import '../../curriculum/v1_lesson.dart';
import '../../drill/drill_copy.dart';
import '../../drill/drill_screen.dart';
import '../../tuner/session_tuning_gate.dart';
import '../../tuner/tuner_screen.dart';
import '../../tuner/tunings.dart';
import '../../ui_copy.dart';
import '../practice_audio_input.dart';

/// The drill button of a clapping lesson whose task has a question part.
class PracticeDrillButton extends StatelessWidget {
  const PracticeDrillButton({
    super.key,
    required this.drill,
    required this.lesson,
    this.enabled = true,
  });

  final bool enabled;
  final V1Drill drill;
  final V1Lesson lesson;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.smPlus),
      child: OutlinedButton.icon(
        key: const Key('practice-drill'),
        icon: const Icon(Icons.quiz_outlined),
        label: Text(
          uiText(context, DrillCopy.start, values: {'v0': drill.count}),
        ),
        onPressed: !enabled
            ? null
            : () {
                final title = lesson.title.of(context);
                Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => DrillScreen(
                      drill: drill,
                      title: title,
                      lessonId: lesson.id,
                      course: lesson.course,
                      minCorrect: lesson.practice.pass.minCorrect,
                      passNote: DrillPassNote.measuredLesson,
                    ),
                  ),
                );
              },
      ),
    );
  }
}

/// Contract §5 rule 2: tuning at session start. The card never blocks
/// ([Continue anyway]).
class PracticeTuningCard extends StatelessWidget {
  const PracticeTuningCard({super.key, this.enabled = true});

  /// False while the mirror opens or is open (the tuner uses the microphone).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.smPlus),
      child: SessionTuningGateCard(
        preset: TuningPresets.guitarStandard,
        onTune: !enabled
            ? null
            : (context) => openTuner(
                context,
                controller: debugFakeTunerController(
                  TuningPresets.guitarStandard,
                ),
              ),
      ),
    );
  }
}

/// The screen body (the Scaffold stays in the screen). In the stage the Play button is a fixed area under the
/// scrolling body (OST-UX-05b2), so it is on the first screen at every size.
class PracticeLoopBody extends StatelessWidget {
  const PracticeLoopBody({
    super.key,
    required this.stageMode,
    required this.scroll,
    required this.safetyLine,
    required this.primary,
  });

  final bool stageMode;
  final Widget scroll;
  final PracticeSafetyLine safetyLine;
  final Widget primary;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      // OST-UX-05b2: in the stage the Play button is a fixed area under the
      // scrolling body, so it is on the first screen at every size.
      child: stageMode
          ? LayoutBuilder(
              builder: (context, box) {
                final scrolls =
                    largeText(context) &&
                    safetyLine.heightAt(
                          context,
                          box.maxWidth - 2 * OstinatoSpace.lg,
                        ) >
                        box.maxHeight * pinnedSafetyShare;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SafetyLineScrolls(scrolls: scrolls, child: scroll),
                    ),
                    // OST-UX-05h1: the fixed area is only the safety line and
                    // Play (the failure text lives in the body). It is whole
                    // unless even 85% of the height cannot hold it (landscape);
                    // then it scrolls from the bottom so Play stays in view.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * 0.85,
                      ),
                      child: SingleChildScrollView(
                        // Reversed: if it ever scrolls, Play stays in view.
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(
                          OstinatoSpace.lg,
                          OstinatoSpace.hair,
                          OstinatoSpace.lg,
                          OstinatoSpace.xsPlus,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Large text: a line that would take more than a
                            // third of this window scrolls with the exercise
                            // ([StageSafetyLine]).
                            if (!scrolls) ...[
                              safetyLine,
                              const SizedBox(height: OstinatoSpace.xs),
                            ],
                            primary,
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            )
          : scroll,
    );
  }
}

/// The top of the body: stage failure text, title bar, task, the drill button
/// and the guitar tuning card (the last two only while idle).
class PracticeLoopHeader extends StatelessWidget {
  const PracticeLoopHeader({
    super.key,
    required this.c,
    required this.lesson,
    required this.drill,
    required this.freeTempo,
    required this.stageMode,
    required this.showTuningCard,
    this.mirrorOpening = false,
  });

  final PracticeSessionController c;
  final V1Lesson lesson;
  final V1Drill? drill;
  final bool freeTempo;
  final bool stageMode;
  final bool showTuningCard;

  /// The mirror route is opening or open: the drill and the tuner are off.
  final bool mirrorOpening;

  @override
  Widget build(BuildContext context) {
    final idle = c.phase == PracticePhase.idle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stageMode && c.phase == PracticePhase.failed)
          PracticeFailureText(c: c, stageMode: stageMode),
        PracticeTopBar(
          c: c,
          lesson: lesson,
          freeTempo: freeTempo,
          stageMode: stageMode,
        ),
        const SizedBox(height: OstinatoSpace.smPlus),
        // The task may name the notes.
        if (!c.fromMemory) ...[
          Text(
            lesson.practice.task.of(context),
            key: const Key('practice-task'),
            style: hankenText(size: OstinatoType.smallPlus, height: 1.45),
          ),
          const SizedBox(height: OstinatoSpace.smPlus),
        ],
        StageSafetyLine(c: c),
        // A clapping lesson whose task also has a question part
        // (ear-s1-m03-04, ear-s2-m07-03/04): the drill opens from here.
        // Clapping alone decides the pass.
        if (drill case final d? when idle)
          PracticeDrillButton(
            drill: d,
            lesson: lesson,
            enabled: !mirrorOpening,
          ),
        // The tuning card is for guitar lines; clapping needs none.
        if (idle && showTuningCard) PracticeTuningCard(enabled: !mirrorOpening),
      ],
    );
  }
}
