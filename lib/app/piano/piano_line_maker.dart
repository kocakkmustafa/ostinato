import 'dart:math' as math;

import '../curriculum/v1_lesson.dart';
import 'piano_notation.dart';

/// One line for each hand, and the same notes as one line for the microphone.
/// [notation]: how it is written on a staff; null for a line whose keys are
/// shown by name.
typedef WrittenLine = ({
  V1Hands hands,
  String sequence,
  PianoNotation? notation,
});

/// O2-166: writes a new line for a part of a piano level test, a checkpoint or
/// a reading lesson, so that nobody passes by remembering the last one.
///
/// Never two keys sound together, whatever the form: the microphone and the
/// keyboard can both judge every line, and no made line can be a chord. The
/// two hands take turns in one stream of notes, from which the text for each
/// hand and the text for the microphone are written.
WrittenLine makePianoLine(V1KeyLine spec, math.Random random) {
  _Maker maker() => _Maker(spec.bars, random);
  switch (spec.form) {
    case V1KeyForm.namedKeys:
      return (maker()..namedKeys()).written();
    case V1KeyForm.rightHand:
      return (maker()..melody(root: 60, hands: const [false])).written();
    case V1KeyForm.handsInTurn:
      return (maker()..melody(root: 60, hands: const [true, true, false]))
          .written();
    case V1KeyForm.bassAndMelody:
      return (maker()
            ..bassAndMelody(_roots(random, spec.bars, const [0, 3, 4])))
          .written();
    case V1KeyForm.reading:
      // G or F position: one sign more to watch than in C.
      return (maker()..melody(
            root: random.nextBool() ? 67 : 65,
            hands: const [false, false, true],
            eighths: true,
          ))
          .written(staff: true);
    case V1KeyForm.accompaniment:
      return (maker()
            ..accompaniment(_roots(random, spec.bars, const [0, 3, 4])))
          .written();
    case V1KeyForm.leadSheet:
      return (maker()..bassAndMelody(
            _roots(random, spec.bars, const [0, 3, 4, 5]),
            low: true,
          ))
          .written(staff: true);
    case V1KeyForm.firstReading ||
        V1KeyForm.readingC ||
        V1KeyForm.readingG ||
        V1KeyForm.readingF ||
        V1KeyForm.readingInThree ||
        V1KeyForm.readingAcrossHands ||
        V1KeyForm.readingCheckpoint:
      // What the lesson promises about its line is not left to chance: a line
      // without it is thrown away.
      while (true) {
        final made = maker()..read(spec.form);
        if (made.keepsPromise(spec.form)) return made.written(staff: true);
      }
    case V1KeyForm.newLeadSheet || V1KeyForm.leadSheetCheckpoint:
      while (true) {
        final made = maker()
          ..newLeadSheet(pickups: spec.form == V1KeyForm.leadSheetCheckpoint);
        if (made.keepsPromise(spec.form)) return made.written(staff: true);
      }
  }
}

/// One chord a bar as steps of the C major scale (0 = C, 3 = F, 4 = G,
/// 5 = Am). Every eight bars end on V–I.
List<int> _roots(math.Random random, int bars, List<int> steps) {
  final roots = <int>[0];
  while (roots.length < bars) {
    final left = 8 - roots.length % 8;
    if (left <= 2) {
      roots.add(left == 2 ? 4 : 0);
      continue;
    }
    final others = [
      for (final s in steps)
        if (s != roots.last) s,
    ];
    roots.add(others[random.nextInt(others.length)]);
  }
  return roots;
}

const _majorSteps = [0, 2, 4, 5, 7, 9, 11];

/// The key [step] steps above [root] in its major scale.
int _key(int root, int step) =>
    root + 12 * (step / 7).floor() + _majorSteps[step % 7];

/// Five-finger places of the reading lessons: where the thumb of the right
/// hand and finger 5 of the left hand lie.
typedef _Place = ({int right, int left, int fifths});
const _Place _placeC = (right: 60, left: 48, fifths: 0);
const _Place _placeG = (right: 67, left: 43, fifths: 1);
const _Place _placeF = (right: 65, left: 53, fifths: -1);

