import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../../audio/audio_capture_channel.dart';
import '../../audio/audio_input_controller.dart';
import '../../audio/practice_audio_root.dart';
import '../setup/audio_environment.dart';
import '../setup/latency_calibration.dart';
import '../own_recording/own_recording.dart';
import '../setup/setup_profile_store.dart';
import 'heard_cause.dart';
import 'hearing_hint.dart';
import 'metronome.dart';
import 'practice_judge.dart';
import 'practice_marks.dart';
import 'practice_outcome.dart';
import 'practice_rhythm.dart';
import 'practice_score.dart';
import 'practice_tab_strip.dart';
import 'practice_transport.dart';

/// Runs one analysis job; production runs it off the UI isolate.
typedef NoteAnalyzer = Future<NoteJudgement> Function(NoteJudgeRequest);

Future<NoteJudgement> analyzeOffMain(NoteJudgeRequest r) =>
    Isolate.run(() => judgeNote(r));

enum PracticePhase { idle, starting, running, paused, finished, failed }

/// F2.2–F2.4 wiring: play+record capture, click stream, timeline, transport,
/// judge. The logic lives in the pure files; this class only schedules.
/// Audio stays in RAM ([CaptureBuffer]); nothing is written or sent. The
/// one exception is FK2: with the setting on, [ownRecorder] keeps a copy of
/// the run for the learner to listen to (temporary, on device, see there).
final class PracticeSessionController extends ChangeNotifier {
  PracticeSessionController({
    required this.score,
    required PracticeTempo tempo,
    required this.audio,
    this.freeTempo = false,
    this.guitar = true,
    NoteAnalyzer? analyzer,
    int Function()? localClockUs,
    this.config = const JudgeConfig(),
    this.anchorTimeout = const Duration(milliseconds: 1200),
    this.requestedSampleRate = 48000,
    this.criteria = const PassCriteria(minAccuracy: .8),
    this.setup,
    this.environment = const AudioEnvironmentProbe(),
    this.ownRecorder,
  }) : _tempo = tempo,
       _waitMode = freeTempo,
       _metronomeSound = !freeTempo,
       _analyze = analyzer ?? analyzeOffMain,
       _localUs = localClockUs ?? _stopwatchUs {
    // Routes change while widgets are built: heard right after that.
    audio.onContextLost = () => scheduleMicrotask(_pauseWhenCovered);
  }

  static final Stopwatch _watch = Stopwatch()..start();
  static int _stopwatchUs() => _watch.elapsedMicroseconds;

  final PracticeScore score;
  final AudioInputController audio;

  /// Lesson has no tempo ("serbest"): "Wait for me" only, no click.
  final bool freeTempo;
  final bool guitar;
  final JudgeConfig config;
  final Duration anchorTimeout;
  final int requestedSampleRate;
  final PassCriteria criteria;

  /// F4.2 results (latency per route). Null: timing is never calibrated.
  final SetupProfileStore? setup;
  final AudioEnvironmentProbe environment;

  /// FK2: null or disabled keeps nothing. The judge never reads it.
  final OwnRecorder? ownRecorder;
  final NoteAnalyzer _analyze;
  final int Function() _localUs;

  // ---- settings (changed only while idle) ----
  PracticeTempo _tempo;
  ({int first, int last})? _loopBars;
  bool _waitMode;
  bool _metronomeSound;

  PracticeTempo get tempo => _tempo;
  ({int first, int last})? get loopBars => _loopBars;
  bool get waitMode => _waitMode;
  bool get metronomeSound => _metronomeSound;
  bool get canEditSettings =>
      phase == PracticePhase.idle ||
      phase == PracticePhase.finished ||
      phase == PracticePhase.failed;

  set tempo(PracticeTempo next) => _edit(() => _tempo = next);
  set loopBars(({int first, int last})? next) => _edit(() {
    if (next == null) {
      _loopBars = null;
      return;
    }
    final first = next.first.clamp(0, score.barCount - 1);
    final last = next.last.clamp(first, score.barCount - 1);
    _loopBars = (first: first, last: last);
  });
  set waitMode(bool v) => _edit(() => _waitMode = freeTempo || v);
  set metronomeSound(bool v) => _edit(() => _metronomeSound = !freeTempo && v);

  void _edit(void Function() change) {
    if (!canEditSettings) return;
    change();
    _notify();
  }

  // ---- run state ----
  PracticePhase phase = PracticePhase.idle;
  String? failure;
  MetronomePlan? plan;
  MetronomeTimeline? timeline;
  PracticeTransport? _transport;
  double displayBeat = -4;
  static const _noBeat = MetronomeBeatState(
    beat: -1,
    beatInBar: -1,
    phase: 0,
    countInRemaining: 4,
  );
  MetronomeBeatState beat = _noBeat;
  Map<int, StripMark> marks = const {};
  final List<NoteOutcome> outcomes = [];
  HearingMonitor hearing = HearingMonitor();

  /// Notes of this run that lie where the capture clock jumped: "not judged",
  /// a state of its own. They have no outcome and no mark (neither right nor
  /// wrong nor "could not hear") and are in no count of the run.
  final List<({int eventIndex, int bar, int pass})> notJudged = [];

  /// How often the clock jumped in this run, and up to which jump the learner
  /// has closed the notice.
  int _clockJumps = 0, _clockJumpsSeen = 0;

  /// So many jumps show the notice about the microphone. Not two: on the
  /// recorded emulator starts of 2026-12-23 one disturbance made two jumps in
  /// neighbouring reads (174 and 530 ms); a third is another disturbance.
  static const int jumpsForNotice = 3;

