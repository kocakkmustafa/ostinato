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

/// The check with a microphone and an ear that are stand-ins.
final class TuningCheckRig {
  TuningCheckRig({SetupProfileStore? store})
    : store = store ?? MemorySetupProfileStore() {
    controller = PianoTuningController(
      store: this.store,
      source: source,
      look: (_, _, _) async => queue.isEmpty ? nothingHeard : queue.removeAt(0),
      now: () => tuningDay,
    );
  }

  final SetupProfileStore store;
  final source = FakeAudioSource();
  final queue = <TunerAnalysis>[];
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
  }
}
