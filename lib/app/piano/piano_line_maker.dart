import 'dart:math' as math;

import '../curriculum/v1_lesson.dart';

/// One line for each hand, and the same notes as one line for the microphone.
typedef WrittenLine = ({V1Hands hands, String sequence});

/// O2-166: writes a new line for a part of a piano level test, so that nobody
/// passes by remembering the last one.
///
/// Never two keys sound together, whatever the form: the microphone and the
/// keyboard can both judge every line, and no made line can be a chord. The
/// two hands take turns in one stream of notes, from which the text for each
/// hand and the text for the microphone are written.
WrittenLine makePianoLine(V1KeyLine spec, math.Random random) {
  final maker = _Maker(spec.bars, random);
  switch (spec.form) {
    case V1KeyForm.namedKeys:
      maker.namedKeys();
    case V1KeyForm.rightHand:
      maker.melody(root: 60, hands: const [false]);
    case V1KeyForm.handsInTurn:
      maker.melody(root: 60, hands: const [true, true, false]);
    case V1KeyForm.bassAndMelody:
      maker.bassAndMelody(_roots(random, spec.bars, const [0, 3, 4]));
    case V1KeyForm.reading:
      // G or F position: one sign more to watch than in C.
      maker.melody(
        root: random.nextBool() ? 67 : 65,
        hands: const [false, false, true],
        eighths: true,
      );
    case V1KeyForm.accompaniment:
      maker.accompaniment(_roots(random, spec.bars, const [0, 3, 4]));
    case V1KeyForm.leadSheet:
      maker.bassAndMelody(
        _roots(random, spec.bars, const [0, 3, 4, 5]),
        low: true,
      );
  }
  return maker.written();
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

typedef _Note = ({bool left, int midi, int eighths});

final class _Maker {
  _Maker(this.bars, this.random);

  final int bars;
  final math.Random random;
  final _bars = <List<_Note>>[];

  /// Tonic pitch class, for the spelling: F major writes B♭, G major F♯.
  int _tonic = 0;

  /// Two different keys a bar between C2 and C5, black ones too, never the same
  /// one twice.
  void namedKeys() {
    final keys = [for (var midi = 36; midi <= 72; midi++) midi]
      ..shuffle(random);
    for (var bar = 0; bar < bars; bar++) {
      _bars.add([
        for (final midi in keys.skip(bar * 2).take(2))
          (left: false, midi: midi, eighths: 4),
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
    _tonic = root % 12;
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
      final notes = <_Note>[];
      for (final length in rhythm) {
        if (bar == bars - 1) {
          finger = 0;
        } else if (_bars.isNotEmpty || notes.isNotEmpty) {
          finger = _next(finger);
        }
        notes.add((
          left: left,
          midi: _key(root, finger) - (left ? 12 : 0),
          eighths: length,
        ));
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

  /// The root on beat 1 in the left hand, then the melody in the right one.
  /// [low]: G and A lie below C, as in a lead sheet; else the left hand stays
  /// on C3–G3 and the right one on C4–G4, and a bar starts near the last note.
  void bassAndMelody(List<int> roots, {bool low = false}) {
    var before = 2;
    for (final (bar, step) in roots.indexed) {
      final bass = _key(48, step) - (low && step > 3 ? 12 : 0);
      final tones = [
        for (var s = 0; s < (low ? 6 : 5); s++)
          if ((s - step) % 7 case 0 || 2 || 4) s,
      ];
      if (!low) {
        final near = tones.map((s) => (s - before).abs()).reduce(math.min);
        tones.removeWhere((s) => (s - before).abs() > near);
      }
      final last = bar == roots.length - 1;
      final rhythm = last
          ? const [2, 4]
          : _pick(const [
              [2, 2, 2],
              [2, 4],
              [4, 2],
              [2, 1, 1, 2],
            ]);
      // Starts on a tone of the chord and moves by step from there.
      var note = tones[random.nextInt(tones.length)];
      _bars.add([
        (left: true, midi: bass, eighths: 2),
        for (final (i, length) in rhythm.indexed)
          (
            left: false,
            midi: _key(
              60,
              last
                  ? (i == rhythm.length - 1 ? 0 : 1)
                  : note = i == 0 ? note : _next(math.min(note, 4)),
            ),
            eighths: length,
          ),
      ]);
      before = note;
    }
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
        for (final midi in half) (left: true, midi: midi, eighths: 1),
        if (bar == roots.length - 1)
          (left: true, midi: low, eighths: 4)
        else
          for (final midi in half) (left: true, midi: midi, eighths: 1),
      ]);
    }
  }

  List<int> _pick(List<List<int>> of) => of[random.nextInt(of.length)];

  WrittenLine written() {
    final notes = _bars.expand((b) => b);
    String hand(bool left) => _text((n) => n.left == left);
    return (
      hands: V1Hands(
        right: notes.any((n) => !n.left) ? hand(false) : null,
        left: notes.any((n) => n.left) ? hand(true) : null,
      ),
      sequence: _text((_) => true),
    );
  }

  String _text(bool Function(_Note) plays) =>
      '4/4: ${[
        for (final bar in _bars) bar.any(plays) ? [for (final n in bar) plays(n) ? '${_name(n.midi)}:${_value(n.eighths)}' : '${_value(n.eighths)}r'].join(' ') : 'wr',
      ].join(' | ')}';

  static String _value(int eighths) => switch (eighths) {
    1 => 'e',
    2 => 'q',
    4 => 'h',
    8 => 'w',
    _ => throw ArgumentError.value(eighths),
  };

  String _name(int midi) {
    const sharps = [
      'C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B', //
    ];
    final name = _tonic == 5 && midi % 12 == 10 ? 'B♭' : sharps[midi % 12];
    return '$name${midi ~/ 12 - 1}';
  }
}
