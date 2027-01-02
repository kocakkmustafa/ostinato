import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../audio/audio_input_controller.dart';
import '../../audio/practice_audio_root.dart';
import '../../curriculum/v1_lesson.dart';
import '../../design/ostinato_tokens.dart';
import '../../app_theme.dart';
import '../../correction/channel_speech_output.dart';
import '../../correction/sound_check.dart';
import '../../correction/sound_check_offer.dart';
import '../../correction/sound_check_screen.dart';
import '../../correction/speech_output.dart';
import '../../ostinato_release_policy.dart';
import '../../stage/ghost_policy.dart' show GhostLevel;
import '../own_recording/own_recording.dart';
import '../own_recording/own_recording_preference.dart';
import '../own_recording/recorder_background_guard.dart';
import '../practice_audio_input.dart';
import '../setup/setup_profile_store.dart';
import '../setup/setup_wizard_screen.dart';
import 'ghost_screen.dart';
import 'practice_hearing_help.dart';
import 'practice_loop_chrome.dart';
import 'practice_loop_controller_factory.dart';
import 'practice_loop_frame.dart';
import 'practice_loop_ghost_panel.dart';
import 'practice_loop_guides.dart';
import 'practice_loop_hints.dart';
import 'practice_loop_mic_strip.dart';
import 'practice_loop_mirror_card.dart';
import 'practice_loop_opening.dart';
import 'practice_loop_result_flow.dart';
import 'practice_loop_settings_panel.dart';
import 'practice_loop_strip_area.dart';
import 'way_back.dart';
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
    this.testTry = false,
    this.opensModule = false,
    this.controllerFactory,
    this.onSessionFinished,
    this.setupStore,
    this.openSetup,
    this.ownRecordingPreference,
    this.seed,
    this.listenTryFixRepeat = ostinatoListenTryFixRepeatOpen,
    this.correction = ostinatoCorrectionAvailable,
    this.speech = const ChannelSpeechOutput(),
    this.soundCheckAudio,
    this.ghostLevel,
    this.suggestionPool = const [],
    this.stageMode = false,
    this.listeningOff = false,
    this.onController,
    this.listenController,
    this.tuningCardSeen = false,
    this.onStarted,
    this.onStarting,
    this.onPreviewChanged,
    this.beforeStart,
    this.startHost,
    this.onRunRecorded,
    this.resultHost,
    this.wayBack,
    this.mirrorCard = true,
    this.mirrorCamera,
  });

  final bool mirrorCard; // OST-074; false = none (a level test's part)
  final MirrorCameraFactory? mirrorCamera;

  /// OST-UX-05d: called once the finished run's store write is over (done or
  /// failed), so a host can re-read the stored records. Null = nothing.
  final VoidCallback? onRunRecorded;
  final PracticeResultHost? resultHost; // stage only
  final WayBack? wayBack; // O2-096: shown on a missed checkpoint's result

  /// OST-UX-05c: asked when Play is tapped, before anything starts. False (or
  /// an error) = the run does not begin (fail closed); the stage re-verifies
  /// the membership here. Null = the screen starts at once, as before.
  final Future<bool> Function()? beforeStart;
  final PracticeStartHost? startHost; // O2-065: stage only

  /// OST-UX-05b2: stage only. True when the stage already showed the tuning
  /// card in this session (a rebuilt screen must not show it again).
  final bool tuningCardSeen;

  /// OST-UX-05b2: called when Play is tapped (the stage remembers it).
  final VoidCallback? onStarted;

  /// O2-057: a start is under way (true) until it runs or was given up
  /// (false): the paid check and the microphone permission included.
  final ValueChanged<bool>? onStarting;

  /// OST-UX-05g3, O2-064: the 3 s preview or the camera mirror began (true)
  /// or is over (false). null = main behaviour (the stage locks on it).
  final ValueChanged<bool>? onPreviewChanged;

  /// OST-UX-05b: embedded in the stage shell (default false = unchanged).
  /// True: no back button, the start button reads "Play"; the reference bar
  /// and loop switch are in the stage's tool shelf (same widgets).
  final bool stageMode;

  /// Stage only (OST-UX-05f): the microphone is refused, so the strip says
  /// nothing is measured instead of showing the check / diamond / circle
  /// counters. False (the default) leaves the old strip exactly as it is.
  final bool listeningOff;

  /// OST-UX-05b: called once with the session controller (the stage reads it).
  final void Function(PracticeSessionController controller)? onController;

  /// OST-UX-05b: the caller's own controller (the stage's shelf); null = ours.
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
  final bool hasNextLesson, opensModule; // a pass opens the next module

  /// O2-166: a part of a piano test, see [PracticeOpening.of].
  final bool testTry;

  /// FK2 setting; defaults to the device file (off unless turned on).
  final OwnRecordingPreference? ownRecordingPreference;

  /// Fixes generated clapping lines (tests); null = a fresh draw.
  final int? seed;

  /// OST-P0-06: the one-correction card, stepped repeat and next exercise on
  /// the result (release policy flag, default closed). False = the result is
  /// exactly as before.
  final bool listenTryFixRepeat;

  /// OS-38: the spoken correction and the notes beside each other on the
  /// result, and the first-use sound check (release policy flag).
  final bool correction;

  /// The voice of the phone; tests replace it.
  final SpeechOutput speech;

  /// Tests give the sound check a made-up microphone.
  final AudioInputController Function()? soundCheckAudio;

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
  late final PracticeOpening _opening = PracticeOpening.of(
    widget.lesson,
    _score,
    testTry: widget.testTry,
  );
  bool get _freeTempo => _opening.freeTempo;
  PassCriteria get _criteria => _opening.criteria;
  TempoLadder get _ladder => _opening.ladder;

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

  /// The run whose result screen was opened: each run's result opens once.
  PracticeRunSummary? _resultShownFor;
  bool _resultDue = false; // from the finish until its result has closed

  /// OST-P0-06: the tempo the current correction started at; never stored.
  int? _fixAnchorBpm;

  /// OST-P0-07: the player's switch and the in-memory level; never stored.
  bool _ghostOn = false;
  GhostState _ghost = const GhostState();

  PracticeGuideView get _view => PracticeGuideView(
    level: widget.ghostLevel,
    ghostScreenOn: _ghostOn,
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
  /// in the background. On `inactive` the audio layer closes capture itself
  /// (except for its own permission dialog); the controller reads that stop as
  /// a pause too, never as a failure.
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
    widget.startHost?.dropped();
  }

  /// FK1 "Listen first"; never sounds while the microphone runs.
  late final ReferenceListenController _listen =
      widget.listenController ?? ReferenceListenController();

  /// The lesson's on-screen drill, when this build can generate it.
  late final V1Drill? _drill = supportedDrillOf(widget.lesson);

  PracticeSessionController _createController() {
    final factory = widget.controllerFactory;
    if (factory != null) return factory(_score, _opening.tempo, _criteria);
    final live = createLivePracticeController(
      score: _score,
      tempo: _opening.tempo,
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
    unawaited(_ownRecordingOn());
  }

  /// FK2: sweep takes a crash may have left, then follow the setting.
  Future<void> _ownRecordingOn() async {
    final recorder = _c.ownRecorder;
    if (recorder == null) return;
    final on = await ownRecordingOn(recorder, widget.ownRecordingPreference);
    if (mounted) setState(() => recorder.enabled = on);
  }

  Future<void> _loadProfile() async {
    final p = await loadSetupProfileOrNull(_setup);
    if (mounted) setState(() => _profile = p);
  }

  bool _mirrorOpening = false;
  void _setMirrorOpening(bool v) {
    if (!mounted || _mirrorOpening == v) return;
    setState(() => _mirrorOpening = v);
    widget.onPreviewChanged?.call(v);
  }

  /// Clears a flag even after dispose; redraws only while mounted.
  void _settle(VoidCallback clear) => mounted ? setState(clear) : clear();

  /// O2-064: a start or a result is under way; read fresh, so a second tap
  /// in the same frame cannot open the camera next to the microphone.
  bool _mirrorBlocked() =>
      _previewing || _settingUp || _beginning || _starting || _resultDue;

  /// Offered until the microphone has once heard a note on this phone.
  bool get _soundCheckDue {
    final profile = _profile;
    return widget.correction &&
        profile != null &&
        !widget.listeningOff &&
        _c.canEditSettings &&
        !_c.fromMemory &&
        SoundCheck.due(passedBefore: profile.room?.heard ?? false);
  }

  Future<void> _openSoundCheck() async {
    if (_mirrorBlocked() || _mirrorOpening) return;
    if (_listen.busy) await _listen.stop();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SoundCheckScreen(
          store: _setup,
          audioFactory: widget.soundCheckAudio,
        ),
      ),
    );
    if (mounted) await _loadProfile();
  }

  Future<void> _openSetup(SetupStep start) async {
    if (_c.running || _mirrorOpening) return;
    await (widget.openSetup?.call(context, start) ??
        openSetupWizard(context, start: start, store: _setup));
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
      _resultDue = true;
      unawaited(
        _showResult().whenComplete(() {
          if (identical(_resultShownFor, summary)) {
            _settle(() => _resultDue = false);
          }
        }),
      );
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
    if (_previewing || _mirrorOpening || _resultDue || _beginning) return;
    final guard = widget.beforeStart;
    if (guard == null) {
      _beginOrPreview();
      return;
    }
    if (_starting) return; // the guard is being asked
    final report = widget.onStarting;
    setState(() => _starting = true);
    report?.call(true);
    unawaited(() async {
      final ok = await startAllowed(guard);
      _starting = false;
      report?.call(false);
      if (!mounted) return;
      setState(() {});
      if (ok && (widget.startHost?.goOn() ?? true)) _beginOrPreview();
    }());
  }

  void _beginOrPreview() {
    if (!_view.previewWanted) {
      _begin(); // exactly main's path
      return;
    }
    // Answered in the background: no preview and no run (Recalling only).
    if (!appInForeground()) return widget.startHost?.dropped();
    _setPreviewing(true);
    _previewTimer = Timer(const Duration(seconds: 3), () {
      _previewTimer = null;
      if (!mounted) return;
      _setPreviewing(false);
      appInForeground() ? _begin() : widget.startHost?.dropped();
    });
  }

  // True until the capture start (permission dialog included) returns.
  bool _beginning = false;

  void _begin() {
    if (_beginning) return;
    _ranOnce = true;
    widget.onStarted?.call();
    _capture((action) => _c.start(captureAction: action));
  }

  /// O2-065: "Listen" is off from here until the start is through.
  void _capture(Future<void> Function(PracticeAudioCaptureAction? a) start) {
    if (_beginning) return;
    final report = widget.onStarting;
    setState(() => _beginning = true);
    report?.call(true);
    _listen.microphoneStart(this, underWay: true);
    unawaited(() async {
      try {
        // Output and input never share the session: release the reference
        // before the capture action reads the native all-clear.
        if (_listen.busy) await _listen.stop();
        if (!mounted) return;
        await startPracticeCapture(context, start, host: widget.startHost);
      } finally {
        _listen.microphoneStart(this, underWay: false);
        _settle(() => _beginning = false);
        report?.call(false);
      }
    }());
  }

  /// OST-150: a setup stop is under way (no second wizard on a second tap).
  bool _settingUp = false;

  /// OST-150: the live card's buttons. The run STOPS and is reset (no summary,
  /// no result, no weekly credit), then the wizard opens at its room step, or
  /// the learner goes on without the microphone (O2-116 S14).
  Future<void> _stopRun({required bool toSetup}) async {
    if (_settingUp) return;
    // Play is off for the whole stop (the microphone is still closing).
    setState(() => _settingUp = true);
    try {
      await _c.stopForSetup();
      if (mounted && toSetup) await _openSetup(SetupStep.room);
    } finally {
      if (mounted) setState(() => _settingUp = false);
    }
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
  /// over" after a background pause, through the same permission gate.
  void _afterPause(bool restart) => _capture(
    (action) => restart
        ? _c.restartAfterBackground(captureAction: action)
        : _c.resumeAfterBackground(captureAction: action),
  );

  Widget _primary() => PracticePrimary(
    c: _c,
    score: _score,
    tempoSign: widget.lesson.tempoSign,
    guides: _view.guides,
    listen: _listen,
    stageMode: widget.stageMode,
    startDisabled: _previewing || _settingUp || _mirrorOpening,
    referenceEnabled: !_mirrorOpening,
    onStart: _start,
    onAfterPause: _afterPause,
  );

  @override
  Widget build(BuildContext context) {
    final failed = _c.phase == PracticePhase.failed;
    if (widget.stageMode && failed && !_failureSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _bodyScroll.hasClients) _bodyScroll.jumpTo(0);
      });
    }
    _failureSeen = failed;
    final scroll = LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        // Stage only: the normal screen keeps the default (primary) controller.
        controller: widget.stageMode ? _bodyScroll : null,
        padding: practiceBodyPadding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: practiceBodyMinHeight(box.maxHeight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PracticeLoopHeader(
                c: _c,
                lesson: widget.lesson,
                drill: _drill,
                freeTempo: _freeTempo,
                stageMode: widget.stageMode,
                showTuningCard: !_ranOnce && widget.lesson.course == 'gtr',
                mirrorOpening: _mirrorOpening,
              ),
              if (_soundCheckDue)
                SoundCheckOffer(onStart: () => unawaited(_openSoundCheck())),
              PracticeMirrorCard(
                screen: widget,
                c: _c,
                listen: _listen,
                busy: _mirrorBlocked,
                onOpening: _setMirrorOpening,
              ),
              if (_c.canEditSettings && !_c.fromMemory)
                PracticeSettingsPanel(
                  c: _c,
                  score: _score,
                  tempoSign: widget.lesson.tempoSign,
                  ladder: _ladder,
                  freeTempo: _freeTempo,
                  stageMode: widget.stageMode,
                  onLadderEnabled: (v) => setState(() => _ladder.enabled = v),
                ),
              PracticeHearingHelp(
                c: _c,
                course: widget.lesson.course,
                stageMode: widget.stageMode,
                stopRun: _stopRun,
              ),
              PracticeStripArea.forScreen(
                c: _c,
                score: _score,
                view: _view,
                freeTempo: _freeTempo,
                profile: _profile,
                onCalibrate: () => unawaited(_openSetup(SetupStep.latency)),
              ),
              PracticeWaitHelp(c: _c),
              const SizedBox(height: OstinatoSpace.smPlus),
              PracticeMicStrip(
                c: _c,
                rhythm: _criteria.rhythm,
                listeningOff: widget.listeningOff,
              ),
              StageSafetyLine.atEnd(c: _c),
              if (!widget.stageMode) ...[
                const SizedBox(height: OstinatoSpace.md),
                _primary(),
                const SizedBox(height: OstinatoSpace.smPlus),
                // Under Start, which stays where it was. The stage has its own
                // Help; rhythm-only lines never fade.
                if (!_score.isRhythmOnly)
                  PracticeGhostPanel(
                    ghostOn: _ghostOn,
                    ghost: _ghost,
                    listen: _listen,
                    onToggle: (v) => setState(() => _ghostOn = v),
                    onGhost: (g) => setState(() => _ghost = g),
                  ),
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
