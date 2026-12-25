part of 'drill_generator.dart';

// The question sets of nine piano lessons. Every answer comes from the
// lesson's own explanation or is worked out from the keyboard.

/// A line with repeats: the signs of `pno-s1-m04-07`. Two thin lines end a
/// section, a thin and a thick one end the piece.
const Set<String> staffSignNames = {
  'bar_line', 'double_bar_line', 'final_bar_line', //
  'repeat_start', 'repeat_end',
};

/// Item → (answer, the answers offered), read from `pno-s3-m12-01`.
const Map<String, (String, List<String>)> pedalFacts = {
  'right_pedal': ('right', ['left', 'middle', 'right']),
  'dampers_lift': ('lift', ['lift', 'press', 'soften']),
  'ped_mark': ('down', ['down', 'up', 'again']),
  'release_mark': ('up', ['down', 'up', 'again']),
  'change_notch': ('again', ['down', 'up', 'again']),
};

/// Passage → what fits it, read from `pno-s3-m12-05`.
const Map<String, String> pedalPassages = {
  'scale_steps': 'dry_blur',
  'staccato': 'dry_silence',
  'rests': 'dry_silence',
  'one_chord_broken': 'pedal_chord',
};

/// The passages as (MIDI, start and length in beats). Each has one answer that
/// fits: only the steps have neighbours that blur, only the broken chord has
/// the notes of a chord; the other two repeat one note.
const Map<String, List<(int, double, double)>> _passages = {
  'scale_steps': [
    (60, 0, 1), (62, 1, 1), (64, 2, 1), (65, 3, 1), (67, 4, 1), //
  ],
  'staccato': [(60, 0, .25), (60, 1, .25), (60, 2, .25), (60, 3, .25)],
  'rests': [(67, 0, 1), (67, 2, 1), (67, 4, 1)],
  'one_chord_broken': [(48, 0, 1), (55, 1, 1), (64, 2, 1), (72, 3, 1)],
};

/// The scales of module 6; `m` = (harmonic) minor.
const Set<String> _pianoScales = {'C', 'G', 'F', 'D', 'Am', 'Em', 'Dm'};

/// One octave up. F major is the exception in the right hand: finger 4 plays
/// its black key.
List<int> pianoScaleFingers(String scale, String hand) =>
    switch ((scale, hand)) {
      ('F', 'right') => const [1, 2, 3, 4, 1, 2, 3, 4],
      (_, 'right') => const [1, 2, 3, 1, 2, 3, 4, 5],
      _ => const [5, 4, 3, 2, 1, 3, 2, 1],
    };

/// The seven notes of a piano scale, from the tonic up. Minor is the harmonic
/// form: the lessons play all three minor scales in it.
List<SpelledNote> pianoScale(String scale) {
  if (!scale.endsWith('m')) return majorScale(SpelledNote.parse(scale));
  final tonic = SpelledNote.parse(scale.substring(0, scale.length - 1));
  const steps = [0, 2, 3, 5, 7, 8, 11];
  return [for (final (i, s) in steps.indexed) tonic.up(i, s)];
}

String _plain(String note) => note.replaceAll('♯', '#').replaceAll('♭', 'b');

int _pitch(String note) => SpelledNote.parse(_plain(note)).pitchClass;

/// The generator's name of a piano set this build can ask, else null.
String? _pianoSet(V1Drill drill) {
  final p = drill.params;
  bool all(String key, bool Function(Object?) known, {int least = 1}) {
    final v = p[key];
    return v is List &&
        v.length >= least &&
        v.toSet().length == v.length &&
        v.every(known);
  }

  bool hands() => all('hands', const {'right', 'left'}.contains);
  final set = p['set'];
  if (drill.type == 'symbol_match' && set is List) {
    // Without the end of the piece it is the ear course's own set.
    return set.contains('final_bar_line') &&
            all('set', staffSignNames.contains, least: 3)
        ? 'staff_signs'
        : null;
  }
  final ok = switch ((drill.type, set, p['diagram'])) {
    ('diagram_match', 'white_key_names', 'keyboard') => all(
      'notes',
      const {'C', 'D', 'E', 'F', 'G', 'A', 'B'}.contains,
      least: 4,
    ),
    ('diagram_match', 'black_key_names', 'keyboard') =>
      all(
            'names',
            (n) => n is String && RegExp(r'^([CDFGA]♯|[DEGAB]♭)$').hasMatch(n),
          ) &&
          {for (final n in p['names']! as List) _pitch(n as String)}.length >=
              4,
    ('diagram_match', 'piano_finger_numbers', 'hand') =>
      hands() && all('fingers', const {1, 2, 3, 4, 5}.contains, least: 3),
    ('diagram_match', 'scale_fingerings', 'keyboard') =>
      hands() && all('keys', _pianoScales.contains),
    ('symbol_match', 'sustain_pedal', null) => all(
      'items',
      pedalFacts.containsKey,
    ),
    ('symbol_match', 'pedal_or_dry', null) => all(
      'items',
      pedalPassages.containsKey,
    ),
    ('symbol_match', 'chord_symbols', null) =>
      all(
            'symbols',
            (s) => s is String && RegExp(r'^[A-G]m?$').hasMatch(s),
            least: 3,
          ) &&
          all(
            'directions',
            const {'symbol_to_notes', 'notes_to_symbol'}.contains,
          ),
    _ => false,
  };
  return ok ? set as String : null;
}