  /// How far before a jump the sound may already have been missing: a loss
  /// that the recorder does not report itself is seen up to 1.7 s later
  /// (losses put into the recorded starts of 2026-12-23).
  static const int uncertainBeforeJumpUs = 1800000;

  /// The card "check the setup" is due: too much not heard, or the clock of
  /// the microphone jumps again and again.
  bool get setupCardDue =>
      hearing.setupCardDue || _clockJumps - _clockJumpsSeen >= jumpsForNotice;

  /// Input route reported by capture for this run (before the grid exists).
  AudioRoute inputRoute = AudioRoute.unknown;

  /// OST-151: the setup warnings detected for this run (Voice Isolation,
  /// Bluetooth microphone, ...), read with the route; empty until read or when
  /// nothing was detected. Only the hint logic reads it.
  List<SetupWarning> setupFindings = const [];

  /// Calibration route of this run; null until known or when unknown.
  CalibrationRoute? calibrationRoute;
  RouteLatency? _routeLatency;

  /// The current run judges and shows timing (calibration for its route).
  bool get timingCalibrated => timeline?.calibrated ?? false;
  PracticeRunSummary? summary;

  /// O2-079: the run is played from memory. The screen then offers nothing
  /// that gives the notes away, no settings and no result page of its own;
  /// whoever set this shows the result.
  bool fromMemory = false;
  int? heldEvent;
  WaitStage waitStage = WaitStage.listening;
  bool get running =>
      phase == PracticePhase.running || phase == PracticePhase.starting;

  /// First beat this pass plays: a resume point, the loop start or 0. Only
  /// during a count-in is [displayBeat] before it.
  double get entryBeat {
    final t = _transport, start = loopRange?.start ?? 0.0;
    if (t != null && t.pass > t.startPass) return start;
    return _resumeAtBeat ?? start;
  }

  ({double start, double end})? get loopRange => _loopBars == null
      ? null
      : barRange(score, _loopBars!.first, _loopBars!.last);

  /// Live microphone strip state on the capture clock.
  MicStripState get micState => hearing.state(_clock.nowUs(_localUs()) ?? 0);

  int countOf(PracticeMark m) => outcomes.where((o) => o.mark == m).length;

  final _clock = CaptureClockEstimator();
  final _buffer = CaptureBuffer();
  final List<double> _floorLevels = [];
  final List<_Pending> _pending = [];
  StreamSubscription<AudioChunk>? _chunkSub;
  StreamSubscription<AudioSurfaceState>? _statusSub;
  StreamSubscription<MetronomeAnchor>? _anchorSub;
  Completer<MetronomeAnchor?>? _anchorWait;
  bool _analysisInFlight = false;
  bool _disposed = false;
  bool _stopping = false;
  int _runEpoch = 0;
  _WaitTarget? _wait;
  int _lastWaitCheckLocalUs = 0;
  int? _listenStartUs;
  Duration _activeDuration = Duration.zero;

  /// OST-159: listening time before a pause. The time spent in the background
  /// is never added (the clock only runs while capture does).
  Duration _activeBefore = Duration.zero;

  /// OST-159: where a resumed run continues: the start of the interrupted bar
  /// (null = the normal start) and the loop pass it carries.
  double? _resumeAtBeat;
  int _resumePass = 0;

  /// The note whose analysis is running (taken out of [_pending] already).
  _Pending? _judging;

  /// A jump was reported; the next chunk is the first one after it.
  bool _clockJumped = false;

  /// Stretches of capture time in which nothing is judged.
  final List<_Span> _uncertain = [];

  /// The capture time each outcome was judged from.
  final Map<NoteOutcome, _Span> _judgedIn = Map.identity();
  Future<void>? _closing;

  /// OST-150: the close in [_closing] is a setup stop's; a start that
  /// overlaps it lets the close's last status event pass first.
  bool _drainClose = false;

  /// Microphone listening time of the last run (first chunk → finish).
  Duration get activeDuration => _activeDuration;

  /// Rhythm-only line judged on onset timing (A3, [PassCriteria.onTimeMs]).
  bool get rhythm => criteria.rhythm && score.isRhythmOnly;

  /// This run's "on time" reference (rhythm lines; created with the grid).
  OnsetTimingReference? _onsets;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start({PracticeAudioCaptureAction? captureAction}) async {
    if (running || _disposed) {
      captureAction?.retire();
      return;
    }
    final epoch = ++_runEpoch;
    // A setup stop (OST-150) or a pause may still be closing the microphone:
    // `starting` locks out a second start, the close finishes, THEN the run
    // resets (so the close's late `AudioStopped` is still filtered by
    // `_stopping`, never read as the app leaving the foreground).
    final closing = _closing;
    final drain = _drainClose;
    _drainClose = false;
    if (closing != null) {
      phase = PracticePhase.starting;
      _notify();
      await closing;
      if (identical(_closing, closing)) _closing = null;
      // After a setup stop the close's own "stopped" event may still be on
      // its way through the status stream; one turn of the event loop lets
      // it pass while `_stopping` is still set (a new run resets it below).
      // (The background pause already waits for its close by itself.)
      if (drain) await Future<void>.delayed(Duration.zero);
      // Stopped again or disposed while waiting: this Play is abandoned.
      if (epoch != _runEpoch || _disposed) return captureAction?.retire();
    }
    _reset();
    phase = PracticePhase.starting;
    _notify();
    await _openCapture(epoch, captureAction);
  }

  Future<void> _openCapture(
    int epoch,
    PracticeAudioCaptureAction? captureAction,
  ) async {
    _chunkSub ??= audio.chunks.listen(_onChunk);
    _statusSub ??= audio.status.listen(_onStatus);
    _anchorSub ??= audio.metronomeAnchors.listen(_onAnchor);
    await audio.start(
      sampleRate: requestedSampleRate,
      captureAction: captureAction,
      sessionMode: AudioSessionMode.playAndRecord,
    );
    if (epoch != _runEpoch) return;
  }

