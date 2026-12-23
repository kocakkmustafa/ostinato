import 'dart:math' as math;

import '../curriculum/v1_lesson.dart';
import '../practice/loop/practice_score.dart';
import 'voice_rules.dart';

/// How a voice lesson runs on the voice screen (O2-155).
enum VoiceTaskKind {
  /// The written note line, sung once.
  line,

  /// New short lines: listen to each one, then sing it back.
  echo,

  /// New lines that are read, not heard first.
  read,

  /// Three free hums: the first own pitch.
  hums,

  /// Five times "mm-hm": the speaking pitch.
  speaking,

  /// The comfortable range, by the person's own answers.
  measure,

  /// Slides without given notes.
  slides,

  /// Sung or breathed, with the pitch line but without a comparison.
  free,
}

final class VoiceTask {
  VoiceTask._(this.lesson, this.kind, this.rules, {this.items = const []});

  /// Null for a lesson without a sung, hummed or breathed part.
  static VoiceTask? of(V1Lesson lesson, {math.Random? random}) {
    if (lesson.course != 'voc') return null;
    final id = lesson.id;
    final codes = lesson.practice.measurement;
    if (!codes.contains('M') &&
        !codes.contains('M!') &&
        !_sungWithoutMeasuring.contains(id)) {
      return null;
    }
    final rules = VoiceTaskRules(lessonId: id, safety: lesson.safety);
    final special = switch (id) {
      kVoiceFirstHum => VoiceTaskKind.hums,
      kVoiceSpeakingPitch => VoiceTaskKind.speaking,
      kVoiceMeasureFirst || kVoiceMeasureAgain => VoiceTaskKind.measure,
      _ when _slides.contains(id) => VoiceTaskKind.slides,
      _ => null,
    };
    if (special != null) return VoiceTask._(lesson, special, rules);
    if (_generated[id] case final make?) {
      final r = random ?? math.Random();
      return VoiceTask._(
        lesson,
        id.startsWith('voc-s3-m13-') ? VoiceTaskKind.read : VoiceTaskKind.echo,
        rules,
        items: [
          for (var i = 0; i < make.$1; i++) PracticeScore.parse(make.$2(r, i)),
        ],
      );
    }
    if (_line(lesson.practice.sequence) case final score?) {
      return VoiceTask._(lesson, VoiceTaskKind.line, rules, items: [score]);
    }
    return VoiceTask._(lesson, VoiceTaskKind.free, rules);
  }

  /// What a task without a line of its own asks for at least, as degrees; null
  /// for the free hums and the breathing, where no note is given.
  PracticeScore? get span => switch (_spans[lesson.id]) {
    final line? when kind == VoiceTaskKind.free => PracticeScore.parse(line),
    _ => null,
  };

  /// These need both saved limits, however small [span] is.
  bool get needsRange =>
      kind == VoiceTaskKind.free && _needRange.contains(lesson.id);

  final V1Lesson lesson;
  final VoiceTaskKind kind;
  final VoiceTaskRules rules;
  final List<PracticeScore> items;

  int get level => lesson.level;

  /// Cents of a match; the lesson's own number, else the level default.
  int? get cents => switch (lesson.id) {
    'voc-s1-m02-08' || 'voc-s1-m02-12' || 'voc-s4-m15-08' => 35,
    'voc-s1-m02-11' => 25,
    _ => null,
  };

  bool get compares =>
      kind == VoiceTaskKind.line ||
      kind == VoiceTaskKind.echo ||
      kind == VoiceTaskKind.read;

  /// Quarter notes in one beat of the shown tempo: these lessons count dotted
  /// quarters (`♩.=50`).
  double get pulse =>
      const {
        'voc-s2-m07-06',
        'voc-s3-m12-09',
        'voc-s4-m18-11',
      }.contains(lesson.id)
      ? 1.5
      : 1;

  /// The lesson gives a tempo, so its line has a click.
  bool get hasClick => compares && lesson.practice.tempo != null;

  /// The first tempo. Question 20: a fast lesson never starts above 60.
  int get firstTempo {
    final open = lesson.practice.tempo?.open ?? 60;
    return rules.isFast ? math.min(open, kVoiceFastFirstTempo) : open;
  }
}

/// A breathing task, and a performance routine with a sung first phrase.
const Set<String> _sungWithoutMeasuring = {'voc-s1-m01-03', 'voc-s4-m19-18'};

const Set<String> _slides = {
  'voc-s1-m01-05',
  'voc-s1-m02-01',
  'voc-s3-m11-02',
  'voc-s3-m11-03',
  'voc-s4-m15-02',
};