/// Bars as eighths; a negative number is a rest.
const _firstBars = [
  [2, 2, 2, 2], [2, 2, 4], [4, 2, 2], [4, 4], //
  [2, 2, 2, -2], [4, 2, -2], [2, -2, 2, 2], [4, -4],
];
const _bars4 = [
  [2, 2, 2, 2], [2, 2, 4], [4, 2, 2], [4, 4], [1, 1, 2, 4], [2, 1, 1, 4], //
  [4, 1, 1, 2], [2, 2, 1, 1, 2], [2, 2, 2, -2], [4, 2, -2], [1, 1, 2, 2, -2],
];
const _bars3 = [
  [2, 2, 2], [4, 2], [2, 4], [6], [1, 1, 2, 2], [2, 1, 1, 2], //
  [2, 2, -2], [4, -2], [1, 1, 2, -2],
];

/// A chord symbol, the bass key it asks for and the notes of its chord.
typedef _Chord = ({String name, int bass, Set<int> tones});

/// Chords of module `pno-s3-m13`. The bass lies between G2 and F3.
const _chords = <String, _Chord>{
  'C': (name: 'C', bass: 48, tones: {0, 4, 7}),
  'C/E': (name: 'C/E', bass: 52, tones: {0, 4, 7}),
  'C7': (name: 'C7', bass: 48, tones: {0, 4, 7, 10}),
  'Dm': (name: 'Dm', bass: 50, tones: {2, 5, 9}),
  'Dm7': (name: 'Dm7', bass: 50, tones: {2, 5, 9, 0}),
  'D': (name: 'D', bass: 50, tones: {2, 6, 9}),
  'Em': (name: 'Em', bass: 52, tones: {4, 7, 11}),
  'F': (name: 'F', bass: 53, tones: {5, 9, 0}),
  'F/C': (name: 'F/C', bass: 48, tones: {5, 9, 0}),
  'G': (name: 'G', bass: 43, tones: {7, 11, 2}),
  'G/B': (name: 'G/B', bass: 47, tones: {7, 11, 2}),
  'G7': (name: 'G7', bass: 43, tones: {7, 11, 2, 5}),
  'Am': (name: 'Am', bass: 45, tones: {9, 0, 4}),
  'Am/G': (name: 'Am/G', bass: 43, tones: {9, 0, 4}),
};

/// A key of a lead sheet: the chords between its first and its last bar, and
/// those that may lead home in the bar before the last one.
typedef _SheetKey = ({
  _Place place,
  String tonic,
  List<String> inside,
  List<String> home,
});
const _sheetKeys = <_SheetKey>[
  (
    place: _placeC,
    tonic: 'C',
    inside: [
      'C', 'Dm', 'Em', 'F', 'G', 'Am', 'C/E', 'F/C', 'G/B', 'Am/G', //
      'Dm7', 'G7', 'C7',
    ],
    home: ['G', 'G7'],
  ),
  (
    place: _placeG,
    tonic: 'G',
    inside: ['G', 'C', 'D', 'Em', 'Am', 'G/B', 'C/E', 'Am/G', 'G7'],
    home: ['D'],
  ),
  (
    place: _placeF,
    tonic: 'F',
    inside: ['F', 'C', 'Dm', 'Am', 'F/C', 'C/E', 'C7'],
    home: ['C', 'C7'],
  ),
];

/// Where a seventh chord pulls to, as its lesson says.
const _pulls = {
  'G7': {'C', 'C/E'},
  'C7': {'F', 'F/C'},
  'Dm7': {'G', 'G/B', 'G7'},
};

final class _Maker {
  _Maker(this.bars, this.random);

  final int bars;
  final math.Random random;
  final _bars = <List<MadeNote>>[];
  final _names = <String>[];

  int _beats = 4;
  int _fifths = 0;

  /// Two different keys a bar between C2 and C5, black ones too, never the same
  /// one twice.
  void namedKeys() {
    final keys = [for (var midi = 36; midi <= 72; midi++) midi]
      ..shuffle(random);
    for (var bar = 0; bar < bars; bar++) {
      _bars.add([
        for (final midi in keys.skip(bar * 2).take(2))
          _note(left: false, midi: midi, eighths: 4),
      ]);
    }
  }

