// O2-143: the six lessons whose questions are made in Rust
// (`rust/src/drill/lesson_sets.rs`), over the bridge. There is no second
// producer in Dart: when the bridge does not load or answers with an error,
// the lesson goes back to its closed state (read it, check yourself).
import 'package:flutter/foundation.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import '../curriculum/v1_lesson.dart';
import 'drill_generator.dart';
import 'drill_sound.dart';
import 'drill_theory.dart';

/// The parts the guitar figure has a point for.
const Set<String> guitarFigureParts = {
  'headstock',
  'tuning_peg',
  'nut',
  'neck',
  'fret_wire',
  'body',
  'bridge',
};

const Set<String> _careSteps = {
  'wipe_strings',
  'loosen_strings_for_travel',
  'case',
  'humidity',
  'check_tuning',
};

/// The steps of the practice map in `pno-s2-m08-10`.
const Set<String> _mapSteps = {
  'key_and_time_signature',
  'hand_positions',
  'sections',
  'hardest_bars',
  'practice_order',
};

const Set<String> _chartSigns = {
  'repeat_start',
  'repeat_end',
  'first_ending',
  'second_ending',
  'double_bar_line',
};

typedef _Request = ({String set, List<String> pool, List<String> keys});

/// [value] as a list of at least two different names, all in [known].
List<String>? _names(Object? value, bool Function(String) known) {
  if (value is! List || value.length < 2) return null;
  if (!value.every((v) => v is String && known(v))) return null;
  return value.toSet().length == value.length ? value.cast<String>() : null;
}

/// What to ask Rust for; null = not one of the six sets (or not in a shape
/// the figures and texts here can show).
_Request? _requestOf(V1Drill drill) {
  final p = drill.params;
  switch ((drill.type, p['set'], p['diagram'])) {
    case ('diagram_match', 'open_chord_names', 'chord'):
      final chords = _names(p['chords'], const {'Em', 'Am', 'D'}.contains);
      if (chords == null) return null;
      return (set: 'open_chord_names', pool: chords, keys: const []);
    case ('diagram_match', 'guitar_parts_strings', 'guitar'):
      final parts = _names(p['parts'], guitarFigureParts.contains);
      // String 6 to string 1 in standard tuning, or the answers are untrue.
      final strings = _names(p['strings'], RegExp(r'^[A-G][#b]?\d$').hasMatch);
      if (parts == null || strings == null || strings.length != 6) return null;
      for (var i = 0; i < 6; i++) {
        if (noteMidi(strings[i]) != standardTuningMidi[6 - i]) return null;
      }
      return (set: 'guitar_parts_strings', pool: parts, keys: strings);
    case ('diagram_match', 'open_string_by_ear', 'guitar'):
      return (set: 'open_string_by_ear', pool: const [], keys: const []);
    case ('symbol_match', final List<Object?> set, _):
      final signs = _names(set, _chartSigns.contains);
      if (signs == null) return null;
      return (set: 'chart_symbols', pool: signs, keys: const []);
    case ('ordering', _, _):
      final steps =
          _names(p['items'], _careSteps.contains) ??
          _names(p['items'], _mapSteps.contains);
      if (steps == null || steps.length != drill.count) return null;
      return (set: 'ordering', pool: steps, keys: const []);
    case ('triad_quality', _, _):
      if (p['display'] != 'roman_numeral' || p['inversions'] == true) {
        return null;
      }
      final degrees = _names(
        p['degrees'],
        const {'I', 'ii', 'iii', 'IV', 'V', 'vi', 'vii'}.contains,
      );
      final keys = _names(p['keys'], keySignatures.containsKey);
      if (degrees == null || keys == null) return null;
      return (set: 'roman_triads', pool: degrees, keys: keys);
  }
  return null;
}

/// The questions of [drill] come from Rust.
bool isRustDrill(V1Drill drill) =>
    !supportsDrill(drill) && _requestOf(drill) != null;

/// The drill is one part of a test (part 5 of the Level 1 test, by ear): it
/// can be done on its own, but passing it never finishes the lesson.
bool isPartDrill(V1Drill drill) =>
    _requestOf(drill)?.set == 'open_string_by_ear';

