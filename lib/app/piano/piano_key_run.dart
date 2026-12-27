import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../../src/rust/api.dart';
import '../audio/audio_capture_channel.dart';
import '../audio/audio_input_controller.dart';
import '../audio/practice_audio_root.dart';
import '../curriculum/v1_lesson.dart';
import '../midi/keyboard_offset.dart';
import '../midi/midi_event.dart';
import '../midi/midi_keyboard.dart';
import '../practice/loop/metronome.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_rhythm.dart' show RhythmTiming;
import '../practice/setup/audio_environment.dart';
import '../practice/setup/setup_profile_store.dart';
import 'piano_task.dart';

/// O2-166: whether a run judged by the microphone passes a part of a level
/// test. The gate of a lesson counts only the notes it could decide; a test
/// asks for the share of all of them.
bool microphonePasses(PracticeRunSummary run, V1Lesson lesson) {
  final criteria = PassCriteria.forLesson(lesson);
  final need =
      criteria.minCorrect ?? (criteria.minAccuracy * run.total - 1e-9).ceil();
  return run.gate.passed && run.correct >= need;
}

enum PianoKeyPhase { idle, starting, running, finished, failed }

/// Why a run ended without a result.
enum PianoKeyFailure { microphone, keyboardLost, other }

/// What a keyboard run shows. Nothing of it is stored.
final class PianoKeyResult {
  const PianoKeyResult({
    required this.report,
    required this.source,
    required this.withClick,
    required this.timingKnown,
  });

  final KeyRunReport report;
  final MidiSource source;
  final bool withClick;

  /// The delay of this keyboard on this output was measured (O2-162). Without
  /// it nothing is said about early or late.
  final bool timingKnown;

  int get notes => report.notes.length;
  int get hits =>
      report.notes.where((n) => n.status == KeyNoteStatus.hit).length;
  int get extra => report.extra.length;

  /// Null when not judged.
  ({int right, int judged})? get onTime =>
      timingKnown ? _of(report.notes.map((n) => n.onTime)) : null;

  ({int right, int judged})? get lengths => _of(
    report.notes.map(
      (n) => n.length == null ? null : n.length == KeyNoteLength.right,
    ),
  );

  /// Of all strikes with more than one key. One with a key missing was not
  /// pressed together; the judge itself says nothing about it.
  ({int right, int judged})? get together => _of(
    report.strikes.where((s) => s.notes > 1).map((s) => s.together ?? false),
  );

  /// O2-166: whether this run passes a part of a level test. Notes: the share of
  /// the level, or the count the lesson names for keys looked for one by one;
  /// as many extra keys as wrong ones are allowed. Timing counts only when the
  /// delay was measured; else nobody can tell the player from the phone.
  bool passes(V1Lesson lesson) {
    final criteria = PassCriteria.forLesson(lesson);
    final need = lesson.practice.tempo == null && criteria.minCorrect != null
        ? criteria.minCorrect!
        : (criteria.minAccuracy * notes - 1e-9).ceil();
    if (hits < need || extra > notes - need) return false;
    if (!timingKnown) return true;
    final timing = onTime;
    return timing != null &&
        timing.right / timing.judged + 1e-9 >=
            (RhythmTiming.onTimeRatio[lesson.level] ?? .75);
  }

  static ({int right, int judged})? _of(Iterable<bool?> verdicts) {
    final judged = verdicts.nonNulls.toList();
    return judged.isEmpty
        ? null
        : (right: judged.where((v) => v).length, judged: judged.length);
  }
}

/// O2-164: a lesson line played on a connected keyboard.
///
/// With the click the run needs the microphone's stream, because only that one
/// tells when the click sounded, on the clock of the keys; its sound is thrown
/// away. Without the click it needs nothing but the keyboard, and only which
/// keys and in what order is judged.
///
/// The keyboard of the start stays the keyboard of the run. When it goes away,
/// or the app leaves the screen, the run ends without a result.
final class PianoKeyRun extends ChangeNotifier {
  PianoKeyRun({
    required this.task,
    required this.keyboard,
    required this.audio,
    required this.store,
    required this.judge,
    this.environment = const AudioEnvironmentProbe(),
    this.anchorTimeout = const Duration(milliseconds: 1500),
  });

  /// A key this much before the first beat already belongs to the line; the
  /// judge's own early window.
  static const earlyUs = 160000;