/// What a piano question asks; null for every other kind.
String? _pianoSubject(DrillQuestion q) => switch (q.kind) {
  DrillPromptKind.keyTap ||
  DrillPromptKind.keyName ||
  DrillPromptKind.scaleFinger ||
  DrillPromptKind.scaleKey ||
  DrillPromptKind.handFinger ||
  DrillPromptKind.symbolOfNotes ||
  DrillPromptKind.staffSign ||
  DrillPromptKind.pedalFact ||
  DrillPromptKind.pedalChoice => [
    q.kind.name,
    ...q.values.values,
    q.hand,
    q.finger,
    q.staff?.sign,
    if (q.figure case KeyboardFigure(:final marked?)) marked % 12,
  ].join(' '),
  _ => null,
};

extension _PianoGen on _Gen {
  bool get _plays => p['playNotes'] == true;

  /// The next one of [pool]: each comes once before any comes again.
  String _dealt(List<String> pool) {
    if (_bag.isEmpty) _bag.addAll([...pool]..shuffle(rng));
    return _bag.removeLast();
  }

  DrillSound _key(int midi) =>
      DrillSound([DrillNote(at: 0, midi: midi.toDouble(), seconds: 1.2)]);

  static const _whites = 10;

  /// Ten white keys from any white key on: the edge of the drawing does not
  /// tell the names.
  List<int> _window() {
    const steps = [0, 2, 4, 5, 7, 9, 11];
    final at = rng.nextInt(7);
    int white(int i) => 60 + 12 * (i ~/ 7) + steps[i % 7];
    return [for (var m = white(at); m <= white(at + _whites - 1); m++) m];
  }

  /// A key named [note] beside or in a group of black keys that is drawn
  /// whole: three black keys cut by the edge look like two.
  int _place(List<int> window, String note) => pick([
    for (final m in window)
      if (m % 12 == _pitch(note) && _wholeGroup(window, m)) m,
  ]);

  /// C to E stand by the group of two, F to B by the group of three.
  bool _wholeGroup(List<int> window, int midi) {
    final at = midi % 12, octave = midi - at;
    final (from, to) = at < 5 ? (0, 4) : (5, 11);
    return octave + from >= window.first && octave + to <= window.last;
  }

  /// "Tap the [asked] key", with the keys of [others] marked too.
  DrillQuestion _tapKey(String asked, Iterable<String> others) {
    final window = _window();
    final placed = [
      for (final n in [asked, ...others]) (note: n, midi: _place(window, n)),
    ]..sort((a, b) => a.midi.compareTo(b.midi));
    final answer = placed.indexWhere((k) => k.note == asked);
    return DrillQuestion(
      kind: DrillPromptKind.keyTap,
      values: {'v0': asked},
      options: [for (final k in placed) k.note],
      answer: answer,
      figure: KeyboardFigure(
        first: window.first,
        whites: _whites,
        choices: [for (final k in placed) k.midi],
      ),
      sound: _plays ? _key(placed[answer].midi) : null,
      optionSounds: _plays ? [for (final k in placed) _key(k.midi)] : null,
    );
  }

  DrillQuestion whiteKey() {
    final notes = [...strings('notes')]..shuffle(rng);
    return _tapKey(notes.first, notes.skip(1).take(3));
  }

  /// Half "tap the named key", half "which name fits". One black key has two
  /// names: no other option ever names the asked key.
  DrillQuestion blackKey() {
    final names = [for (final n in strings('names')) _plain(n)]..shuffle(rng);
    final taken = <int>{};
    final options = [
      for (final n in names)
        if (taken.add(_pitch(n))) n,
    ].take(4).toList();
    final asked = options.first;
    if (rng.nextBool()) return _tapKey(asked, options.skip(1));
    final window = _window();
    final marked = _place(window, asked);
    options.shuffle(rng);
    return DrillQuestion(
      kind: DrillPromptKind.keyName,
      values: const {},
      options: options,
      answer: options.indexOf(asked),
      figure: KeyboardFigure(
        first: window.first,
        whites: _whites,
        marked: marked,
      ),
      sound: _plays ? _key(marked) : null,
    );
  }

