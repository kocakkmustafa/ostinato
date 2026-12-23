import 'dart:math' as math;

import '../curriculum/v1_lesson.dart';
import '../practice/loop/practice_score.dart';
import '../ui_copy.dart';
import 'voice_backing.dart';
import 'voice_key.dart';
import 'voice_marks.dart';
import 'voice_parts_copy.dart';
import 'voice_staff.dart' show VoiceStaffKey;
import 'voice_state.dart';
import 'voice_task.dart';

/// The parts of the level tests and checkpoints (O2-158): each is an ordinary
/// [VoiceTask], so the gate, the clock, the rests and the question after
/// singing are the same as everywhere. New lines are made for every attempt.
final class VoiceTestPart {
  const VoiceTestPart(
    this.number,
    this.key,
    this.title,
    this.text, {
    required this.make,
    this.tempo = 60,
    this.kind = VoiceTaskKind.line,
    this.click = true,
    this.need,
    this.ownWord = false,
    this.atLeast = Duration.zero,
    this.fast = false,
    this.asksInterval = false,
    this.marks = VoiceMarks.none,
    this.pool = const [],
  });

  /// As the lesson counts; two entries may belong to one part.
  final int number;
  final String key;
  final UiCopy title, text;
  final int tempo;
  final VoiceTaskKind kind;
  final bool click;
  final int? need;
  final bool ownWord, fast, asksInterval;

  /// Its bars at a quick 120: less is no improvisation of that length.
  final Duration atLeast;
  final VoiceMarks marks;

  /// Lessons whose tune may be sung here; the person picks one.
  final List<String> pool;

  /// The lines, best first: the first choice whose lines all fit the person's
  /// notes is taken, else the last one. An improvisation gives its notes.
  final List<List<String>> Function(math.Random r) make;

  static List<VoiceTestPart> of(String lessonId) => _of[lessonId] ?? const [];

  static Iterable<String> get lessons => _of.keys;

  VoiceTask task(
    V1Lesson lesson,
    VoiceState state, {
    V1Lesson? piece,
    math.Random? random,
  }) {
    assert((piece != null) == pool.isNotEmpty);
    final r = random ?? math.Random();
    final choices = piece == null
        ? make(r)
        : [
            [piece.practice.sequence!],
          ];
    final tempo = piece?.practice.tempo?.target ?? this.tempo;
    VoiceTask build(List<String> lines) => VoiceTask.part(
      lesson,
      VoiceTaskPart(
        key: key,
        title: title,
        text: text,
        tempo: tempo,
        click: click,
        need: need,
        ownWord: ownWord,
        atLeast: atLeast,
        fast: fast,
        span: kind == VoiceTaskKind.free ? lines.single : null,
        asksInterval: asksInterval,
        backing: key == _harmony ? VoiceBacking.harmony(lines[1]) : null,
        marks: marks,
        piece: piece,
      ),
      kind,
      items: [
        if (kind != VoiceTaskKind.free)
          for (final line in key == _harmony ? lines.take(1) : lines)
            PracticeScore.parse(line),
      ],
      staffKeys: [
        if (kind == VoiceTaskKind.read)
          for (final _ in lines)
            VoiceStaffKey.values[r.nextInt(VoiceStaffKey.values.length)],
      ],
    );

    late VoiceTask task;
    for (final lines in choices) {
      task = build(lines);
      final fits = [...task.items, ?task.span].every((line) {
        final plan = voicePlan(line, state, task.rules, bpm: tempo);
        return plan.kind == VoicePlanKind.whole && plan.movedPhrases.isEmpty;
      });
      if (fits) break;
    }
    return task;
  }

  static const _harmony = 'harmony';

  static const List<String> _songs = [
    'voc-s4-m19-02',
    'voc-s4-m19-03',
    'voc-s4-m19-04',
    'voc-s4-m19-05',
    'voc-s4-m19-17',
  ];
  static const List<String> _artSongs = [
    'voc-s4-m19-06',
    'voc-s4-m19-07',
    'voc-s4-m19-08',
    'voc-s4-m19-09',
    'voc-s4-m19-15',
    'voc-s4-m19-16',
  ];
  static const List<String> _vocalises = [
    'voc-s4-m19-10',
    'voc-s4-m19-11',
    'voc-s4-m19-12',
    'voc-s4-m19-13',
    'voc-s4-m19-14',
  ];

