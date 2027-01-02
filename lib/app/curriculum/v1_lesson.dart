import 'dart:typed_data';

import 'package:motion_content/motion_content.dart'
    show MotionLessonEnvelope, MusicLessonExtension;

import '../course/new_courses.dart';
import '../guitar_journey.dart' show GuitarText;

/// One v1 lesson body (contract: docs/v1-curriculum/00-ders-format-sozlesmesi.md
/// §2). Source files live in `content/v1/<course>/<id>.json`; the `gtr` and
/// `ear` folders are bundled as assets and read through [V1Lesson.decode]
/// (the Core lesson envelope), while `tool/curriculum_lint.py --check` ties
/// each file to its plan row.
///
/// Parsing is strict: unknown or missing keys throw, so a typo in one of the
/// content files fails a test instead of silently dropping copy.
final class V1Lesson {
  V1Lesson._({
    required this.id,
    required this.course,
    required this.level,
    required this.title,
    required this.goal,
    required this.explanation,
    required this.referenceAudio,
    required this.practice,
    required this.fallback,
    required this.safety,
    required this.prerequisites,
    required this.selfCheck,
    required this.commonErrors,
    required this.adaptation,
    required this.repertoire,
    required this.legacy,
    required this.minutes,
    required this.expertPending,
    required this.programme,
  });

  final String id;
  final String course;
  final int level;
  final GuitarText title;
  final GuitarText goal;
  final List<GuitarText> explanation;
  final V1ReferenceAudio referenceAudio;
  final V1Practice practice;

  /// The tempo of these lessons counts dotted quarters, the big beats of 6/8
  /// and 12/8: `♩.=50`, as their task says.
  bool get countsDottedQuarters => const {
    'gtr-s2-m06-12',
    'gtr-s3-m13-10',
    'gtr-s4-m19a-12',
    'voc-s2-m07-06',
    'voc-s3-m12-09',
    'voc-s4-m18-11',
  }.contains(id);

  /// [text] with the note this lesson's tempo counts: `♩.=50`, not `♩=50`,
  /// when it [countsDottedQuarters]. The one place for this, on every page.
  /// Only the pages ask for it: the score and the judge know the number alone.
  String tempoSign(String text) =>
      countsDottedQuarters ? text.replaceAll('♩=', '♩.=') : text;

  final V1Fallback fallback;
  final List<String> safety;

  /// Empty = default rule (contract §9); listed only for exceptions.
  final List<String> prerequisites;
  final List<GuitarText> selfCheck;
  final List<V1CommonError> commonErrors;
  final GuitarText adaptation;
  final String? repertoire;
  final String? legacy;
  final int minutes;

  /// Where the lesson stands in the practice programme (`practice.programme`):
  /// every lesson of a [ostinatoNewCourses] course has one, no other does.
  final V1Programme? programme;

  /// Pass thresholds are defaults until a music teacher signs them off.
  final bool expertPending;

  /// A test-flow clapping section as a lesson the practice screen runs:
  /// same id and texts, the section's title, an A3 checkpoint practice.
  V1Lesson forSection(V1TestSection section) {
    if (section.kind != V1SectionKind.clap) {
      throw ArgumentError('Only clap sections run in the practice loop');
    }
    return _with(
      section,
      steps: const ['A3'],
      sequence: section.sequence,
      clap: section.clap,
      // The test's own rule text covers all parts; this run is one part.
      pass: V1Pass(true, null, practice.pass.minCorrect),
    );
  }

  /// A test-flow part at the piano as a lesson of its own: [hands] and
  /// [sequence] are the section's written line or the one just made for it.
  V1Lesson forKeys(
    V1TestSection section, {
    required V1Hands hands,
    required String sequence,
  }) {
    if (section.kind != V1SectionKind.keys) {
      throw ArgumentError('Not a part at the piano');
    }
    return _with(
      section,
      steps: section.tempo == null ? const ['A6'] : const ['A6', 'A3'],
      sequence: sequence,
      hands: hands,
      // The count belongs to keys looked for one by one, without a tempo.
      pass: section.tempo == null
          ? practice.pass
          : V1Pass(practice.pass.levelDefault, practice.pass.text, null),
    );
  }

  /// A line just made for a reading lesson ([V1Practice.line]), as the lesson
  /// it belongs to.
  V1Lesson forMadeLine({required V1Hands hands, required String sequence}) {
    if (practice.line == null) throw ArgumentError('Not a reading lesson');
    return _as(
      title: title,
      V1Practice(
        measurement: practice.measurement,
        engineSteps: practice.engineSteps,
        task: practice.task,
        sequence: sequence,
        tempo: practice.tempo,
        pass: practice.pass,
        drill: null,
        hands: hands,
      ),
    );
  }

