import 'dart:math' as math;

import '../curriculum/v1_lesson.dart';
import '../practice/loop/practice_score.dart';
import '../ui_copy.dart' show UiCopy;
import 'voice_backing.dart';
import 'voice_marks.dart';
import 'voice_words.dart';
import 'voice_rules.dart';
import 'voice_staff.dart' show VoiceStaffKey;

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
  free;

  /// The judge compares the sung notes with written ones (O2-155).
  bool get compares => this == line || this == echo || this == read;
}

/// One part of a level test or checkpoint (O2-158); the list of them is in
/// `voice_parts.dart`.
final class VoiceTaskPart {
  const VoiceTaskPart({
    required this.key,
    required this.title,
    required this.text,
    this.tempo = 60,
    this.click = false,
    this.need,
    this.ownWord = false,
    this.atLeast = Duration.zero,
    this.fast = false,
    this.span,
    this.asksInterval = false,
    this.backing,
    this.marks = VoiceMarks.none,
    this.piece,
  });

  /// Under this name a passed part is kept.
  final String key;
  final UiCopy title, text;
  final int tempo;
  final bool click;

  /// So many of the items must match, each on its own; null: every one.
  final int? need;

  /// Nothing is compared: the part counts on the person's own word.
  final bool ownWord;

  /// A free part that ended sooner was not sung.
  final Duration atLeast;

  /// Starts slowly (question 20) and passes at a slower tempo too.
  final bool fast;

  /// The notes of an improvisation.
  final String? span;
  final bool asksInterval;
  final VoiceBacking? backing;
  final VoiceMarks marks;

  /// The tune the person chose for this part.
  final V1Lesson? piece;
}

final class VoiceTask {
  VoiceTask._(
    this.lesson,
    this.kind,
    this.rules, {
    this.items = const [],
    this.staffKeys = const [],
  }) : part = null;

  /// One part of [lesson]. The fast rule holds only for the fast part, and a
  /// tune brings the codes of its own lesson.
  VoiceTask.part(
    this.lesson,
    VoiceTaskPart this.part,
    this.kind, {
    this.items = const [],
    this.staffKeys = const [],
  }) : rules = VoiceTaskRules(
         lessonId: lesson.id,
         safety: {
           for (final code in lesson.safety)
             if (code != 'V5' || part.fast) code,
           ...?part.piece?.safety,
         }.toList(),
       );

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
        staffKeys: [
          if (id.startsWith('voc-s3-m13-'))
            for (var i = 0; i < make.$1; i++)
              VoiceStaffKey.values[r.nextInt(VoiceStaffKey.values.length)],
        ],
      );
    }
    if (_line(lesson.practice.sequence) case final score?) {
      return VoiceTask._(
        lesson,
        VoiceTaskKind.line,
        rules,
        items: [score],
        staffKeys: [
          if (id.startsWith('voc-s3-m13-'))
            switch (id) {
              'voc-s3-m13-04' || 'voc-s3-m13-07' => VoiceStaffKey.g,
              'voc-s3-m13-05' || 'voc-s3-m13-09' => VoiceStaffKey.f,
              _ => VoiceStaffKey.c,
            },
        ],
      );
    }
    return VoiceTask._(lesson, VoiceTaskKind.free, rules);
  }

  /// What a task without a line of its own asks for at least, as degrees; null
  /// for the free hums and the breathing, where no note is given.
  PracticeScore? get span => switch (part == null
      ? _spans[lesson.id]
      : part!.span) {
    final line? when kind == VoiceTaskKind.free => PracticeScore.parse(line),
    _ => null,
  };

  /// These need both saved limits, however small [span] is.
  bool get needsRange =>
      part == null &&
      kind == VoiceTaskKind.free &&
      _needRange.contains(lesson.id);

  final V1Lesson lesson;
  final VoiceTaskKind kind;
  final VoiceTaskRules rules;
  final List<PracticeScore> items;

  /// Module s3-m13 is read from the staff: the key of each line, else empty.
  final List<VoiceStaffKey> staffKeys;

  /// Only the starting note sounds; the screen asks for the interval above it.
  bool get asksInterval => part?.asksInterval ?? lesson.id == 'voc-s2-m06-08';

  /// Set when this is one part of a test.
  final VoiceTaskPart? part;

  /// The lesson that [items] come from: the chosen tune, else [lesson].
  String get _tune => part?.piece?.id ?? lesson.id;

  VoiceBacking? get backing =>
      part == null ? VoiceBacking.of(lesson.id) : part!.backing;

  VoiceMarks get marks =>
      part == null || part!.piece != null ? VoiceMarks.of(_tune) : part!.marks;

  /// The words under the notes, where the lesson sings them.
  VoiceWords? get words =>
      part == null || part!.piece != null ? VoiceWords.of(_tune) : null;

  /// A test names its tempo; only the fast part passes at a slower one.
  bool get fixedTempo => part != null && !part!.fast;

  int get level => lesson.level;

  /// Cents of a match; the lesson's own number, else the level default.
  int? get cents => switch (lesson.id) {
    'voc-s1-m02-08' || 'voc-s1-m02-12' || 'voc-s4-m15-08' => 35,
    'voc-s1-m02-11' => 25,
    _ => null,
  };

  bool get compares => kind.compares;

  /// Quarter notes in one beat of the shown tempo: these lessons count dotted
  /// quarters (`♩.=50`).
  double get pulse => piece.countsDottedQuarters ? 1.5 : 1;

  /// The lesson whose line is sung: the chosen piece of a test part, else
  /// [lesson].
  V1Lesson get piece => part?.piece ?? lesson;

  /// The lesson gives a tempo, so its line has a click.
  bool get hasClick =>
      compares && (part?.click ?? lesson.practice.tempo != null);

  /// The first tempo. Question 20: a fast lesson never starts above 60.
  int get firstTempo {
    final open = part?.tempo ?? lesson.practice.tempo?.open ?? 60;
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
  'voc-s1-m02-03': (6, voiceNoteItem),
  'voc-s1-m02-04': (6, voiceNoteItem),
  'voc-s1-m02-06': (6, voiceNoteItem),
  'voc-s1-m02-07': (6, voiceNoteItem),
  'voc-s1-m02-08': (8, voiceNoteItem),
  'voc-s1-m02-09': (4, voiceNoteItem),
  'voc-s1-m02-11': (8, voiceNoteItem),
  'voc-s1-m02-12': (10, voiceNoteItem),
  'voc-s2-m06-08': (8, _interval),
  'voc-s2-m09-01': (6, _rhythm),
  'voc-s2-m09-02': (6, (r, _) => _motif(r, 3).join('-')),
  'voc-s2-m09-03': (6, (r, _) => _motif(r, 4).join('-')),
  'voc-s2-m09-04': (4, voiceMelody),
  'voc-s2-m09-06': (4, voiceMelody),
  'voc-s3-m13-10': (6, (r, _) => voiceStudy(r, 4)),
  'voc-s3-m13-11': (1, (r, _) => voiceStudy(r, 8)),
  'voc-s4-m15-12': (4, (r, i) => '${_degree(r, i)}:w hr'),
  'voc-s4-m17-07': (6, voiceNoteItem),
  'voc-s4-m17-08': (6, voiceNoteItem),
};