  void _reset() {
    unawaited(ownRecorder?.reset());
    _buffer.clear();
    _clock.reset();
    _floorLevels.clear();
    _pending.clear();
    outcomes.clear();
    notJudged.clear();
    _clockJumps = _clockJumpsSeen = 0;
    _forgetStretches();
    marks = const {};
    hearing = HearingMonitor();
    summary = null;
    failure = null;
    plan = null;
    timeline = null;
    inputRoute = AudioRoute.unknown;
    calibrationRoute = null;
    setupFindings = const [];
    _routeLatency = null;
    _transport = null;
    heldEvent = null;
    _wait = null;
    waitStage = WaitStage.listening;
    displayBeat = -4;
    beat = _noBeat;
    _stopping = false;
    _listenStartUs = null;
    _activeDuration = Duration.zero;
    _activeBefore = Duration.zero;
    _resumeAtBeat = null;
    _resumePass = 0;
    _judging = null;
    _onsets = null;
  }

  void _onStatus(AudioSurfaceState s) {
    if (!running || _stopping) return;
    switch (s) {
      case AudioPermissionDenied():
        _fail('permission');
      case AudioUnavailable(:final reason):
        _fail(reason);
      case AudioSetupFailed(:final reason):
        _fail(reason);
      case AudioStopped():
        // The audio layer closes capture itself when the app leaves the
        // foreground (inactive, hidden, paused) and says so only after the
        // native close, by which time the app may already be back (a quick
        // notification shade). Our own stop is filtered above (`_stopping`),
        // real audio errors have their own states: so any other stop is the
        // app leaving the foreground, a pause (OST-159), never a failure.
        unawaited(pauseForBackground());
      case AudioCalibrating() when isCaptureClockJump(s):
        // The microphone is the same and goes on: so does practice.
        _clockJumped = true;
      case AudioCalibrating(:final route):
        // Route change after the grid exists: the grid is invalid
        // (and so is the route's latency). The first report (unknown →
        // known) is not a change: native start replies before it, and a
        // free-tempo grid can already exist by then.
        final firstReport =
            inputRoute == AudioRoute.unknown && route != AudioRoute.unknown;
        if (timeline != null && !firstReport) {
          _fail('input_changed');
        } else if (route != AudioRoute.unknown) {
          inputRoute = route;
        }
      case AudioStarting() || AudioStreaming():
        break;
    }
  }

  void _onChunk(AudioChunk c) {
    if (!running || _stopping) return;
    if (_clockJumped) _afterClockJump(c);
    _clock.observeChunk(
      tStartUs: c.tStartUs,
      sampleCount: c.samples.length,
      sampleRate: c.sampleRate,
      localNowUs: _localUs(),
    );
    _listenStartUs ??= c.tStartUs;
    ownRecorder?.add(c);
    final level = _buffer.push(c);
    hearing.observeLevel(level);
    hearing.loudestDb = HeardCause.louder(hearing.loudestDb, level);
    final t = timeline, p = plan;
    if (t == null) {
      if (p == null) _startGrid(c.sampleRate);
      return;
    }
    final b = t.beatAt(c.tStartUs);
    if (b >= 0 && b < p!.countInBeats - .25) _floorLevels.add(level);
    if (b < p!.countInBeats - .25) return;
    hearing.loudestInLineDb = HeardCause.louder(hearing.loudestInLineDb, level);
    hearing.roomFloorDb ??= HearingMonitor.floorOf(_floorLevels);
  }

  /// The clock is set anew at [c]. What was judged, or waits to be judged, in
  /// the stretch where sound may be missing is "not judged".
  void _afterClockJump(AudioChunk c) {
    _clockJumped = false;
    _clockJumps++;
    final endUs = _buffer.endUs ?? c.tStartUs;
    final stretch = (
      fromUs: math.min(endUs, c.tStartUs) - uncertainBeforeJumpUs,
      toUs: math.max(endUs, c.tStartUs),
    );
    _uncertain.add(stretch);
    final held = _wait;
    if (held != null) {
      held.consumedUntilUs = math.max(held.consumedUntilUs, stretch.toUs);
      final first = held.firstDecisiveIn;
      if (first != null && _isUncertain(first)) {
        held.firstDecisive = held.firstDecisiveIn = null;
      }
      // What the held note showed so far may be wrong as well.
      marks = Map.of(marks)..remove(held.event.index);
    }
    final kept = <NoteOutcome>[];
    for (final o in outcomes) {
      final w = _judgedIn[o];
      if (w == null || !_isUncertain(w)) {
        kept.add(o);
        continue;
      }
      notJudged.add((eventIndex: o.eventIndex, bar: o.bar, pass: o.pass));
      marks = Map.of(marks)..remove(o.eventIndex);
    }
    outcomes
      ..clear()
      ..addAll(kept);
    final onsets = _onsets;
    if (onsets != null) {
      // The run's own pulse is taken from the notes that still stand.
      final fresh = _onsets = OnsetTimingReference(
        calibrated: onsets.calibrated,
        windowMs: onsets.windowMs,
      );
      for (final o in kept) {
        if (o.offsetMs != null) fresh.add(o.offsetMs!);
      }
    }
  }

  bool _isUncertain(_Span w) =>
      _uncertain.any((s) => w.fromUs < s.toUs && w.toUs > s.fromUs);

  /// The samples that decide a note, 0.1 s before its window included.
  static _Span _spanOf(NoteWindow w) =>
      (fromUs: w.searchFromUs - 100000, toUs: w.readyAtUs);