  V1Lesson _with(
    V1TestSection section, {
    required List<String> steps,
    required V1Pass pass,
    String? sequence,
    V1ClapLines? clap,
    V1Hands? hands,
  }) {
    return _as(
      title: section.title,
      V1Practice(
        measurement: const ['M!'],
        engineSteps: steps,
        task: section.title,
        sequence: sequence,
        tempo: section.tempo,
        pass: pass,
        drill: null,
        clap: clap,
        hands: hands,
        testPart: true,
      ),
    );
  }

  V1Lesson _as(V1Practice practice, {required GuitarText title}) {
    return V1Lesson._(
      id: id,
      course: course,
      level: level,
      title: title,
      goal: goal,
      explanation: explanation,
      referenceAudio: referenceAudio,
      practice: practice,
      fallback: fallback,
      safety: safety,
      prerequisites: prerequisites,
      selfCheck: selfCheck,
      commonErrors: commonErrors,
      adaptation: adaptation,
      repertoire: repertoire,
      legacy: legacy,
      minutes: minutes,
      expertPending: expertPending,
      programme: programme,
    );
  }

  static final RegExp idPattern = RegExp(
    r'^(gtr|voc|pno|ear|uke|bas|vln|flt|rhy|rth)'
    r'-s([1-4])-(?:m\d{2}[ab]?-\d{2}|test(?:-[ab])?)$',
  );
  static const Set<String> safetyCodes = {
    'Ç', 'G1', 'G2', 'G3', 'V1', 'V2', 'V3', 'V4', 'V5', 'P1', 'P2', 'E1', //
  };
  static const Set<String> _keys = {
    'id', 'title', 'goal', 'explanation', 'referenceAudio', 'practice',
    'fallback', 'safety', 'prerequisites', 'selfCheck', 'commonErrors',
    'adaptation', 'minutes', 'expertPending', //
  };
  static const Set<String> _optionalKeys = {'repertoire', 'legacy'};

  /// Decodes a flat source file through the Core lesson envelope (YENİ-24,
  /// K-75/K-78): the strict Core decoder rejects duplicate keys and oversized
  /// input (`ContentException`), then [V1Lesson.fromEnvelope] applies the v1
  /// rules.
  static V1Lesson decode(Uint8List bytes) =>
      V1Lesson.fromEnvelope(MusicLessonExtension.splitFlat(bytes));

  /// A lesson read from the Core envelope: shared pedagogy from the
  /// envelope, music fields from `extensions.music`. The envelope must carry
  /// exactly the music extension, and its course and level must match the
  /// id. Every v1 rule of [V1Lesson.fromJson] still applies.
  factory V1Lesson.fromEnvelope(MotionLessonEnvelope envelope) {
    final music = MusicLessonExtension.fromEnvelope(envelope);
    if (music == null || envelope.extensions.length != 1) {
      throw FormatException(
        '${envelope.id}: needs exactly the music extension',
      );
    }
    final lesson = V1Lesson.fromJson(<String, dynamic>{
      ...envelope.toJson()..remove('extensions'),
      ...music.toJson()
        ..remove('course')
        ..remove('level'),
    });
    if (lesson.course != music.course || lesson.level != music.level) {
      throw FormatException('${envelope.id}: course or level differs from id');
    }
    return lesson;
  }