/// Where a lesson offers a smaller version ("or 1→6→1"), that one counts. In
/// a level test and in a piece of one's own choice the smallest part counts: the
/// screen names the notes of today, and what goes beyond them is left out.
const Map<String, String> _spans = {
  'voc-s1-m03-09': '1-5',
  'voc-s1-m04-03': '1',
  'voc-s1-test': '1-6',
  'voc-s2-m08-02': '1',
  'voc-s2-m08-07': '1',
  'voc-s2-test': '1-6',
  'voc-s3-test': '1-6',
  'voc-s4-m16-06': '1-3',
  'voc-s4-m16-07': '1-6',
  'voc-s4-m16-08': '1-5',
  'voc-s4-m16-13': '1-5',
  'voc-s4-m17-09': '7,-6',
  'voc-s4-m19-18': '1-5',
  'voc-s4-m19-19': '1-5',
  'voc-s4-m19-20': '1-5',
  'voc-s4-m19-21': '1-5',
  'voc-s4-test': '1-5',
};

/// Level tests and whole pieces: more than the first window of question 13.
const Set<String> _needRange = {
  'voc-s1-test',
  'voc-s2-test',
  'voc-s3-test',
  'voc-s4-test',
  kVoiceSoftEdges,
  'voc-s4-m19-18',
  'voc-s4-m19-19',
  'voc-s4-m19-20',
  'voc-s4-m19-21',
};

/// Null when the line is not a run of degrees or of note values.
PracticeScore? _line(String? sequence) {
  if (sequence == null) return null;
  final score = PracticeScore.parse(sequence);
  final kind = score.events.isEmpty ? null : score.events.first.kind;
  return kind == null ||
          kind == PracticeEventKind.pitch ||
          score.events.any((e) => e.kind != kind)
      ? null
      : score;
}

typedef _Make = String Function(math.Random r, int index);

/// Lessons that promise new notes on every attempt. Only degrees 1 to 5 are
/// drawn, so that they fit the first window of question 13.
final Map<String, (int, _Make)> _generated = {
  'voc-s1-m02-03': (6, _note),
  'voc-s1-m02-04': (6, _note),
  'voc-s1-m02-06': (6, _note),
  'voc-s1-m02-07': (6, _note),
  'voc-s1-m02-08': (8, _note),
  'voc-s1-m02-09': (4, _note),
  'voc-s1-m02-11': (8, _note),
  'voc-s1-m02-12': (10, _note),
  'voc-s2-m06-08': (8, _interval),
  'voc-s2-m09-01': (6, _rhythm),
  'voc-s2-m09-02': (6, (r, _) => _motif(r, 3).join('-')),
  'voc-s2-m09-03': (6, (r, _) => _motif(r, 4).join('-')),
  'voc-s2-m09-04': (4, _melody),
  'voc-s2-m09-06': (4, _melody),
  'voc-s3-m13-10': (6, (r, _) => _study(r, 4)),
  'voc-s3-m13-11': (1, (r, _) => _study(r, 8)),
  'voc-s4-m15-12': (4, (r, i) => '${_degree(r, i)}:w hr'),
  'voc-s4-m17-07': (6, _note),
  'voc-s4-m17-08': (6, _note),
};

/// Neighbouring items differ.
int _degree(math.Random r, int i) => const [
  [1, 3, 5],
  [2, 4],
][i % 2][r.nextInt(i.isEven ? 3 : 2)];

String _note(math.Random r, int i) => '${_degree(r, i)}:h hr';

String _interval(math.Random r, int i) {
  final low = 1 + r.nextInt(2);
  return '$low:h ${low + 1 + r.nextInt(5 - low)}:h';
}

List<int> _motif(math.Random r, int length) {
  final notes = [1 + r.nextInt(5)];
  while (notes.length < length) {
    final next = notes.last + const [-2, -1, 1, 2][r.nextInt(4)];
    if (next >= 1 && next <= 5) notes.add(next);
  }
  return notes;
}

String _melody(math.Random r, int _) =>
    '${_motif(r, 4).join('-')} | ${_motif(r, 2).join('-')} 1:h';

const List<String> _bars = ['q q ee q', 'ee q q qr', 'q ee h', 'ee ee q qr'];

String _rhythm(math.Random r, int _) =>
    '4/4: ${_bars[r.nextInt(4)]} | ${_bars[r.nextInt(4)]}';

String _study(math.Random r, int bars) => [
  for (var b = 1; b < bars; b++)
    b % 4 == 0 ? '${_motif(r, 2).join('-')} hr' : _motif(r, 4).join('-'),
  '2-3 1:h',
].join(' | ');