  void _leaveUnjudged(_Pending p) => notJudged.add((
    eventIndex: p.event.index,
    bar: p.event.bar,
    pass: p.pass,
  ));

  void _forgetStretches() {
    _clockJumped = false;
    _uncertain.clear();
    _judgedIn.clear();
  }

  /// A grid that cannot be made ends the run; "starting" is not kept (O2-067).
  void _startGrid(int sampleRate) {
    final epoch = _runEpoch;
    unawaited(
      _beginGrid(sampleRate).catchError((Object _) {
        if (epoch == _runEpoch && running) _fail('grid_failed');
      }),
    );
  }

  Future<void> _beginGrid(int sampleRate) async {
    final epoch = _runEpoch;
    final p = MetronomePlan(
      bpm: _tempo.bpm,
      sampleRate: sampleRate,
      beatsPerBar: score.beatsPerBar,
      clicks: _clicks(),
    );
    plan = p;
    // Route and stored latency are read while the click stream starts.
    final setupRead = _readSetup();
    MetronomeAnchor? anchor;
    if (_metronomeSound) {
      final clicks = MetronomeClicks.forSampleRate(sampleRate);
      final waiter = _anchorWait = Completer<MetronomeAnchor?>();
      try {
        await audio.startMetronome(
          MetronomeStreamRequest(
            sampleRate: sampleRate,
            framesPerBeat: p.framesPerBeat,
            beatsPerBar: p.beatsPerBar,
            accent: clicks.accent,
            beat: clicks.beat,
            clicks: p.clicks,
          ),
        );
        anchor = await waiter.future.timeout(
          anchorTimeout,
          onTimeout: () => null,
        );
      } on Object {
        anchor = null;
      }
      // Only this run's own waiter: a stale continuation must not clear the
      // next run's.
      if (identical(_anchorWait, waiter)) _anchorWait = null;
    }
    if (epoch != _runEpoch || !running) return;
    // The route is read once the clicks play (capture has reported it by
    // then); environment and stored values were loaded meanwhile. The run is
    // checked again after the wait, before anything is applied to it.
    if (anchor != null) {
      final read = await setupRead;
      if (epoch != _runEpoch || !running) return;
      _applyRoute(read);
    } else {
      // No clicks (wait mode): the warnings are still worth keeping, but the
      // start does not wait for the probe.
      unawaited(
        setupRead.then((read) {
          if (epoch == _runEpoch && running) _keepFindings(read);
        }),
      );
    }
    if (epoch != _runEpoch || !running) return;
    // Closed meanwhile (a page on top): no line may run without a microphone.
    if (audio.contextLost) return _fail('capture_context_stale');
    final latency = _routeLatency;
    final now = _clock.nowUs(_localUs()) ?? 0;
    // Calibration applies only to an audible click stream: a silent grid
    // has no heard click to be early or late against.
    timeline = anchor == null
        ? MetronomeTimeline(
            anchorUs: now + 400000,
            sampleRate: sampleRate,
            framesPerBeat: p.framesPerBeat,
            source: MetronomeAnchorSource.silent,
          )
        : MetronomeTimeline(
            anchorUs: anchor.anchorUs,
            sampleRate: sampleRate,
            framesPerBeat: anchor.framesPerBeat,
            outputLatencyUs: anchor.outputLatencyUs,
            latencyCorrectionUs:
                latency?.latencyCorrectionUs(
                  outputLatencyUs: anchor.outputLatencyUs,
                ) ??
                0,
            calibrated: latency != null,
            source: MetronomeAnchorSource.native,
          );
    if (rhythm) {
      _onsets = OnsetTimingReference(
        calibrated: timeline!.calibrated,
        windowMs: criteria.onTimeMs!,
      );
    }
    _transport = PracticeTransport(
      score: score,
      countInBeats: p.countInBeats,
      loop: loopRange,
      waitMode: _waitMode,
      resumeAtBeat: _resumeAtBeat,
      startPass: _resumePass,
      pulse: (p.clicks?.spacingOf(0) ?? ClickBars.quarter) / 2,
    );
    phase = PracticePhase.running;
    _notify();
  }

  int get _entryBar => _barOf(_resumeAtBeat ?? loopRange?.start ?? 0);

  /// Clicks of the bar a run counts in with, for the dots before it starts.
  int get clicksAtEntry {
    final clicks = _clicks();
    return clicks == null
        ? score.beatsPerBar
        : score.beatsPerBar * 2 ~/ clicks.spacingOf(0);
  }

  /// The clicks of this run. A held note ("Wait for me") moves the line
  /// against the running stream, so it keeps a steady quarter while a change
  /// of meter lies ahead; a run that resumes behind it has the meter's click.
  ClickBars? _clicks() {
    final loop = loopRange;
    final clicks = score.clicksFrom(
      _entryBar,
      loop: loop == null
          ? null
          : (first: _barOf(loop.start), last: _barOf(loop.end - 1)),
    );
    return _waitMode && (clicks?.lead.isNotEmpty ?? false) ? null : clicks;
  }

  void _onAnchor(MetronomeAnchor a) {
    final wait = _anchorWait;
    if (wait != null && !wait.isCompleted) {
      wait.complete(a);
      return;
    }
    // A later re-anchor (Android underrun) moves the grid; the beat length
    // stays the stream's own.
    final t = timeline;
    if (t != null && t.source == MetronomeAnchorSource.native) {
      timeline = MetronomeTimeline(
        anchorUs: a.anchorUs,
        sampleRate: t.sampleRate,
        framesPerBeat: t.framesPerBeat,
        outputLatencyUs: a.outputLatencyUs,
        latencyCorrectionUs:
            _routeLatency?.latencyCorrectionUs(
              outputLatencyUs: a.outputLatencyUs,
            ) ??
            0,
        calibrated: t.calibrated,
        source: MetronomeAnchorSource.native,
      );
    }
  }

