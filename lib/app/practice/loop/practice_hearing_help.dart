import 'dart:async';

import 'package:flutter/material.dart';

import '../../account_connection.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../retention/weekly_goal.dart';
import '../../retention/weekly_goal_store.dart';
import '../../stage/stage_copy.dart';
import '../../ui_copy.dart';
import 'hearing_hint.dart';
import 'hearing_hint_copy.dart';
import 'practice_loop_hints.dart';
import 'practice_session_controller.dart';

/// O2-116 S14: what the practice screen offers when it cannot hear. After two
/// unclear results the live card names one reason and one action and offers the
/// way to own practice; that way stops the run (no result, nothing judged) and
/// leaves the line on the screen with the microphone off.
class PracticeHearingHelp extends StatefulWidget {
  const PracticeHearingHelp({
    super.key,
    required this.c,
    required this.course,
    required this.stageMode,
    required this.stopRun,
  });

  final PracticeSessionController c;

  /// The lesson's course (`gtr`), for the learner's own mark.
  final String course;
  final bool stageMode;

  /// Drops the run and closes the microphone; [toSetup] opens the setup after.
  final Future<void> Function({required bool toSetup}) stopRun;

  @override
  State<PracticeHearingHelp> createState() => _PracticeHearingHelpState();
}

class _PracticeHearingHelpState extends State<PracticeHearingHelp> {
  /// OST-078: the hint of the visible card (null while no card shows).
  HearingHint? _hint;

  /// Own practice was chosen, until the next run; [_marked]: and ticked.
  bool _own = false, _marked = false;

  /// The card changes once the run has really stopped: its text says so.
  Future<void> _practiseOwn() async {
    await widget.stopRun(toSetup: false);
    if (!mounted || widget.c.running) return;
    setState(() {
      _own = true;
      _marked = false;
    });
  }

  /// The learner's own word: it counts for the week like a ticked lesson and
  /// never as a run, a result or a pass.
  void _mark() {
    if (_marked) return;
    setState(() => _marked = true);
    recordSelfMarkedPracticeInBackground(
      WeeklyGoalStore(
        accountUserId: AccountScope.maybeOf(context)?.currentUserId,
      ),
      PracticeCourse.forLessonCourse(widget.course),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    if (c.setupCardDue && c.running) {
      // The card keeps the hint it opened with until it closes (no flipping);
      // only "no sound" goes when sound arrives.
      final hint = _hint = practiceSetupCardHint(c, shown: _hint);
      return PracticeSetupCard(
        c: c,
        hint: hint,
        withSetup:
            !widget.stageMode &&
            hearingHintAction(hint) == HearingHintAction.openSetup,
        onStopAndCheckSetup: () => unawaited(widget.stopRun(toSetup: true)),
        onPractiseOwn: () => unawaited(_practiseOwn()),
      );
    }
    _hint = null;
    // Play again ends own practice.
    if (c.running) _own = false;
    return _own ? _ownCard(context) : const SizedBox.shrink();
  }

  Widget _ownCard(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
    child: GlassCard(
      key: const Key('practice-own-card'),
      padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            container: true,
            child: Text(
              uiText(
                context,
                _marked
                    ? NextDayRepeatCopy.onMyOwn
                    : HearingHintCopy.ownPracticeOn,
              ),
              key: const Key('practice-own-text'),
              style: hankenText(size: OstinatoType.small, height: 1.4),
            ),
          ),
          if (!_marked)
            TextButton(
              key: const Key('practice-own-done'),
              style: practiceCardButton,
              onPressed: _mark,
              child: Text(uiText(context, NextDayRepeatCopy.practisedAlone)),
            ),
        ],
      ),
    ),
  );
}
