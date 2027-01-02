// The free recordings fetched by fetch_tinysol.py.
import 'dart:io';
import 'dart:math' as math;

import '../../tool/audio_fixture_io.dart';
import 'sounds.dart';
import 'trials.dart';

/// MIDI number of a name such as `C#4` (C4 is 60), else null.
int? midiOfName(String name) {
  final m = RegExp(r'^([A-G])(#|b)?(-?\d)$').firstMatch(name);
  if (m == null) return null;
  const steps = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  final accidental = switch (m[2]) {
    '#' => 1,
    'b' => -1,
    _ => 0,
  };
  return 12 * (int.parse(m[3]!) + 1) + steps[m[1]]! + accidental;
}

/// TinySOL names end `...-<note>-<loudness>-<string>-<take>.wav`.
int? midiOfFile(String path) {
  for (final part in path.split(Platform.pathSeparator).last.split('-')) {
    final midi = midiOfName(part);
    if (midi != null) return midi;
  }
  return null;
}

/// Where a recorded note begins: the first 5 ms within 30 dB of its loudest.
/// The set has no hand-marked beginnings, so timing on it is approximate.
int startOf(List<double> x) {
  final step = (sampleRate * .005).round();
  final levels = [
    for (var i = 0; i + step <= x.length; i += step) rmsDbOf(x, i, i + step),
  ];
  if (levels.isEmpty) return 0;
  final top = levels.reduce(math.max);
  return levels.indexWhere((l) => l > top - 30) * step;
}

final class Recording {
  const Recording(this.midi, this.note);
  final int midi;

  /// One second at most, starting at the note's beginning.
  final List<double> note;
}

/// The notes of [folder] inside [low]..[high], in a fixed order.
List<Recording> load(Directory folder, int low, int high) {
  if (!folder.existsSync()) return const [];
  final files = folder.listSync().whereType<File>().map((f) => f.path).toList()
    ..sort();
  final out = <Recording>[];
  for (final path in files) {
    final midi = midiOfFile(path);
    if (midi == null || midi < low || midi > high) continue;
    final wav = PcmWav.readFile(path);
    if (wav.sampleRate != sampleRate) {
      throw FormatException('unexpected rate ${wav.sampleRate} in $path');
    }
    final mono = wav.toMono();
    final start = startOf(mono);
    final end = math.min(mono.length, start + sampleRate);
    final note = mono.sublist(start, end);
    final fade = math.min(note.length, (sampleRate * .03).round());
    for (var i = 0; i < fade; i++) {
      note[note.length - 1 - i] *= i / fade;
    }
    out.add(Recording(midi, note));
  }
  return out;
}

Clip recordedClip(Recording r, Condition c, {int seed = 1}) {
  final pre = (preRollSeconds * sampleRate).round();
  return Clip(
    hear([...List<double>.filled(pre, 0), ...r.note], c, seed: seed),
    r.midi,
    pre,
  );
}