  /// The phone corrects the click's frame as the two clocks drift apart. Moves
  /// up to this much in all are that; the line stays where it began.
  static const driftUs = 15000;

  /// A constant lateness (the phone's delay, never measured) up to this much
  /// is taken off before keys are matched, but never more than half a beat.
  static const maxShiftUs = 500000;

  final PianoTask task;
  final MidiKeyboard keyboard;
  final AudioInputController audio;
  final SetupProfileStore store;
  final KeyJudge judge;
  final AudioEnvironmentProbe environment;
  final Duration anchorTimeout;

  PianoKeyPhase phase = PianoKeyPhase.idle;
  PianoKeyFailure? failure;
  PianoKeyResult? result;

  /// The last run ended without one key; there is no result to show.
  bool nothingPlayed = false;

  /// The line so far, judged after every key.
  KeyRunReport? live;

  /// Whole beats since the start of the line; negative in the count-in, null
  /// without the click or before it sounds.
  int? beat;

  bool get busy =>
      phase == PianoKeyPhase.starting || phase == PianoKeyPhase.running;

  /// The microphone of the run before is still closing.
  bool get closing => _closing > 0;
  int _closing = 0;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _presses = <_Press>[];
  MidiSource? _source;
  int? _bpm;
  int? _rate;
  MetronomePlan? _plan;
  Completer<MetronomeAnchor>? _anchor;
  KeyboardOffset? _offset;
  String? _offsetKey;
  bool _ending = false;

  /// Beat 0 of the line on the clock of the keys, for this keyboard.
  int? _startUs;
  int _lastUs = 0;
  int _run = 0;
  bool _disposed = false;

  double get _beatUs => _plan!.framesPerBeat * 1e6 / _plan!.sampleRate;

  /// [bpm] null: without the click.
  Future<void> start(
    MidiSource source, {
    int? bpm,
    PracticeAudioCaptureAction? captureAction,
  }) async {
    if (busy || closing || _disposed) {
      captureAction?.retire();
      return;
    }
    ++_run;
    forget();
    _source = source;
    _bpm = bpm;
    _ending = false;
    beat = null;
    _presses.clear();
    _rate = null;
    _plan = null;
    _anchor = null;
    _offset = null;
    _offsetKey = null;
    _startUs = null;
    _lastUs = 0;
    if (!keyboard.sources.value.any(_same)) {
      // Gone between the tap and now.
      captureAction?.retire();
      _bpm = null;
      return _fail(PianoKeyFailure.keyboardLost);
    }
    keyboard.sources.addListener(_sourcesChanged);
    _subscriptions.add(keyboard.events.listen(_onKey));
    if (bpm == null) {
      captureAction?.retire();
      return _set(PianoKeyPhase.running);
    }
    _set(PianoKeyPhase.starting);
    _subscriptions.addAll([
      audio.chunks.listen(_onChunk),
      audio.status.listen(_onStatus),
      audio.metronomeAnchors.listen(_onAnchor),
    ]);
    await audio.start(
      sampleRate: 48000,
      captureAction: captureAction,
      sessionMode: AudioSessionMode.playAndRecord,
    );
  }

  /// Drops what the run before has left, so that it is never shown as the
  /// result of the next one.
  void forget() {
    if (busy) return;
    failure = null;
    result = null;
    live = null;
    nothingPlayed = false;
  }

  /// The keyboard of this run, as long as it is connected.
  MidiSource? get source => _source;

  bool _same(MidiSource s) => _source!.isSameKeyboard(s);

  void _sourcesChanged() {
    if (busy && !keyboard.sources.value.any(_same)) {
      _fail(
        keyboard.status.value == MidiKeyboardStatus.suspended
            ? PianoKeyFailure.other
            : PianoKeyFailure.keyboardLost,
      );
    }
  }

  /// The app has left the screen.
  void interrupt() {
    if (busy) _fail(PianoKeyFailure.other);
  }

  void _onStatus(AudioSurfaceState s) {
    if (!busy) return;
    switch (s) {
      case AudioPermissionDenied():
        _fail(PianoKeyFailure.microphone);
      case AudioCalibrating():
        // Another output has another delay.
        if (_startUs != null) _fail(PianoKeyFailure.other);
      case AudioStarting() || AudioStreaming():
        break;
      case AudioUnavailable() || AudioSetupFailed() || AudioStopped():
        _fail(PianoKeyFailure.other);
    }
  }