  /// Five fingers in one place, mostly by step. [hands]: true = left; the hand
  /// changes every two bars.
  void melody({
    required int root,
    required List<bool> hands,
    bool eighths = false,
  }) {
    _fifths = switch (root % 12) {
      7 => 1,
      5 => -1,
      _ => 0,
    };
    var finger = random.nextBool() ? 0 : 2;
    for (var bar = 0; bar < bars; bar++) {
      final left = hands[(bar ~/ 2) % hands.length];
      final phraseEnd = bar % 4 == 3;
      final rhythm = bar == bars - 1
          ? const [8]
          : _pick(
              phraseEnd
                  ? const [
                      [2, 2, 4],
                      [4, 4],
                    ]
                  : eighths
                  ? const [
                      [2, 2, 2, 2],
                      [1, 1, 2, 2, 2],
                      [2, 1, 1, 4],
                      [2, 2, 1, 1, 2],
                    ]
                  : const [
                      [2, 2, 2, 2],
                      [2, 2, 4],
                      [4, 2, 2],
                    ],
            );
      final notes = <MadeNote>[];
      for (final length in rhythm) {
        if (bar == bars - 1) {
          finger = 0;
        } else if (_bars.isNotEmpty || notes.isNotEmpty) {
          finger = _next(finger);
        }
        notes.add(
          _note(
            left: left,
            midi: _key(root, finger) - (left ? 12 : 0),
            eighths: length,
          ),
        );
      }
      _bars.add(notes);
    }
  }

  /// Another finger, a step away or (one time in four) a third.
  int _next(int finger) {
    final size = random.nextInt(4) == 0 ? 2 : 1;
    final up = random.nextBool() ? size : -size;
    final next = finger + up;
    return next < 0 || next > 4 ? finger - up : next;
  }

  /// The line of a reading lesson: both hands may have five keys, one place,
  /// and it ends on the first note of that place.
  void read(V1KeyForm form) {
    final checkpoint = form == V1KeyForm.readingCheckpoint;
    final place = switch (form) {
      V1KeyForm.readingG => _placeG,
      V1KeyForm.readingF => _placeF,
      V1KeyForm.readingInThree => _one(const [_placeC, _placeG]),
      V1KeyForm.readingCheckpoint => _one(const [_placeC, _placeG, _placeF]),
      _ => _placeC,
    };
    if (form == V1KeyForm.readingInThree || checkpoint && random.nextBool()) {
      _beats = 3;
    }
    // Before lesson 9 no lesson of the module has named a key signature.
    // The sharp of G position is never on a key of it and no lesson names it.
    if (place == _placeF) _fifths = place.fifths;
    final rhythms = form == V1KeyForm.firstReading
        ? _firstBars
        : _beats == 3
        ? _bars3
        : _bars4;
    final last = _pick(switch (form) {
      V1KeyForm.firstReading => const [
        [8],
      ],
      _ when _beats == 3 => const [
        [6],
      ],
      _ => const [
        [6, -2],
        [2, 6],
      ],
    });
    final changes = checkpoint || form == V1KeyForm.readingAcrossHands;
    var left = random.nextBool();
    var finger = _one(const [0, 2, 4]);
    for (var bar = 0; bar < bars; bar++) {
      if (changes && bar > 0 && random.nextInt(2) == 0) left = !left;
      final end = bar == bars - 1;
      final rhythm = end ? last : _pick(rhythms);
      // Every bar of 4/4 can be cut in the middle, except the last one.
      final middle = changes && !end && _beats == 4 && random.nextInt(2) == 0;
      final short = checkpoint && !end && random.nextInt(4) == 0;
      final accent = checkpoint && !end && random.nextInt(3) == 0;
      final notes = <MadeNote>[];
      var at = 0;
      for (final (i, length) in rhythm.indexed) {
        if (middle && at == 4) left = !left;
        at += length.abs();
        if (length < 0) {
          notes.add(MadeNote.rest(-length));
          continue;
        }
        if (end) {
          finger = i == rhythm.length - 1 || rhythm.last < 0 ? 0 : 1;
        } else if (_bars.isNotEmpty || notes.isNotEmpty) {
          finger = _next(finger);
        }
        notes.add(
          _note(
            left: left,
            midi: _key(left ? place.left : place.right, finger),
            eighths: length,
            staccato: short && length == 2,
            accent: accent && i == 0,
          ),
        );
      }
      _bars.add(notes);
    }
  }

