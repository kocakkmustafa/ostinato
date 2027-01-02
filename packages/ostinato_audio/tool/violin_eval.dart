// Measures the violin engine on isolated recorded notes (TinySOL layout:
// `Vn-<technique>-<note>-<dynamic>-...wav`, 16 bit PCM).
//
//   dart run tool/violin_eval.dart <folder> [--phone]
//
// `--phone` adds a 120 Hz high-pass and noise (30 dB below the signal).
// Prints one report; the numbers of record are in
// docs/research/violin-listening-engine.md.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart' show SyntheticTone;
import 'package:ostinato_audio/violin.dart';

const _names = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B'
];
const _file = r'Vn-ord-([A-G]#?)(\d)-(pp|mf|ff)-';

({List<double> x, int rate}) _readWav(File file) {
  final bytes = file.readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  var at = 12, rate = 0, channels = 0, bits = 0;
  while (at + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes, at, at + 4);
    final size = data.getUint32(at + 4, Endian.little);
    if (id == 'fmt ') {
      channels = data.getUint16(at + 10, Endian.little);
      rate = data.getUint32(at + 12, Endian.little);
      bits = data.getUint16(at + 22, Endian.little);
    } else if (id == 'data') {
      if (bits != 16) throw FormatException('$bits bit: ${file.path}');
      final n = math.min(size, bytes.length - at - 8) ~/ (2 * channels);
      return (
        x: List<double>.generate(n, (i) {
          var s = 0.0;
          for (var c = 0; c < channels; c++) {
            s += data.getInt16(at + 8 + 2 * (i * channels + c), Endian.little);
          }
          return s / channels / 32768;
        }),
        rate: rate,
      );
    }
    at += 8 + size + (size & 1);
  }
  throw FormatException('no data: ${file.path}');
}

/// Plays [x] faster by [cents] (cubic interpolation).
List<double> _shift(List<double> x, double cents) {
  final step = math.pow(2, cents / 1200).toDouble();
  return List<double>.generate(((x.length - 3) / step).floor(), (i) {
    final p = 1 + i * step;
    final k = p.floor().clamp(1, x.length - 3), u = p - k;
    final a = x[k - 1], b = x[k], c = x[k + 1], d = x[k + 2];
    return b +
        0.5 *
            u *
            (c -
                a +
                u * (2 * a - 5 * b + 4 * c - d + u * (3 * (b - c) + d - a)));
  });
}

/// First and last sample within 35 dB of the loudest 10 ms.
({int from, int to}) _sounding(List<double> x, int rate) {
  final size = rate ~/ 100;
  final power = [
    for (var i = 0; i + size <= x.length; i += size)
      x.sublist(i, i + size).fold(0.0, (s, v) => s + v * v) / size
  ];
  final floor = power.reduce(math.max) / math.pow(10, 3.5);
  return (
    from: power.indexWhere((p) => p > floor) * size,
    to: (power.lastIndexWhere((p) => p > floor) + 1) * size,
  );
}

/// A note as it stands in a phrase: from its start, [seconds] long, 15 ms fade.
List<double> _head(List<double> x, int rate, double seconds) {
  final s = _sounding(x, rate);
  final out =
      x.sublist(s.from, math.min(s.to, s.from + (seconds * rate).round()));
  final fade = rate * 15 ~/ 1000;
  for (var i = 0; i < fade && i < out.length; i++) {
    out[out.length - 1 - i] *= i / fade;
  }
  return out;
}

String _at(List<double> sorted, double q) => sorted.isEmpty
    ? '-'
    : sorted[(q * (sorted.length - 1)).round()].toStringAsFixed(1);

