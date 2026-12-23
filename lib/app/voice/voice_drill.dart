import 'dart:convert';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show Int64List;
import 'package:ostinato/src/rust/api.dart';

import '../curriculum/v1_lesson.dart';
import '../practice/loop/rust_note_judge.dart' show loadNoteJudge;
import 'voice_tone.dart';

/// O2-158: the questions of the voice course come from Rust, and so does the
/// verdict. This file only converts; it never decides by itself whether a round
/// is passed.
abstract interface class VoiceDrillPort {
  Future<List<VoiceDrillQuestion>> round(V1Drill drill, int seed);

  Future<VoiceDrillVerdict> verdict(
    V1Drill drill,
    int seed,
    int minCorrect,
    List<List<int>> given,
  );
}

/// The bridge. A round is a few microseconds of work, so it needs no isolate.
final class RustVoiceDrill implements VoiceDrillPort {
  const RustVoiceDrill();

  static String _json(V1Drill d) =>
      jsonEncode({'type': d.type, 'count': d.count, 'params': d.params});

  @override
  Future<List<VoiceDrillQuestion>> round(V1Drill drill, int seed) async {
    await loadNoteJudge();
    return voiceDrillRound(drillJson: _json(drill), seed: seed);
  }

  @override
  Future<VoiceDrillVerdict> verdict(
    V1Drill drill,
    int seed,
    int minCorrect,
    List<List<int>> given,
  ) async {
    await loadNoteJudge();
    return voiceDrillVerdict(
      drillJson: _json(drill),
      seed: seed,
      minCorrect: minCorrect,
      given: [for (final g in given) Int64List.fromList(g)],
    );
  }
}

/// The right answers a round of this lesson needs.
int voiceDrillNeeds(V1Lesson lesson) =>
    lesson.practice.pass.minCorrect ?? lesson.practice.drill!.count;

List<VoicePart> voiceDrillSound(List<VoiceDrillTone> tones) => [
  for (final t in tones)
    (
      at: t.atMs / 1000,
      midi: t.cents / 100,
      // A small gap keeps two equal notes apart.
      seconds: t.lengthMs / 1000 * .95,
      gain: t.gain / 100,
      timbre: t.voiceLike ? VoiceTimbre.voice : VoiceTimbre.plain,
    ),
];

/// A line of `situations.rs` as a person reads it: `3:h` is a held 3, `4:e` a
/// short 4, `~` a tie, `‸` the place that is asked for.
String voiceSpotLine(String line) => line
    .replaceAll('-ing', '‑ing')
    .split(' ')
    .map((bar) {
      if (!RegExp(r'\d').hasMatch(bar) && !bar.startsWith('w')) return bar;
      return bar
          .split('-')
          .map(
            (note) => note
                .replaceAll(':q', '')
                .replaceAll(':h', ' –')
                .replaceAll(':w', ' – – –')
                .replaceAll(':e', '♪')
                .replaceAll('~', ' ⁀')
                .replaceAll(RegExp(r'^w$'), '– – – –'),
          )
          .join(' ');
    })
    .join(' ');
