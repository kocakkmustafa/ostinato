import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:ostinato_audio/ostinato_audio.dart' show AudioRoute;
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../audio/audio_input_controller.dart';
import '../../bidi_notation.dart';
import '../../curriculum/v1_lesson.dart';
import '../../design/ostinato_theme.dart';
import '../../design/widgets.dart';
import '../../drill/drill_copy.dart';
import '../../drill/drill_generator.dart';
import '../../drill/drill_screen.dart';
import '../../tuner/session_tuning_gate.dart';
import '../../tuner/tuner_screen.dart';
import '../../tuner/tunings.dart';
import '../../ostinato_release_policy.dart';
import '../../stage/ghost_policy.dart' show GhostItem, GhostLevel, GhostPolicy;
import '../../stage/ghost_level_copy.dart';
import '../../stage/stage_copy.dart';
import '../../ui_copy.dart';
import '../own_recording/own_recording.dart';
import '../own_recording/own_recording_copy.dart';
import '../own_recording/own_recording_preference.dart';
import '../own_recording/recorder_background_guard.dart';
import '../practice_audio_input.dart';
import '../setup/setup_audio_controller.dart' show RoomNoise, roomNoiseFor;
import '../setup/setup_profile_store.dart';
import '../setup/setup_wizard_screen.dart';
import 'ghost_screen.dart';
import 'ghost_screen_copy.dart';
import 'hearing_hint.dart';
import 'hearing_hint_copy.dart';
import 'listen_try_fix.dart';
import 'listen_try_fix_copy.dart';
import 'metronome_beat_view.dart';
import 'practice_judge.dart';
import 'practice_marks.dart';
import 'practice_outcome.dart';
import 'practice_pause_copy.dart';
import 'practice_progress_store.dart';
import 'practice_result_screen.dart';
import 'practice_rhythm_copy.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_tab_strip.dart';
import 'practice_tempo_ladder.dart';
import 'practice_transport.dart';
import 'practice_visual_theme.dart';
import 'reference_listen.dart';
import 'reference_listen_bar.dart';
import 'tempo_ladder_copy.dart';
import 'v1_practice_catalog.dart';

/// What the practice screen hands back to the lesson list.
enum PracticeExit { closed, openNextLesson }

/// F2.3–F2.5 practice screen (`4-rakip-arayuzleri` §6.5): top bar, mode
/// controls, flowing TAB with a fixed NOW line, visual beat, an always
/// visible microphone strip with ✓/◆/◯ counters, start/stop.
class PracticeLoopScreen extends StatefulWidget {
  const PracticeLoopScreen({
    super.key,
    required this.lesson,
    required this.progress,
    this.hasNextLesson = false,
    this.controllerFactory,
    this.onSessionFinished,
    this.setupStore,
    this.openSetup,
    this.ownRecordingPreference,
    this.seed,
    this.listenTryFixRepeat = ostinatoListenTryFixRepeatOpen,
    this.ghostScreen = ostinatoGhostScreenOpen,
    this.ghostLevel,
    this.suggestionPool = const [],
    this.stageMode = false,
    this.listeningOff = false,
    this.onController,
    this.listenController,
    this.tuningCardSeen = false,
    this.onStarted,
    this.onPreviewChanged,
    this.beforeStart,
    this.onRunRecorded,
  });

  /// OST-UX-05d: called once the finished run's store write is over (done or
  /// failed), so a host can re-read the stored records. Null = nothing.
  final VoidCallback? onRunRecorded;

  /// OST-UX-05c: asked when Play is tapped, before anything starts. False (or
  /// an error) = the run does not begin (fail closed); the stage re-verifies
  /// the membership here. Null = the screen starts at once, as before.
  final Future<bool> Function()? beforeStart;

  /// OST-UX-05b2: stage only. True when the stage already showed the tuning
  /// card in this session (a rebuilt screen must not show it again).
  final bool tuningCardSeen;

  /// OST-UX-05b2: called when Play is tapped (the stage remembers it).
  final VoidCallback? onStarted;

  /// OST-UX-05g3: the Recalling 3 s preview began (true) or ended / was
  /// cancelled (false). null = main behaviour (the stage locks on it).
  final ValueChanged<bool>? onPreviewChanged;

  /// OST-UX-05b: embedded in the stage shell (default false = unchanged).
  /// True: no back button (the stage owns back), the start button reads
  /// "Play", and the reference bar and loop switch are left to the stage's
  /// tool shelf (same controller, same widgets).
  final bool stageMode;

  /// Stage only (OST-UX-05f): the microphone is refused, so the strip says
  /// nothing is measured instead of showing the check / diamond / circle
  /// counters. False (the default) leaves the old strip exactly as it is.
  final bool listeningOff;

  /// OST-UX-05b: called once with the session controller (the stage reads
  /// the run state and the beat from it). Default null = nothing happens.
  final void Function(PracticeSessionController controller)? onController;

  /// OST-UX-05b: a reference-listen controller owned by the caller, shared
  /// with the stage's shelf; null = the screen owns its own (as before).
  final ReferenceListenController? listenController;

  final V1Lesson lesson;

  /// F4.2 results (latency per route); defaults to the device store.
  final SetupProfileStore? setupStore;

  /// Opens the setup wizard at a step; tests replace it.
  final Future<void> Function(BuildContext context, SetupStep start)? openSetup;

  /// "Session finished" for retention (weekly goal / streak). Fired once per
  /// run that has a summary, before the result screen opens.
  final void Function(PracticeSessionFinished event)? onSessionFinished;
  final V1PracticeProgress progress;
  final bool hasNextLesson;

  /// FK2 setting; defaults to the device file (off unless turned on).
  final OwnRecordingPreference? ownRecordingPreference;

  /// Fixes generated clapping lines (tests); null = a fresh draw.
  final int? seed;

  /// OST-P0-06: the one-correction card, stepped repeat and next exercise on
  /// the result (release policy flag, default closed). False = the result is
  /// exactly as before.
  final bool listenTryFixRepeat;

