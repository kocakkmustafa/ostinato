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

  /// What the last three keys gave; null before that and after a stop.
  PianoTuningResult? result;

  /// The value on the phone.
  PianoTuning? saved;
  bool loaded = false;
  bool saveFailed = false;
  int _quiet = 0;
  bool _disposed = false;

  TunerPhase get phase => _tuner.phase;
  bool get canStart => _tuner.canStart;
  bool get active => _tuner.isActive;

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
    if (!canStart) {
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
      result = combinePianoTuning(current.keyCents, at: _now());
      unawaited(_tuner.stop());
      // A piano without one offset has none: an older value goes.
      unawaited(
        _keep(switch (result) {
          PianoTuningKept(:final tuning) => tuning,
          _ => null,
        }),
      );
    }
    _notify();
  }

  Future<void> _keep(PianoTuning? value) async {
    saveFailed = false;
    try {
      saved = (await store.update((p) => p.withPianoTuning(value))).pianoTuning;
    } on Object {
      saveFailed = true;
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