  /// The root on beat 1 in the left hand, then the melody in the right one.
  /// [low]: G and A lie below C, as in a lead sheet; else the left hand stays
  /// on C3–G3 and the right one on C4–G4, and a bar starts near the last note.
  void bassAndMelody(List<int> roots, {bool low = false}) {
    var before = 2;
    for (final (bar, step) in roots.indexed) {
      _names.add(const {0: 'C', 3: 'F', 4: 'G', 5: 'Am'}[step]!);
      final tones = [
        for (var s = 0; s < (low ? 6 : 5); s++)
          if ((s - step) % 7 case 0 || 2 || 4) s,
      ];
      if (!low) {
        final near = tones.map((s) => (s - before).abs()).reduce(math.min);
        tones.removeWhere((s) => (s - before).abs() > near);
      }
      before = _bassBar(
        bass: _key(48, step) - (low && step > 3 ? 12 : 0),
        root: 60,
        tones: tones,
        last: bar == roots.length - 1,
      );
    }
  }

  /// [tones]: the steps above [root] that belong to the chord of the bar.
  /// Gives back the last step it wrote.
  int _bassBar({
    required int bass,
    required int root,
    required List<int> tones,
    required bool last,
  }) {
    final rhythm = last
        ? (_beats == 3 ? const [4] : const [2, 4])
        : _pick(
            _beats == 3
                ? const [
                    [2, 2],
                    [4],
                    [2, 1, 1],
                    [1, 1, 2],
                  ]
                : const [
                    [2, 2, 2],
                    [2, 4],
                    [4, 2],
                    [2, 1, 1, 2],
                  ],
          );
    // Starts on a tone of the chord and moves by step from there.
    var note = tones[random.nextInt(tones.length)];
    _bars.add([
      _note(left: true, midi: bass, eighths: 2),
      for (final (i, length) in rhythm.indexed)
        _note(
          left: false,
          midi: _key(
            root,
            last
                ? (i == rhythm.length - 1 ? 0 : 1)
                : note = i == 0 ? note : _next(math.min(note, 4)),
          ),
          eighths: length,
        ),
    ]);
    return note;
  }

  /// A lead sheet in C, G or F: a chord symbol for every bar, its bass key on
  /// beat 1, then the melody.
  void newLeadSheet({required bool pickups}) {
    final key = _one(_sheetKeys);
    _fifths = key.place.fifths;
    _beats = random.nextBool() ? 4 : 3;
    if (pickups && random.nextBool()) {
      _names.add('');
      _bars.add([
        // The beats before it are counted.
        if (_beats == 4) const MadeNote.rest(6) else const MadeNote.rest(4),
        _note(
          left: false,
          midi: _key(key.place.right, _one(const [1, 4])),
          eighths: 2,
        ),
      ]);
    }
    for (final (bar, name) in _progression(key).indexed) {
      final chord = _chords[name]!;
      _names.add(name);
      _bassBar(
        bass: chord.bass,
        root: key.place.right,
        tones: [
          for (var s = 0; s < 6; s++)
            if (chord.tones.contains(_key(key.place.right, s) % 12)) s,
        ],
        last: bar == bars - 1,
      );
    }
  }

  /// Every eight bars go from the tonic back to the tonic.
  List<String> _progression(_SheetKey key) {
    final names = <String>[];
    while (names.length < bars) {
      final at = names.length % 8;
      if (at == 0 || at == 7) {
        names.add(key.tonic);
        continue;
      }
      final pull = _pulls[names.last];
      final from = at == 6 ? key.home : key.inside;
      final fits = [
        for (final n in from)
          if (n != names.last && (pull?.contains(n) ?? true)) n,
      ];
      // A seventh that cannot go where it pulls to: this sheet starts again.
      if (fits.isEmpty) {
        names.clear();
        continue;
      }
      names.add(_one(fits));
    }
    return names;
  }