  factory V1Lesson.fromJson(Object? json) {
    final m = _object(json, _keys, optional: _optionalKeys);
    final id = _string(m['id']);
    final match = idPattern.firstMatch(id);
    if (match == null) throw FormatException('Invalid v1 lesson id $id');
    // A new course keeps its programme place inside `practice`, which the
    // shared envelope carries as it is.
    final added = ostinatoNewCourses.containsKey(match.group(1));
    var body = m['practice'];
    V1Programme? programme;
    if (added) {
      if (body is! Map || !body.containsKey('programme')) {
        throw FormatException('$id: a lesson of this course needs a programme');
      }
      programme = V1Programme.fromJson(body['programme']);
      body = <String, dynamic>{...body.cast<String, dynamic>()}
        ..remove('programme');
    }
    // The entry stage has no level of its own: module `m00` of level 1.
    final level = int.parse(match.group(2)!);
    if (programme != null &&
        programme.stage != (id.startsWith('-s1-m00-', 3) ? 0 : level)) {
      throw FormatException('$id: programme.stage differs from the id');
    }
    final practice = V1Practice.fromJson(body);
    final fallback = V1Fallback.values.byName(_string(m['fallback']));
    if (fallback != V1Fallback.forMeasurement(practice.measurement)) {
      throw FormatException('$id: fallback does not follow measurement');
    }
    // The drafts of the new courses have shorter pages.
    final explanation = _texts(m['explanation']);
    final fewest = added ? 1 : 3;
    if (explanation.length < fewest || explanation.length > 6) {
      throw FormatException('$id: explanation needs $fewest–6 points');
    }
    final safety = _strings(m['safety']);
    if (!safety.contains('Ç') || !safetyCodes.containsAll(safety)) {
      throw FormatException('$id: safety must include Ç and known codes');
    }
    final selfCheck = _texts(m['selfCheck']);
    if (practice.measurement.contains('Ö') &&
        (selfCheck.length < 3 || selfCheck.length > 5)) {
      throw FormatException('$id: Ö lessons need a 3–5 item self-check');
    }
    final rawErrors = m['commonErrors'];
    if (rawErrors is! List) throw FormatException('$id: commonErrors list');
    final errors = rawErrors
        .map(V1CommonError.fromJson)
        .toList(growable: false);
    if (errors.isEmpty && !added || errors.length > 3) {
      throw FormatException('$id: commonErrors needs 1–3 entries');
    }
    final prerequisites = _strings(m['prerequisites']);
    if (prerequisites.any((p) => !idPattern.hasMatch(p))) {
      throw FormatException('$id: invalid prerequisite id');
    }
    final goBack = [
      ...practice.goBack,
      for (final s in practice.sections) ...s.goBack,
    ];
    if (goBack.any(
      (g) => g == id || idPattern.firstMatch(g)?.group(1) != match.group(1),
    )) {
      throw FormatException('$id: goBack needs other lessons of this course');
    }
    final hidden = practice.withoutCamera?.hide;
    if (hidden != null &&
        (!practice.measurement.contains('K') ||
            hidden.length >= explanation.length ||
            hidden.any((i) => i >= explanation.length))) {
      throw FormatException('$id: withoutCamera does not fit this lesson');
    }
    final minutes = m['minutes'];
    if (minutes is! int || minutes < 2 || minutes > 30) {
      throw FormatException('$id: minutes must be 2–30');
    }
    final expertPending = m['expertPending'];
    if (expertPending is! bool) {
      throw FormatException('$id: expertPending must be a bool');
    }
    return V1Lesson._(
      id: id,
      course: match.group(1)!,
      level: level,
      title: _text(m['title']),
      goal: _text(m['goal']),
      explanation: explanation,
      referenceAudio: V1ReferenceAudio.fromJson(m['referenceAudio']),
      practice: practice,
      fallback: fallback,
      safety: safety,
      prerequisites: prerequisites,
      selfCheck: selfCheck,
      commonErrors: errors,
      adaptation: _text(m['adaptation']),
      repertoire: m['repertoire'] == null ? null : _string(m['repertoire']),
      legacy: m['legacy'] == null ? null : _string(m['legacy']),
      minutes: minutes,
      expertPending: expertPending,
      programme: programme,
    );
  }
}

/// What happens when the engine step a lesson needs is late (contract §4.2).
enum V1Fallback {
  selfCheck,
  held,
  experimental,
  camera,
  noEngine;

  static V1Fallback forMeasurement(List<String> codes) {
    if (codes.contains('M!')) return held;
    if (codes.contains('M~')) return experimental;
    if (codes.contains('M')) return selfCheck;
    if (codes.contains('K')) return camera;
    return noEngine;
  }
}

/// Synthesized reference only (contract §7); never a recording.
final class V1ReferenceAudio {
  const V1ReferenceAudio(this.kinds, this.brief);
  final List<String> kinds;
  final GuitarText? brief;

  static const Set<String> allowed = {'S', 'SE', 'DR', 'KL'};

  factory V1ReferenceAudio.fromJson(Object? json) {
    final m = _object(json, {'kinds'}, optional: {'brief'});
    final kinds = _strings(m['kinds']);
    if (!allowed.containsAll(kinds)) {
      throw const FormatException('Unknown reference audio kind');
    }
    return V1ReferenceAudio(
      kinds,
      m['brief'] == null ? null : _text(m['brief']),
    );
  }
}