  /// Which route this run is on and whether it has a stored calibration.
  /// Never throws: a missing store or probe means "not calibrated", and so does
  /// one without an answer in the time every other read of a start has.
  Future<({AudioEnvironment env, SetupProfile profile})?> _readSetup() async {
    final store = setup;
    if (store == null) return null;
    try {
      final results = await Future.wait<Object?>([
        environment.read(),
        store.load(),
      ]).timeout(PracticeAudioRootOwner.captureReadTimeout);
      return (
        env: results[0]! as AudioEnvironment,
        profile: results[1]! as SetupProfile,
      );
    } on Object {
      return null;
    }
  }

  void _keepFindings(({AudioEnvironment env, SetupProfile profile})? read) {
    if (read != null) setupFindings = setupWarnings(read.env);
  }

  void _applyRoute(({AudioEnvironment env, SetupProfile profile})? read) {
    final store = setup;
    if (read == null || store == null) return;
    _keepFindings(read);
    final profile = read.profile;
    final route = calibrationRouteOf(inputRoute, read.env);
    calibrationRoute = route;
    _routeLatency = profile.latencyFor(route);
    if (route != null && profile.lastRoute != route) {
      unawaited(
        store
            .update((p) => p.copyWith(lastRoute: route))
            .then((_) {}, onError: (Object _) {}),
      );
    }
  }

  /// Called every frame by the screen (and directly by tests).
  void tick() {
    final t = timeline, transport = _transport, p = plan;
    if (phase != PracticePhase.running || t == null || transport == null) {
      return;
    }
    final now = _clock.nowUs(_localUs());
    if (now == null) return;
    final m = t.beatAt(now);
    beat = MetronomeBeatState.at(
      t,
      now,
      beatsPerBar: p!.beatsPerBar,
      countInBeats: p.countInBeats,
      clicks: p.clicks,
    );
    final step = transport.advance(m);
    displayBeat = step.displayBeat;
    for (final r in step.reached) {
      _expect(r, t);
    }
    if (_wait != null) _serviceWait(now, m);
    _servicePending(now);
    if (transport.finished &&
        _pending.isEmpty &&
        !_analysisInFlight &&
        _wait == null) {
      _finish(completed: true);
      return;
    }
    _notify();
  }

  void _expect(ReachedEvent r, MetronomeTimeline t) {
    final e = r.event;
    if (marks.containsKey(e.index)) {
      // A new loop pass shows the note as pending again.
      marks = Map.of(marks)..remove(e.index);
    }
    final expectedUs = t.beatTimeUs(r.metronomeBeat);
    if (_waitMode) {
      heldEvent = e.index;
      _wait = _WaitTarget(
        event: e,
        pass: r.pass,
        expectedUs: expectedUs,
        sinceLocalUs: _localUs(),
        listenFromUs: expectedUs - config.earlyMs * 1000,
      );
      waitStage = WaitStage.listening;
      return;
    }
    final i = e.index;
    final prev = i > 0 ? score.events[i - 1] : null;
    final next = i + 1 < score.events.length ? score.events[i + 1] : null;
    int us(double beats) => (beats * t.beatUs).round();
    _pending.add(
      _Pending(
        event: e,
        pass: r.pass,
        window: NoteWindow.forNote(
          expectedUs: expectedUs,
          durationUs: us(e.durationBeats),
          prevGapUs: prev == null ? null : us(e.startBeat - prev.startBeat),
          nextGapUs: next == null ? null : us(next.startBeat - e.startBeat),
          config: config,
        ),
      ),
    );
  }

  void _servicePending(int now) {
    if (_analysisInFlight) return;
    while (_pending.isNotEmpty &&
        _isUncertain(_spanOf(_pending.first.window))) {
      _leaveUnjudged(_pending.removeAt(0));
    }
    if (_pending.isEmpty) return;
    final p = _pending.first;
    final w = p.window;
    // [now] runs ahead of the last chunk between two deliveries: judge only
    // when the window's own samples are here, not their zero-filled place.
    final captured = _buffer.endUs;
    if (captured == null || math.min(now, captured) < w.readyAtUs) return;
    _pending.removeAt(0);
    final from = w.searchFromUs - 100000;
    final slice = _buffer.slice(
      from,
      w.readyAtUs,
      flagFromUs: w.searchFromUs,
      flagToUs: w.readyAtUs,
    );
    final request = NoteJudgeRequest(
      samples: slice.samples,
      sampleRate: slice.sampleRate,
      kind: p.event.kind,
      expectedMidi: p.event.midi,
      expectedIndex: slice.indexOf(w.expectedUs),
      searchFrom: slice.indexOf(w.searchFromUs),
      searchTo: slice.indexOf(w.searchToUs),
      analysisMs: w.analysisMs,
      roomFloorDb: hearing.roomFloorDb,
      playback: slice.playback,
      incomplete: slice.incomplete,
      config: config,
    );
    _judging = p;
    _run(request, (j) {
      _judging = null;
      if (_isUncertain(_spanOf(w))) return _leaveUnjudged(p);
      _record(p.event, p.pass, j, w.expectedUs, attackUs: _attackUs(slice, j));
      _judgedIn[outcomes.last] = _spanOf(w);
    });
  }

  int? _attackUs(CaptureSlice s, NoteJudgement j) =>
      j.attackIndex == null ? null : s.timeOf(j.attackIndex!);

