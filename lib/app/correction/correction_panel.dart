import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../curriculum/v1_lesson.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';
import '../ui_copy.dart';
import 'compared_notes_card.dart';
import 'correction_advice.dart';
import 'correction_copy.dart';
import 'correction_speaker.dart';
import 'correction_text.dart';
import 'heard_wrong_report.dart';
import 'speech_output.dart';

/// The correction on the result of a finished take: the one sentence, said
/// aloud, the notes beside each other and the "heard wrong" copy. It is on the
/// screen only after a take, and leaving it stops the voice, so nothing is
/// spoken while somebody plays. With a screen reader on, nothing is spoken by
/// itself: the sentence is announced by the reader and has a button.
class CorrectionPanel extends StatefulWidget {
  const CorrectionPanel({
    super.key,
    required this.summary,
    required this.score,
    required this.lesson,
    required this.freeTempo,
    required this.output,
  });

  final PracticeRunSummary summary;
  final PracticeScore score;
  final V1Lesson lesson;
  final bool freeTempo;
  final SpeechOutput output;

  @override
  State<CorrectionPanel> createState() => _CorrectionPanelState();
}

class _CorrectionPanelState extends State<CorrectionPanel>
    with WidgetsBindingObserver {
  late final CorrectionSpeaker _speaker = CorrectionSpeaker(
    widget.output,
    onError: (error, stack) => FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    ),
  );
  bool _started = false;
  bool _noVoice = false;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Fault put in on purpose: nothing is said after the take.
    if (MediaQuery.accessibleNavigationOf(context)) unawaited(_say());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_speaker.stop());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_speaker.stop());
    super.dispose();
  }

  Future<void> _say() async {
    final language = Localizations.localeOf(context).toLanguageTag();
    final result = await _speaker.afterTake(
      widget.summary,
      score: widget.score,
      lesson: widget.lesson,
      freeTempo: widget.freeTempo,
      languageTag: language,
      render: (advice) => correctionSentence(context, advice),
    );
    if (mounted && result == SpeechResult.noVoice) {
      setState(() => _noVoice = true);
    }
  }

  Future<void> _report() async {
    await Clipboard.setData(
      ClipboardData(
        text: heardWrongReport(
          widget.summary,
          score: widget.score,
          lessonId: widget.lesson.id,
        ),
      ),
    );
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final advice = adviceFor(
      widget.summary,
      score: widget.score,
      lesson: widget.lesson,
      freeTempo: widget.freeTempo,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (advice != null) ...[
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    correctionSentence(context, advice),
                    key: const Key('correction-sentence'),
                  ),
                ),
                if (_noVoice)
                  Text(uiText(context, CorrectionCopy.noVoice))
                else
                  TextButton(
                    key: const Key('correction-say'),
                    onPressed: () => unawaited(_say()),
                    child: Text(uiText(context, CorrectionCopy.sayAloud)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: OstinatoSpace.md),
        ],
        ComparedNotesCard(summary: widget.summary, score: widget.score),
        TextButton(
          key: const Key('correction-report'),
          onPressed: () => unawaited(_report()),
          child: Text(uiText(context, CorrectionCopy.report)),
        ),
        if (_copied)
          Semantics(
            liveRegion: true,
            child: Text(uiText(context, CorrectionCopy.reportCopied)),
          ),
      ],
    );
  }
}
