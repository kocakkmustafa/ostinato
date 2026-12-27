import 'dart:async';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;
import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../bidi_notation.dart';
import '../../curriculum/v1_lesson.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';
import '../own_recording/own_recording_copy.dart';
import '../setup/mic_failure_text.dart';
import 'ghost_screen.dart';
import 'hearing_hint.dart';
import 'hearing_hint_copy.dart';
import 'practice_pause_copy.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'reference_listen.dart';
import 'reference_listen_bar.dart';

/// Space round the scrolling body of the practice screen.
const EdgeInsets practiceBodyPadding = EdgeInsets.fromLTRB(
  OstinatoSpace.lg,
  OstinatoSpace.smPlus,
  OstinatoSpace.lg,
  OstinatoSpace.lg,
);

/// Height of that body when its content is shorter than [viewport].
double practiceBodyMinHeight(double viewport) =>
    (viewport - practiceBodyPadding.vertical).clamp(0.0, double.infinity);

/// The safety / privacy line above Play. Text and meaning unchanged.
class PracticeSafetyLine extends StatelessWidget {
  const PracticeSafetyLine({super.key, required this.c});

  final PracticeSessionController c;

  // With the own-recording setting on, this run IS kept on the device, so
  // the "nothing is recorded" line would be false.
  String _text(BuildContext context) => c.ownRecorder?.enabled ?? false
      ? uiText(context, OwnRecordingCopy.practiceFooterOn)
      : localized(
          context,
          'Stop for pain, numbness or tingling. Audio is held only briefly in working memory while you play; nothing is recorded or sent.',
          'Ağrı, uyuşma ya da karıncalanmada dur. Ses yalnız çalarken kısa süre çalışma belleğinde tutulur; kaydedilmez, gönderilmez.',
        );

  TextStyle _style(BuildContext context) => hankenText(
    size: OstinatoType.caption,
    color: OstinatoPalette.of(context).textMuted,
    height: 1.4,
  );

  /// The height of the line in a box of [width], as [build] draws it.
  double heightAt(BuildContext context, double width) {
    var style = DefaultTextStyle.of(context).style.merge(_style(context));
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      text: TextSpan(text: _text(context), style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) => Text(
    key: const Key('practice-safety-line'),
    _text(context),
    style: _style(context),
  );
}

/// The most the pinned safety line may take of the stage's practice window
/// with large text; a longer one scrolls with the exercise (O2-072, O2-080).
/// Up to 1.3x it is always pinned.
const double pinnedSafetyShare = 1 / 3;

/// Tells the scrolling body of the stage that the safety line stands in it.
class SafetyLineScrolls extends InheritedWidget {
  const SafetyLineScrolls({
    super.key,
    required this.scrolls,
    required super.child,
  });

  final bool scrolls;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<SafetyLineScrolls>()
          ?.scrolls ??
      false;

  @override
  bool updateShouldNotify(SafetyLineScrolls old) => old.scrolls != scrolls;
}

/// The safety line inside the scrolling body of the stage, when it is too long
/// to stay pinned above Play ([pinnedSafetyShare]): right under the task before
/// a run, at the end during one, where it does not push the notes away.
class StageSafetyLine extends StatelessWidget {
  const StageSafetyLine({super.key, required this.c}) : _run = false;
  const StageSafetyLine.atEnd({super.key, required this.c}) : _run = true;

  final PracticeSessionController c;
  final bool _run;

  @override
  Widget build(BuildContext context) =>
      SafetyLineScrolls.of(context) && c.canEditSettings != _run
      ? Padding(
          padding: const EdgeInsets.only(bottom: OstinatoSpace.smPlus),
          child: PracticeSafetyLine(c: c),
        )
      : const SizedBox.shrink();
}

/// The microphone failure text (and its Settings button on the plain screen).
class PracticeFailureText extends StatelessWidget {
  const PracticeFailureText({
    super.key,
    required this.c,
    required this.stageMode,
  });