  void _run(NoteJudgeRequest request, void Function(NoteJudgement) done) {
    final epoch = _runEpoch;
    _analysisInFlight = true;
    _analyze(request)
        .then((j) {
          _analysisInFlight = false;
          if (epoch != _runEpoch || _disposed) return;
          done(j);
          _notify();
        })
        .catchError((Object _) {
          _analysisInFlight = false;
          if (epoch != _runEpoch || _disposed) return;
          done(
            const NoteJudgement(
              PracticeMark.couldNotHear,
              reason: HearingReason.unclear,
            ),
          );
          _notify();
        });
  }

  void _serviceWait(int clockUs, double m) {
    final w = _wait!;
    waitStage = waitStageOf(_localUs() - w.sinceLocalUs);
    if (_analysisInFlight) return;
    final local = _localUs();
    if (local - _lastWaitCheckLocalUs < 150000) return;
    _lastWaitCheckLocalUs = local;
    // Look only at what was captured: the clock runs ahead of the last chunk.
    final now = math.min(clockUs, _buffer.endUs ?? clockUs);
    final rate = _buffer.sampleRate ?? requestedSampleRate;
    // Only the last 1.5 s: an answer older than that was already analysed.
    final from = math.max(
      math.max(w.listenFromUs, w.consumedUntilUs),
      now - 1500000,
    );
    if (now - from < (config.skipAfterOnsetMs + config.minAnalysisMs) * 1000) {
      return;
    }
    // Not back into a hole: such a slice says nothing about what came after.
    final slice = _buffer.slice(
      math.max(from - 100000, _uncertain.isEmpty ? 0 : _uncertain.last.toUs),
      now,
    );
    final searchFrom = slice.indexOf(from);
    final tail =
        ((config.skipAfterOnsetMs + config.minAnalysisMs) * rate / 1000)
            .round();
    final searchTo = slice.samples.length - tail;
    if (searchTo <= searchFrom) return;
    final available =
        ((slice.samples.length - searchFrom) * 1000 / rate).round() -
        config.skipAfterOnsetMs;
    final request = NoteJudgeRequest(
      samples: slice.samples,
      sampleRate: slice.sampleRate,
      kind: w.event.kind,
      expectedMidi: w.event.midi,
      // Prefer the latest attack: the learner is answering now.
      expectedIndex: searchTo,
      searchFrom: searchFrom,
      searchTo: searchTo,
      analysisMs: available.clamp(config.minAnalysisMs, config.analysisMs),
      roomFloorDb: hearing.roomFloorDb,
      playback: slice.playback,
      incomplete: slice.incomplete,
      config: config,
    );
    _run(request, (j) {
      final target = _wait;
      if (target == null || !identical(target, w)) return;
      final at = _attackUs(slice, j);
      if (at == null) return; // nothing played yet: keep listening
      // The clock jumped meanwhile: only what is played after it counts.
      if (at < target.consumedUntilUs) return;
      target.consumedUntilUs = at + 50000;
      // No `short` here: "wait for me" holds the grid, so the tempo hint
      // ("play them one by one / lower the tempo") would not apply.
      hearing.observe(j, clockUs);
      if (j.mark != PracticeMark.couldNotHear && target.firstDecisive == null) {
        target.firstDecisive = j;
        target.firstDecisiveIn = (
          fromUs: at - 100000,
          toUs: at + (config.skipAfterOnsetMs + config.analysisMs) * 1000,
        );
      }
      if (j.mark == PracticeMark.correct) {
        _record(
          w.event,
          w.pass,
          target.firstDecisive!,
          w.expectedUs,
          attackUs: at,
          observed: false,
        );
        _judgedIn[outcomes.last] = target.firstDecisiveIn!;
        _releaseWait();
      } else if (j.mark == PracticeMark.differentNote) {
        marks = Map.of(marks)
          ..[w.event.index] = StripMark(
            PracticeMark.differentNote,
            observedMidi: j.observedMidi,
          );
      }
    });
  }

  /// "Skip" in "Wait for me" (offered after 8 s).
  void skipHeld() {
    final w = _wait;
    if (w == null) return;
    _record(
      w.event,
      w.pass,
      w.firstDecisive ??
          const NoteJudgement(
            PracticeMark.couldNotHear,
            reason: HearingReason.skipped,
          ),
      w.expectedUs,
      observed: false,
    );
    // A jump seen after the skip takes this verdict back too.
    if (w.firstDecisiveIn case final span?) _judgedIn[outcomes.last] = span;
    _releaseWait();
    _notify();
  }

  void _releaseWait() {
    final t = timeline, transport = _transport;
    _wait = null;
    heldEvent = null;
    waitStage = WaitStage.listening;
    if (t == null || transport == null) return;
    final now = _clock.nowUs(_localUs());
    if (now != null) transport.releaseHeld(t.beatAt(now));
  }

  /// "Listen to this note": the expected note, synthesized on the device
  /// (never a recording). Chunks while it sounds are low confidence.
  Future<void> listenHeld() async {
    final held = heldEvent;
    if (held == null) return;
    final midi = score.events[held].midi;
    final rate = _buffer.sampleRate ?? requestedSampleRate;
    if (midi == null) return;
    final pcm = referenceNote(midi, sampleRate: rate);
    try {
      await audio.playCue(pcm, sampleRate: rate);
    } on Object {
      // A missing reference never stops practice.
    }
  }