final class V1Practice {
  const V1Practice({
    required this.measurement,
    required this.engineSteps,
    required this.task,
    required this.sequence,
    required this.tempo,
    required this.pass,
    required this.drill,
    this.alternative,
    this.clap,
    this.sections = const [],
    this.goBack = const [],
    this.testPart = false,
    this.withoutCamera,
    this.hands,
    this.line,
  });

  /// What the page says where the camera part is not in the build (O2-096).
  final V1WithoutCamera? withoutCamera;

  /// One part of a test, made by [V1Lesson.forSection]; never in a file.
  final bool testPart;

  /// Dominant code first, as in the plan row (`D+M`).
  final List<String> measurement;
  final List<String> engineSteps;
  final GuitarText task;

  /// Scientific pitch, sounding pitch for guitar; degrees for voice (§6.1).
  final String? sequence;

  /// Which hand plays each key of the measured run, and for how long (piano).
  final V1Hands? hands;

  /// The lines a reading lesson gets, new at every try; no [sequence].
  final V1KeyLine? line;

  /// Null = free tempo ("serbest").
  final V1Tempo? tempo;
  final V1Pass pass;

  /// Generated on-screen questions: required for D, optional for M!.
  final V1Drill? drill;

  /// The on-screen version a singing (A5) task offers instead of singing.
  /// It is the lesson's measured path; singing stays a self-check.
  final V1Alternative? alternative;

  /// A level test or checkpoint run part by part (test flow); empty for
  /// ordinary lessons.
  final List<V1TestSection> sections;

  /// Lessons of the same course to practise first when this checkpoint or
  /// test is not passed yet (O2-096); a part of a test names its own.
  final List<String> goBack;

  /// The drill this lesson can run: its own (D, M!) or a singing
  /// alternative.
  V1Drill? get anyDrill => drill ?? alternative?.drill;

  /// Clapping lines generated per attempt (ear course, A3); no `sequence`.
  final V1ClapLines? clap;

  /// The tempo ladder of this lesson's practice: a clap block's own, else
  /// [tempo].
  V1Tempo? get practiceTempo => clap?.tempo ?? tempo;

  static const Set<String> measurementCodes = {
    'M', 'M!', 'M~', 'MIDI', 'K', 'Ö', 'D', //
  };
  static const Set<String> engineCodes = {
    'A0', 'A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A6p', 'A7', //
  };

  factory V1Practice.fromJson(Object? json) {
    final m = _object(
      json,
      {'measurement', 'engineSteps', 'task', 'pass'},
      optional: {
        'sequence',
        'tempo',
        'drill',
        'clap',
        'alternative',
        'sections',
        'goBack',
        'hands',
        'line',
        'withoutCamera',
      },
    );
    final measurement = _strings(m['measurement']);
    final steps = _strings(m['engineSteps']);
    if (measurement.isEmpty || !measurementCodes.containsAll(measurement)) {
      throw const FormatException('Unknown measurement code');
    }
    if (steps.isEmpty || !engineCodes.containsAll(steps)) {
      throw const FormatException('Unknown engine step');
    }
    final screenOnly = measurement.every((c) => c == 'D' || c == 'Ö');
    if (steps.contains('A0') != screenOnly ||
        (steps.contains('A0') && steps.length > 1)) {
      throw const FormatException('A0 iff measurement is D/Ö only');
    }
    final drill = m['drill'] == null ? null : V1Drill.fromJson(m['drill']);
    // D lessons need a drill; checkpoints (M!) may carry one for their
    // on-screen part; nothing else may.
    if (measurement.contains('D') && drill == null ||
        drill != null &&
            !measurement.contains('D') &&
            !measurement.contains('M!')) {
      throw const FormatException('Drill only on D lessons and checkpoints');
    }
    final alternative = m['alternative'] == null
        ? null
        : V1Alternative.fromJson(m['alternative']);
    if (alternative != null && !steps.contains('A5')) {
      throw const FormatException('An alternative replaces singing (A5)');
    }
    final clap = m['clap'] == null ? null : V1ClapLines.fromJson(m['clap']);
    if (clap != null &&
        (m['sequence'] != null ||
            !steps.every((s) => s == 'A3') ||
            !(measurement.contains('M') || measurement.contains('M!')))) {
      throw const FormatException(
        'A clap block is for A3 microphone lessons without a sequence',
      );
    }
    final sections = m['sections'] == null
        ? const <V1TestSection>[]
        : [
            for (final x in m['sections'] as List<dynamic>)
              V1TestSection.fromJson(x),
          ];
    if (sections.isNotEmpty) {
      if (!measurement.contains('M!')) {
        throw const FormatException('Sections belong to checkpoints (M!)');
      }
      // Parts that are all the learner's own check decide nothing (O2-116 P3).
      if (!sections.any((x) => x.required) &&
          sections.any((x) => x.kind != V1SectionKind.selfCheck)) {
        throw const FormatException('A test needs a required section');
      }
    }
    final hands = m['hands'] == null ? null : V1Hands.fromJson(m['hands']);
    if (hands != null && m['sequence'] == null) {
      throw const FormatException('Hands belong to a written sequence');
    }
    final line = m['line'] == null ? null : V1KeyLine.fromJson(m['line']);
    if (line != null &&
        (!measurement.contains('M') ||
            m['sequence'] != null ||
            m['tempo'] == null ||
            clap != null ||
            line.form == V1KeyForm.namedKeys)) {
      throw const FormatException(
        'A made line is for M lessons with a tempo and no written line',
      );
    }
    return V1Practice(
      hands: hands,
      line: line,
      withoutCamera: m['withoutCamera'] == null
          ? null
          : V1WithoutCamera.fromJson(m['withoutCamera']),
      sections: sections,
      goBack: _goBack(m['goBack']),
      alternative: alternative,
      clap: clap,
      measurement: measurement,
      engineSteps: steps,
      task: _text(m['task']),
      sequence: m['sequence'] == null ? null : _string(m['sequence']),
      tempo: m['tempo'] == null ? null : V1Tempo.fromJson(m['tempo']),
      pass: V1Pass.fromJson(m['pass']),
      drill: drill,
    );
  }
}