  void _onAnchor(MetronomeAnchor a) {
    final wait = _anchor;
    if (wait != null && !wait.isCompleted) return wait.complete(a);
    if (_startUs == null || !busy) return;
    final moved = _startOf(a);
    if ((moved - _startUs!).abs() <= driftUs) return;
    // The click has moved (a hole in the sound). In the count-in the line moves
    // with it; later the keys before and after belong to two clicks.
    if ((beat ?? 0) >= 0) return _fail(PianoKeyFailure.other);
    _startUs = moved;
  }

  /// The offset runs from the click's frame to the key and so holds the output
  /// delay too; without one the phone's own estimate has to do.
  int _startOf(MetronomeAnchor a) =>
      a.anchorUs +
      (_offset?.offsetUs ?? a.outputLatencyUs) +
      (_plan!.countInBeats * _beatUs).round();

  void _onChunk(AudioChunk c) {
    if (!busy) return;
    if (_rate == null) {
      _rate = c.sampleRate;
      unawaited(_startClick(c.sampleRate));
      return;
    }
    final start = _startUs;
    if (start == null || _ending) return;
    final now = c.tStartUs + c.samples.length * 1000000 ~/ c.sampleRate;
    if (now > _lastUs) _lastUs = now;
    final line = live;
    if (line == null) return;
    // The last keys may be held or come late.
    final end = start + line.totalBeats * _beatUs + math.max(600000.0, _beatUs);
    if (_lastUs > end) return finish();
    final next = ((_lastUs - start) / _beatUs).floor();
    if (next == beat) return;
    beat = next;
    _judgeSoFar();
  }

  Future<void> _startClick(int rate) async {
    final run = _run;
    final key = await _readOffsetKey();
    KeyboardOffset? offset;
    try {
      offset = key == null ? null : (await store.load()).keyboardOffsets[key];
    } on Object {
      // Unknown: the timing is not judged.
    }
    if (run != _run || !busy) return;
    _offset = offset;
    _offsetKey = key;
    final line = _schedule();
    if (line == null) return;
    final plan = _plan = MetronomePlan(
      bpm: _bpm!,
      sampleRate: rate,
      beatsPerBar: line.beatsPerBar,
    );
    final clicks = MetronomeClicks.forSampleRate(rate);
    final wait = _anchor = Completer<MetronomeAnchor>();
    MetronomeAnchor? anchor;
    try {
      await audio.startMetronome(
        MetronomeStreamRequest(
          sampleRate: rate,
          framesPerBeat: plan.framesPerBeat,
          beatsPerBar: plan.beatsPerBar,
          accent: clicks.accent,
          beat: clicks.beat,
        ),
      );
      anchor = await wait.future.timeout(anchorTimeout);
    } on Object {
      anchor = null;
    }
    if (run != _run || !busy) return;
    if (anchor == null) return _fail(PianoKeyFailure.other);
    _startUs = _startOf(anchor);
    beat = -plan.countInBeats;
    live = line;
    _set(PianoKeyPhase.running);
  }

  /// Which measured delay belongs to this keyboard on the output of now.
  Future<String?> _readOffsetKey() async {
    final source = _source!;
    try {
      return keyboardOffsetKey(
        source,
        calibrationRouteOf(AudioRoute.unknown, await environment.read()),
      );
    } on Object {
      return null;
    }
  }

  KeyRunReport? _schedule() {
    try {
      return task.schedule(judge);
    } on Object {
      _fail(PianoKeyFailure.other);
      return null;
    }
  }

  void _onKey(MidiKeyEvent e) {
    if (phase != PianoKeyPhase.running ||
        _ending ||
        !keyboard.sources.value.any((s) => s.id == e.sourceId && _same(s))) {
      return;
    }
    switch (e) {
      case MidiNoteOn():
        final start = _startUs;
        // Trying keys in the count-in is no part of the run.
        if (start != null && e.timeUs < start - earlyUs) return;
        _presses.add(_Press(e.sourceId, e.channel, e.note, e.timeUs));
      case MidiNoteOff():
        for (final p in _presses.reversed) {
          if (p.open && p.matches(e)) {
            p.open = false;
            if (e.cause.isPlayed) p.upUs = e.timeUs;
            break;
          }
        }
      case MidiPedal():
        return;
    }
    if (e.timeUs > _lastUs) _lastUs = e.timeUs;
    _judgeSoFar();
    if (_bpm == null &&
        _presses.every((p) => !p.open) &&
        (live?.notes.every((n) => n.status == KeyNoteStatus.hit) ?? false)) {
      finish();
    }
  }