  final PracticeSessionController c;
  final bool stageMode;

  @override
  Widget build(BuildContext context) {
    final denied = c.failure == 'permission';
    final message = Text(
      denied
          ? uiText(context, HearingHintCopy.permission)
          : micFailureText(context, c.failure),
      key: const Key('practice-failure'),
      style: hankenText(size: OstinatoType.small),
    );
    // One live-region node: the page may have been scrolled away, and a screen
    // reader says by itself that listening stopped. The button is not in it.
    final spoken = Semantics(liveRegion: true, container: true, child: message);
    // OST-078: the permission hint's one button (Settings). A live run has no
    // button (it could not open the setup wizard); in the stage the listening
    // band already carries the way to Settings, so only the plain screen gets
    // it. Whatever is shown here works: `openAppSettings` is the platform call.
    final withAction =
        denied &&
        !stageMode &&
        hearingHintAction(HearingHint.permission) ==
            HearingHintAction.openSettings;
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
      child: withAction
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                spoken,
                TextButton(
                  key: const Key('practice-failure-action'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: OstinatoSpace.sm,
                    ),
                  ),
                  onPressed: () => unawaited(openAppSettings()),
                  child: Text(uiText(context, HearingHintCopy.openSettings)),
                ),
              ],
            )
          : spoken,
    );
  }
}

/// Back button, lesson title and the tempo label.
class PracticeTopBar extends StatelessWidget {
  const PracticeTopBar({
    super.key,
    required this.c,
    required this.lesson,
    required this.freeTempo,
    required this.stageMode,
  });

  final PracticeSessionController c;
  final V1Lesson lesson;
  final bool freeTempo;
  final bool stageMode;

  @override
  Widget build(BuildContext context) {
    final t = c.tempo;
    return TextRow(
      children: [
        if (!stageMode) ...[
          GlassIconButton(
            icon: '‹',
            semanticLabel: localized(context, 'Back', 'Geri'),
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: OstinatoSpace.md),
        ],
        Expanded(
          child: Text(
            lesson.title.of(context),
            style: hankenText(
              size: OstinatoType.leadPlus,
              weight: FontWeight.w600,
            ),
          ),
        ),
        if (!freeTempo)
          Text(
            ltrNotation(context, lesson.tempoSign('♩=${t.bpm}/${t.targetBpm}')),
            key: const Key('practice-tempo-label'),
            style: monoText(size: OstinatoType.caption, letterSpacing: .4),
          ),
      ],
    );
  }
}

/// OST-159: Continue / Start over after a background pause.
class PracticePausedCard extends StatelessWidget {
  const PracticePausedCard({
    super.key,
    required this.onAfterPause,
    this.focusNode,
  });