/// A lesson's place in the weekly practice programme; its length is
/// [V1Lesson.minutes].
final class V1Programme {
  const V1Programme({
    required this.stage,
    required this.week,
    required this.session,
    required this.sessionsPerWeek,
    this.sessionMinutes,
    this.block,
  });

  /// 0 to 4. Stage 0 is written as module `m00` of level 1, the others as
  /// their level.
  final int stage;

  /// Week of the stage, and session of the week, both from 1.
  final int week, session;
  final int sessionsPerWeek;

  /// Shortest and longest length of one session, when the course says it.
  final (int, int)? sessionMinutes;

  /// The part of the session (warm-up, technique, piece…), when named.
  final String? block;

  factory V1Programme.fromJson(Object? json) {
    final m = _object(
      json,
      {'stage', 'week', 'session', 'sessionsPerWeek'},
      optional: {'sessionMinutes', 'block'},
    );
    final stage = m['stage'];
    if (stage is! int || stage < 0 || stage > 4) {
      throw const FormatException('programme.stage must be 0–4');
    }
    final week = m['week'], session = m['session'], per = m['sessionsPerWeek'];
    if (week is! int || week < 1 || week > 52) {
      throw const FormatException('programme.week must be 1–52');
    }
    if (per is! int || per < 1 || per > 7) {
      throw const FormatException('programme.sessionsPerWeek must be 1–7');
    }
    if (session is! int || session < 1 || session > per) {
      throw const FormatException('programme.session must fit the week');
    }
    (int, int)? minutes;
    if (m['sessionMinutes'] case final span?) {
      if (span case [
        final int low,
        final int high,
      ] when low >= 1 && high >= low && high <= 90) {
        minutes = (low, high);
      } else {
        throw const FormatException('programme.sessionMinutes: two numbers');
      }
    }
    return V1Programme(
      stage: stage,
      week: week,
      session: session,
      sessionsPerWeek: per,
      sessionMinutes: minutes,
      block: m['block'] == null ? null : _string(m['block']),
    );
  }
}

/// The keys of the measured run, one line per hand (lesson guide §3.4). At
/// least one hand plays. The lines are read by `KeySchedule` in
/// `rust/src/practice/keys.rs`; `rust/parity/tests/practice_keys.rs` checks
/// every lesson file against its [V1Practice.sequence].
final class V1Hands {
  const V1Hands({this.right, this.left});
  final String? right, left;

  factory V1Hands.fromJson(Object? json) {
    final m = _object(json, const {}, optional: {'right', 'left'});
    if (m.isEmpty) throw const FormatException('A hand must play');
    return V1Hands(
      right: m.containsKey('right') ? _string(m['right']) : null,
      left: m.containsKey('left') ? _string(m['left']) : null,
    );
  }
}