  static final Map<String, List<VoiceTestPart>> _of = {
    'voc-s1-test': [
      VoiceTestPart(
        1,
        'matching',
        VoicePartsCopy.matching,
        VoicePartsCopy.doMatching,
        kind: VoiceTaskKind.echo,
        click: false,
        need: 6,
        make: (r) => [
          [for (var i = 0; i < 8; i++) voiceNoteItem(r, i)],
        ],
      ),
      VoiceTestPart(
        2,
        'scale',
        VoicePartsCopy.scale,
        VoicePartsCopy.doWithClick,
        tempo: 70,
        make: (_) => const [
          ['1-2-3-4 | 5-6-7-8 | 7-6-5-4 | 3-2 1:h'],
          ['1-2-3-4 | 5-6-5-4 | 3-2 1:h'],
          ['1-2-3-4 | 5-4-3-2 | 1:w'],
        ],
      ),
      VoiceTestPart(
        3,
        'holding',
        VoicePartsCopy.holding,
        VoicePartsCopy.doHolding,
        kind: VoiceTaskKind.echo,
        click: false,
        need: 2,
        make: (r) => [
          [
            for (final d in ([1, 2, 3, 4, 5]..shuffle(r)).take(2)) '$d:h. qr',
          ],
        ],
      ),
      VoiceTestPart(
        4,
        'melody',
        VoicePartsCopy.melody,
        VoicePartsCopy.doMelody,
        tempo: 70,
        make: (r) => [
          [voiceStudy(r, 8, plain: true)],
        ],
      ),
    ],
    'voc-s2-test': [
      VoiceTestPart(
        1,
        'arpeggio',
        VoicePartsCopy.arpeggio,
        VoicePartsCopy.doWithClick,
        tempo: 80,
        make: (_) => const [
          ['1-3-5-8 | 5-3 1:h'],
          ['1-3-5-3 | 1:w'],
        ],
      ),
      VoiceTestPart(
        2,
        'intervals',
        VoicePartsCopy.intervals,
        VoicePartsCopy.doIntervals,
        kind: VoiceTaskKind.echo,
        click: false,
        need: 6,
        asksInterval: true,
        make: (r) => [_eightIntervals(r)],
      ),
      VoiceTestPart(
        3,
        'dynamics',
        VoicePartsCopy.dynamics,
        VoicePartsCopy.doDynamics,
        tempo: 76,
        marks: const VoiceMarks(loudness: {1: 'p', 3: 'f', 5: 'p', 7: 'f'}),
        make: (r) => [
          [voiceStudy(r, 8)],
        ],
      ),
      VoiceTestPart(
        4,
        'echo',
        VoicePartsCopy.echo,
        VoicePartsCopy.doEcho,
        tempo: 70,
        kind: VoiceTaskKind.echo,
        need: 2,
        make: _threeMelodies,
      ),
      VoiceTestPart(
        5,
        'piece',
        VoicePartsCopy.piece,
        VoicePartsCopy.doPiece,
        pool: const ['voc-s2-m09-07', 'voc-s2-m09-08', 'voc-s2-m09-09'],
        make: _none,
      ),
    ],
    'voc-s3-test': [
      VoiceTestPart(
        1,
        'minor',
        VoicePartsCopy.minor,
        VoicePartsCopy.doMinor,
        tempo: 76,
        make: (_) => const [
          ['1-2-b3-4 | 5-b6-b7-8 | b7-b6-5-4 | b3-2 1:h', '1-b3-5-b3 | 1:w'],
          ['1-2-b3-4 | 5-b6-5-4 | b3-2 1:h', '1-b3-5-b3 | 1:w'],
          ['1-2-b3-4 | 5-4-b3-2 | 1:w', '1-b3-5-b3 | 1:w'],
        ],
      ),
      VoiceTestPart(
        2,
        'register',
        VoicePartsCopy.register,
        VoicePartsCopy.doRegister,
        tempo: 70,
        make: (r) => [
          ['1-5 1:h | ×4', _wide(r)],
          ['1-5 1:h | ×4', voiceStudy(r, 8)],
        ],
      ),
      VoiceTestPart(
        3,
        'sight',
        VoicePartsCopy.sight,
        VoicePartsCopy.doSight,
        tempo: 70,
        kind: VoiceTaskKind.read,
        make: (r) => [
          [voiceStudy(r, 8)],
        ],
      ),
      VoiceTestPart(
        4,
        'articulation',
        VoicePartsCopy.articulation,
        VoicePartsCopy.doArticulation,
        tempo: 80,
        marks: const VoiceMarks(
          accents: {(2, 0), (6, 0)},
          short: {3, 7},
          slurs: [(1, 1), (5, 5)],
        ),
        make: (r) => [
          [voiceStudy(r, 8, plain: true)],
        ],
      ),
      VoiceTestPart(
        5,
        'piece',
        VoicePartsCopy.piece,
        VoicePartsCopy.doPiece,
        pool: const [
          'voc-s3-m14-09',
          'voc-s3-m14-08',
          'voc-s3-m12-09',
          'voc-s3-m12-10',
        ],
        make: _none,
      ),
    ],
    'voc-s4-test': [
      VoiceTestPart(
        1,
        'range',
        VoicePartsCopy.range,
        VoicePartsCopy.doRange,
        tempo: 76,
        // The held note: 5.5 beats are 4.3 seconds.
        make: (_) => const [
          ['1-3-5-8 | 9-8-5-3 | 1:w', '3:w~q. er qr'],
          ['1-3-5-8 | 5-3 1:h', '3:w~q. er qr'],
          ['1-3-5-3 | 1:w', '3:w~q. er qr'],
        ],
      ),
      VoiceTestPart(
        2,
        'pentatonic',
        VoicePartsCopy.pentatonic,
        VoicePartsCopy.doWithClick,
        tempo: 80,
        make: (r) => r.nextBool()
            ? [_majorScale, _majorSmall, _majorLeast]
            : [_minorScale, _minorSmall, _minorLeast],
      ),
      VoiceTestPart(
        2,
        'improvisation',
        VoicePartsCopy.improvisation,
        VoicePartsCopy.doImprovisation,
        kind: VoiceTaskKind.free,
        ownWord: true,
        atLeast: const Duration(seconds: 16),
        make: (r) => r.nextBool()
            ? const [
                ['1-2-3-5-6'],
                ['1-2-3-5'],
              ]
            : const [
                ['1-b3-4-5-b7'],
                ['1-b3-4-5'],
              ],
      ),
      VoiceTestPart(
        3,
        'melisma',
        VoicePartsCopy.melisma,
        VoicePartsCopy.doMelisma,
        tempo: 90,
        fast: true,
        make: (r) => [
          [_runs(r, 6)],
          [_runs(r, 5)],
        ],
      ),
      VoiceTestPart(
        4,
        _harmony,
        VoicePartsCopy.harmony,
        VoicePartsCopy.doHarmony,
        tempo: 76,
        ownWord: true,
        make: (r) => [_twoVoices(r)],
      ),
      VoiceTestPart(
        5,
        'song',
        VoicePartsCopy.song,
        VoicePartsCopy.doPiece,
        pool: const [..._songs, ..._artSongs],
        make: _none,
      ),
      VoiceTestPart(
        5,
        'vocalise',
        VoicePartsCopy.vocalise,
        VoicePartsCopy.doVocalise,
        pool: _vocalises,
        make: _none,
      ),
    ],
    'voc-s2-m09-15': [
      VoiceTestPart(
        1,
        'echo',
        VoicePartsCopy.echo,
        VoicePartsCopy.doEcho,
        tempo: 70,
        kind: VoiceTaskKind.echo,
        need: 2,
        make: _threeMelodies,
      ),
      VoiceTestPart(
        2,
        'ode',
        VoicePartsCopy.ode,
        VoicePartsCopy.doPiece,
        pool: const ['voc-s2-m09-08'],
        make: _none,
      ),
    ],
    'voc-s4-m16-14': [
      VoiceTestPart(
        1,
        'major',
        VoicePartsCopy.majorPentatonic,
        VoicePartsCopy.doWithClick,
        tempo: 80,
        make: (_) => const [_majorScale, _majorSmall],
      ),
      VoiceTestPart(
        2,
        'minor',
        VoicePartsCopy.minorPentatonic,
        VoicePartsCopy.doWithClick,
        tempo: 80,
        make: (_) => const [_minorScale, _minorSmall, _minorLeast],
      ),
      VoiceTestPart(
        3,
        'improvisation',
        VoicePartsCopy.improvisation,
        VoicePartsCopy.doChorus,
        kind: VoiceTaskKind.free,
        ownWord: true,
        atLeast: const Duration(seconds: 24),
        make: (_) => const [
          ['1-b3-4-b5-5-b7'],
          ['1-b3-4-b5-5'],
        ],
      ),
    ],
    'voc-s4-m19-20': [
      for (final (i, title) in const [
        VoicePartsCopy.firstPiece,
        VoicePartsCopy.secondPiece,
      ].indexed)
        VoiceTestPart(
          i + 1,
          'piece${i + 1}',
          title,
          VoicePartsCopy.doPiece,
          pool: const [..._songs, ..._artSongs, ..._vocalises],
          make: _none,
        ),
    ],
    'voc-s4-m19-21': [
      VoiceTestPart(
        1,
        'song',
        VoicePartsCopy.song,
        VoicePartsCopy.doPiece,
        pool: _songs,
        make: _none,
      ),
      VoiceTestPart(
        2,
        'vocalise',
        VoicePartsCopy.vocalise,
        VoicePartsCopy.doVocalise,
        pool: _vocalises,
        make: _none,
      ),
    ],
  };
}

