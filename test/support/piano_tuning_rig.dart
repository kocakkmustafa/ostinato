import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/piano/piano_tuning.dart';
import 'package:ostinato/app/piano/piano_tuning_controller.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

final tuningDay = DateTime.utc(2026, 12, 26, 9);
const tuningRate = 48000;

double keyHz(num midi, [double cents = 0]) =>
    440 * math.pow(2, (midi - 69 + cents / 100) / 12).toDouble();

TunerAnalysis keyHeard(num midi, double cents, {bool confident = true}) =>
    TunerAnalysis.reading(
      TunerPitch(f0Hz: keyHz(midi, cents), confident: confident),
    );

const nothingHeard = TunerAnalysis.refused(TunerRefusal.tooQuiet);

/// Two steady looks at each key.
List<TunerAnalysis> threeKeys(double a4, double c4, double c3) => [
  for (final (midi, cents) in [(69, a4), (60, c4), (48, c3)]) ...[
    keyHeard(midi, cents),
    keyHeard(midi, cents),
  ],
];

PianoTuning measuredTuning(double cents) =>
    (combinePianoTuning([cents, cents, cents], at: tuningDay)!
            as PianoTuningKept)
        .tuning;

/// A phone memory that answers, or fails to write, when the test says so.
final class HeldProfileStore implements SetupProfileStore {
  HeldProfileStore([PianoTuning? saved])
    : profile = SetupProfile.empty.withPianoTuning(saved);

  SetupProfile profile;
  bool failWrites = false;
  Completer<void>? hold;

  @override
  Future<SetupProfile> load() async {
    await hold?.future;
    return profile;
  }

  @override
  Future<SetupProfile> update(
    SetupProfile Function(SetupProfile) change,
  ) async {
    final fail = failWrites;
    await hold?.future;
    if (fail) throw StateError('no room');
    return profile = change(profile);
  }
}

/// The check with a microphone and an ear that are stand-ins.
final class TuningCheckRig {
  TuningCheckRig({SetupProfileStore? store})
    : store = store ?? MemorySetupProfileStore() {
    controller = PianoTuningController(
      store: this.store,
      source: _Input(this),
      look: (samples, _, _) async {
        longestLook = math.max(longestLook, samples.length);
        return queue.isEmpty ? nothingHeard : queue.removeAt(0);
      },
      now: () => tuningDay,
    );
  }

  final SetupProfileStore store;
  final source = FakeAudioSource();
  final _lost = StreamController<AudioSurfaceState>.broadcast();

  /// The input stops by itself, as it does when the app loses the focus.
  Future<void> loseMicrophone(WidgetTester t) async {
    await source.stop();
    _lost.add(const AudioStopped());
    await _turn(t);
  }

  final queue = <TunerAnalysis>[];

  /// Samples of the longest sound a look was given.
  int longestLook = 0;
  late final PianoTuningController controller;

  PianoTuning? get kept =>
      (store as MemorySetupProfileStore).profile.pianoTuning;

  Future<void> _turn(WidgetTester? t) async {
    for (var i = 0; i < 4; i++) {
      t == null ? await Future<void>.delayed(Duration.zero) : await t.pump();
    }
  }

  Future<void> room([WidgetTester? t]) async {
    await _turn(t);
    source.pushChunk(List<double>.filled(tuningRate, .0005));
    await _turn(t);
  }

  Future<void> looks(List<TunerAnalysis> heard, [WidgetTester? t]) async {
    queue.addAll(heard);
    for (var i = 0; queue.isNotEmpty && i < 200; i++) {
      source.pushChunk(List<double>.filled(tuningRate ~/ 4, .001));
      await _turn(t);
    }
    expect(queue, isEmpty, reason: 'every look was taken');
  }

  Future<void> close() async {
    controller.dispose();
    await source.dispose();
    await _lost.close();
  }
}

/// [FakeAudioSource] that can also stop by itself.
final class _Input implements AudioSource {
  _Input(this._rig) {
    _rig.source.status.listen(_status.add, onDone: _status.close);
    _rig._lost.stream.listen(_status.add);
  }
  final TuningCheckRig _rig;
  final _status = StreamController<AudioSurfaceState>.broadcast();

  @override
  Stream<AudioChunk> get chunks => _rig.source.chunks;
  @override
  Stream<AudioSurfaceState> get status => _status.stream;
  @override
  Future<void> start({required int sampleRate}) =>
      _rig.source.start(sampleRate: sampleRate);
  @override
  Future<void> stop() => _rig.source.stop();
}