  DrillQuestion pianoFinger() {
    final fingers = [...p['fingers']! as List].cast<int>()..sort();
    final finger = pick(fingers);
    return DrillQuestion(
      kind: DrillPromptKind.handFinger,
      values: const {},
      options: [for (final f in fingers) '$f'],
      answer: fingers.indexOf(finger),
      finger: finger,
      hand: pick(strings('hands')),
    );
  }

  /// Mostly "which finger plays the marked key"; about one in three asks for
  /// the key of a finger.
  DrillQuestion scaleFingering() {
    final scale = pick(strings('keys')), hand = pick(strings('hands'));
    final fingers = pianoScaleFingers(scale, hand);
    final notes = pianoScale(scale);
    final root = notes.first.pitchClass;
    final tonic = (hand == 'right' ? 60 : 48) + root;
    final midis = [
      for (final n in notes) tonic + (n.pitchClass - root) % 12,
      tonic + 12,
    ];
    final at = rng.nextInt(8);
    final finger = fingers[at];
    final sound = _plays
        ? DrillSound([
            for (final (i, m) in midis.indexed)
              DrillNote(at: i * .4, midi: m.toDouble(), seconds: .45),
          ])
        : null;
    if (rng.nextInt(3) > 0) {
      return DrillQuestion(
        kind: DrillPromptKind.scaleFinger,
        values: {'v0': scale},
        options: const ['1', '2', '3', '4', '5'],
        answer: finger - 1,
        hand: hand,
        figure: KeyboardFigure(
          first: tonic,
          whites: 8,
          marked: midis[at],
          scale: midis,
        ),
        sound: sound,
      );
    }
    // A finger can play two keys, and the tonic stands at both ends. The
    // options are note names, so none of the others may name a note this
    // finger plays anywhere in the scale.
    final played = {
      for (var i = 0; i < 8; i++)
        if (fingers[i] == finger) i % 7,
    };
    final others = [
      for (var i = 0; i < 7; i++)
        if (!played.contains(i)) i,
    ]..shuffle(rng);
    final offered = [at, ...others.take(3)]..sort();
    return DrillQuestion(
      kind: DrillPromptKind.scaleKey,
      values: {'v0': scale, 'v1': finger},
      options: [for (final i in offered) notes[i % 7].name],
      answer: offered.indexOf(at),
      hand: hand,
      figure: KeyboardFigure(
        first: tonic,
        whites: 8,
        scale: midis,
        choices: [for (final i in offered) midis[i]],
        numbered: false,
      ),
      sound: sound,
    );
  }

  DrillQuestion chordSymbols() {
    final symbols = strings('symbols');
    final symbol = pick(symbols);
    String spell(String s) {
      final c = parseChord(s);
      return chordTones(c.root, c.quality).map((n) => n.name).join(' ');
    }

    return pick(strings('directions')) == 'symbol_to_notes'
        ? choice(
            kind: DrillPromptKind.chordTones,
            answer: spell(symbol),
            pool: symbols.map(spell),
            values: {'v0': symbol},
          )
        : choice(
            kind: DrillPromptKind.symbolOfNotes,
            answer: symbol,
            pool: symbols,
            values: {'v0': spell(symbol)},
          );
  }

  DrillQuestion staffSign() {
    final set = strings('set');
    final sign = _dealt(set);
    return choice(
      kind: DrillPromptKind.staffSign,
      answer: sign,
      pool: set,
      options: set.length,
    ).withStaff(
      DrillStaff(
        clef: 'treble',
        notes: const ['A4', 'C5'],
        bars: 2,
        sign: sign,
      ),
    );
  }

  DrillQuestion pedalFact() {
    final item = _dealt(strings('items'));
    final (answer, offered) = pedalFacts[item]!;
    return choice(
      kind: DrillPromptKind.pedalFact,
      answer: answer,
      pool: offered,
      values: {'v0': item},
    );
  }

  /// The passage sounds without pedal, then with it: there every note rings on
  /// to the end.
  DrillQuestion pedalChoice() {
    final item = _dealt(strings('items'));
    final notes = _passages[item]!;
    const beat = .45;
    final end = notes.last.$2 + notes.last.$3;
    final again = (end + 2) * beat;
    return choice(
      kind: DrillPromptKind.pedalChoice,
      answer: pedalPassages[item]!,
      pool: pedalPassages.values,
      values: {'v0': item},
    ).withSound(
      DrillSound([
        for (final (midi, at, length) in notes)
          DrillNote(
            at: at * beat,
            midi: midi.toDouble(),
            seconds: length * beat,
          ),
        for (final (midi, at, _) in notes)
          DrillNote(
            at: again + at * beat,
            midi: midi.toDouble(),
            seconds: (end + 1.5 - at) * beat,
          ),
      ]),
    );
  }
}