List<List<String>> _none(math.Random _) => const [];

List<List<String>> _threeMelodies(math.Random r) => [
  [for (var i = 0; i < 3; i++) voiceMelody(r, i)],
];

const List<String> _majorScale = ['1-2-3-5 | 6-8-6-5 | 3-2 1:h'];
const List<String> _majorSmall = ['1-2-3-5 | 6-5-3-2 | 1:w'];
const List<String> _majorLeast = ['1-2-3-5 | 3-2 1:h'];
const List<String> _minorScale = ['1-b3-4-5 | b7-8-b7-5 | 4-b3 1:h'];
const List<String> _minorSmall = ['1-b3-4-5 | b7-5-4-b3 | 1:w'];
const List<String> _minorLeast = ['1-b3-4-5 | 4-b3 1:h'];

/// Each of the five kinds at least once, up or down, inside 1 to 5.
List<String> _eightIntervals(math.Random r) {
  const pairs = [
    [(1, 2), (2, 3), (4, 5)],
    [(1, 3)],
    [(1, 4), (2, 5)],
    [(1, 5)],
    [(2, 4), (3, 5)],
  ];
  final kinds = [
    ...pairs,
    for (var i = 0; i < 3; i++) pairs[r.nextInt(pairs.length)],
  ]..shuffle(r);
  return [
    for (final kind in kinds)
      () {
        final (low, high) = kind[r.nextInt(kind.length)];
        return r.nextBool() ? '$low:h $high:h' : '$high:h $low:h';
      }(),
  ];
}