/// A drill this build can ask and that finishes its lesson.
bool canRunDrill(V1Drill drill) =>
    supportsDrill(drill) || (isRustDrill(drill) && !isPartDrill(drill));

/// Loads the bridge once and turns its questions into [DrillQuestion]s.
final class RustDrills {
  RustDrills({Future<void> Function()? loader})
    : _loader = loader ?? _defaultLoader;

  /// The app's one instance; tests put their own here.
  static RustDrills shared = RustDrills();

  final Future<void> Function() _loader;
  Future<bool>? _loading;
  bool _loaded = false;
  bool _down = false;
  final Set<V1Drill> _refused = {};

  /// The questions can be asked now, without waiting.
  bool get ready => _loaded;

  /// The bridge did not load. The next [load] tries again.
  bool get down => _down;

  /// [drill] comes from Rust and cannot be asked: its lesson is closed. One
  /// refused drill does not close the others.
  bool closes(V1Drill? drill) =>
      drill != null &&
      isRustDrill(drill) &&
      (_down || _refused.contains(drill));

  /// `RustLib` is process-global and refuses a second `init`.
  static Future<void> _defaultLoader() async {
    // ignore: invalid_use_of_internal_member
    if (RustLib.instance.initialized) return;
    await RustLib.init();
  }

  Future<bool> load() => _loading ??= _load();

  Future<bool> _load() async {
    try {
      await _loader();
      _loaded = true;
      _down = false;
    } on Object {
      _down = true;
      _loading = null;
    }
    return ready;
  }

  /// A new set, or null when Rust cannot give one ([closes] is then true).
  List<DrillQuestion>? questions(V1Drill drill, {required int seed}) {
    final request = _requestOf(drill);
    if (request == null) throw UnsupportedError('Not a Rust drill');
    if (!ready) return null;
    try {
      final asked = lessonDrill(
        set_: request.set,
        pool: request.pool,
        keys: request.keys,
        count: drill.count,
        seed: seed,
      );
      return [for (final q in asked) drillQuestionOf(q)];
    } on Object {
      _refused.add(drill);
      return null;
    }
  }
}

/// Throws when Rust sends something this screen cannot show.
@visibleForTesting
DrillQuestion drillQuestionOf(LessonDrillQuestion q) {
  if (q.answer < 0 || q.answer >= q.options.length) {
    throw RangeError.index(q.answer, q.options);
  }
  DrillQuestion question(
    DrillPromptKind kind, {
    Map<String, Object> values = const {},
    DrillFigure? figure,
    List<String> order = const [],
    DrillSound? sound,
    List<DrillSound?>? optionSounds,
  }) => DrillQuestion(
    kind: kind,
    values: values,
    options: q.options,
    answer: q.answer,
    figure: figure,
    order: order,
    sound: sound,
    optionSounds: optionSounds,
  );
  final v = q.values;
  return switch (q.kind) {
    'open_chord_names' => question(
      DrillPromptKind.chordDiagram,
      figure: ChordShapeFigure(v[0]),
    ),
    'triad_quality_roman' => question(
      DrillPromptKind.triadRoman,
      values: {'v0': v[0], 'v1': v[1]},
    ),
    'guitar_part' => question(
      DrillPromptKind.guitarPart,
      values: {'v0': v[0]},
      figure: const GuitarPartsFigure(),
    ),
    'string_note' => question(
      DrillPromptKind.stringNote,
      values: {'v0': int.parse(v[0])},
    ),
    'ordering' => question(DrillPromptKind.careOrder, order: v),
    'chart_symbol' => question(
      DrillPromptKind.chartSign,
      figure: ChordChartFigure(v[0]),
    ),
    'open_string' => question(
      DrillPromptKind.openString,
      sound: _openString(int.parse(v[0])),
      optionSounds: [
        for (final o in q.options)
          _openString(standardTuningMidi[int.parse(o)]!),
      ],
    ),
    final other => throw ArgumentError.value(other, 'kind'),
  };
}

DrillSound _openString(int midi) => DrillSound([
  DrillNote(
    at: 0,
    midi: midi.toDouble(),
    seconds: 2,
    timbre: DrillTimbre.string,
  ),
]);
