import 'dart:math' as math;

import 'voice_rules.dart';
import 'voice_state.dart';

/// Question 11: measuring the comfortable range. One direction a day, half
/// step by half step from the speaking pitch, one pass, and never past the cap
/// even if it still feels easy.
enum VoiceDirection { down, up }

/// The direction that is measured on this day; null = none is left today.
/// Low comes first, high on another day; later the older one.
VoiceDirection? voiceDirectionFor(VoiceState s, DateTime now) {
  final today = voiceDay(now);
  if (s.lowOn == today || s.highOn == today) return null;
  if (s.low == null) return VoiceDirection.down;
  if (s.high == null) return VoiceDirection.up;
  return (s.highOn ?? '').compareTo(s.lowOn ?? '') < 0
      ? VoiceDirection.up
      : VoiceDirection.down;
}

/// The last note that may be tried in [d].
int voiceCap(VoiceState s, VoiceDirection d, DateTime now) {
  final start = s.speakingPitch!;
  final saved = d == VoiceDirection.down ? s.low : s.high;
  if (saved == null) {
    return d == VoiceDirection.down
        ? start - kVoiceFirstDown
        : start + kVoiceFirstUp;
  }
  final last = s.widenedAt;
  final wider = last == null || now.difference(last) >= kVoiceWidenEvery
      ? kVoiceWiden
      : 0;
  return d == VoiceDirection.down ? saved - wider : saved + wider;
}

/// Saves [lastEasy], the last note that was easy. A narrower result counts at
/// once and in full, a wider one never past [voiceCap].
VoiceState voiceMeasured(
  VoiceState s,
  VoiceDirection d,
  int lastEasy,
  DateTime now,
) {
  final cap = voiceCap(s, d, now);
  final day = voiceDay(now);
  if (d == VoiceDirection.down) {
    final note = math.min(math.max(lastEasy, cap), s.high ?? s.speakingPitch!);
    final old = s.low;
    return s.copyWith(
      low: note,
      lowOn: day,
      widenedAt: old != null && note < old ? now : null,
    );
  }
  final note = math.max(math.min(lastEasy, cap), s.low ?? s.speakingPitch!);
  final old = s.high;
  return s.copyWith(
    high: note,
    highOn: day,
    widenedAt: old != null && note > old ? now : null,
  );
}

/// The middle of the pitches of several short sounds ("mm-hm", free hums), as
/// a whole MIDI note. Null with fewer than [atLeast] of them.
int? voiceMiddle(List<double> midi, {required int atLeast}) {
  if (midi.length < atLeast) return null;
  final sorted = [...midi]..sort();
  final n = sorted.length;
  final middle = n.isOdd
      ? sorted[n ~/ 2]
      : (sorted[n ~/ 2 - 1] + sorted[n ~/ 2]) / 2;
  final note = middle.round();
  return note < 24 || note > 96 ? null : note;
}
