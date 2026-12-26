// O2-164: measures the piano tuning check against
// `docs/piano/TUNING-CHECK-LIMITS.md`, on made-up sounds and, where its files
// were fetched, on the recorded piano. Not part of the suite:
//   flutter test tool/piano_tuning/measure_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/piano/piano_tuning.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio_fixture_io.dart';

const rate = 48000;
const offsets = [-38.0, -25.0, -12.0, -4.0, 0.0, 7.0, 15.0, 28.0, 38.0];
const variants = 4;

/// Stiffness per key, from a stiff small piano to a long one.
const stiffness = {
  69: [6e-4, 8e-4, 1e-3, 1.3e-3],
  60: [2.5e-4, 3.5e-4, 5e-4, 7e-4],
  48: [1e-4, 1.8e-4, 3e-4, 5e-4],
};

double hz(num midi, double cents) =>
    440 * math.pow(2, (midi - 69 + cents / 100) / 12).toDouble();

/// Three strings of one key, not quite in unison, held for [seconds].
Float64List key(int midi, double cents, int variant, {double seconds = 4.5}) {
  final rng = math.Random(midi * 100 + variant);
  final b =
      (stiffness[midi] ??
      stiffness[midi > 64 ? 69 : (midi > 54 ? 60 : 48)]!)[variant];
  final detune = [0.0, .3 + .5 * rng.nextDouble(), 0.0];
  detune[2] = -detune[1];
  Float64List? sum;
  for (var s = 0; s < 3; s++) {
    final x = SyntheticString.pluck(
      f0Hz: hz(midi, cents + detune[s]),
      sampleRate: rate,
      seconds: seconds,
      inharmonicityB: b,
      pluckPosition: .12 + .01 * variant,
      fundamentalDecaySeconds: 2.2 - .4 * variant,
      spectralTilt: 1.2,
      pickNoiseLevel: .1,
      peak: .15,
      seed: 7 + variant * 3 + s,
    );
    final into = sum ??= Float64List(x.length);
    for (var i = 0; i < x.length; i++) {
      into[i] += x[i];
    }
  }
  return sum!;
}

/// Silence of 0.8 s, then the keys with half a second between them.
Float64List stream(List<Float64List> sounds) {
  final gap = (rate * .5).round(), lead = (rate * .8).round();
  final out = Float64List(
    lead + sounds.fold<int>(0, (n, s) => n + s.length + gap),
  );
  var at = lead;
  for (final s in sounds) {
    out.setAll(at, s);
    at += s.length + gap;
  }
  return out;
}

final Float64List room = () {
  final rng = math.Random(5);
  final ir = Float64List((rate * .4).round())..[0] = 1;
  for (var i = 200; i < ir.length; i++) {
    ir[i] = .05 * (rng.nextDouble() * 2 - 1) * math.exp(-6.9 * i / ir.length);
  }
  return ir;
}();

PhoneChannelConfig phone(int variant) => PhoneChannelConfig(
  name: 'v$variant',
  impulseResponse: room,
  noise: ChannelNoise.pink,
  snrDb: variant.isEven ? 40 : 20,
  lowCutHz: 120,
  agc: variant >= 2,
);

/// Feeds [x] as the screen does: the rolling buffer, a look every 250 ms, or
/// every [everyMs] where a phone needs longer for one look.
List<PianoTuningStep> listen(
  PianoTuningRun run,
  List<double> x, {
  int? sr,
  int everyMs = 250,
  int? bufferMs,
}) {
  final r = sr ?? rate;
  final size = (bufferMs ?? kPianoTuningBufferMs) * r ~/ 1000;
  final steps = <PianoTuningStep>[];
  final lead = x.sublist(0, (r * .5).round());
  final floor =
      10 *
      math.log(
        math.max(1e-10, lead.fold(0.0, (a, v) => a + v * v) / lead.length),
      ) /
      math.ln10;
  for (var end = size ~/ 2; end <= x.length; end += r * everyMs ~/ 1000) {
    if (run.complete) break;
    steps.add(
      run.add(
        analyzeTunerBuffer(
          x.sublist(math.max(0, end - size), end),
          sampleRate: r,
          profile: kPianoTunerProfile,
          roomFloorDb: floor,
        ),
      ),
    );
  }
  return steps;
}

final out = StringBuffer();
void say(String s) {
  // ignore: avoid_print
  print(s);
  out.writeln(s);
}

void report(String name, int cases, List<double> errors) {
  final a = [for (final e in errors) e.abs()]..sort();
  final within = a.where((e) => e <= 5).length;
  say(
    '| $name | $cases | ${errors.length} | '
    '${a.isEmpty ? '-' : a[a.length ~/ 2].toStringAsFixed(2)} | '
    '${a.isEmpty ? '-' : a.last.toStringAsFixed(2)} | $within |',
  );
}