  /// OST-P0-07: the ghost-screen switch and fading guides (release policy
  /// flag, default closed). False = no new widget, no new text; every guide
  /// is drawn as before.
  final bool ghostScreen;

  /// OST-UX-05g2: the stage's chosen help level (null = off, the screen is
  /// exactly as before). Applies the help matrix to the written line / tab
  /// (one strip) and the visual beat only; nothing is stored or counted here.
  final GhostLevel? ghostLevel;

  /// Lessons a "next exercise" may be taken from (the open course).
  final List<V1Lesson> suggestionPool;

  /// Tests inject a controller on a fake channel.
  final PracticeSessionController Function(
    PracticeScore score,
    PracticeTempo tempo,
    PassCriteria criteria,
  )?
  controllerFactory;

  @override
  State<PracticeLoopScreen> createState() => _PracticeLoopScreenState();
}

class _PracticeLoopScreenState extends State<PracticeLoopScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// Lessons with generated clapping lines draw new lines each time the
  /// screen opens; written lines ignore the seed.
  late final PracticeScore _score = V1PracticeCatalog.scoreOf(
    widget.lesson,
    seed: widget.seed ?? DateTime.now().microsecondsSinceEpoch,
  )!;
  late final V1Tempo? _tempo = widget.lesson.practice.practiceTempo;
  late final bool _freeTempo = _tempo == null;
  late final PracticeTempo _initialTempo = _freeTempo
      ? PracticeTempo(openBpm: 60, targetBpm: 60)
      : PracticeTempo(openBpm: _tempo!.open, targetBpm: _tempo.target);
  late final PassCriteria _criteria = PassCriteria.forLesson(
    widget.lesson,
    score: _score,
  );

  /// FK6: per lesson session, never stored; starts at the current tempo.
  late final TempoLadder _ladder = TempoLadder.forLesson(
    freeTempo: _freeTempo,
    tempo: _initialTempo,
  );
  late final SetupProfileStore _setup =
      widget.setupStore ?? FileSetupProfileStore.device;
  SetupProfile? _profile;
  late bool _ranOnce = widget.tuningCardSeen;
  AudioInputController? _ownedAudio;
  OwnRecorder? _ownedRecorder;
  RecorderBackgroundGuard? _guard;
  late final PracticeSessionController _c = _createController();
  late final Ticker _ticker = createTicker((_) => _c.tick());
  // OST-UX-05h1: the stage's failure text sits at the top of the body; a new
  // failure scrolls the body back to it.
  final ScrollController _bodyScroll = ScrollController();
  bool _failureSeen = false;

  /// The run whose result screen was opened: each run's result opens once,
  /// so a setting changed after it (tempo, loop) never reopens it.
  PracticeRunSummary? _resultShownFor;

  /// OST-P0-06: the tempo at which the current correction started, so the
  /// repeat steps keep climbing; in memory only, never stored.
  int? _fixAnchorBpm;

  /// OST-P0-07: the player's switch (off until turned on) and the in-memory
  /// level; never stored.
  bool _ghostOn = false;
  GhostState _ghost = const GhostState();

  /// The guides drawn now: all of them unless the ghost screen is on.
  Set<Guide> get _guides {
    if (widget.ghostScreen && _ghostOn) {
      return GhostScreenPolicy.visible(_ghost);
    }
    final level = widget.ghostLevel;
    // Rhythm-only lines never enter the Ghost (ADR 2026-11-12).
    if (level == null || _score.isRhythmOnly) {
      return Set.of(Guide.values);
    }
    final items = GhostPolicy.itemsFor(level);
    return <Guide>{
      Guide.referenceAudio,
      if (items.contains(GhostItem.notation) || items.contains(GhostItem.tab))
        Guide.notation,
      if (items.contains(GhostItem.beat)) Guide.beatVisual,
    };
  }

  /// The stage's help level hides the line (no "Show guides" switch exists
  /// there, so the older hidden-line text would promise something absent).
  bool get _stepHidesLine =>
      widget.ghostLevel != null &&
      !_score.isRhythmOnly &&
      !(widget.ghostScreen && _ghostOn) &&
      !_previewing &&
      !_guides.contains(Guide.notation);

  /// OST-UX-05g3: the Learning step's note-name label above each mark.
  bool get _showNoteNames =>
      widget.ghostLevel == GhostLevel.learn &&
      !_score.isRhythmOnly &&
      !(widget.ghostScreen && _ghostOn);

  /// OST-UX-05g3: Recalling shows the hidden line for a fixed 3 s after Start.
  bool get _previewWanted =>
      widget.ghostLevel == GhostLevel.recall &&
      !_score.isRhythmOnly &&
      !(widget.ghostScreen && _ghostOn);

  bool _previewing = false;
  Timer? _previewTimer;

  void _setPreviewing(bool v) {
    if (_previewing == v) return;
    setState(() => _previewing = v);
    widget.onPreviewChanged?.call(v);
  }

  /// The app left the foreground: the preview is cancelled and no run starts.
  /// A run in progress PAUSES (OST-159, H-15): the microphone does not listen
  /// in the background. On `inactive` (notification shade, incoming call) the
  /// audio layer closes capture itself; the controller reads that stop as a
  /// pause too, never as a failure. (The microphone permission dialog is the
  /// audio layer's own exception: it keeps capture while asking.)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_c.pauseForBackground());
    }
    if (state == AppLifecycleState.resumed || !_previewing) return;
    _previewTimer?.cancel();
    _previewTimer = null;
    _setPreviewing(false);
  }

  /// FK1 "Listen first"; never sounds while the microphone runs.
  late final ReferenceListenController _listen =
      widget.listenController ?? ReferenceListenController();

  /// The lesson's on-screen drill, when this build can generate it.
  late final V1Drill? _drill = switch (widget.lesson.practice.anyDrill) {
    final d? when supportsDrill(d) => d,
    _ => null,
  };

  PracticeSessionController _createController() {
    final factory = widget.controllerFactory;
    if (factory != null) return factory(_score, _initialTempo, _criteria);
    final audio = _ownedAudio = createPracticeAudioInput(
      // Debug fake microphone only (`--dart-define=OSTINATO_FAKE_MIC`).
      lesson: () => (
        score: _score,
        countInBeats: _c.plan?.countInBeats ?? _score.beatsPerBar,
        loop: _c.loopRange,
        heldMidi: _c.heldEvent == null
            ? null
            : _score.events[_c.heldEvent!].midi,
      ),
    );
    return PracticeSessionController(
      score: _score,
      tempo: _initialTempo,
      audio: audio,
      freeTempo: _freeTempo,
      criteria: _criteria,
      setup: _setup,
      ownRecorder: _ownedRecorder = OwnRecorder(),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_changed);
    final ownTake = _c.ownRecorder;
    if (ownTake != null) _guard = RecorderBackgroundGuard(ownTake)..attach();
    widget.onController?.call(_c);
    unawaited(_loadProfile());
    unawaited(_prepareOwnRecording());
  }

  /// FK2: sweep takes a crash may have left, then follow the setting.
  Future<void> _prepareOwnRecording() async {
    final recorder = _c.ownRecorder;
    if (recorder == null) return;
    await recorder.sweep();
    final on =
        await (widget.ownRecordingPreference ??
                const FileOwnRecordingPreference())
            .read();
    if (mounted) setState(() => recorder.enabled = on);
  }

  Future<void> _loadProfile() async {
    SetupProfile? p;
    try {
      p = await _setup.load();
    } on Object {
      p = null;
    }
    if (mounted) setState(() => _profile = p);
  }

  /// Timing is judged and shown: the run's own route when a run exists,
  /// otherwise the last measured route of this phone.
  bool get _timingReady {
    // Free tempo has no click, so timing is never judged: nothing to ask.
    if (_freeTempo) return true;
    if (_c.timeline != null) return _c.timingCalibrated;
    final p = _profile;
    return p != null && p.latencyFor(p.lastRoute) != null;
  }

  Future<void> _openSetup(SetupStep start) async {
    if (_c.running) return;
    final open = widget.openSetup;
    if (open != null) {
      await open(context, start);
    } else {
      await openSetupWizard(context, start: start, store: _setup);
    }
    if (mounted) await _loadProfile();
  }

  void _changed() {
    if (!mounted) return;
    final running = _c.running;
    if (running && !_ticker.isActive) _ticker.start();
    if (!running && _ticker.isActive) _ticker.stop();
    final summary = _c.summary;
    if (_c.phase == PracticePhase.finished &&
        summary != null &&
        !identical(summary, _resultShownFor)) {
      _resultShownFor = summary;
      unawaited(_showResult());
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bodyScroll.dispose();
    _previewTimer?.cancel();
    _c.removeListener(_changed);
    _guard?.detach();
    if (widget.listenController == null) _listen.dispose();
    _ticker.dispose();
    unawaited(_c.stop());
    _c.dispose();
    _ownedRecorder?.dispose();
    unawaited(_ownedAudio?.dispose());
    super.dispose();
  }

  Future<void> _showResult() async {
    final summary = _c.summary;
    if (summary == null) return;
    widget.onSessionFinished?.call(
      PracticeSessionFinished(
        lessonId: widget.lesson.id,
        course: widget.lesson.course == 'ear' ? 'ear' : 'guitar',
        activeDuration: _c.activeDuration,
        heardEvents: summary.correct + summary.different,
        summary: summary,
      ),
    );
    V1PracticeRecord? record;
    var newlyPassed = false;
    try {
      final before = (await widget.progress.load())[widget.lesson.id];
      record = await widget.progress.recordRun(widget.lesson.id, summary);
      newlyPassed = record.passed && !(before?.passed ?? false);
    } on Object {
      record = null;
    }
    widget.onRunRecorded?.call();
    if (!mounted) return;
    // FK6: the next run's tempo is set before the result opens, so the
    // result screen states exactly what the next run will be.
    final ladder = _ladder.afterRun(summary);
    _c.tempo = TempoLadder.apply(ladder, _c.tempo);
    if (widget.ghostScreen && _ghostOn) {
      // A pure read of the run; the anchor and pool are not used here.
      final read = ListenTryFix.of(
        summary,
        lesson: widget.lesson,
        freeTempo: _freeTempo,
      );
      setState(
        () => _ghost = GhostScreenPolicy.afterAttempt(
          _ghost,
          GhostScreenPolicy.classifyRun(summary, read),
        ),
      );
    }
    ListenTryFixResult? fix;
    if (widget.listenTryFixRepeat) {
      fix = ListenTryFix.of(
        summary,
        lesson: widget.lesson,
        freeTempo: _freeTempo,
        anchorBpm: _fixAnchorBpm,
        pool: widget.suggestionPool,
      );
      _fixAnchorBpm = switch (fix) {
        FixCorrection() => _fixAnchorBpm ?? summary.bpm,
        FixClear(:final nextBpm) => nextBpm == null ? null : _fixAnchorBpm,
        FixUnmeasured() || FixNoClearDifference() => _fixAnchorBpm,
      };
    }
    final action = await Navigator.of(context).push<ResultAction>(
      MaterialPageRoute(
        builder: (_) => PracticeResultScreen(
          lesson: widget.lesson,
          score: _score,
          summary: summary,
          progressSaved: record != null,
          nextLessonOpened: newlyPassed && widget.hasNextLesson,
          hasNextLesson: widget.hasNextLesson,
          ownRecorder: _c.ownRecorder,
          ladder: ladder,
          fix: fix,
          stage: widget.stageMode,
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case ResultActionNextLesson():
        Navigator.of(context).pop(PracticeExit.openNextLesson);
      case ResultActionLoop(:final first, :final last, :final slower):
        _c.loopBars = (first: first, last: last);
        if (slower) {
          _c.tempo = _c.tempo.withBpm(
            (_c.tempo.targetBpm * .7).round().clamp(
              PracticeTempo.minBpm(_c.tempo.targetBpm),
              _c.tempo.bpm,
            ),
          );
        }
      case ResultActionRepeat(:final bpm, :final first, :final last):
        _c.loopBars = first == null || last == null
            ? null
            : (first: first, last: last);
        _c.waitMode = false;
        _c.tempo = _c.tempo.withBpm(bpm);
      case ResultActionRaiseTempo():
        // The ladder already raised it: never two steps for one run.
        if (ladder is! TempoLadderStepped) _c.tempo = _c.tempo.stepped(5);
      case ResultActionCheckSetup():
        await _openSetup(SetupStep.placement);
      case ResultActionPerformance():
        _c.loopBars = null;
        _c.waitMode = false;
        _c.tempo = _c.tempo.withBpm(_c.tempo.targetBpm);
      case ResultActionRetry() || null:
        break;
    }
  }

  bool _starting = false;

  void _start() {
    if (_previewing) return; // second tap during the 3 s preview
    final guard = widget.beforeStart;
    if (guard == null) {
      _beginOrPreview();
      return;
    }
    if (_starting) return; // a second tap while the guard is being asked
    _starting = true;
    unawaited(() async {
      var ok = false;
      try {
        ok = await guard();
      } on Object {
        ok = false;
      }
      _starting = false;
      if (ok && mounted) _beginOrPreview();
    }());
  }

  void _beginOrPreview() {
    if (!_previewWanted) {
      _begin(); // exactly main's path
      return;
    }
    // The guard answered while the app is in the background: no preview and
    // no run (Recalling only).
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    _setPreviewing(true);
    _previewTimer = Timer(const Duration(seconds: 3), () {
      _previewTimer = null;
      if (!mounted) return;
      final life = WidgetsBinding.instance.lifecycleState;
      final foreground = life == null || life == AppLifecycleState.resumed;
      _setPreviewing(false);
      if (foreground) _begin();
    });
  }

  // True from `_begin` until the capture start (permission dialog included)
  // returns: a tap in that window must not run `_begin` a second time.
  bool _beginning = false;

  void _begin() {
    if (_beginning) return;
    _beginning = true;
    _ranOnce = true;
    widget.onStarted?.call();
    unawaited(() async {
      try {
        // Output and input never share the session: release the reference
        // before the capture action reads the native all-clear.
        if (_listen.busy) await _listen.stop();
        if (!mounted) return;
        await startPracticeCapture(
          context,
          (action) => _c.start(captureAction: action),
        );
      } finally {
        _beginning = false;
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final lesson = widget.lesson;
    final failed = _c.phase == PracticePhase.failed;
    if (widget.stageMode && failed && !_failureSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _bodyScroll.hasClients) _bodyScroll.jumpTo(0);
      });
    }
    _failureSeen = failed;
    // The card keeps the hint it opened with until it closes, so the text
    // (and its live-region announcement) does not flip while the run goes on.
    if (!(_c.hearing.setupCardDue && _c.running)) _cardHint = null;
    final scroll = LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        // Stage only: the normal screen keeps the default (primary) controller.
        controller: widget.stageMode ? _bodyScroll : null,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (box.maxHeight - 26).clamp(0.0, double.infinity),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.stageMode && _c.phase == PracticePhase.failed)
                _failureText(context),
              _topBar(context, lesson),
              const SizedBox(height: 10),
              Text(
                lesson.practice.task.of(context),
                style: hankenText(size: 13.5, height: 1.45),
              ),
              const SizedBox(height: 10),
              // A clapping lesson whose task also has a question part
              // (ear-s1-m03-04, ear-s2-m07-03/04): the drill opens from
              // here. Clapping alone decides the pass.
              if (_drill case final drill? when _c.phase == PracticePhase.idle)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton.icon(
                    key: const Key('practice-drill'),
                    icon: const Icon(Icons.quiz_outlined),
                    label: Text(
                      uiText(
                        context,
                        DrillCopy.start,
                        values: {'v0': drill.count},
                      ),
                    ),
                    onPressed: () {
                      final title = lesson.title.of(context);
                      Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => DrillScreen(
                            drill: drill,
                            title: title,
                            lessonId: widget.lesson.id,
                            course: widget.lesson.course,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              // The tuning card is for guitar lines; clapping needs none.
              if (!_ranOnce &&
                  _c.phase == PracticePhase.idle &&
                  widget.lesson.course == 'gtr')
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  // Contract §5 rule 2: tuning at session start. The
                  // card never blocks ([Continue anyway]).
                  child: SessionTuningGateCard(
                    preset: TuningPresets.guitarStandard,
                    onTune: (context) => openTuner(
                      context,
                      controller: debugFakeTunerController(
                        TuningPresets.guitarStandard,
                      ),
                    ),
                  ),
                ),
              if (_c.canEditSettings) _settings(context),
              if (_c.hearing.setupCardDue && _c.running) _setupCard(context),
              if (widget.ghostScreen) _ghostPanel(context),
              _stripArea(context),
              if (_c.heldEvent != null) _waitHelp(context),
              const SizedBox(height: 10),
              _micStrip(context),
              if (!widget.stageMode) ...[
                const SizedBox(height: 12),
                _primary(context),
              ],
              if (!widget.stageMode) ...[
                const SizedBox(height: 10),
                _safetyLine(context),
              ],
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        // OST-UX-05b2: in the stage the Play button is a fixed area under the
        // scrolling body, so it is on the first screen at every size.
        child: widget.stageMode
            ? LayoutBuilder(
                builder: (context, box) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: scroll),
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
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _safetyLine(context),
                            const SizedBox(height: 4),
                            _primary(context),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : scroll,
      ),
    );
  }

  /// The safety / privacy line. Scrolling body in the normal screen; fixed
  /// above Play in the stage (OST-UX-05h1). Text and meaning unchanged.
  Widget _safetyLine(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    // With the own-recording setting on, this run IS kept on the device, so
    // the "nothing is recorded" line would be false.
    return Text(
      _c.ownRecorder?.enabled ?? false
          ? uiText(context, OwnRecordingCopy.practiceFooterOn)
          : localized(
              context,
              'Stop for pain, numbness or tingling. Audio stays in memory on this device; nothing is recorded or sent.',
              'Ağrı, uyuşma ya da karıncalanmada dur. Ses yalnız bu cihazın belleğinde kalır; kaydedilmez, gönderilmez.',
            ),
      style: hankenText(size: 11.5, color: palette.textMuted, height: 1.4),
    );
  }

  /// The microphone failure text. In the stage it sits at the top of the
  /// scrolling body (OST-UX-05h1) so the fixed area stays safety line + Play.
  Widget _failureText(BuildContext context) {
    final denied = _c.failure == 'permission';
    final message = Text(
      denied
          ? uiText(context, HearingHintCopy.permission)
          : localized(
              context,
              'The microphone stopped (the input changed or another app took it). Start again.',
              'Mikrofon durdu (giriş değişti ya da başka bir uygulama aldı). Yeniden başlat.',
            ),
      key: const Key('practice-failure'),
      style: hankenText(size: 13),
    );
    // OST-078: the permission hint's one button (Settings). A live run has no
    // button (it could not open the setup wizard); in the stage the listening
    // band already carries the way to Settings, so only the plain screen gets
    // it. Whatever is shown here works: `openAppSettings` is the platform call.
    final withAction =
        denied &&
        !widget.stageMode &&
        hearingHintAction(HearingHint.permission) ==
            HearingHintAction.openSettings;
    final text = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: withAction
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                message,
                TextButton(
                  key: const Key('practice-failure-action'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => unawaited(openAppSettings()),
                  child: Text(uiText(context, HearingHintCopy.openSettings)),
                ),
              ],
            )
          : message,
    );
    // Stage: one live-region node (the body may have been scrolled away).
    return widget.stageMode
        ? Semantics(liveRegion: true, container: true, child: text)
        : text;
  }

  Widget _topBar(BuildContext context, V1Lesson lesson) {
    final t = _c.tempo;
    return Row(
      children: [
        if (!widget.stageMode) ...[
          GlassIconButton(
            icon: '‹',
            semanticLabel: localized(context, 'Back', 'Geri'),
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            lesson.title.of(context),
            style: hankenText(size: 17, weight: FontWeight.w600),
          ),
        ),
        if (!_freeTempo)
          Text(
            ltrNotation(context, '♩=${t.bpm}/${t.targetBpm}'),
            key: const Key('practice-tempo-label'),
            style: monoText(size: 12, letterSpacing: .4),
          ),
      ],
    );
  }

  Widget _settings(BuildContext context) {
    final t = _c.tempo;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_freeTempo) ...[
            Text(
              localized(
                context,
                'Tempo ♩={v0} · {v1} of the target {v2}',
                'Tempo ♩={v0} · hedef {v2} temposunun {v1}',
                values: {
                  'v0': t.bpm,
                  'v1': appPercent(context, t.percent / 100),
                  'v2': t.targetBpm,
                },
              ),
              style: hankenText(size: 13),
            ),
            Row(
              children: [
                IconButton(
                  key: const Key('practice-tempo-down'),
                  tooltip: localized(context, 'Slower', 'Daha yavaş'),
                  onPressed: () => _c.tempo = t.stepped(-5),
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  // DEN-AE-11: spoken name "Tempo" and the BPM number as the
                  // value (the default would read a percentage of the range).
                  child: MergeSemantics(
                    child: Semantics(
                      label: localized(context, 'Tempo', 'Tempo'),
                      child: Slider(
                        key: const Key('practice-tempo-slider'),
                        min: PracticeTempo.minBpm(t.targetBpm).toDouble(),
                        max: PracticeTempo.maxBpm(t.targetBpm).toDouble(),
                        value: t.bpm.toDouble(),
                        label: ltrNotation(context, '♩=${t.bpm}'),
                        semanticFormatterCallback: (v) => '${v.round()}',
                        onChanged: (v) => _c.tempo = t.withBpm(v.round()),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('practice-tempo-up'),
                  tooltip: localized(context, 'Faster', 'Daha hızlı'),
                  onPressed: () => _c.tempo = t.stepped(5),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (_ladder.available)
              SwitchListTile(
                key: const Key('practice-tempo-ladder'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  uiText(
                    context,
                    _ladder.enabled
                        ? TempoLadderCopy.switchOn
                        : TempoLadderCopy.switchOff,
                  ),
                ),
                subtitle: _ladder.enabled
                    ? Text(
                        uiText(
                          context,
                          TempoLadderCopy.switchHint,
                          values: {'v0': _ladder.step, 'v1': t.targetBpm},
                        ),
                        key: const Key('practice-tempo-ladder-hint'),
                      )
                    : null,
                value: _ladder.enabled,
                onChanged: (v) => setState(() => _ladder.enabled = v),
              ),
          ],
          SwitchListTile(
            key: const Key('practice-wait-mode'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              _c.waitMode
                  ? localized(context, 'Wait for me: On', 'Beni bekle: Açık')
                  : localized(
                      context,
                      'Wait for me: Off',
                      'Beni bekle: Kapalı',
                    ),
            ),
            value: _c.waitMode,
            onChanged: _freeTempo ? null : (v) => _c.waitMode = v,
          ),
          if (!_freeTempo)
            SwitchListTile(
              key: const Key('practice-metronome-sound'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                _c.metronomeSound
                    ? localized(context, 'Click sound: On', 'Klik sesi: Açık')
                    : localized(
                        context,
                        'Click sound: Off',
                        'Klik sesi: Kapalı',
                      ),
              ),
              value: _c.metronomeSound,
              onChanged: (v) => _c.metronomeSound = v,
            ),
          if (_score.barCount > 1 && !widget.stageMode) _loopControl(context),
        ],
      ),
    );
  }

  Widget _loopControl(BuildContext context) {
    final loop = _c.loopBars;
    final bars = _score.barCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('practice-loop'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            loop == null
                ? localized(context, 'Loop: Off', 'Döngü: Kapalı')
                : localized(
                    context,
                    'Loop: bars {v0}–{v1}',
                    'Döngü: {v0}–{v1}. ölçüler',
                    values: {'v0': loop.first + 1, 'v1': loop.last + 1},
                  ),
          ),
          value: loop != null,
          onChanged: (v) =>
              _c.loopBars = v ? (first: 0, last: bars > 1 ? 1 : 0) : null,
        ),
        if (loop != null)
          // DEN-AE-11: each thumb is its own accessibility node, so the name
          // goes into the spoken value ("Loop 2" / "Loop 4"), not only on a
          // wrapper.
          Semantics(
            label: uiText(context, StageCopy.loop),
            child: RangeSlider(
              key: const Key('practice-loop-range'),
              min: 0,
              max: (bars - 1).toDouble(),
              divisions: bars - 1,
              values: RangeValues(loop.first.toDouble(), loop.last.toDouble()),
              semanticFormatterCallback: (v) =>
                  '${uiText(context, StageCopy.loop)} ${v.round() + 1}',
              onChanged: (v) =>
                  _c.loopBars = (first: v.start.round(), last: v.end.round()),
            ),
          ),
      ],
    );
  }

  Widget _stripArea(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_c.plan != null &&
                  _c.timeline != null &&
                  !_guides.contains(Guide.beatVisual))
                const SizedBox.shrink()
              else if (_c.plan != null && _c.timeline != null)
                MetronomeBeatView(
                  state: _c.beat,
                  beatsPerBar: _score.beatsPerBar,
                )
              else
                // Natural width while it fits (7:5 against the badge, the
                // widths main gave them at 360 px); wraps instead of
                // overflowing at large text scales.
                Flexible(
                  flex: 7,
                  child: Text(
                    localized(context, 'Metronome ready', 'Metronom hazır'),
                    style: monoText(size: 11, color: palette.textMuted),
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _timingReady
                      ? const SizedBox.shrink()
                      : Tooltip(
                          message: localized(
                            context,
                            'Timing is shown only after latency calibration.',
                            'Zamanlama yalnız gecikme kalibrasyonundan sonra gösterilir.',
                          ),
                          // OST-274: halka metni örtmesin; içerik yerinde.
                          child: FocusBleed(
                            child: FocusRing(
                              child: InkWell(
                                onTap: _c.running
                                    ? null
                                    : () => unawaited(
                                        _openSetup(SetupStep.latency),
                                      ),
                                // DEN-AE-12: the text stays as it is; only the
                                // touch area grows to 48 dp (Android) / 44 pt (iOS).
                                child: FocusBleed.inset(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    child: Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      widthFactor: 1,
                                      child: Text(
                                        localized(
                                          context,
                                          'Calibrate for timing',
                                          'Zamanlama için kalibrasyon yap',
                                        ),
                                        key: const Key(
                                          'practice-calibration-badge',
                                        ),
                                        textAlign: TextAlign.end,
                                        style: monoText(
                                          size: 10,
                                          color: palette.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_stepHidesLine)
            // 05h-3: yer tutucu dekoratiftir; ekran okuyucu bos alani hicbir
            // sey olarak okumaz (gorsel olarak da bos). Basamak durumu ayri
            // etiketli Hayalet kontrolunden okunur.
            const ExcludeSemantics(
              child: SizedBox(key: Key('ghost-step-line-hidden'), height: 190),
            )
          else if (!_guides.contains(Guide.notation) && !_previewing)
            Container(
              key: const Key('ghost-line-hidden'),
              height: 190,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(16),
              child: Text(
                uiText(context, GhostScreenCopy.hiddenLine),
                textAlign: TextAlign.center,
                style: hankenText(size: 13, color: palette.textMuted),
              ),
            )
          else
            SizedBox(
              height: 190,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PracticeTabStrip(
                  score: _score,
                  displayBeat: _c.displayBeat,
                  marks: _c.marks,
                  heldEvent: _c.heldEvent,
                  loop: _c.loopRange,
                  // A rhythm-only line is one lane of strokes, not six strings.
                  guitar: !_score.isRhythmOnly,
                  showNoteNames: _showNoteNames,
                ),
              ),
            ),
          // Fixed height while the Recalling step is on, so the preview text
          // coming and going does not move what is below.
          if (_previewWanted)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 26),
              child: _previewing
                  ? Semantics(
                      key: const Key('practice-preview-note'),
                      liveRegion: true,
                      label: uiText(context, GhostLevelCopy.preStartPreview),
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            uiText(context, GhostLevelCopy.preStartPreview),
                            style: hankenText(
                              size: 13,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
        ],
      ),
    );
  }

  String _stageName(BuildContext context, GhostStage stage) =>
      uiText(context, switch (stage) {
        GhostStage.learn => GhostScreenCopy.learn,
        GhostStage.reinforce => GhostScreenCopy.reinforce,
        GhostStage.recall => GhostScreenCopy.recall,
        GhostStage.independent => GhostScreenCopy.independent,
      });

  /// OST-P0-07 controls: every one is a labelled button/switch (>= 48 dp,
  /// focusable); none depends on colour or a gesture. Start/stop are not in
  /// here and never hidden.
  Widget _ghostPanel(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final sized = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    final status = uiText(
      context,
      GhostScreenCopy.status,
      values: {'v0': _stageName(context, _ghost.stage)},
    );
    final done = _ghost.completion;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const Key('ghost-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              uiText(context, GhostScreenCopy.toggle),
              style: hankenText(size: 13),
            ),
            value: _ghostOn,
            onChanged: (v) => setState(() => _ghostOn = v),
          ),
          if (_ghostOn) ...[
            Semantics(
              liveRegion: true,
              label: status,
              child: ExcludeSemantics(
                child: Text(
                  status,
                  key: const Key('ghost-status'),
                  style: monoText(size: 11, color: palette.textMuted),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  key: const Key('ghost-show'),
                  style: sized,
                  onPressed: () => setState(
                    () => _ghost = GhostScreenPolicy.setShowAll(
                      _ghost,
                      !_ghost.showAll,
                    ),
                  ),
                  child: Text(
                    uiText(
                      context,
                      _ghost.showAll
                          ? GhostScreenCopy.hideAgain
                          : GhostScreenCopy.showGuides,
                    ),
                  ),
                ),
                if (_ghost.stage != GhostStage.learn)
                  TextButton(
                    key: const Key('ghost-back'),
                    style: sized,
                    onPressed: () => setState(
                      () => _ghost = GhostScreenPolicy.stepBack(_ghost),
                    ),
                    child: Text(uiText(context, GhostScreenCopy.moreGuides)),
                  ),
              ],
            ),
            if (done != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  uiText(context, switch (done) {
                    GhostCompletion.measuredClear =>
                      GhostScreenCopy.independentDone,
                    GhostCompletion.measuredNotClear =>
                      ListenTryFixCopy.noClearDifference,
                    GhostCompletion.unmeasured =>
                      ListenTryFixCopy.couldNotMeasure,
                  }),
                  key: const Key('ghost-completion'),
                  style: hankenText(size: 13),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _waitHelp(BuildContext context) {
    final stage = _c.waitStage;
    if (stage == WaitStage.listening) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          localized(
            context,
            'Listening for this note…',
            'Bu notayı dinliyorum…',
          ),
          style: hankenText(size: 13),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GlassCard(
        key: const Key('practice-wait-hint'),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localized(
                context,
                "I couldn't hear this note. Play it a little stronger and on its own.",
                'Bu notayı duyamadım. Biraz daha güçlü ve tek başına çal.',
              ),
              style: hankenText(size: 13),
            ),
            if (stage == WaitStage.actions)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    key: const Key('practice-wait-skip'),
                    onPressed: _c.skipHeld,
                    child: Text(localized(context, 'Skip', 'Atla')),
                  ),
                  TextButton(
                    key: const Key('practice-wait-listen'),
                    onPressed: () => unawaited(_c.listenHeld()),
                    child: Text(
                      localized(
                        context,
                        'Listen to this note',
                        'Bu notayı dinle',
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// The hint the visible setup card opened with (null while no card shows).
  HearingHint? _cardHint;

  /// The room as the hint logic needs it; `unknown` until the count-in ended.
  HearingRoom get _hintRoom {
    final floor = _c.hearing.roomFloorDb;
    if (floor == null) return HearingRoom.unknown;
    return roomNoiseFor(floor) == RoomNoise.quiet
        ? HearingRoom.quiet
        : HearingRoom.noisy;
  }

  /// OST-150: a setup stop is under way (a second tap must not open a second
  /// wizard).
  bool _settingUp = false;

  /// OST-150: the live card's button. The run STOPS and is reset (no summary,
  /// no result page, no weekly credit; the microphone closes because the
  /// wizard needs it), the wizard opens at its room step, and back here Play
  /// starts a fresh run.
  Future<void> _stopAndCheckSetup() async {
    if (_settingUp) return;
    // Play is off for the whole stop (the microphone is still closing).
    setState(() => _settingUp = true);
    try {
      await _c.stopForSetup();
      if (!mounted) return;
      setState(() => _cardHint = null);
      await _openSetup(SetupStep.room);
    } finally {
      if (mounted) setState(() => _settingUp = false);
    }
  }

  /// OST-078: the live card names the likely cause in neutral words. OST-150:
  /// the two hints whose text says "stop here and check the setup" (silent
  /// microphone, noisy room) carry that button on the plain screen; the other
  /// hints have none (it would do nothing). The permission hint, shown once
  /// the run failed, has its own Settings button. In the stage the listening
  /// band owns the way to the setup, so the card has no button there.
  Widget _setupCard(BuildContext context) {
    final route = _c.inputRoute;
    final hint = _cardHint ??= selectHearingHint(
      HearingHintInput(
        recent: _c.hearing.recentUnheard,
        room: _hintRoom,
        floorDb: _c.hearing.roomFloorDb,
        peakLevelDb: _c.hearing.peakLevelDb,
        headsetInput:
            route == AudioRoute.wiredHeadset || route == AudioRoute.bluetooth,
      ),
    );
    final withSetup =
        !widget.stageMode &&
        hearingHintAction(hint) == HearingHintAction.openSetup;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        key: const Key('practice-setup-card'),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    key: const Key('practice-hint-live'),
                    liveRegion: true,
                    container: true,
                    child: Text(
                      uiText(context, HearingHintCopy.forHint(hint)),
                      key: const Key('practice-hint-text'),
                      style: hankenText(size: 13, height: 1.4),
                    ),
                  ),
                  if (withSetup)
                    TextButton(
                      key: const Key('practice-hint-setup'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => unawaited(_stopAndCheckSetup()),
                      child: Text(
                        uiText(context, HearingHintCopy.stopAndCheckSetup),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: const Key('practice-setup-card-close'),
              tooltip: localized(context, 'Close', 'Kapat'),
              onPressed: _c.dismissSetupCard,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  Widget _micStrip(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final theme = PracticeVisualThemeScope.of(context);
    final state = _c.running ? _c.micState : MicStripState.silent;
    final label = !_c.running
        ? localized(context, 'Microphone off', 'Mikrofon kapalı')
        : switch (state) {
            MicStripState.silent => localized(
              context,
              'Quiet — I listen once you play',
              'Sessiz — çalmaya başlayınca dinliyorum',
            ),
            MicStripState.hearing => localized(
              context,
              'I hear you',
              'Seni duyuyorum',
            ),
            MicStripState.unclear => localized(
              context,
              "I hear you but can't tell the note apart",
              'Duyuyorum ama ayırt edemiyorum',
            ),
          };
    Widget count(PracticeMark m, String name, {bool first = false}) {
      final style = theme.style(m);
      return Semantics(
        label: '$name ${_c.countOf(m)}',
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.only(left: first ? 0 : 8),
            child: Text(
              '${style.symbol}${_c.countOf(m)}',
              key: Key('practice-count-${m.name}'),
              style: monoText(size: 13, color: style.color, letterSpacing: .2),
            ),
          ),
        ),
      );
    }

    final meter = SizedBox(
      width: 46,
      height: 16,
      child: CustomPaint(
        painter: _LevelBars(_c.running ? _c.hearing.meter : 0, palette.ink),
      ),
    );
    final micIcon = Icon(
      _c.running ? Icons.mic : Icons.mic_off,
      size: 18,
      color: palette.ink,
    );
    final labelText = widget.listeningOff
        ? Text(
            uiText(context, StageCopy.counterOff),
            key: const Key('stage-listening-off-counter'),
            style: hankenText(size: 12.5),
          )
        : Text(
            label,
            key: const Key('practice-mic-label'),
            style: hankenText(size: 12.5),
          );
    final counters = <(PracticeMark, String)>[
      (PracticeMark.correct, localized(context, 'Correct', 'Doğru')),
      (
        PracticeMark.differentNote,
        _criteria.rhythm
            ? uiText(context, RhythmCopy.earlyOrLate)
            : localized(context, 'Different note', 'Farklı nota'),
      ),
      (
        PracticeMark.couldNotHear,
        localized(context, "Couldn't hear", 'Duyamadım'),
      ),
    ];

    // OST-097 (DEN-AE-21): above 1.3x text the one-row strip leaves the label
    // a few dp (it split words, and the counters overflowed). It then takes
    // three rows: icon and level bar, the label on the full width, the
    // counters wrapping underneath. Up to 1.3x the strip is exactly the old
    // one-row strip. The level bar stays 46 dp wide; the counters keep their
    // left-to-right isolation in both layouts.
    if (MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3 + 0.05) {
      return GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [micIcon, const SizedBox(width: 8), meter]),
            const SizedBox(height: 6),
            labelText,
            if (!widget.listeningOff)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Wrap(
                    key: const Key('practice-counts'),
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (m, name) in counters)
                        count(m, name, first: true),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          micIcon,
          const SizedBox(width: 8),
          meter,
          const SizedBox(width: 8),
          Expanded(child: labelText),
          if (!widget.listeningOff) const SizedBox(width: 8),
          // Each counter is a glyph and a number. In a right-to-left locale
          // the bidi algorithm put the glyph after the number ("0✓") and
          // mirrored the row; the group reads left to right everywhere.
          if (!widget.listeningOff)
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                key: const Key('practice-counts'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, (m, name)) in counters.indexed)
                    count(m, name, first: i == 0),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// OST-159: "Continue" (from the start of the interrupted bar) or "Start
  /// over" after the run paused in the background. The capture start goes
  /// through the same microphone-permission gate as a normal start.
  void _afterPause({required bool restart}) {
    if (_beginning) return;
    _beginning = true;
    unawaited(() async {
      try {
        await startPracticeCapture(
          context,
          (action) => restart
              ? _c.restartAfterBackground(captureAction: action)
              : _c.resumeAfterBackground(captureAction: action),
        );
      } finally {
        _beginning = false;
      }
    }());
  }

  Widget _pausedCard(BuildContext context) {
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
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('practice-resume'),
          // OST-173: the card replaces the stop button, so focus would be lost;
          // the primary action takes it when the card opens (presentation only).
          autofocus: true,
          onPressed: () => _afterPause(restart: false),
          icon: const Icon(Icons.play_arrow),
          label: Text(
            uiText(context, PracticePauseCopy.continueBar),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('practice-restart'),
          onPressed: () => _afterPause(restart: true),
          icon: const Icon(Icons.restart_alt),
          label: Text(
            uiText(context, PracticePauseCopy.startOver),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _primary(BuildContext context) {
    final phase = _c.phase;
    if (phase == PracticePhase.paused) return _pausedCard(context);
    if (phase == PracticePhase.starting) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: OstinatoBusy(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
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
      return FilledButton.icon(
        key: const Key('practice-stop'),
        onPressed: () => unawaited(_c.stop()),
        icon: const Icon(Icons.stop),
        label: Text(
          _c.loopBars != null
              ? localized(context, 'Finish', 'Bitir')
              : localized(context, 'Stop', 'Durdur'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase == PracticePhase.failed && !widget.stageMode)
          _failureText(context),
        if (!widget.stageMode &&
            (_score.hasPitches || _score.isRhythmOnly) &&
            _guides.contains(Guide.referenceAudio)) ...[
          ReferenceListenBar(
            controller: _listen,
            score: _score,
            tempos: [_c.tempo.bpm],
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          key: const Key('practice-start'),
          onPressed: _previewing || _settingUp ? null : _start,
          icon: const Icon(Icons.play_arrow),
          label: Text(
            widget.stageMode
                ? localized(context, 'Play', 'Çal')
                : localized(context, 'Start', 'Başlat'),
          ),
        ),
      ],
    );
  }
}

class _LevelBars extends CustomPainter {
  _LevelBars(this.level, this.color);
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 6;
    final w = size.width / (bars * 1.6);
    for (var i = 0; i < bars; i++) {
      final on = level * bars > i;
      final h = size.height * (.35 + .65 * (i + 1) / bars);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * w * 1.6, size.height - h, w, h),
          const Radius.circular(1.5),
        ),
        Paint()..color = on ? color : color.withValues(alpha: .18),
      );
    }
  }

  @override
  bool shouldRepaint(_LevelBars old) => old.level != level;
}