  final void Function(bool restart) onAfterPause;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            uiText(context, PracticePauseCopy.title),
            key: const Key('practice-paused-note'),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: OstinatoSpace.md),
        FilledButton.icon(
          key: const Key('practice-resume'),
          focusNode: focusNode,
          // OST-173: the card replaces the stop button, so focus would be lost;
          // the primary action takes it when the card opens (presentation only).
          autofocus: true,
          onPressed: () => onAfterPause(false),
          icon: const Icon(Icons.play_arrow),
          label: Text(
            uiText(context, PracticePauseCopy.continueBar),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: OstinatoSpace.sm),
        OutlinedButton.icon(
          key: const Key('practice-restart'),
          onPressed: () => onAfterPause(true),
          icon: const Icon(Icons.restart_alt),
          label: Text(
            uiText(context, PracticePauseCopy.startOver),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

/// The one primary action: Start, Stop, the paused card or the busy row.
class PracticePrimary extends StatefulWidget {
  const PracticePrimary({
    super.key,
    required this.c,
    required this.score,
    required this.tempoSign,
    required this.guides,
    required this.listen,
    required this.stageMode,
    required this.startDisabled,
    this.referenceEnabled = true,
    required this.onStart,
    required this.onAfterPause,
  });

  final PracticeSessionController c;
  final PracticeScore score;

  /// `V1Lesson.tempoSign` of the lesson.
  final String Function(String text) tempoSign;
  final Set<Guide> guides;
  final ReferenceListenController listen;
  final bool stageMode;
  final bool startDisabled;

  /// False while the mirror is opening (the reference audio stays off).
  final bool referenceEnabled;
  final VoidCallback onStart;
  final void Function(bool restart) onAfterPause;

  @override
  State<PracticePrimary> createState() => _PracticePrimaryState();
}

class _PracticePrimaryState extends State<PracticePrimary> {
  /// O2-073: Start, Stop and Continue replace each other. Whoever had the
  /// focus on one of them (keyboard, switch, screen reader) stays on the one
  /// that takes its place instead of being sent somewhere else on the screen.
  final FocusNode _area = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
  );
  final FocusNode _button = FocusNode();
  PracticePhase? _shown;
  bool _keepFocus = false;

  @override
  void dispose() {
    _area.dispose();
    _button.dispose();
    super.dispose();
  }

  void _followFocus(PracticePhase phase) {
    if (_shown != phase) {
      _keepFocus = _keepFocus || _area.hasFocus;
      _shown = phase;
    }
    if (!_keepFocus || phase == PracticePhase.starting) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_keepFocus || _button.context == null) return;
      _keepFocus = false;
      if (ModalRoute.of(context)?.isCurrent ?? true) _button.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    _followFocus(widget.c.phase);
    return Focus(
      focusNode: _area,
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      child: _control(context),
    );
  }

  Widget _control(BuildContext context) {
    final PracticePrimary(
      :c,
      :score,
      :guides,
      :listen,
      :stageMode,
      :startDisabled,
      :referenceEnabled,
      :onStart,
      :onAfterPause,
    ) = widget;
    final phase = c.phase;
    if (phase == PracticePhase.paused) {
      return PracticePausedCard(onAfterPause: onAfterPause, focusNode: _button);
    }
    if (phase == PracticePhase.starting) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: OstinatoSize.icon,
            height: OstinatoSize.icon,
            child: OstinatoBusy(strokeWidth: 2),
          ),
          const SizedBox(width: OstinatoSpace.smPlus),
          Flexible(
            child: Text(
              localized(
                context,
                'Opening the microphone…',
                'Mikrofon açılıyor…',
              ),
            ),
          ),
        ],
      );
    }
    if (phase == PracticePhase.running) {
      return FocusRing(
        borderRadius: OstinatoRadius.all(OstinatoRadius.pill),
        child: FilledButton.icon(
          key: const Key('practice-stop'),
          focusNode: _button,
          onPressed: () => unawaited(c.stop()),
          icon: const Icon(Icons.stop),
          label: Text(
            c.loopBars != null
                ? localized(context, 'Finish', 'Bitir')
                : localized(context, 'Stop', 'Durdur'),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase == PracticePhase.failed && !stageMode)
          PracticeFailureText(c: c, stageMode: stageMode),
        if (!stageMode &&
            (score.hasPitches || score.isRhythmOnly) &&
            guides.contains(Guide.referenceAudio)) ...[
          ReferenceListenBar(
            controller: listen,
            score: score,
            tempoSign: widget.tempoSign,
            tempos: [c.tempo.bpm],
            enabled: referenceEnabled,
          ),
          const SizedBox(height: OstinatoSpace.smPlus),
        ],
        FocusRing(
          borderRadius: OstinatoRadius.all(OstinatoRadius.pill),
          child: FilledButton.icon(
            key: const Key('practice-start'),
            focusNode: _button,
            onPressed: startDisabled ? null : onStart,
            icon: const Icon(Icons.play_arrow),
            label: Text(
              stageMode
                  ? localized(context, 'Play', 'Çal')
                  : localized(context, 'Start', 'Başlat'),
            ),
          ),
        ),
      ],
    );
  }
}