void main() {
  // Beside the classes of the limits document, no limit of its own.
  test('slow looks', timeout: Timeout.none, () {
    say('| Buffer | Look every | whole checks | complete | "not sure" shown |');
    say('|---|---|---|---|---|');
    final short = tunerBufferMs(kPianoTunerProfile);
    final watch = Stopwatch();
    var looks = 0;
    for (final (buffer, every) in [
      (short, 350),
      for (final every in const [250, 300, 350, 400, 500, 700, 900])
        (kPianoTuningBufferMs, every),
    ]) {
      var complete = 0, unsure = 0;
      for (final o in offsets) {
        for (var v = 0; v < variants; v++) {
          final run = PianoTuningRun();
          final x = PhoneChannel.apply(
            stream([for (final k in kPianoTuningKeys) key(k, o, v)]),
            rate,
            phone(v),
            seed: v + 9,
          );
          watch.start();
          final steps = listen(run, x, everyMs: every, bufferMs: buffer);
          watch.stop();
          looks += steps.length;
          if (run.complete) complete++;
          unsure += steps.where((s) => s == PianoTuningStep.unsure).length;
        }
      }
      say(
        '| $buffer ms | $every ms | ${offsets.length * variants} | '
        '$complete | $unsure |',
      );
    }
    say('one look here: ${watch.elapsedMilliseconds / looks} ms');
  });

  test('measure', timeout: Timeout.none, () {
    say('| Class | cases | shown | median error | largest error | within 5 |');
    say('|---|---|---|---|---|---|');
    for (final (name, channel) in [('A clean', false), ('B phone', true)]) {
      for (final k in kPianoTuningKeys) {
        final errors = <double>[];
        for (final o in offsets) {
          for (var v = 0; v < variants; v++) {
            var x = stream([key(k, o, v)]);
            if (channel) x = PhoneChannel.apply(x, rate, phone(v), seed: v + 1);
            final run = PianoTuningRun(keys: [k]);
            listen(run, x);
            if (run.complete) errors.add(run.keyCents.single - o);
          }
        }
        report('$name $k', offsets.length * variants, errors);
      }
    }
    final whole = <double>[];
    var wrongKey = 0, wrongCases = 0;
    for (final o in offsets) {
      for (var v = 0; v < variants; v++) {
        final run = PianoTuningRun();
        listen(
          run,
          PhoneChannel.apply(
            stream([for (final k in kPianoTuningKeys) key(k, o, v)]),
            rate,
            phone(v),
            seed: v + 9,
          ),
        );
        final made = combinePianoTuning(run.keyCents, at: DateTime(2026));
        if (made is PianoTuningKept) whole.add(made.tuning.cents - o);
      }
    }
    report('C whole check', offsets.length * variants, whole);
    for (final k in kPianoTuningKeys) {
      for (final by in [-12, -7, -1, 1, 7, 12]) {
        for (final (i, o) in [-38.0, 0.0, 38.0].indexed) {
          final run = PianoTuningRun(keys: [k]);
          listen(
            run,
            PhoneChannel.apply(stream([key(k + by, o, i)]), rate, phone(i)),
          );
          wrongCases++;
          if (run.complete) wrongKey++;
        }
      }
    }
    say('D wrong key taken: $wrongKey of $wrongCases');
    var shown = 0, silent = 0;
    for (final k in kPianoTuningKeys) {
      for (final noise in ChannelNoise.values) {
        for (final level in [.002, .05]) {
          final x = noise == ChannelNoise.none
              ? Float64List(rate * 5)
              : PhoneChannel.generateNoise(noise, rate * 5, rate, 3);
          for (var i = 0; i < x.length; i++) {
            x[i] = (x[i] * level).clamp(-1.0, 1.0);
          }
          final run = PianoTuningRun(keys: [k]);
          listen(run, x);
          silent++;
          if (run.complete) shown++;
        }
      }
    }
    say('E number without a key: $shown of $silent');
    for (final (name, midi) in [
      ('AF-R002-piano-c3', 48),
      ('AF-R003-piano-c4', 60),
      ('AF-R004-piano-a4', 69),
    ]) {
      final file = File('fixtures/audio-real/$name.wav');
      if (!file.existsSync()) {
        say('F $name: file not on this computer, not measured');
        continue;
      }
      final wav = PcmWav.readFile(file.path);
      final run = PianoTuningRun(keys: [midi]);
      listen(run, wav.samples, sr: wav.sampleRate);
      say('F $name: ${run.complete ? run.keyCents.single : 'not shown'}');
    }
    final target = Platform.environment['PIANO_TUNING_OUT'];
    if (target != null) File(target).writeAsStringSync('$out');
  });
}