  /// Without a measured delay nobody knows how late the click reaches the ear.
  /// The keys are then matched by their order first, and the middle lateness
  /// is taken off; else a right key would count as "not played" only for being
  /// late, while the page says that timing is not judged.
  double _shiftMs(List<KeyRunPress> presses) {
    if (_offset != null || presses.isEmpty) return 0;
    final late = <double>[
      for (final n in judge(input: task.input(presses: presses)).notes)
        if (n.press case final i?)
          presses[i].downMs - n.startBeat * _beatUs / 1000,
    ]..sort();
    if (late.isEmpty) return 0;
    final middle = late[late.length ~/ 2];
    return middle.abs() * 1000 <= math.min(maxShiftUs, _beatUs / 2)
        ? middle
        : 0;
  }

  KeyRunReport? _judged({required bool playing}) {
    final bpm = _bpm;
    final zero = _startUs ?? 0;
    final presses = [
      for (final p in _presses)
        KeyRunPress(
          midi: p.note,
          downMs: (p.downUs - zero) / 1000,
          upMs: p.upUs == null ? null : (p.upUs! - zero) / 1000,
        ),
    ];
    try {
      return judge(
        input: task.input(
          presses: presses,
          // The click's own beat, rounded to frames, not the written tempo.
          bpm: bpm == null ? null : 60e6 / _beatUs,
          startMs: bpm == null ? 0 : _shiftMs(presses),
          nowMs: playing ? (_lastUs - zero) / 1000 : null,
          calibrated: _offset != null,
        ),
      );
    } on Object {
      return null;
    }
  }

  void _judgeSoFar() {
    final report = _judged(playing: true);
    if (report == null) return _fail(PianoKeyFailure.other);
    live = report;
    if (!_disposed) notifyListeners();
  }

  /// The line is over, or the person says so.
  void finish() {
    if (phase != PianoKeyPhase.running || _ending) return;
    final report = _judged(playing: false);
    if (report == null) return _fail(PianoKeyFailure.other);
    // Nothing was played: there is nothing to tell.
    if (_presses.isEmpty) {
      nothingPlayed = true;
      return cancel();
    }
    if (_offset == null) return _publish(report);
    _ending = true;
    unawaited(_confirmOutput(report));
  }

  /// A phone may tell nothing when the sound goes elsewhere in the run, for
  /// example to headphones. Their delay is another one, so the measured one
  /// says nothing about these keys.
  Future<void> _confirmOutput(KeyRunReport report) async {
    final run = _run;
    final key = await _readOffsetKey();
    if (run != _run || !busy) return;
    key == _offsetKey ? _publish(report) : _fail(PianoKeyFailure.other);
  }

  void _publish(KeyRunReport report) {
    ++_run;
    _close();
    live = report;
    result = PianoKeyResult(
      report: report,
      source: _source!,
      withClick: _bpm != null,
      timingKnown: _offset != null,
    );
    _set(PianoKeyPhase.finished);
  }

  /// The person stops the run: no result.
  void cancel() {
    if (!busy) return;
    ++_run;
    live = null;
    _close();
    _set(PianoKeyPhase.idle);
  }

  void _fail(PianoKeyFailure why) {
    ++_run;
    failure = why;
    live = null;
    _close();
    _set(PianoKeyPhase.failed);
  }

  void _close() {
    beat = null;
    keyboard.sources.removeListener(_sourcesChanged);
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    if (_bpm != null) unawaited(_stopAudio());
  }

  Future<void> _stopAudio() async {
    _closing++;
    try {
      await audio.stopMetronome();
      await audio.stop();
    } on Object {
      // The capture close latch reports itself on the next start.
    }
    _closing--;
    if (!_disposed) notifyListeners();
  }

  void _set(PianoKeyPhase next) {
    phase = next;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    ++_run;
    super.dispose();
  }
}

final class _Press {
  _Press(this.sourceId, this.channel, this.note, this.downUs);

  final String sourceId;
  final int channel, note, downUs;

  /// When the player let go. Null while held, and for an end the app or the
  /// keyboard wrote itself: then the length is not judged.
  int? upUs;
  bool open = true;

  bool matches(MidiNoteOff e) =>
      e.sourceId == sourceId && e.channel == channel && e.note == note;
}
