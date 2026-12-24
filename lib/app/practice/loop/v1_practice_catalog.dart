import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../curriculum/v1_lesson.dart';
import '../../drill/drill_dictation.dart';
import 'practice_score.dart';
import 'practice_staff.dart';

/// The v1 guitar lessons the measured practice loop can run: microphone
/// lessons (`M`, `M!`) with a written pitch sequence, or a rhythm-only line
/// in an A3 lesson (onset timing). Course order = lesson id
/// order (`gtr-s1-m02-02` < `gtr-s1-m02-03` < … < `gtr-s1-test`).
final class V1PracticeCatalog {
  V1PracticeCatalog(Iterable<V1Lesson> lessons)
    : lessons = List.unmodifiable(
        lessons.where(isPracticable).toList()
          ..sort((a, b) => a.id.compareTo(b.id)),
      );

  static const String assetPrefix = 'content/v1/gtr/';

  final List<V1Lesson> lessons;

  List<String> get orderedIds => [for (final l in lessons) l.id];

  V1Lesson? nextAfter(String id) {
    final i = lessons.indexWhere((l) => l.id == id);
    return i < 0 || i + 1 >= lessons.length ? null : lessons[i + 1];
  }

  /// Technique tokens the single-note judge cannot carry (guide §3.3):
  /// double stops `C3/E4`, hammer-on `h`, pull-off `p`, slide ` / `, bend
  /// `b`/`pb`, release `r`, vibrato `vib`.
  static final RegExp technique = RegExp(
    r'(?:^|\s)(?:h|p|b|pb|r|vib|/)(?=\s|$)|[A-G][#b♯♭]?\d/[A-G]',
  );

  /// The number the texts of [l] give [bar] (0-based).
  static int barNumber(V1Lesson l, int bar) =>
      scoreOf(l)?.barNumber(bar) ?? bar + 1;

  /// The lesson's line as the practice screen runs it (guitar power chords
  /// before a rhythm are labels); null without a sequence or when the line
  /// does not parse.
  static PracticeScore? scoreOf(V1Lesson l, {int seed = 0}) {
    final seq = l.practice.sequence ?? clapSequence(l, seed: seed);
    if (seq == null) return null;
    try {
      return PracticeScore.parse(
        seq,
        powerChordLabels: l.course == 'gtr',
        staff: practiceStaffPlans[l.id],
      );
    } on FormatException {
      return null;
    }
  }

  /// A clap block's lines as one written rhythm line (lesson guide §3.1
  /// notation): each attempt draws new lines from [seed]. Null without one.
  static String? clapSequence(V1Lesson l, {int seed = 0}) {
    final clap = l.practice.clap;
    if (clap == null) return null;
    final rng = math.Random(seed);
    final bars = <String>[];
    for (var i = 0; i < clap.lines; i++) {
      final line = generateRhythm(
        rng,
        clap.values,
        bars: clap.bars,
        ties: clap.ties,
      );
      var bar = <String>[];
      var at = 0.0;
      for (var k = 0; k < line.length; k++) {
        final v = line[k];
        if (v == kTie) {
          // A tie across the bar line closes the previous bar (`q~ | q`);
          // a pair is written as two eighths so the tie sits on one note.
          String tie(String token) => token == 'ee' ? 'e e~' : '$token~';
          if (bar.isEmpty) {
            final last = bars.removeLast().split(' ');
            bars.add(
              [...last.sublist(0, last.length - 1), tie(last.last)].join(' '),
            );
          } else {
            bar[bar.length - 1] = tie(bar.last);
          }
          continue;
        }
        bar.add(_token[v]!);
        at += rhythmBeats[v]!;
        if (at % 4 == 0) {
          bars.add(bar.join(' '));
          bar = <String>[];
        }
      }
    }
    return '4/4: ${bars.join(' | ')}';
  }

  static const Map<String, String> _token = {
    'whole': 'w',
    'half': 'h',
    'dottedQuarter': 'q.',
    'quarter': 'q',
    'eighthPair': 'ee',
    'eighth': 'e',
    'quarterRest': 'qr',
    'halfRest': 'hr',
  };

  /// Engine steps a rhythm-only line can carry: A3 judges the onsets; A1
  /// (tuning) and A2 (which open string) are not in a line without pitches.
  static const Set<String> _rhythmSteps = {'A1', 'A2', 'A3'};

  static bool isPracticable(V1Lesson l) {
    final seq = l.practice.sequence ?? clapSequence(l);
    if (seq == null) return false;
    // Ear course: clapping lessons only (a rhythm-only line, A3 onsets).
    if (l.course == 'ear') return _isClapLine(l);
    if (l.course != 'gtr') return false;
    final m = l.practice.measurement;
    if (!m.contains('M') && !m.contains('M!')) return false;
    final steps = l.practice.engineSteps;
    // Chord lessons need the A4 chord engine; their sequences are chord
    // charts, not single notes, and a chord-labelled rhythm still needs the
    // chord itself checked.
    if (steps.contains('A4')) return false;
    final score = scoreOf(l);
    if (score == null) return false;
    if (score.hasPitches) {
      // Technique notation (`h` would otherwise parse as a half-note onset).
      return !technique.hasMatch(seq);
    }
    // Rhythm-only line (`4/4: q q ee q | h h`): A3 onset timing. Here `h` is
    // a half note, never a hammer-on.
    return score.isRhythmOnly &&
        steps.contains('A3') &&
        steps.every(_rhythmSteps.contains);
  }

  /// An ear-course lesson the practice loop can run: microphone (`M`,
  /// `M!`), only the A3 onset engine, and a rhythm-only written line.
  static bool _isClapLine(V1Lesson l) {
    // A clap block passed the model's checks (A3, microphone, no sequence).
    if (l.practice.clap != null) return true;
    final m = l.practice.measurement;
    if (!m.contains('M') && !m.contains('M!')) return false;
    final steps = l.practice.engineSteps;
    if (steps.isEmpty || steps.any((s) => s != 'A3')) return false;
    final score = scoreOf(l);
    return score != null && score.isRhythmOnly;
  }

  static Future<V1PracticeCatalog> load({AssetBundle? bundle}) async {
    final b = bundle ?? rootBundle;
    final manifest = await AssetManifest.loadFromAssetBundle(b);
    final paths =
        manifest
            .listAssets()
            .where((p) => p.startsWith(assetPrefix) && p.endsWith('.json'))
            .toList()
          ..sort();
    final lessons = <V1Lesson>[];
    for (final path in paths) {
      // YENİ-24: through the Core envelope (strict decoder + v1 rules).
      lessons.add(V1Lesson.decode(Uint8List.sublistView(await b.load(path))));
    }
    return V1PracticeCatalog(lessons);
  }
}