  void _record(
    PracticeEvent e,
    int pass,
    NoteJudgement j,
    int expectedUs, {
    int? attackUs,
    bool observed = true,
  }) {
    final t = timeline;
    final onsets = _onsets;
    var mark = j.mark;
    double? timing, offset;
    if (onsets != null) {
      // Rhythm line: a heard attack is judged on its timing (flow mode only;
      // "Wait for me" holds the grid, so a held beat has no timing).
      if (observed && attackUs != null && j.mark == PracticeMark.correct) {
        offset = (attackUs - expectedUs) / 1000;
        final r = onsets.add(offset);
        mark = r.mark;
        timing = r.timingMs;
      }
    } else if (t != null &&
        t.calibrated &&
        attackUs != null &&
        j.mark == PracticeMark.correct) {
      timing = (attackUs - expectedUs) / 1000;
    }
    outcomes.add(
      NoteOutcome(
        eventIndex: e.index,
        bar: e.bar,
        pass: pass,
        mark: mark,
        reason: j.reason,
        expectedMidi: e.midi,
        observedMidi: j.observedMidi,
        centsFromExpected: j.centsFromExpected,
        timingMs: timing,
        offsetMs: offset,
      ),
    );
    marks = Map.of(marks)
      ..[e.index] = StripMark(mark, observedMidi: j.observedMidi);
    if (observed) {
      hearing.observe(
        j,
        _clock.nowUs(_localUs()) ?? 0,
        short: isShortNote(e, score.events, _tempo.bpm),
      );
    }
  }

  void dismissSetupCard() {
    hearing.dismissSetupCard(_clock.nowUs(_localUs()) ?? 0);
    _clockJumpsSeen = _clockJumps;
    _notify();
  }

  /// The bar a lesson beat lies in (clamped to the score).
  int _barOf(double beat) => math.min(
    math.max((beat / score.beatsPerBar).floor(), 0),
    score.barCount - 1,
  );

  /// OST-159 (H-15): the app left the foreground while a run was going, so the
  /// run PAUSES. The microphone is closed (nothing listens in the background),
  /// the take is dropped, notes still waiting for their window are forgotten
  /// WITHOUT a mark ("couldn't hear" is never written for time spent away) and
  /// the listening time stops. The learner then continues
  /// ([resumeAfterBackground]) or starts over ([restartAfterBackground]).
  Future<void> pauseForBackground() async {
    if (!running || _disposed) return;
    final t = _transport;
    final pass = t?.pass ?? _resumePass;
    final from = _resumeAtBeat ?? loopRange?.start ?? 0.0;
    // Still inside the count-in of a resume: the old resume point stands. After
    // the loop wrapped (a later pass than the one resumed in) the line is past
    // that count-in whatever `from` says.
    if (t != null && (t.pass > t.startPass || displayBeat >= from)) {
      // Continue from the start of the earliest bar of this pass that is not
      // fully judged: a note still pending, being analysed or held for.
      var bar = _barOf(displayBeat);
      for (final p in _pending) {
        if (p.pass == pass) bar = math.min(bar, p.event.bar);
      }
      final judging = _judging, held = _wait;
      if (judging != null && judging.pass == pass) {
        bar = math.min(bar, judging.event.bar);
      }
      if (held != null && held.pass == pass) {
        bar = math.min(bar, held.event.bar);
      }
      _resumeAtBeat = barRange(score, bar, bar).start;
    }
    _resumePass = pass;
    final start = _listenStartUs, now = _clock.nowUs(_localUs());
    if (start != null && now != null) {
      _activeBefore += Duration(microseconds: math.max(0, now - start));
    }
    ++_runEpoch;
    _pending.clear();
    _judging = null;
    _wait = null;
    heldEvent = null;
    waitStage = WaitStage.listening;
    unawaited(ownRecorder?.discard());
    phase = PracticePhase.paused;
    _notify();
    await (_closing = _closeAudio());
  }

  /// A page on top closed the microphone of a running line: a pause as well,
  /// never a line that goes on unheard. A start says so itself (O2-067).
  void _pauseWhenCovered() {
    if (phase == PracticePhase.running && audio.contextLost) {
      unawaited(pauseForBackground());
    }
  }

  /// OST-159: "Continue" after a pause: the run restarts from the first note
  /// of the interrupted bar after the normal count-in. That bar's earlier
  /// judgements are dropped, so every note counts once.
  Future<void> resumeAfterBackground({
    PracticeAudioCaptureAction? captureAction,
  }) async {
    if (phase != PracticePhase.paused || _disposed) {
      captureAction?.retire();
      return;
    }
    await _closing;
    final at = _resumeAtBeat;
    if (at != null) {
      final bar = _barOf(at);
      outcomes.removeWhere((o) => o.pass == _resumePass && o.bar >= bar);
      notJudged.removeWhere((o) => o.pass == _resumePass && o.bar >= bar);
      marks = {
        for (final e in marks.entries)
          if (score.events[e.key].bar < bar) e.key: e.value,
      };
    }
    final epoch = ++_runEpoch;
    _buffer.clear();
    _clock.reset();
    _forgetStretches();
    _floorLevels.clear();
    _pending.clear();
    plan = null;
    timeline = null;
    _transport = null;
    _onsets = null;
    inputRoute = AudioRoute.unknown;
    calibrationRoute = null;
    setupFindings = const [];
    _routeLatency = null;
    displayBeat = (at ?? loopRange?.start ?? 0.0) - score.beatsPerBar;
    _stopping = false;
    _listenStartUs = null;
    phase = PracticePhase.starting;
    _notify();
    await _openCapture(epoch, captureAction);
  }

  /// OST-159: "Start over" after a pause: a fresh run, every counter reset.
  Future<void> restartAfterBackground({
    PracticeAudioCaptureAction? captureAction,
  }) async {
    if (phase != PracticePhase.paused) {
      captureAction?.retire();
      return;
    }
    await _closing;
    await start(captureAction: captureAction);
  }

