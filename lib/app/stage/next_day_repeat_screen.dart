import 'dart:async';

import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../bidi_notation.dart';
import '../curriculum/v1_lesson.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../practice/loop/practice_loop_result_flow.dart';
import '../practice/loop/practice_loop_screen.dart';
import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/practice_result_screen.dart';
import '../practice/loop/practice_score.dart';
import '../practice/loop/practice_session_controller.dart';
import '../practice/loop/practice_transport.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/loop/reference_listen_bar.dart';
import '../practice/loop/v1_practice_catalog.dart';
import '../practice/setup/setup_profile_store.dart';
import '../ui_copy.dart';
import 'ghost_policy.dart' show GhostLevel;
import 'next_day_repeat.dart';
import 'stage_body_fit.dart';
import 'stage_copy.dart';

/// Only a measured match of a later day says "without help": what was played on
/// one's own was not heard by anyone, so nothing is said about it.
UiCopy repeatResultCopy(RepeatResult r, {bool withHelp = false}) => switch (r) {
  RepeatResult.matched when withHelp => NextDayRepeatCopy.matched,
  RepeatResult.matched => NextDayRepeatCopy.matchedAlone,
  RepeatResult.notYet => NextDayRepeatCopy.practising,
  RepeatResult.unclear => NextDayRepeatCopy.unclear,
  RepeatResult.onMyOwn => NextDayRepeatCopy.onMyOwn,
};

/// O2-079: the one place of the bar that comes back. The target, the example,
/// two tries with help and the result of a later day without it. It uses the
/// practice screen the lesson uses; the loop it plays in never passes a gate.
class NextDayRepeatScreen extends StatefulWidget {
  const NextDayRepeatScreen({
    super.key,
    required this.lesson,
    required this.score,
    required this.state,
    required this.onChanged,
    required this.progress,
    this.controllerFactory,
    this.setupStore,
    this.beforeStart,
    this.onSessionFinished,
    this.onRunRecorded,
    this.openSetup,
    this.referencePort,
    this.now = DateTime.now,
  });

  final V1Lesson lesson;
  final PracticeScore score;

  /// Has an item of [lesson].
  final RepeatState state;
  final ValueChanged<RepeatState> onChanged;
  final V1PracticeProgress progress;
  final PracticeSessionController Function(
    PracticeScore score,
    PracticeTempo tempo,
    PassCriteria criteria,
  )?
  controllerFactory;
  final SetupProfileStore? setupStore;

  /// Membership of a paid lesson, as on the stage.
  final Future<bool> Function(BuildContext page)? beforeStart;

  /// Listening time for the weekly goal, as after any other run.
  final ValueChanged<PracticeSessionFinished>? onSessionFinished;
  final VoidCallback? onRunRecorded;
  final Future<void> Function(BuildContext context)? openSetup;
  final ReferencePlaybackPort? Function(BuildContext context)? referencePort;
  final DateTime Function() now;

  @override
  State<NextDayRepeatScreen> createState() => _NextDayRepeatScreenState();
}

class _NextDayRepeatScreenState extends State<NextDayRepeatScreen> {
  final ReferenceListenController _listen = ReferenceListenController();
  late RepeatState _state = widget.state;
  NextDayRepeat get _item => _state.item!;
  String get _today => NextDayRepeatPolicy.dayOf(widget.now());
  bool get _due => NextDayRepeatPolicy.due(_item, _today);
  bool _opening = false;

  @override
  void dispose() {
    _listen.dispose();
    super.dispose();
  }

  void _set(RepeatState next) {
    if (identical(next, _state)) return;
    if (mounted) setState(() => _state = next);
    widget.onChanged(next);
  }

  Future<void> _play({required bool unaided}) async {
    if (_opening) return;
    _opening = true;
    try {
      await _listen.stop();
      if (mounted) await _run(unaided: unaided);
    } finally {
      _opening = false;
    }
  }