/// The on-screen version a singing task names ("If you'd rather not sing,
/// …"). [source] quotes where it comes from.
final class V1Alternative {
  const V1Alternative(this.drill, this.source);
  final V1Drill drill;
  final String source;

  factory V1Alternative.fromJson(Object? json) {
    final m = _object(json, {'drill', 'source'});
    return V1Alternative(V1Drill.fromJson(m['drill']), _string(m['source']));
  }
}

/// Clapping lines made at run time (lesson guide §3.1: generated lines carry
/// no `sequence`). [derivedFrom] records where the values came from.
final class V1ClapLines {
  const V1ClapLines({
    required this.values,
    required this.bars,
    required this.lines,
    required this.tempo,
    required this.ties,
    required this.derivedFrom,
  });

  /// Rhythm value names of the dictation drills (`quarter`, `eighthPair`…).
  final List<String> values;
  final int bars, lines;
  final V1Tempo tempo;
  final bool ties;
  final String derivedFrom;

  static const Set<String> valueNames = {
    'whole', 'half', 'dottedQuarter', 'quarter', 'eighthPair', 'eighth', //
    'quarterRest', 'halfRest',
  };

  factory V1ClapLines.fromJson(Object? json) {
    final m = _object(
      json,
      {'values', 'bars', 'lines', 'tempo', 'derivedFrom'},
      optional: {'ties'},
    );
    final values = _strings(m['values']);
    final bars = m['bars'], lines = m['lines'], ties = m['ties'] ?? false;
    if (values.isEmpty || !valueNames.containsAll(values)) {
      throw const FormatException('Unknown clap value');
    }
    if (bars is! int || bars < 1 || bars > 4) {
      throw const FormatException('Clap bars must be 1–4');
    }
    if (lines is! int || lines < 1 || lines > 8) {
      throw const FormatException('Clap lines must be 1–8');
    }
    if (ties is! bool) throw const FormatException('ties must be a boolean');
    return V1ClapLines(
      values: values,
      bars: bars,
      lines: lines,
      tempo: V1Tempo.fromJson(m['tempo']),
      ties: ties,
      derivedFrom: _string(m['derivedFrom']),
    );
  }
}

/// The forms of a made piano line (`lib/app/piano/piano_line_maker.dart`).
enum V1KeyForm {
  /// Eight keys by name, one after another; no tempo.
  namedKeys,
  rightHand,
  handsInTurn,
  bassAndMelody,
  reading,
  accompaniment,
  leadSheet,

  // Lines of the reading lessons and of two checkpoints. What each of them
  // holds is written in its lesson; `_Maker.keepsPromise` makes sure of it.
  firstReading,
  readingC,
  readingG,
  readingF,
  readingInThree,
  readingAcrossHands,
  readingCheckpoint,
  newLeadSheet,
  leadSheetCheckpoint,
}

/// A piano line that is written anew at every attempt (O2-166), like
/// [V1ClapLines] for clapping. [derivedFrom] records where the form came from.
final class V1KeyLine {
  const V1KeyLine({
    required this.form,
    required this.bars,
    required this.derivedFrom,
    this.lines = 1,
  });

  final V1KeyForm form;
  final int bars;

  /// How many new lines a lesson asks for, one after another; a part of a test
  /// has one.
  final int lines;
  final String derivedFrom;

  factory V1KeyLine.fromJson(Object? json) {
    final m = _object(
      json,
      {'form', 'bars', 'derivedFrom'},
      optional: {'lines'},
    );
    final form = _string(m['form']);
    final known = V1KeyForm.values.asNameMap()[form];
    if (known == null) throw const FormatException('Unknown key line form');
    final bars = m['bars'];
    if (bars is! int || bars < 4 || bars > 16 || bars % 4 != 0) {
      throw const FormatException('Key line bars must be 4, 8, 12 or 16');
    }
    final lines = m.containsKey('lines') ? m['lines'] : 1;
    if (lines is! int || lines < 1 || lines > 8) {
      throw const FormatException('Key lines must be 1–8');
    }
    return V1KeyLine(
      form: known,
      bars: bars,
      lines: lines,
      derivedFrom: _string(m['derivedFrom']),
    );
  }
}

enum V1SectionKind { drill, clap, keys, selfCheck }