/// Eight bars up to high do and back, so that they cross the middle.
String _wide(math.Random r) {
  String pick(List<String> of) => of[r.nextInt(of.length)];
  return [
    pick(const ['1-3-5-6', '1-2-3-5', '3-4-5-6']),
    pick(const ['5:h 3:h', '5-4 3:h', '6-5 3:h']),
    pick(const ['4-5-6-7', '3-5-6-7', '5-4-5-7']),
    pick(const ["1':h. qr", "1'-7 1':q qr"]),
    pick(const ["1'-7-6-5", "1'-6-5-6", "1':h 6:h"]),
    pick(const ['4-6 5:h', '6:h 5:h', '5-6 5:h']),
    pick(const ['4-3-2-3', '3-4 2:h', '5-4-3-2']),
    '1:w',
  ].join(' | ');
}

/// Runs of four eighths by step, each into a longer note; [top] is the highest
/// degree.
String _runs(math.Random r, int top) {
  final bars = <String>[];
  for (var b = 1; b < 8; b++) {
    final up = r.nextBool();
    final from = (up ? 1 : 5) + r.nextInt(top - 4);
    int at(int i) => up ? from + i : from - i;
    bars.add(
      '${[for (var i = 0; i < 4; i++) '${at(i)}:e'].join(' ')} '
      '${at(4)}:${b == 4 ? 'q qr' : 'h'}',
    );
  }
  return [...bars, '1:w'].join(' | ');
}

/// The lower voice, then the upper one a third above it; both end at home.
List<String> _twoVoices(math.Random r) {
  final low = voiceStudy(r, 8, plain: true);
  return [
    low,
    low.replaceAllMapped(
      RegExp(r'(?<!\d)([1-5])(?=[:\- ])'),
      (m) => '${int.parse(m[1]!) + 2}',
    ),
  ];
}