  /// Whether the line has what the text of its lesson says about it.
  bool keepsPromise(V1KeyForm form) {
    final all = [for (final b in _bars) ...b];
    final played = all.where((n) => !n.isRest);
    bool lasts(int eighths) => played.any((n) => n.eighths == eighths);
    // Where the hand changes: at a bar line, and inside a bar.
    var atBar = 0, inside = 0;
    bool? before;
    for (final bar in _bars) {
      var first = true;
      for (final n in bar.where((n) => !n.isRest)) {
        if (before != null && before != n.left) first ? atBar++ : inside++;
        before = n.left;
        first = false;
      }
    }
    final rest = all.any((n) => n.isRest);
    return switch (form) {
      V1KeyForm.firstReading => rest && lasts(2) && lasts(4),
      V1KeyForm.readingC ||
      V1KeyForm.readingG => rest && lasts(1) && lasts(2) && lasts(4),
      V1KeyForm.readingF =>
        rest &&
            lasts(1) &&
            lasts(2) &&
            lasts(4) &&
            played.any((n) => n.midi! % 12 == 10),
      V1KeyForm.readingInThree => rest && lasts(1) && lasts(2) && lasts(4),
      V1KeyForm.readingAcrossHands => atBar > 0 && inside > 0,
      V1KeyForm.readingCheckpoint =>
        atBar + inside >= 2 &&
            played.any((n) => n.staccato) &&
            played.any((n) => n.accent) &&
            // In F the key signature must matter.
            (_fifths != -1 || played.any((n) => n.midi! % 12 == 10)),
      V1KeyForm.newLeadSheet || V1KeyForm.leadSheetCheckpoint =>
        _names.any((n) => n.contains('m')) &&
            _names.any((n) => n.contains('/')) &&
            _names.any((n) => n.endsWith('7')),
      _ => true,
    };
  }

  /// Left hand alone in eighths: Alberti (low, high, middle, high) and broken
  /// chords (low, middle, high, middle), one of them for four bars.
  void accompaniment(List<int> roots) {
    var alberti = random.nextBool();
    for (final (bar, step) in roots.indexed) {
      if (bar > 0 && bar % 4 == 0) alberti = !alberti;
      // The nearest shape: C E G, C F A, B D G.
      final (low, middle, high) = switch (step) {
        3 => (48, 53, 57),
        4 => (47, 50, 55),
        _ => (48, 52, 55),
      };
      final half = alberti
          ? [low, high, middle, high]
          : [low, middle, high, middle];
      _bars.add([
        for (final midi in half) _note(left: true, midi: midi, eighths: 1),
        if (bar == roots.length - 1)
          _note(left: true, midi: low, eighths: 4)
        else
          for (final midi in half) _note(left: true, midi: midi, eighths: 1),
      ]);
    }
  }

  List<int> _pick(List<List<int>> of) => _one(of);
  T _one<T>(List<T> of) => of[random.nextInt(of.length)];

  WrittenLine written({bool staff = false}) {
    final notes = _bars.expand((b) => b).where((n) => !n.isRest);
    String hand(bool left) => _text((n) => n.left == left, touch: true);
    return (
      hands: V1Hands(
        right: notes.any((n) => !n.left) ? hand(false) : null,
        left: notes.any((n) => n.left) ? hand(true) : null,
      ),
      sequence: _text((_) => true),
      notation: staff
          ? PianoNotation(
              beatsPerBar: _beats,
              fifths: _fifths,
              bars: _bars,
              chords: _names,
            )
          : null,
    );
  }

  /// [touch]: a short note is written with its half length, as in
  /// `pno-s2-m09-01`; the line for the microphone has only the beats.
  String _text(bool Function(MadeNote) plays, {bool touch = false}) {
    String token(MadeNote n) {
      final value = _value(n.eighths);
      if (n.isRest || !plays(n)) return '${value}r';
      final short = touch && n.staccato ? '_${_value(n.eighths ~/ 2)}' : '';
      return '${n.name}$short:$value';
    }

    return '$_beats/4: ${[for (final bar in _bars) bar.any((n) => !n.isRest && plays(n)) ? bar.map(token).join(' ') : '${_value(_beats * 2)}r'].join(' | ')}';
  }

  static String _value(int eighths) => switch (eighths) {
    1 => 'e',
    2 => 'q',
    4 => 'h',
    6 => 'h.',
    8 => 'w',
    _ => throw ArgumentError.value(eighths),
  };

  MadeNote _note({
    required bool left,
    required int midi,
    required int eighths,
    bool staccato = false,
    bool accent = false,
  }) {
    const sharps = [
      'C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B', //
    ];
    // F major writes B♭, G major F♯.
    final name = _fifths < 0 && midi % 12 == 10 ? 'B♭' : sharps[midi % 12];
    return MadeNote(
      left: left,
      midi: midi,
      name: '$name${midi ~/ 12 - 1}',
      eighths: eighths,
      staccato: staccato,
      accent: accent,
    );
  }
}
