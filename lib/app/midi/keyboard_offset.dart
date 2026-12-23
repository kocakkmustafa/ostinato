import '../practice/setup/latency_calibration.dart';
import 'midi_event.dart';

/// O2-162: how late a keyboard reports, pure Dart.
///
/// Like the microphone's `RouteLatency` this is a whole way, not one part of
/// it: from the click's frame on the output stream (`anchorUs + frame / rate`)
/// to the time stamp of the key struck on the click that was heard. It holds
/// the phone's output delay, the connection's delay and the player's own habit.
/// So it belongs to one keyboard, one kind of connection AND one output, and
/// where one of them is another, the offset is unknown.
///
/// The limits are chosen, not verified on a real keyboard.
const int kOffsetListenClicks = 4;
const int kOffsetTapClicks = 8;
const int kOffsetMinTaps = 6;

/// Interquartile range of the distances. People tap with about 20 to 40 ms.
const int kOffsetMaxSpreadUs = 50000;

/// Most people strike a little before a click, hence the negative side. The
/// window is shorter than one beat, so a tap counts for one click only. A whole
/// way longer than [kOffsetMaxUs] can't be told from an early tap on the next
/// click; no such connection is expected, none was measured.
const int kOffsetMinUs = -100000;
const int kOffsetMaxUs = 400000;

final class KeyboardOffset {
  const KeyboardOffset({
    required this.offsetUs,
    required this.spreadUs,
    required this.taps,
    required this.measuredAt,
  });

  final int offsetUs;
  final int spreadUs;
  final int taps;
  final DateTime measuredAt;

  Map<String, Object?> toJson() => {
    'offsetUs': offsetUs,
    'spreadUs': spreadUs,
    'taps': taps,
    'measuredAt': measuredAt.toUtc().toIso8601String(),
  };

  /// Null for anything this app would not have measured: then the offset is
  /// unknown, and the rest of the profile stays.
  static KeyboardOffset? tryParse(Object? json) {
    if (json
        case {
          'offsetUs': final int offsetUs,
          'spreadUs': final int spreadUs,
          'taps': final int taps,
          'measuredAt': final String at,
        }
        when offsetUs >= kOffsetMinUs &&
            offsetUs <= kOffsetMaxUs &&
            spreadUs >= 0 &&
            spreadUs <= kOffsetMaxSpreadUs &&
            taps >= kOffsetMinTaps) {
      final measuredAt = DateTime.tryParse(at);
      if (measuredAt != null) {
        return KeyboardOffset(
          offsetUs: offsetUs,
          spreadUs: spreadUs,
          taps: taps,
          measuredAt: measuredAt,
        );
      }
    }
    return null;
  }
}

/// The name an offset is kept under: the keyboard's own name, else its model,
/// marked so that it is never taken for a name. Null when neither is certain
/// (two of one maker may be two models) or the output is unknown: then nothing
/// may be measured or used.
String? keyboardOffsetKey(MidiSource source, CalibrationRoute? output) {
  final model = source.model;
  final known = model ?? source.name;
  if (known.isEmpty || output == null) return null;
  final way = source.bluetooth ? 'bluetooth' : 'cable';
  return '$way${model == null ? '' : '-model'}/${output.name}/$known';
}

sealed class KeyboardOffsetResult {
  const KeyboardOffsetResult();
}

final class KeyboardOffsetMeasured extends KeyboardOffsetResult {
  const KeyboardOffsetMeasured(this.offset);
  final KeyboardOffset offset;
}

final class KeyboardOffsetTooFewTaps extends KeyboardOffsetResult {
  const KeyboardOffsetTooFewTaps(this.taps);
  final int taps;
}

final class KeyboardOffsetUneven extends KeyboardOffsetResult {
  const KeyboardOffsetUneven(this.spreadUs);
  final int spreadUs;
}

/// [clicksUs] are the clicks to tap with, [keysUs] all keys struck, both on
/// the clock of the microphone and of `MidiKeyEvent.timeUs`.
KeyboardOffsetResult measureKeyboardOffset({
  required List<int> clicksUs,
  required List<int> keysUs,
  required DateTime at,
}) {
  final distances = <int>[];
  final keys = [...keysUs]..sort();
  for (final click in clicksUs) {
    // The first key counts: a chord is one tap.
    final near = keys.where(
      (k) => k >= click + kOffsetMinUs && k <= click + kOffsetMaxUs,
    );
    if (near.isNotEmpty) distances.add(near.first - click);
  }
  if (distances.length < kOffsetMinTaps) {
    return KeyboardOffsetTooFewTaps(distances.length);
  }
  distances.sort();
  final n = distances.length;
  // Outwards where a quarter falls between two taps: rather too wide.
  final spread = distances[((n - 1) * 3 / 4).ceil()] - distances[(n - 1) ~/ 4];
  if (spread > kOffsetMaxSpreadUs) return KeyboardOffsetUneven(spread);
  return KeyboardOffsetMeasured(
    KeyboardOffset(
      offsetUs: (distances[(n - 1) ~/ 2] + distances[n ~/ 2]) ~/ 2,
      spreadUs: spread,
      taps: n,
      measuredAt: at.toUtc(),
    ),
  );
}

/// A judgement in time about one key.
sealed class KeyTiming {
  const KeyTiming();
}

/// The offset is unknown: the screen says "timing not judged" and shows no
/// early, late or number.
final class KeyTimingNotJudged extends KeyTiming {
  const KeyTimingNotJudged();
}

final class KeyTimingKnown extends KeyTiming {
  const KeyTimingKnown(this.deviationUs);

  /// Negative is early.
  final int deviationUs;
}

/// The one way from a key's time stamp to early or late, for every
/// connection. [expectedUs] is the note's frame on the output stream, without
/// any delay added.
KeyTiming keyTiming({
  required int keyUs,
  required int expectedUs,
  required KeyboardOffset? offset,
}) => offset == null
    ? const KeyTimingNotJudged()
    : KeyTimingKnown(keyUs - expectedUs - offset.offsetUs);
