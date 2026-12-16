import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../audio/audio_input_controller.dart';
import '../../curriculum/v1_lesson.dart';
import '../../app_theme.dart';
import '../../drill/drill_generator.dart';
import '../../ostinato_release_policy.dart';
import '../../stage/ghost_policy.dart' show GhostLevel;
import '../camera/camera_lesson.dart';
import '../camera/mirror_camera.dart';
import '../own_recording/own_recording.dart';
import '../own_recording/own_recording_preference.dart';
import '../own_recording/recorder_background_guard.dart';
import '../practice_audio_input.dart';
import '../setup/setup_profile_store.dart';
import '../setup/setup_wizard_screen.dart';
import 'ghost_screen.dart';
import 'hearing_hint.dart';
import 'practice_loop_chrome.dart';
import 'practice_loop_controller_factory.dart';
import 'practice_loop_frame.dart';
import 'practice_loop_ghost_panel.dart';
import 'practice_loop_guides.dart';
import 'practice_loop_hints.dart';
import 'practice_loop_mic_strip.dart';
import 'practice_loop_mirror_card.dart';
import 'practice_loop_result_flow.dart';
import 'practice_loop_settings_panel.dart';
import 'practice_loop_strip_area.dart';
import 'practice_outcome.dart';
import 'practice_progress_store.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_tempo_ladder.dart';
import 'practice_transport.dart';
import 'reference_listen.dart';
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
    this.cameraLessonsOpen = ostinatoCameraLessonsOpen,
    this.mirrorCamera,
  });

  /// OST-074: the optional mirror rehearsal card (release flag, default
  /// closed). False = no card, nothing else changes.
  final bool cameraLessonsOpen;

  /// The rehearsal's mirror camera; null = the device front camera.
  final MirrorCamera Function()? mirrorCamera;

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

  PracticeGuideView get _view => PracticeGuideView(
    level: widget.ghostLevel,
    ghostScreenOn: widget.ghostScreen && _ghostOn,
    ghost: _ghost,
    score: _score,
    previewing: _previewing,
  );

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
    final live = createLivePracticeController(
      score: _score,
      tempo: _initialTempo,
      freeTempo: _freeTempo,
      criteria: _criteria,
      setup: _setup,
      current: () => _c,
    );
    _ownedAudio = live.audio;
    _ownedRecorder = live.recorder;
    return live.controller;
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
    if (!_view.previewWanted) {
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

  /// OST-078: the hint the visible setup card opened with (null while no
  /// card shows).
  HearingHint? _cardHint;

  /// OST-150: a setup stop is under way (a second tap must not open a
  /// second wizard).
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
  /// hints have none (it would do nothing). In the stage the listening band
  /// owns the way to the setup, so the card has no button there.
  Widget _setupCard() {
    final hint = _cardHint ??= practiceSetupCardHint(_c);
    return PracticeSetupCard(
      c: _c,
      hint: hint,
      withSetup:
          !widget.stageMode &&
          hearingHintAction(hint) == HearingHintAction.openSetup,
      onStopAndCheckSetup: () => unawaited(_stopAndCheckSetup()),
    );
  }

  Future<void> _showResult() => PracticeResultFlow(
    c: _c,
    screen: widget,
    score: _score,
    tempoLadder: _ladder,
    freeTempo: _freeTempo,
    ghostOn: () => _ghostOn,
    ghost: () => _ghost,
    onGhost: (g) => setState(() => _ghost = g),
    fixAnchor: () => _fixAnchorBpm,
    onFixAnchor: (v) => _fixAnchorBpm = v,
    openSetup: _openSetup,
  ).run(context);

  /// OST-159: "Continue" (from the start of the interrupted bar) or "Start
  /// over" after the run paused in the background. The capture start goes
  /// through the same microphone-permission gate as a normal start.
  void _afterPause(bool restart) {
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

  Widget _primary() => PracticePrimary(
    c: _c,
    score: _score,
    guides: _view.guides,
    listen: _listen,
    stageMode: widget.stageMode,
    startDisabled: _previewing || _settingUp,
    onStart: _start,
    onAfterPause: _afterPause,
  );

  @override
  Widget build(BuildContext context) {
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
              PracticeLoopHeader(
                c: _c,
                lesson: lesson,
                drill: _drill,
                freeTempo: _freeTempo,
                stageMode: widget.stageMode,
                showTuningCard: !_ranOnce && widget.lesson.course == 'gtr',
              ),
              if (widget.cameraLessonsOpen &&
                  !widget.stageMode &&
                  _c.canEditSettings &&
                  !(_previewing || _settingUp || _beginning) &&
                  v1MirrorRehearsals.containsKey(lesson.id))
                PracticeMirrorCard(
                  lesson: lesson,
                  listen: _listen,
                  camera: widget.mirrorCamera,
                ),
              if (_c.canEditSettings)
                PracticeSettingsPanel(
                  c: _c,
                  score: _score,
                  ladder: _ladder,
                  freeTempo: _freeTempo,
                  stageMode: widget.stageMode,
                  onLadderEnabled: (v) => setState(() => _ladder.enabled = v),
                ),
              if (_c.hearing.setupCardDue && _c.running) _setupCard(),
              if (widget.ghostScreen)
                PracticeGhostPanel(
                  ghostOn: _ghostOn,
                  ghost: _ghost,
                  onToggle: (v) => setState(() => _ghostOn = v),
                  onGhost: (g) => setState(() => _ghost = g),
                ),
              PracticeStripArea(
                c: _c,
                score: _score,
                guides: _view.guides,
                timingReady: practiceTimingReady(
                  c: _c,
                  freeTempo: _freeTempo,
                  profile: _profile,
                ),
                stepHidesLine: _view.stepHidesLine,
                previewing: _previewing,
                previewWanted: _view.previewWanted,
                showNoteNames: _view.showNoteNames,
                onCalibrate: () => unawaited(_openSetup(SetupStep.latency)),
              ),
              if (_c.heldEvent != null) PracticeWaitHelp(c: _c),
              const SizedBox(height: 10),
              PracticeMicStrip(
                c: _c,
                rhythm: _criteria.rhythm,
                listeningOff: widget.listeningOff,
              ),
              if (!widget.stageMode) ...[
                const SizedBox(height: 12),
                _primary(),
              ],
              if (!widget.stageMode) ...[
                const SizedBox(height: 10),
                PracticeSafetyLine(c: _c),
              ],
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: PracticeLoopBody(
        stageMode: widget.stageMode,
        scroll: scroll,
        safetyLine: PracticeSafetyLine(c: _c),
        primary: _primary(),
      ),
    );
  }
}
