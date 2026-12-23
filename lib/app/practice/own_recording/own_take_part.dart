import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../loop/reference_passage.dart';

/// One playable stretch of a take: at most [kMaxReferenceSeconds], because the
/// permitted output plays no longer clip (O2-096).
final class OwnTakePart {
  const OwnTakePart({
    required this.samples,
    required this.sampleRate,
    required this.start,
    required this.total,
  });

  final Float32List samples;

  /// What the output accepts: 44100 or 48000.
  final int sampleRate;

  /// Where the part begins in the take, and how long the take is.
  final Duration start, total;

  /// Where the next part begins; [total] when this is the last one.
  Duration get end {
    final e =
        start + Duration(microseconds: samples.length * 1000000 ~/ sampleRate);
    return total - e < const Duration(milliseconds: 1) ? total : e;
  }
}

const int _header = 44;

/// Reads the part of the WAV [path] (written by `encodeWav`: 16 bit, mono)
/// that begins at [from]. Local file only; throws when it is not such a file.
OwnTakePart readOwnTakePart(String path, Duration from) {
  final file = File(path).openSync();
  try {
    final head = file.readSync(_header);
    if (head.length < _header) throw const FormatException('no take');
    final h = ByteData.sublistView(head);
    String tag(int at) => String.fromCharCodes(head, at, at + 4);
    final rate = h.getUint32(24, Endian.little);
    if (tag(0) != 'RIFF' ||
        tag(8) != 'WAVE' ||
        h.getUint16(20, Endian.little) != 1 ||
        h.getUint16(22, Endian.little) != 1 ||
        h.getUint16(34, Endian.little) != 16 ||
        rate == 0) {
      throw const FormatException('not a take');
    }
    final frames =
        math.min(h.getUint32(40, Endian.little), file.lengthSync() - _header) ~/
        2;
    if (frames <= 0) throw const FormatException('empty take');
    final first = (from.inMicroseconds * rate / 1e6).round().clamp(
      0,
      frames - 1,
    );
    final n = math.min(frames - first, rate * kMaxReferenceSeconds);
    file.setPositionSync(_header + first * 2);
    final pcm = ByteData.sublistView(file.readSync(n * 2));
    final x = Float32List(pcm.lengthInBytes ~/ 2);
    for (var i = 0; i < x.length; i++) {
      x[i] = pcm.getInt16(i * 2, Endian.little) / 32768;
    }
    final (samples, playRate) = _playable(x, rate);
    Duration at(int frame) => Duration(microseconds: frame * 1000000 ~/ rate);
    return OwnTakePart(
      samples: samples,
      sampleRate: playRate,
      start: at(first),
      total: at(frames),
    );
  } finally {
    file.closeSync();
  }
}

/// A headset microphone may record at another rate; the output takes two.
(Float32List, int) _playable(Float32List x, int rate) {
  const out = 48000;
  if (rate == 44100 || rate == out) return (x, rate);
  final y = Float32List(math.max(1, x.length * out ~/ rate));
  for (var i = 0; i < y.length; i++) {
    final at = i * rate / out;
    final k = math.min(at.floor(), x.length - 1);
    final next = math.min(k + 1, x.length - 1);
    y[i] = x[k] + (x[next] - x[k]) * (at - k);
  }
  return (y, out);
}