/// One part of a test run by the test flow: an on-screen drill, a clapping
/// line (fixed `sequence` or a generated `clap` block), a line at the piano
/// (written `hands` or a made [line]) or an unmeasured self-check (singing). Only `required` sections decide the test.
final class V1TestSection {
  const V1TestSection({
    required this.title,
    required this.kind,
    required this.required,
    required this.source,
    this.drill,
    this.clap,
    this.sequence,
    this.hands,
    this.line,
    this.tempo,
    this.items = const [],
    this.goBack = const [],
  });

  final GuitarText title;
  final V1SectionKind kind;
  final bool required;

  /// Where the part comes from (the task sentence it implements).
  final String source;
  final V1Drill? drill;
  final V1ClapLines? clap;
  final String? sequence;
  final V1Hands? hands;
  final V1KeyLine? line;
  final V1Tempo? tempo;

  /// Self-check items (singing), ticked by the learner.
  final List<GuitarText> items;

  /// Lessons to practise first when this part is not passed yet.
  final List<String> goBack;

  factory V1TestSection.fromJson(Object? json) {
    final m = _object(
      json,
      {'title', 'kind', 'source'},
      optional: {
        'drill',
        'clap',
        'sequence',
        'hands',
        'line',
        'tempo',
        'items',
        'required',
        'goBack',
      },
    );
    final kind = switch (m['kind']) {
      'drill' => V1SectionKind.drill,
      'clap' => V1SectionKind.clap,
      'keys' => V1SectionKind.keys,
      'selfCheck' => V1SectionKind.selfCheck,
      _ => throw const FormatException('Unknown section kind'),
    };
    final drill = m['drill'] == null ? null : V1Drill.fromJson(m['drill']);
    final clap = m['clap'] == null ? null : V1ClapLines.fromJson(m['clap']);
    final sequence = m['sequence'] == null ? null : _string(m['sequence']);
    final hands = m['hands'] == null ? null : V1Hands.fromJson(m['hands']);
    final line = m['line'] == null ? null : V1KeyLine.fromJson(m['line']);
    final tempo = m['tempo'] == null ? null : V1Tempo.fromJson(m['tempo']);
    final items = m['items'] == null
        ? const <GuitarText>[]
        : [for (final x in m['items'] as List<dynamic>) _text(x)];
    final ok = switch (kind) {
      V1SectionKind.drill => drill != null && clap == null && sequence == null,
      V1SectionKind.clap =>
        drill == null && (clap != null) != (sequence != null),
      V1SectionKind.keys => drill == null && clap == null && items.isEmpty,
      // Its questions, if any, can be answered instead of ticking (O2-116 P3).
      V1SectionKind.selfCheck => clap == null && items.isNotEmpty,
    };
    final keys = kind != V1SectionKind.keys
        ? hands == null && line == null
        : line != null && line.lines != 1
        ? false
        : line == null
        ? hands != null && sequence != null
        // A made line runs with a click; keys looked for one by one do not.
        : hands == null &&
              sequence == null &&
              (tempo != null) == (line.form != V1KeyForm.namedKeys);
    if (!ok || !keys) {
      throw const FormatException('Section fields do not fit its kind');
    }
    final required = m['required'] ?? kind != V1SectionKind.selfCheck;
    if (required is! bool) throw const FormatException('required: boolean');
    if (kind == V1SectionKind.selfCheck && required) {
      throw const FormatException('A self-check cannot decide a test');
    }
    return V1TestSection(
      title: _text(m['title']),
      kind: kind,
      required: required,
      source: _string(m['source']),
      drill: drill,
      clap: clap,
      sequence: sequence,
      hands: hands,
      line: line,
      tempo: tempo,
      items: items,
      goBack: _goBack(m['goBack']),
    );
  }
}

/// A camera lesson's page while the camera part is closed: the explanation
/// points about the camera are left out ([hide], by place in the list), and
/// [task] (and [goal], where it names the camera) say what to do without it.
final class V1WithoutCamera {
  const V1WithoutCamera(this.hide, this.task, this.goal);
  final List<int> hide;
  final GuitarText task;
  final GuitarText? goal;

  factory V1WithoutCamera.fromJson(Object? json) {
    final m = _object(json, {'hide', 'task'}, optional: {'goal'});
    final hide = m['hide'];
    if (hide is! List ||
        hide.isEmpty ||
        hide.toSet().length != hide.length ||
        hide.any((i) => i is! int || i < 0)) {
      throw const FormatException('withoutCamera.hide needs different places');
    }
    return V1WithoutCamera(
      List<int>.unmodifiable(hide),
      _text(m['task']),
      m['goal'] == null ? null : _text(m['goal']),
    );
  }
}