void main(List<String> args) {
  final phone = args.contains('--phone');
  final files = Directory(args.first)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => RegExp(_file).hasMatch(f.uri.pathSegments.last))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) {
    stderr.writeln('no recordings under ${args.first}');
    exit(66);
  }

  final reasons = <String, int>{};
  final cents = <double>[], shiftError = <double>[];
  final extra = <String, int>{};
  var oneStart = 0;
  final notes = <({int midi, String dyn, List<double> x, int rate})>[];
  for (final f in files) {
    final m = RegExp(_file).firstMatch(f.uri.pathSegments.last)!;
    final midi = 12 * (int.parse(m[2]!) + 1) + _names.indexOf(m[1]!);
    var (:x, :rate) = _readWav(f);
    if (phone) {
      x = SyntheticTone.addNoise(
          SyntheticTone.phoneHighpass(x, sampleRate: rate),
          snrDb: 30);
    }
    notes.add((midi: midi, dyn: m[3]!, x: x, rate: rate));

    ViolinIntonation measure(List<double> y) {
      final s = _sounding(y, rate);
      return const ViolinIntonationMeter().measure(
          const ViolinPitchTracker().track(y, sampleRate: rate),
          targetMidi: midi,
          fromUs: s.from * 1000000 ~/ rate,
          toUs: s.to * 1000000 ~/ rate);
    }

    final r = measure(x);
    reasons.update(r.reason.name, (v) => v + 1, ifAbsent: () => 1);
    if (r.reason == ViolinIntonationReason.heard) {
      cents.add(r.cents!);
      final up = measure(_shift(x, 20));
      if (up.reason == ViolinIntonationReason.heard) {
        shiftError.add((up.cents! - r.cents! - 20).abs());
      }
    } else {
      stdout.writeln('  not heard: ${f.uri.pathSegments.last} ${r.reason.name} '
          '${r.cents?.toStringAsFixed(0) ?? ''}');
    }

    final starts = const ViolinStartDetector()
        .detect([...List<double>.filled(rate ~/ 5, 0), ...x], sampleRate: rate);
    if (starts.length == 1 &&
        starts.single.kind == ViolinStartKind.fromSilence) {
      oneStart++;
    }
    for (final s in starts.skip(1)) {
      extra.update(s.kind.name, (v) => v + 1, ifAbsent: () => 1);
    }
  }
  cents.sort();
  shiftError.sort();
  stdout.writeln('recordings ${files.length}${phone ? ' (phone)' : ''}');
  stdout.writeln('intonation $reasons');
  stdout.writeln('cents against the named note: p5 ${_at(cents, .05)} '
      'median ${_at(cents, .5)} p95 ${_at(cents, .95)}');
  stdout.writeln('+20 cent shift, error: median ${_at(shiftError, .5)} '
      'p95 ${_at(shiftError, .95)} max ${_at(shiftError, 1)} '
      'n ${shiftError.length}');
  stdout.writeln('single held note: exactly one start $oneStart, '
      'further events $extra');

  // Joins made from two recorded notes of one dynamic, a step of 1 or 2
  // semitones: a new stroke, a re-bowed same note, and a slur (crossfade).
  for (final kind in ['new stroke', 'same note again', 'slur']) {
    final found = <String, int>{};
    var n = 0;
    for (var i = 0; i + 2 < notes.length; i++) {
      final a = notes[i];
      final b = kind == 'same note again'
          ? a
          : notes
              .where((o) =>
                  o.dyn == a.dyn &&
                  (o.midi - a.midi == 2 || o.midi == a.midi + 1))
              .firstOrNull;
      if (b == null || a.rate != b.rate) continue;
      n++;
      final rate = a.rate;
      final first = _head(a.x, rate, 1.0);
      var second = _head(b.x, rate, 1.0);
      var join = first.length;
      List<double> phrase;
      if (kind == 'slur') {
        // Both from the sustain, overlapped 20 ms with equal power.
        final over = rate ~/ 50, cut = rate * 3 ~/ 10;
        if (second.length <= cut + over) continue;
        second = second.sublist(cut);
        final keep = first.sublist(0, first.length - rate * 15 ~/ 1000);
        join = keep.length - over;
        phrase = [
          ...keep.sublist(0, join),
          for (var k = 0; k < over; k++)
            keep[join + k] * math.cos(math.pi / 2 * k / over) +
                second[k] * math.sin(math.pi / 2 * k / over),
          ...second.sublist(over),
        ];
      } else {
        phrase = [...first, ...second];
      }
      final starts = const ViolinStartDetector().detect(
          [...List<double>.filled(rate ~/ 5, 0), ...phrase],
          sampleRate: rate);
      final atUs = 200000 + join * 1000000 ~/ rate;
      final near = starts.where((s) => (s.tUs - atUs).abs() < 150000).toList();
      found.update(near.isEmpty ? 'missed' : near.first.kind.name, (v) => v + 1,
          ifAbsent: () => 1);
    }
    stdout.writeln('join "$kind": n $n, found as $found');
  }
}