/// Neighbouring items differ.
int _degree(math.Random r, int i) => const [
  [1, 3, 5],
  [2, 4],
][i % 2][r.nextInt(i.isEven ? 3 : 2)];

String voiceNoteItem(math.Random r, int i) => '${_degree(r, i)}:h hr';

/// M2, M3, P4 or P5 above a new starting note; from re P5 would leave 1 to 5.
String _interval(math.Random r, int i) => i.isEven
    ? '1:h ${const ['2', '3', '4', '5'][r.nextInt(4)]}:h'
    : '2:h ${const ['3', '#4', '5'][r.nextInt(3)]}:h';

List<int> _motif(math.Random r, int length) {
  final notes = [1 + r.nextInt(5)];
  while (notes.length < length) {
    final next = notes.last + const [-2, -1, 1, 2][r.nextInt(4)];
    if (next >= 1 && next <= 5) notes.add(next);
  }
  return notes;
}

String voiceMelody(math.Random r, int _) =>
    '${_motif(r, 4).join('-')} | ${_motif(r, 2).join('-')} 1:h';

const List<String> _bars = ['q q ee q', 'ee q q qr', 'q ee h', 'ee ee q qr'];

String _rhythm(math.Random r, int _) =>
    '4/4: ${_bars[r.nextInt(4)]} | ${_bars[r.nextInt(4)]}';

const List<List<String>> _values = [
  ['q', 'q', 'q', 'q'],
  ['q', 'e', 'e', 'q', 'q'],
  ['h', 'q', 'q'],
  ['q', 'q', 'h'],
];

/// Steps and thirds, eighths in bar 1, a fourth or a fifth into bar 2, and in
/// the long line a dotted quarter. Every fourth bar ends with a rest; the last
/// bar goes home. [plain]: without the leap and the dotted note.
String voiceStudy(math.Random r, int bars, {bool plain = false}) {
  var at = 1 + r.nextInt(5);
  int move(List<int> steps) {
    final to = [
      for (final by in steps)
        if (at + by >= 1 && at + by <= 5) at + by,
    ];
    return at = to[r.nextInt(to.length)];
  }

  final out = <String>[];
  for (var b = 1; b < bars; b++) {
    final values = switch (b) {
      1 => _values[1],
      7 when !plain => const ['q.', 'e', 'q', 'q'],
      _ when b % 4 == 0 => const ['q', 'q'],
      _ => _values[r.nextInt(_values.length)],
    };
    final notes = <int>[];
    for (var i = 0; i < values.length; i++) {
      if (b == 1 && i == values.length - 1) {
        // From mi no fourth or fifth stays inside 1 to 5.
        notes.add(at = at == 3 ? 2 + 2 * r.nextInt(2) : move(const [-1, 1]));
        if (at == 3) notes.last = at = 2;
      } else {
        notes.add(
          move(
            !plain && b == 2 && i == 0
                ? const [-4, -3, 3, 4]
                : const [-2, -1, 1, 2],
          ),
        );
      }
    }
    out.add(
      [
        for (final (i, v) in values.indexed) '${notes[i]}:$v',
        if (b % 4 == 0) 'hr',
      ].join(' '),
    );
  }
  return [...out, '2-3 1:h'].join(' | ');
}