  /// OST-150: the learner leaves a running run to check the setup (the live
  /// hint card's button). The run is dropped, NOT finished: the microphone is
  /// closed (the setup wizard needs it), the take is discarded, nothing is
  /// judged or marked any more, there is no summary (no result page, never
  /// counted for the weekly goal) and no failure. Every counter is reset
  /// ([_reset]), the hearing ones too, so the hint card does not return with
  /// the old counters; the phase is `idle` and a new Play starts a fresh run.
  /// (The background pause keeps the counters and so is not used here.)
  Future<void> stopForSetup() async {
    if (!running || _disposed) return;
    ++_runEpoch;
    unawaited(ownRecorder?.discard());
    // Reset and go idle FIRST (a tick or a late analysis during the close can
    // then neither write a mark nor finish the run); the capture closes after.
    _reset();
    phase = PracticePhase.idle;
    _notify();
    _drainClose = true;
    final closing = _closing = _closeAudio();
    await closing;
    if (identical(_closing, closing)) _closing = null;
  }

  /// User stop. A loop run ("practice") ends with its summary; a stopped
  /// single run is kept as a summary too but never counts for the gate.
  Future<void> stop() async {
    if (!running) return;
    if (outcomes.isEmpty && notJudged.isEmpty) {
      ++_runEpoch;
      unawaited(ownRecorder?.discard());
      phase = PracticePhase.idle;
      beat = _noBeat;
      await _closeAudio();
      _notify();
      return;
    }
    _finish(completed: false);
  }

  void _finish({required bool completed}) {
    ++_runEpoch;
    beat = _noBeat;
    final start = _listenStartUs, now = _clock.nowUs(_localUs());
    _activeDuration =
        _activeBefore +
        (start == null || now == null
            ? Duration.zero
            : Duration(microseconds: math.max(0, now - start)));
    final onsets = _onsets;
    if (onsets != null && !onsets.calibrated) {
      // Uncalibrated rhythm run: every onset against the whole run's median.
      final remarked = onsets.remark(outcomes);
      outcomes
        ..clear()
        ..addAll(remarked);
      final latest = <int, NoteOutcome>{};
      for (final o in outcomes) {
        final prev = latest[o.eventIndex];
        if (prev == null || o.pass >= prev.pass) latest[o.eventIndex] = o;
      }
      marks = {
        ...marks,
        for (final o in latest.values) o.eventIndex: StripMark(o.mark),
      };
    }
    summary = PracticeRunSummary.of(
      score: score,
      outcomes: List.of(outcomes),
      notJudged: [for (final n in notJudged) n.eventIndex],
      bpm: _tempo.bpm,
      openBpm: _tempo.openBpm,
      targetBpm: _tempo.targetBpm,
      completed: completed,
      loopUsed: _loopBars != null,
      waitUsed: _waitMode && !freeTempo,
      timingCalibrated: timeline?.calibrated ?? false,
      criteria: criteria,
      loudestDb: hearing.loudestDb,
      loudestInLineDb: hearing.loudestInLineDb,
    );
    phase = PracticePhase.finished;
    unawaited(ownRecorder?.seal());
    _pending.clear();
    _wait = null;
    heldEvent = null;
    unawaited(_closeAudio());
    _notify();
  }

  void _fail(String reason) {
    ++_runEpoch;
    failure = reason;
    phase = PracticePhase.failed;
    unawaited(ownRecorder?.discard());
    _pending.clear();
    _wait = null;
    heldEvent = null;
    unawaited(_closeAudio());
    _notify();
  }

  /// O2-064: waits until the microphone, this run's or any other owner's, has
  /// closed. False = still open or not confirmed closed (no camera then).
  Future<bool> microphoneClosed() async {
    await _lastClose; // never throws; the coordinator knows a failed close
    return awaitCaptureClosed();
  }

  Future<void>? _lastClose;
  Future<void> _closeAudio() => _lastClose = _closeCapture();

  Future<void> _closeCapture() async {
    _stopping = true;
    try {
      await audio.stopMetronome();
      await audio.stop();
    } on Object {
      // The capture close latch reports itself on the next start.
    }
    _buffer.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_runEpoch;
    unawaited(_chunkSub?.cancel());
    unawaited(_statusSub?.cancel());
    unawaited(_anchorSub?.cancel());
    unawaited(ownRecorder?.discard());
    _buffer.clear();
    super.dispose();
  }
}

/// A short synthesized reference note (stiff-string model, deterministic).
Float64List referenceNote(int midi, {required int sampleRate}) {
  final hz = 440 * math.pow(2, (midi - 69) / 12).toDouble();
  final pluck = SyntheticString.pluck(
    f0Hz: hz,
    sampleRate: sampleRate,
    seconds: 1.2,
    pickNoiseLevel: 0,
    peak: .5,
  );
  // Fade the last 50 ms so the cue ends without a step.
  final fade = (sampleRate * .05).round();
  for (var i = 0; i < fade && i < pluck.length; i++) {
    pluck[pluck.length - 1 - i] *= i / fade;
  }
  return pluck;
}

final class _Pending {
  _Pending({required this.event, required this.pass, required this.window});
  final PracticeEvent event;
  final int pass;
  final NoteWindow window;
}

final class _WaitTarget {
  _WaitTarget({
    required this.event,
    required this.pass,
    required this.expectedUs,
    required this.sinceLocalUs,
    required this.listenFromUs,
  }) : consumedUntilUs = listenFromUs;
  final PracticeEvent event;
  final int pass;
  final int expectedUs, sinceLocalUs, listenFromUs;
  int consumedUntilUs;
  NoteJudgement? firstDecisive;

  /// The capture time [firstDecisive] was judged from.
  _Span? firstDecisiveIn;
}

typedef _Span = ({int fromUs, int toUs});