/// The ids of a `goBack` list; absent means none.
List<String> _goBack(Object? json) {
  if (json == null) return const <String>[];
  final ids = _strings(json);
  if (ids.isEmpty || ids.toSet().length != ids.length) {
    throw const FormatException('goBack needs one or more different lessons');
  }
  return ids;
}

final class V1Tempo {
  const V1Tempo(this.open, this.target);
  final int open;
  final int target;

  factory V1Tempo.fromJson(Object? json) {
    final m = _object(json, {'open', 'target'});
    final open = m['open'], target = m['target'];
    if (open is! int ||
        target is! int ||
        open < 30 ||
        target < open ||
        target > 240) {
      throw const FormatException('Invalid tempo ladder');
    }
    return V1Tempo(open, target);
  }
}

/// `levelDefault` = contract §6.2 for the lesson's level; otherwise a custom
/// rule stated in copy (and, for D drills, a minimum correct count).
final class V1Pass {
  const V1Pass(this.levelDefault, this.text, this.minCorrect);
  final bool levelDefault;
  final GuitarText? text;
  final int? minCorrect;

  factory V1Pass.fromJson(Object? json) {
    final m = _object(json, {'levelDefault'}, optional: {'text', 'minCorrect'});
    final levelDefault = m['levelDefault'];
    if (levelDefault is! bool) {
      throw const FormatException('pass.levelDefault must be a bool');
    }
    if (!levelDefault && m['text'] == null) {
      throw const FormatException('Custom pass rule needs text');
    }
    final minCorrect = m['minCorrect'];
    if (minCorrect != null && (minCorrect is! int || minCorrect < 1)) {
      throw const FormatException('Invalid pass.minCorrect');
    }
    return V1Pass(
      levelDefault,
      m['text'] == null ? null : _text(m['text']),
      minCorrect as int?,
    );
  }
}

/// A generated on-screen exercise. Questions are produced from `params` at
/// run time, so a lesson file never carries an answer key that can drift.
final class V1Drill {
  const V1Drill(this.type, this.count, this.params);
  final String type;
  final int count;
  final Map<String, Object?> params;

  static const Set<String> types = {
    'tempo_compare', 'pitch_direction', 'same_different', 'interval_name',
    'triad_quality', 'scale_degree', 'key_signature', 'note_name',
    'rhythm_dictation', 'melodic_dictation', 'symbol_match', 'diagram_match',
    'ordering', 'half_step_place', 'degree_over_drone', 'staff_match', //
  };

  factory V1Drill.fromJson(Object? json) {
    final m = _object(json, {'type', 'count', 'params'});
    final type = _string(m['type']);
    final count = m['count'];
    final params = m['params'];
    if (!types.contains(type)) {
      throw FormatException('Unknown drill type $type');
    }
    if (count is! int || count < 1 || count > 40) {
      throw const FormatException('Drill count must be 1–40');
    }
    if (params is! Map<String, dynamic>) {
      throw const FormatException('Drill params must be an object');
    }
    return V1Drill(type, count, Map.unmodifiable(params));
  }
}

/// Tied to a measured outcome ("different note, a semitone high → …").
final class V1CommonError {
  const V1CommonError(this.error, this.fix);
  final GuitarText error;
  final GuitarText fix;

  factory V1CommonError.fromJson(Object? json) {
    final m = _object(json, {'error', 'fix'});
    return V1CommonError(_text(m['error']), _text(m['fix']));
  }
}

Map<String, dynamic> _object(
  Object? value,
  Set<String> required, {
  Set<String> optional = const {},
}) {
  if (value is! Map<String, dynamic> ||
      !value.keys.toSet().containsAll(required) ||
      !required.union(optional).containsAll(value.keys)) {
    throw FormatException(
      'Invalid v1 lesson fields: expected $required (+$optional)',
    );
  }
  return value;
}

String _string(Object? value) {
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('Expected a non-empty string');
  }
  return value;
}

List<String> _strings(Object? value) {
  if (value is! List) throw const FormatException('Expected a list');
  return List.unmodifiable(value.map(_string));
}

GuitarText _text(Object? value) {
  final m = _object(value, {'en', 'tr'});
  return GuitarText(_string(m['en']), _string(m['tr']));
}

List<GuitarText> _texts(Object? value) {
  if (value is! List) throw const FormatException('Expected a list');
  return List.unmodifiable(value.map(_text));
}