  /// A run from memory comes straight back here with its answer; one with help
  /// may be repeated from its result page.
  Future<void> _run({required bool unaided}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _RepeatRunScreen(
          host: widget,
          item: _item,
          unaided: unaided,
          onFinished: (e) {
            widget.onSessionFinished?.call(e);
            if (!unaided) {
              return _set(
                NextDayRepeatPolicy.afterRun(
                  _state,
                  e.summary,
                  lessonId: widget.lesson.id,
                  score: widget.score,
                  today: _today,
                ),
              );
            }
            final result =
                NextDayRepeatPolicy.resultOf(
                  e.summary,
                  widget.score,
                  _item.bar,
                ) ??
                RepeatResult.unclear;
            _set(NextDayRepeatPolicy.answered(_state, result, _today));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final item = _item;
    final due = _due;
    final unclear = due && item.answer == RepeatResult.unclear;
    final canTryAlone =
        due ||
        (!item.closed && item.tries.length < NextDayRepeatPolicy.maxTries);
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          key: const Key('repeat-scroll'),
          padding: const EdgeInsets.all(OstinatoSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _RepeatHeader(
                lesson: widget.lesson,
                item: item,
                title: NextDayRepeatCopy.title,
              ),
              const SizedBox(height: OstinatoSpace.md),
              if (due && !unclear)
                Text(
                  uiText(context, NextDayRepeatCopy.dueNow),
                  key: const Key('repeat-due'),
                  style: hankenText(size: OstinatoType.body),
                )
              else if (unclear)
                Semantics(
                  liveRegion: true,
                  container: true,
                  child: Text(
                    uiText(context, NextDayRepeatCopy.unclearHelp),
                    key: const Key('repeat-unclear'),
                    style: hankenText(size: OstinatoType.body),
                  ),
                )
              else ...[
                if (!item.closed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OstinatoSpace.md),
                    child: Text(
                      uiText(context, NextDayRepeatCopy.comesBack),
                      key: const Key('repeat-comes-back'),
                      style: hankenText(size: OstinatoType.body),
                    ),
                  ),
                ReferenceListenBar(
                  controller: _listen,
                  score: widget.score.onlyBar(item.bar),
                  tempoSign: widget.lesson.tempoSign,
                  tempos: [item.bpm],
                  port: widget.referencePort,
                ),
              ],
              const SizedBox(height: OstinatoSpace.md),
              _results(context, item),
              const SizedBox(height: OstinatoSpace.md),
              if (due)
                FilledButton(
                  key: const Key('repeat-play-memory'),
                  onPressed: () => unawaited(_play(unaided: true)),
                  child: Text(
                    uiText(context, NextDayRepeatCopy.playFromMemory),
                    textAlign: TextAlign.center,
                  ),
                )
              else if (!item.closed)
                OutlinedButton(
                  key: const Key('repeat-practise'),
                  onPressed: () => unawaited(_play(unaided: false)),
                  child: Text(
                    uiText(context, NextDayRepeatCopy.practiseBar),
                    textAlign: TextAlign.center,
                  ),
                ),
              if (unclear && widget.openSetup != null) ...[
                const SizedBox(height: OstinatoSpace.sm),
                OutlinedButton(
                  key: const Key('repeat-setup'),
                  onPressed: () => unawaited(widget.openSetup!(context)),
                  child: Text(
                    localized(
                      context,
                      'Check the setup',
                      'Kurulumu kontrol et',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              if (canTryAlone) ...[
                const SizedBox(height: OstinatoSpace.sm),
                TextButton(
                  key: const Key('repeat-alone'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () =>
                      _set(NextDayRepeatPolicy.practisedAlone(_state, _today)),
                  child: Text(
                    uiText(context, NextDayRepeatCopy.practisedAlone),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _results(BuildContext context, NextDayRepeat item) {
    Widget heading(UiCopy copy) => Semantics(
      header: true,
      child: Text(
        uiText(context, copy),
        style: hankenText(size: OstinatoType.body, weight: FontWeight.w600),
      ),
    );
    Widget row(String key, String text) => Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.xs),
      child: Text(
        text,
        key: Key(key),
        style: hankenText(size: OstinatoType.body),
      ),
    );
    String words(RepeatResult? r, {bool withHelp = false}) => uiText(
      context,
      r == null
          ? NextDayRepeatCopy.notPlayed
          : repeatResultCopy(r, withHelp: withHelp),
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(NextDayRepeatCopy.withHelp),
          for (var i = 0; i < NextDayRepeatPolicy.maxTries; i++)
            row(
              'repeat-try-${i + 1}',
              '${uiText(context, NextDayRepeatCopy.attempt, values: {'v0': i + 1})}: '
                  '${words(item.tries.elementAtOrNull(i), withHelp: true)}',
            ),
          const SizedBox(height: OstinatoSpace.md),
          heading(NextDayRepeatCopy.laterDay),
          row('repeat-answer', words(item.answer)),
        ],
      ),
    );
  }
}

class _RepeatHeader extends StatelessWidget {
  const _RepeatHeader({
    required this.lesson,
    required this.item,
    required this.title,
  });

  final V1Lesson lesson;
  final NextDayRepeat item;
  final UiCopy title;

  @override
  Widget build(BuildContext context) => TextRow(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GlassIconButton(
        key: const Key('repeat-back'),
        icon: '‹',
        semanticLabel: localized(context, 'Back', 'Geri'),
        onTap: () => Navigator.of(context).maybePop(),
      ),
      const SizedBox(width: OstinatoSpace.md),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                uiText(context, title),
                key: const Key('repeat-title'),
                style: hankenText(
                  size: OstinatoType.leadPlus,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              lesson.title.of(context),
              key: const Key('repeat-lesson'),
              style: hankenText(size: OstinatoType.body),
            ),
            Text(
              lesson.practice.practiceTempo == null
                  ? uiText(
                      context,
                      NextDayRepeatCopy.targetFree,
                      values: {
                        'v0': V1PracticeCatalog.barNumber(lesson, item.bar),
                      },
                    )
                  : uiText(
                      context,
                      NextDayRepeatCopy.target,
                      values: {
                        'v0': V1PracticeCatalog.barNumber(lesson, item.bar),
                        'v1': ltrNotation(
                          context,
                          lesson.tempoSign('♩=${item.bpm}'),
                        ),
                      },
                    ),
              key: const Key('repeat-target'),
              style: hankenText(size: OstinatoType.body),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The practice screen on the one bar. It stops by itself after the first
/// pass; without help the line and the beat are not drawn.
class _RepeatRunScreen extends StatefulWidget {
  const _RepeatRunScreen({
    required this.host,
    required this.item,
    required this.unaided,
    required this.onFinished,
  });

  final NextDayRepeatScreen host;
  final NextDayRepeat item;
  final bool unaided;
  final ValueChanged<PracticeSessionFinished> onFinished;

  @override
  State<_RepeatRunScreen> createState() => _RepeatRunScreenState();
}

class _RepeatRunScreenState extends State<_RepeatRunScreen> {
  PracticeSessionController? _c;
  bool _stopped = false;
  bool _unverified = false;

  Future<bool> _admit() async {
    setState(() => _unverified = false);
    try {
      return await widget.host.beforeStart!(context);
    } on Object {
      if (mounted) setState(() => _unverified = true);
      return false;
    }
  }

  void _got(PracticeSessionController c) {
    c.fromMemory = widget.unaided;
    // Called while the practice screen is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bar = widget.item.bar;
      _c = c
        ..loopBars = (first: bar, last: bar)
        ..tempo = c.tempo.withBpm(widget.item.bpm)
        ..addListener(_changed);
    });
  }

  /// The first pass is the try; the loop does not go on for another one.
  void _changed() {
    final c = _c;
    if (c == null) return;
    // "Try again" on the result page starts another first pass.
    if (!c.running) _stopped = false;
    // While a run is starting the notes of the last one are still there.
    if (_stopped || c.phase != PracticePhase.running) return;
    final notes = widget.host.score.events
        .where((e) => e.bar == widget.item.bar)
        .length;
    // A note that could not be judged (O2-065) was played too.
    final done =
        c.outcomes.where((o) => o.mark != PracticeMark.pending).length +
        c.notJudged.length;
    if (done < notes) return;
    _stopped = true;
    scheduleMicrotask(() => unawaited(c.stop()));
  }

  void _closed(ResultAction? action) {
    // "Next lesson" does not exist here; every other choice is practice.
    if (action == null && mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _c?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: StageBodyFit(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(OstinatoSpace.lg),
                child: _RepeatHeader(
                  lesson: host.lesson,
                  item: widget.item,
                  title: widget.unaided
                      ? NextDayRepeatCopy.playFromMemory
                      : NextDayRepeatCopy.practiseBar,
                ),
              ),
              if (_unverified)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OstinatoSpace.lg,
                  ),
                  child: Semantics(
                    liveRegion: true,
                    container: true,
                    child: Text(
                      uiText(context, StageCopy.startNotVerified),
                      key: const Key('repeat-start-unverified'),
                      style: hankenText(size: OstinatoType.small),
                    ),
                  ),
                ),
              Expanded(
                key: const Key('repeat-practice-slot'),
                child: PracticeLoopScreen(
                  lesson: host.lesson,
                  progress: host.progress,
                  stageMode: true,
                  tuningCardSeen: true,
                  mirrorCard: false,
                  ghostLevel: widget.unaided ? GhostLevel.independent : null,
                  controllerFactory: host.controllerFactory,
                  setupStore: host.setupStore,
                  beforeStart: host.beforeStart == null ? null : _admit,
                  onController: _got,
                  onSessionFinished: widget.onFinished,
                  onRunRecorded: host.onRunRecorded,
                  resultHost: PracticeResultHost(
                    findNext: () async => false,
                    onClosed: _closed,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
