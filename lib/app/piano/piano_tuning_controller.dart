import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio/practice_audio_root.dart';
import '../practice/setup/setup_profile_store.dart';
import '../tuner/tuner_analysis.dart';
import '../tuner/tuner_check_memory.dart';
import '../tuner/tuner_controller.dart';
import 'piano_tuning.dart';

typedef PianoTuningLook =
    Future<TunerAnalysis> Function(
      List<double> samples,
      int sampleRate,
      double roomFloorDb,
    );

/// O2-164: the tuning check of a piano. The tuner's own controller owns the
/// microphone (start, route, room level, rolling buffer in memory, close); this
/// one asks for three keys and keeps one value on the phone.
final class PianoTuningController extends ChangeNotifier {
  PianoTuningController({
    required this.store,
    AudioSource? source,
    PianoTuningLook? look,
    DateTime Function()? now,
  }) : _look = look ?? _lookOffMain,
       _now = now ?? DateTime.now {
    _tuner = TunerController(
      source: source,
      analyzer: _analyze,
      // Not the tuner's "tuned today": that one belongs to the guitar.
      memory: TunerCheckMemory(),
      bufferMs: kPianoTuningBufferMs,
    )..addListener(_notify);
  }

  /// Looks without a sound before the page says that it heard nothing
  /// (four looks in a second).
  static const int quietLooks = 32;

  final SetupProfileStore store;
  final PianoTuningLook _look;
  final DateTime Function() _now;
  late final TunerController _tuner;

  PianoTuningRun? run;
  PianoTuningStep step = PianoTuningStep.waiting;

  /// What the last three keys gave, once it is on the phone; null before that
  /// and after a stop.
  PianoTuningResult? result;

  /// The value on the phone.
  PianoTuning? saved;
  bool loaded = false;
  bool saveFailed = false;
  int _quiet = 0;
  int _writes = 0;
  bool _disposed = false;

  TunerPhase get phase => _tuner.phase;
  bool get canStart => _tuner.canStart;

  /// False while a microphone is held: [closeAgain] first, then start.
  bool get captureGateReady => _tuner.captureGateReady;
  Future<bool> closeAgain() => _tuner.closeAgain();
  bool get active => _tuner.isActive;

  /// Ended before the third key, and not by [stop]: the app lost the
  /// microphone, for example behind the phone's own control panel.
  bool get cutOff =>
      run?.complete == false && !active && phase == TunerPhase.idle;

  Future<void> load() async {
    try {
      saved = (await store.load()).pianoTuning;
    } on Object {
      saved = null;
    }
    loaded = true;
    _notify();
  }

  Future<void> start({PracticeAudioCaptureAction? captureAction}) async {
    if (!canStart || !captureGateReady) {
      captureAction?.retire();
      return;
    }
    run = PianoTuningRun();
    step = PianoTuningStep.waiting;
    result = null;
    saveFailed = false;
    _quiet = 0;
    await _tuner.start(captureAction: captureAction);
  }

  /// Stopped by the person: nothing changes.
  Future<void> stop() async {
    run = null;
    await _tuner.stop();
  }

  Future<void> delete() {
    // Also a result that is still being written: it is not shown after this.
    run = null;
    result = null;
    return _keep(null);
  }

  Future<TunerAnalysis> _analyze(
    List<double> samples,
    int sampleRate,
    double roomFloorDb,
    PreciseTunerProfile _,
  ) async {
    final current = run;
    final analysis = await _look(samples, sampleRate, roomFloorDb);
    if (!_disposed && active && current != null && identical(current, run)) {
      _take(current, analysis);
    }
    // The tuner's own readout is not shown here.
    return const TunerAnalysis.refused(TunerRefusal.insufficientSamples);
  }

  void _take(PianoTuningRun current, TunerAnalysis analysis) {
    final next = current.add(analysis);
    if (next == PianoTuningStep.waiting) {
      if (++_quiet >= quietLooks) step = PianoTuningStep.unsure;
    } else {
      _quiet = 0;
      step = next;
    }
    if (current.complete) {
      unawaited(_tuner.stop());
      unawaited(_finish(current));
    }
    _notify();
  }

  /// Says what came out only when the phone has it.
  Future<void> _finish(PianoTuningRun current) async {
    final made = combinePianoTuning(current.keyCents, at: _now());
    // A piano without one offset has none: an older value goes.
    await _keep(made is PianoTuningKept ? made.tuning : null);
    if (_disposed || !identical(current, run)) return;
    result = made;
    _notify();
  }

  Future<void> _keep(PianoTuning? value) async {
    final write = ++_writes;
    saveFailed = false;
    try {
      saved = (await store.update((p) => p.withPianoTuning(value))).pianoTuning;
    } on Object {
      // An older write says nothing about the newer one.
      if (write == _writes) saveFailed = true;
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tuner
      ..removeListener(_notify)
      ..dispose();
    super.dispose();
  }
}

Future<TunerAnalysis> _lookOffMain(
  List<double> samples,
  int sampleRate,
  double roomFloorDb,
) => Isolate.run(
  () => analyzeTunerBuffer(
    samples,
    sampleRate: sampleRate,
    profile: kPianoTunerProfile,
    roomFloorDb: roomFloorDb,
  ),
);
