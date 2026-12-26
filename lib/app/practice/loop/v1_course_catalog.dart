import 'package:flutter/services.dart';

import '../../curriculum/v1_lesson.dart';
import '../../drill/rust_drills.dart';
import 'practice_progress_store.dart';
import 'v1_practice_catalog.dart';

/// How a v1 lesson runs in this build (contract
/// docs/v1-curriculum/00-ders-format-sozlesmesi.md §3, §4.2).
enum V1LessonAvailability {
  /// The measured practice loop runs it (A2 single notes + A3 timing, or an
  /// A3 rhythm-only line judged on onset timing).
  measured,

  /// A1 tuning lesson: the precise tuner (±5 c) is the practice.
  tuner,

  /// `M` / `M~` lesson whose engine step is not in this build: shipped as Ö
  /// (§4.2) — checklist, completion recorded as self-reported.
  selfCheck,

  /// A self-check lesson by design (`Ö` only).
  selfCheckLesson,

  /// `K` camera lesson: the checklist decides; the camera's hint or mirror
  /// (`v1CameraLessons`) is optional.
  camera,

  /// `D` on-screen drill: the drill generator is not built yet; the lesson
  /// text and a self-check.
  drillSoon,

  /// `M!` checkpoint or level test the practice loop cannot measure. When
  /// this build cannot check it at all, a self-check opens the next unit
  /// labelled "not measured" (§4.2's level-test rule, applied to module
  /// gates), also when the learner checks it part by part
  /// ([V1CourseLesson.isOwnCheckTest]). When it has another test flow
  /// ([V1CourseLesson.hasTestFlow]) or an on-screen drill
  /// ([V1CourseLesson.drillReady]), only passing that does.
  held,
}

/// Why a lesson is not measured in this build (shown on the reader).
enum V1PendingReason {
  none,

  /// A4 chord engine.
  chords,

  /// A5 pitch track (bends, vibrato).
  pitchTrack,

  /// A6/A6p piano engine.
  piano,

  /// A7 camera check.
  camera,

  /// Technique notation (double stops, hammer-on/pull-off, slides, bends,
  /// vibrato; 90-ders-yazim-kilavuzu §3.3) the single-note judge cannot read.
  technique,

  /// No written single-note line the practice screen can follow (no
  /// sequence, a rhythm-only line, or a chart).
  notation,

  /// D drill generator (F2.6).
  drill,
}

final class V1CourseLesson {
  const V1CourseLesson({
    required this.lesson,
    required this.availability,
    required this.reason,
    required this.unitId,
  });

  final V1Lesson lesson;
  final V1LessonAvailability availability;
  final V1PendingReason reason;
  final String unitId;

  String get id => lesson.id;

  /// Self-reported completion is offered (never on measured/tuner lessons).
  bool get selfReportable =>
      availability != V1LessonAvailability.measured &&
      availability != V1LessonAvailability.tuner;

  /// A checkpoint this build runs part by part.
  bool get hasTestFlow => lesson.practice.sections.isNotEmpty;

  /// O2-116 P3: a test in parts that no part can pass, because the learner
  /// checks every one of them. Done, it is a self-report like any other on a
  /// checkpoint this build cannot check (O2-092-R1).
  bool get isOwnCheckTest => ownCheckTest(lesson.practice.sections);

  static bool ownCheckTest(List<V1TestSection> sections) =>
      sections.isNotEmpty && !sections.any((s) => s.required);

  /// The parts a test is made of: the ones that decide it, or all of them when
  /// the learner checks every one ([own]). The test screen and the account
  /// sync go by the same list.
  static ({List<int> parts, bool own}) neededPartsOf(
    List<V1TestSection> sections,
  ) {
    final own = ownCheckTest(sections);
    return (
      parts: [
        for (final (i, s) in sections.indexed)
          if (own || s.required) i,
      ],
      own: own,
    );
  }

  /// F2.6: a lesson whose on-screen drill this build can generate. The drill
  /// of a level test is only one of its parts (O2-146): on its own it would
  /// pass the test and open the next level, so it runs as a part or not at all.
  bool get drillReady => switch (lesson.practice.anyDrill) {
    final drill? =>
      unitId != id &&
          const {
            V1LessonAvailability.drillSoon,
            V1LessonAvailability.selfCheck,
            V1LessonAvailability.held,
          }.contains(availability) &&
          // O2-158: every round of the voice course is made in Rust.
          (lesson.course == 'voc' || canRunDrill(drill)),
    null => false,
  };

  /// A held checkpoint the learner can pass in this build, by its test in
  /// parts or its on-screen drill (O2-096).
  bool get passable =>
      availability == V1LessonAvailability.held &&
      (hasTestFlow && !isOwnCheckTest || drillReady);

  /// The required parts of a test in parts, by how each one is judged:
  /// clapping is measured by the microphone, a drill is answered on screen.
  ({int measured, int answered}) get requiredParts =>
      requiredPartsOf(lesson.practice.sections);

  static ({int measured, int answered}) requiredPartsOf(
    List<V1TestSection> sections,
  ) {
    int count(V1SectionKind kind) =>
        sections.where((s) => s.required && s.kind == kind).length;
    return (
      measured: count(V1SectionKind.clap) + count(V1SectionKind.keys),
      answered: count(V1SectionKind.drill),
    );
  }
}

/// A module (`gtr-s1-m02`), a track module (`gtr-s4-m19a`) or a level test
/// (`gtr-s1-test`, `gtr-s4-test-a`). Its gate (§6.4) is its last lesson that is
/// not a drill-only lesson ([V1LessonAvailability.drillSoon]): such a lesson
/// has no measurement, so as a gate its own self-report would open the next
/// unit (YENİ-14: pilot lessons were appended after the old gates). A unit
/// made only of drill-only lessons keeps its last lesson.
final class V1CourseUnit {
  const V1CourseUnit({
    required this.id,
    required this.level,
    required this.module,
    required this.track,
    required this.lessons,
    required this.requiredGateIds,
  });

  final String id;
  final int level;

  /// Null for a level test.
  final int? module;

  /// `a` / `b` for the S4 tracks and their tests, else null.
  final String? track;
  final List<V1CourseLesson> lessons;

  /// Lesson ids whose clearance opens this unit; empty = open from the start.
  final List<String> requiredGateIds;

  bool get isTest => module == null;
  V1CourseLesson get gate => lessons.lastWhere(
    (l) => l.availability != V1LessonAvailability.drillSoon,
    orElse: () => lessons.last,
  );
}

final class V1CourseLevel {
  const V1CourseLevel(this.level, this.units);
  final int level;
  final List<V1CourseUnit> units;
}

/// One full v1 course (`gtr` guitar, `ear` ear training): every lesson of
/// [course], grouped into levels and units, in id order, each with its
/// [V1LessonAvailability] in this build.
final class V1CourseCatalog {
  V1CourseCatalog(Iterable<V1Lesson> lessons, {this.course = 'gtr'}) {
    final sorted = lessons.where((l) => l.course == course).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    final byUnit = <String, List<V1Lesson>>{};
    for (final l in sorted) {
      byUnit.putIfAbsent(unitIdOf(l.id), () => []).add(l);
    }
    final units = <V1CourseUnit>[];
    final ids = byUnit.keys.toList();
    for (var i = 0; i < ids.length; i++) {
      final id = ids[i];
      final m = _unitPattern.firstMatch(id)!;
      final level = int.parse(m.group(1)!);
      final mod = m.group(2) == null ? null : int.parse(m.group(2)!);
      final track = m.group(3) ?? m.group(4);
      final members = byUnit[id]!;
      units.add(
        V1CourseUnit(
          id: id,
          level: level,
          module: mod,
          track: track,
          lessons: List.unmodifiable([
            for (final l in members)
              () {
                final (a, r) = classify(l);
                return V1CourseLesson(
                  lesson: l,
                  availability: a,
                  reason: r,
                  unitId: id,
                );
              }(),
          ]),
          requiredGateIds: List.unmodifiable(
            _requiredGates(
              id,
              level,
              mod,
              track,
              members.first,
              byUnit,
              i == 0 ? null : ids[i - 1],
              course,
            ),
          ),
        ),
      );
    }
    this.units = List.unmodifiable(units);
    this.lessons = List.unmodifiable([for (final u in units) ...u.lessons]);
    _byId = {for (final l in this.lessons) l.id: l};
    _unitById = {for (final u in units) u.id: u};
  }

  static const String assetPrefix = V1PracticeCatalog.assetPrefix;

  /// Bundled lesson folder of a course (`content/v1/ear/`).
  static String assetPrefixOf(String course) => 'content/v1/$course/';

  /// The course id every lesson here belongs to.
  final String course;

  late final List<V1CourseUnit> units;

  /// Course order (= id order).
  late final List<V1CourseLesson> lessons;
  late final Map<String, V1CourseLesson> _byId;
  late final Map<String, V1CourseUnit> _unitById;

  List<String> get orderedIds => [for (final l in lessons) l.id];

  List<V1CourseLevel> get levels {
    final out = <int, List<V1CourseUnit>>{};
    for (final u in units) {
      out.putIfAbsent(u.level, () => []).add(u);
    }
    return [for (final e in out.entries) V1CourseLevel(e.key, e.value)];
  }

  V1CourseLesson? lesson(String id) => _byId[id];
  V1CourseUnit? unit(String id) => _unitById[id];
  V1CourseUnit unitOf(String lessonId) => _unitById[unitIdOf(lessonId)]!;

  V1CourseLesson? nextAfter(String id) {
    final i = lessons.indexWhere((l) => l.id == id);
    return i < 0 || i + 1 >= lessons.length ? null : lessons[i + 1];
  }

  static final RegExp _unitPattern = RegExp(
    r'^[a-z]+-s(\d)-(?:m(\d{2})([ab])?|test(?:-([ab]))?)$',
  );

  /// `gtr-s1-m02-03` → `gtr-s1-m02`; `gtr-s1-test` → itself.
  static String unitIdOf(String lessonId) {
    final m = RegExp(r'^(.*-m\d{2}[ab]?)-\d{2}$').firstMatch(lessonId);
    return m == null ? lessonId : m.group(1)!;
  }

  /// Contract §9: a unit opens when the previous unit's gate clears; the S4
  /// tracks need M15 + M17 (§9.4, or the first lesson's listed
  /// prerequisites); a track test follows its own track.
  static List<String> _requiredGates(
    String id,
    int level,
    int? module,
    String? track,
    V1Lesson first,
    Map<String, List<V1Lesson>> byUnit,
    String? previousUnit,
    String course,
  ) {
    // Same rule as [V1CourseUnit.gate].
    String? gateOf(String unitId) {
      final ls = byUnit[unitId];
      if (ls == null) return null;
      return ls
          .lastWhere(
            (l) => classify(l).$1 != V1LessonAvailability.drillSoon,
            orElse: () => ls.last,
          )
          .id;
    }

    if (module != null && track != null) {
      if (first.prerequisites.isNotEmpty) return first.prerequisites;
      return [
        for (final m in const [15, 17])
          ?gateOf('$course-s$level-m${m.toString().padLeft(2, '0')}'),
      ];
    }
    if (module == null && track != null) {
      final g = byUnit.keys
          .where((k) => RegExp('^$course-s$level-m\\d{2}$track\$').hasMatch(k))
          .map(gateOf)
          .nonNulls
          .toList();
      return g;
    }
    if (first.prerequisites.isNotEmpty) return first.prerequisites;
    final prev = previousUnit == null ? null : gateOf(previousUnit);
    return prev == null ? const [] : [prev];
  }

  /// Units whose gate is another lesson than in a published app, with that
  /// lesson: 1.0.2 opened `ear-s1-test` with `ear-s1-m04-05`; `ear-s1-m04-08`
  /// did not exist yet. A gate that changes after a release gets a line here
  /// (`test/o2_142_catalogue_move_test.dart` asks for it).
  static const Map<String, String> formerGates = {
    'ear-s1-test': 'ear-s1-m04-05',
  };

  /// Whether a lesson here is passed part by part.
  late final bool hasTestFlows = lessons.any((l) => l.hasTestFlow);

  static RegExp get technique => V1PracticeCatalog.technique;

  static (V1LessonAvailability, V1PendingReason) classify(V1Lesson l) {
    final m = l.practice.measurement;
    final steps = l.practice.engineSteps;
    final mic = m.contains('M') || m.contains('M!');
    if (mic && steps.every((s) => s == 'A1')) {
      return (V1LessonAvailability.tuner, V1PendingReason.none);
    }
    if (V1PracticeCatalog.isPracticable(l)) {
      return (V1LessonAvailability.measured, V1PendingReason.none);
    }
    final seq = l.practice.sequence;
    final dominant = m.first;
    final reason = steps.contains('A7')
        ? V1PendingReason.camera
        : dominant == 'D'
        ? V1PendingReason.drill
        : steps.contains('A5')
        ? V1PendingReason.pitchTrack
        : steps.contains('A4')
        ? V1PendingReason.chords
        : steps.contains('A6') || steps.contains('A6p')
        ? V1PendingReason.piano
        : seq != null && technique.hasMatch(seq)
        ? V1PendingReason.technique
        : V1PendingReason.notation;
    if (dominant == 'D') return (V1LessonAvailability.drillSoon, reason);
    if (m.contains('M!')) return (V1LessonAvailability.held, reason);
    if (dominant == 'K') return (V1LessonAvailability.camera, reason);
    if (m.contains('M') || m.contains('M~')) {
      return (V1LessonAvailability.selfCheck, reason);
    }
    if (m.every((c) => c == 'Ö')) {
      return (V1LessonAvailability.selfCheckLesson, V1PendingReason.none);
    }
    return (V1LessonAvailability.drillSoon, reason);
  }

  /// The finished catalogs of each bundle, by course. A bundle never changes
  /// while the app runs, and a catalog is read only.
  static final _finished = Expando<Map<String, V1CourseCatalog>>();

  /// Reads and strictly decodes every lesson file of [course] once per bundle;
  /// later calls get the same catalog. Only a finished catalog is kept: after
  /// a failed read the next call ("Retry") reads the files again.
  static Future<V1CourseCatalog> load({
    AssetBundle? bundle,
    String course = 'gtr',
  }) async {
    final b = bundle ?? rootBundle;
    final finished = _finished[b] ??= {};
    if (finished[course] case final known?) return known;
    final manifest = await AssetManifest.loadFromAssetBundle(b);
    final prefix = assetPrefixOf(course);
    final paths =
        manifest
            .listAssets()
            .where((p) => p.startsWith(prefix) && p.endsWith('.json'))
            .toList()
          ..sort();
    final lessons = <V1Lesson>[];
    for (final path in paths) {
      // YENİ-24: through the Core envelope (strict decoder + v1 rules).
      lessons.add(V1Lesson.decode(Uint8List.sublistView(await b.load(path))));
    }
    // Two first calls may read side by side: both get the first finished one.
    return finished[course] ??= V1CourseCatalog(lessons, course: course);
  }
}

/// How a gate (a unit's last lesson) is cleared.
enum V1GateClear {
  none,

  /// Measured pass (practice loop or tuner).
  measured,

  /// Self-check on a lesson this build cannot measure.
  selfReported,
}

/// Whether a unit is open, and on what evidence.
enum V1UnitOpen {
  locked,

  /// First unit, or every required gate passed by measurement.
  open,

  /// At least one required gate cleared only by self-check: open, labelled
  /// "not measured".
  openNotMeasured,

  /// Required gates not cleared, but the learner already has progress in the
  /// unit (earlier builds unlocked lessons one by one) or opened it in an
  /// earlier app by its former gate: kept open.
  openEarlierProgress,
}

/// O2-092-T3: what finishing a lesson did to the units that need it as a gate,
/// read from the real unlock state (what the lesson reader says).
enum V1ReaderUnlock {
  /// A unit that needs this gate is open because of a measured clearance.
  openedMeasured,

  /// A unit that needs this gate is open, labelled "not measured".
  openedNotMeasured,

  /// The lesson is a gate, nothing opened: its test or drill is still needed.
  needsPass,

  /// No unit needs this lesson, or its units stay closed for another gate.
  opensNothing,
}

/// Per-lesson state for the course screen.
enum V1LessonStatus {
  locked,
  open,

  /// Measured lesson: played at least once, not passed.
  played,

  /// Measured pass at the opening tempo (opens nothing on its own unless it
  /// is the gate; contract §6.3).
  passed,

  /// Measured pass at the target tempo.
  completed,

  /// Tuner lesson: every string in tune, measured by the tuner.
  tuned,

  /// Self-check done (self-reported, not measured).
  selfReported,

  /// F2.6: the on-screen drill passed (theory part checked; a playing part
  /// is not measured).
  drillPassed,

  /// A test-flow checkpoint: every required part passed.
  testPassed,

  /// Measured lesson that only has a self-report from a build that could not
  /// measure it: "repeat with measurement".
  repeatWithMeasurement,

  /// Held checkpoint, not practised yet.
  held,

  /// Held checkpoint practised as a self-check (not passed).
  heldSelfReported,
}

/// Unlock state over the full course (contract §6.4, §9). Inside an open
/// unit every lesson is open (suggested order, no lock).
final class V1CourseState {
  V1CourseState(
    this.catalog,
    this.records,
    this.checks, {
    this.startedTests = const {},
  }) {
    for (final u in catalog.units) {
      units[u.id] = _open(u);
    }
  }

  final V1CourseCatalog catalog;
  final Map<String, V1PracticeRecord> records;
  final Map<String, V1LessonCheck> checks;

  /// Lessons whose test has a stored part (`TestFlowStore.startedTests`).
  final Set<String> startedTests;
  final Map<String, V1UnitOpen> units = {};

  V1GateClear gateClear(V1CourseLesson l) {
    if (records[l.id]?.passed ?? false) return V1GateClear.measured;
    final check = checks[l.id];
    if (check == null) return V1GateClear.none;
    if (check.evidence == V1CheckEvidence.tunerCheck ||
        (check.evidence == V1CheckEvidence.testPass &&
            l.requiredParts.measured > 0)) {
      return V1GateClear.measured;
    }
    // A held checkpoint this build can check, by a test flow or an on-screen
    // drill, needs that pass; ticking its checklist opens nothing.
    if (l.passable && check.evidence == V1CheckEvidence.selfReport) {
      return V1GateClear.none;
    }
    // O2-092-R1 (founder, 2026-12-22): a self-report on a held checkpoint this
    // build cannot check opens the next unit, as "not measured" (contract
    // §4.2). It is never a pass. A passed drill, or a test whose required
    // parts were all answered on screen, opens it the same way.
    return l.selfReportable ? V1GateClear.selfReported : V1GateClear.none;
  }

  /// What the learner's record of [l] opened (reads, never changes, a gate).
  V1ReaderUnlock readerUnlock(V1CourseLesson l) {
    final dependents = [
      for (final u in catalog.units)
        if (u.requiredGateIds.contains(l.id)) units[u.id],
    ];
    if (dependents.isEmpty) return V1ReaderUnlock.opensNothing;
    final clear = gateClear(l);
    if (clear == V1GateClear.none) return V1ReaderUnlock.needsPass;
    if (clear == V1GateClear.measured && dependents.contains(V1UnitOpen.open)) {
      return V1ReaderUnlock.openedMeasured;
    }
    if (clear == V1GateClear.selfReported &&
        dependents.contains(V1UnitOpen.openNotMeasured)) {
      return V1ReaderUnlock.openedNotMeasured;
    }
    return V1ReaderUnlock.opensNothing;
  }

  V1UnitOpen _open(V1CourseUnit u) {
    if (u.requiredGateIds.isEmpty) return V1UnitOpen.open;
    final clears = [
      for (final id in u.requiredGateIds)
        catalog.lesson(id) == null
            ? V1GateClear.none
            : gateClear(catalog.lesson(id)!),
    ];
    if (clears.every((c) => c == V1GateClear.measured)) return V1UnitOpen.open;
    if (clears.every((c) => c != V1GateClear.none)) {
      return V1UnitOpen.openNotMeasured;
    }
    final progress = u.lessons.any(
      (l) =>
          (records[l.id]?.passed ?? false) ||
          checks.containsKey(l.id) ||
          // O2-142: a test in the middle stays open whatever its gate became.
          startedTests.contains(l.id),
    );
    return progress || _openedByFormerGate(u)
        ? V1UnitOpen.openEarlierProgress
        : V1UnitOpen.locked;
  }

  /// O2-142: a unit opened by a drill passed in 1.0.2 stays open when an update
  /// moves its gate. Only those passes have no criteria version: one of today,
  /// or a tick, opens nothing here.
  bool _openedByFormerGate(V1CourseUnit u) {
    final former = checks[V1CourseCatalog.formerGates[u.id]];
    return former?.evidence == V1CheckEvidence.drillPass &&
        former?.criteria == null;
  }

  bool isOpen(String lessonId) =>
      (units[V1CourseCatalog.unitIdOf(lessonId)] ?? V1UnitOpen.locked) !=
      V1UnitOpen.locked;

  V1LessonStatus status(V1CourseLesson l) {
    final r = records[l.id];
    final c = checks[l.id];
    switch (l.availability) {
      case V1LessonAvailability.measured:
        if (r?.completed ?? false) return V1LessonStatus.completed;
        if (r?.passed ?? false) return V1LessonStatus.passed;
        if (c?.evidence == V1CheckEvidence.selfReport) {
          return V1LessonStatus.repeatWithMeasurement;
        }
        if (!isOpen(l.id)) return V1LessonStatus.locked;
        return (r?.runs ?? 0) > 0 ? V1LessonStatus.played : V1LessonStatus.open;
      case V1LessonAvailability.tuner:
        if (c?.evidence == V1CheckEvidence.tunerCheck) {
          return V1LessonStatus.tuned;
        }
        if (r?.completed ?? false) return V1LessonStatus.completed;
        if (r?.passed ?? false) return V1LessonStatus.passed;
        return isOpen(l.id) ? V1LessonStatus.open : V1LessonStatus.locked;
      case V1LessonAvailability.held:
        if (r?.passed ?? false) {
          return (r!.completed)
              ? V1LessonStatus.completed
              : V1LessonStatus.passed;
        }
        if (c?.evidence == V1CheckEvidence.testPass) {
          return V1LessonStatus.testPassed;
        }
        if (c?.evidence == V1CheckEvidence.drillPass) {
          return V1LessonStatus.drillPassed;
        }
        if (c != null) return V1LessonStatus.heldSelfReported;
        if (!isOpen(l.id)) return V1LessonStatus.locked;
        // A test or drill can pass it now: it is not on hold.
        return l.passable ? V1LessonStatus.open : V1LessonStatus.held;
      case V1LessonAvailability.selfCheck:
      case V1LessonAvailability.selfCheckLesson:
      case V1LessonAvailability.camera:
      case V1LessonAvailability.drillSoon:
        if (r?.passed ?? false) {
          return (r!.completed)
              ? V1LessonStatus.completed
              : V1LessonStatus.passed;
        }
        if (c?.evidence == V1CheckEvidence.drillPass) {
          return V1LessonStatus.drillPassed;
        }
        if (c != null) return V1LessonStatus.selfReported;
        return isOpen(l.id) ? V1LessonStatus.open : V1LessonStatus.locked;
    }
  }

  /// Finished for "Start next lesson": measured lessons need a measured
  /// pass; others a check of the kind they offer. A tick does not finish a
  /// checkpoint that its test or drill can pass.
  bool isDone(V1CourseLesson l) => switch (status(l)) {
    V1LessonStatus.passed ||
    V1LessonStatus.completed ||
    V1LessonStatus.tuned ||
    V1LessonStatus.selfReported ||
    V1LessonStatus.drillPassed ||
    V1LessonStatus.testPassed => true,
    V1LessonStatus.heldSelfReported => !l.passable,
    _ => false,
  };

  /// The first open lesson in course order that is not done.
  V1CourseLesson? get next {
    for (final l in catalog.lessons) {
      if (isOpen(l.id) && !isDone(l)) return l;
    }
    return null;
  }

  /// YENİ-20: "Start next lesson" on a fresh install (no run, no check yet)
  /// goes straight to the first open measured lesson; the reading and tuner
  /// lessons stay in the list, in course order, for later. Once there is any
  /// progress this is [next].
  V1CourseLesson? get startNext {
    if (records.isEmpty && checks.isEmpty) {
      for (final l in catalog.lessons) {
        if (l.availability == V1LessonAvailability.measured &&
            isOpen(l.id) &&
            !isDone(l)) {
          return l;
        }
      }
    }
    return next;
  }

  /// A held checkpoint or level test of [u] is done only by self-report: the
  /// unit is finished but not verified, so it never gets the passed check mark.
  bool hasHeldSelfReport(V1CourseUnit u) =>
      u.lessons.any((l) => status(l) == V1LessonStatus.heldSelfReported);

  /// The finished lessons of [u] that rest on the learner's own report.
  int ownCount(V1CourseUnit u) => u.lessons
      .where(
        (l) => switch (status(l)) {
          V1LessonStatus.selfReported ||
          V1LessonStatus.heldSelfReported => isDone(l),
          _ => false,
        },
      )
      .length;

  /// [u] is open without a measured checkpoint because the learner passed
  /// the questions of every gate that was not measured.
  bool openedByAnswers(V1CourseUnit u) =>
      units[u.id] == V1UnitOpen.openNotMeasured &&
      u.requiredGateIds
          .map((id) => catalog.lesson(id)!)
          .where((l) => gateClear(l) != V1GateClear.measured)
          .every(
            (l) => switch (checks[l.id]?.evidence) {
              V1CheckEvidence.drillPass || V1CheckEvidence.testPass => true,
              _ => false,
            },
          );

  /// A measured pass of [l] opens a unit that is closed now.
  bool passOpensUnit(V1CourseLesson l) => catalog.units.any(
    (u) =>
        units[u.id] == V1UnitOpen.locked &&
        u.requiredGateIds.contains(l.id) &&
        u.requiredGateIds.every(
          (id) =>
              id == l.id ||
              switch (catalog.lesson(id)) {
                final gate? => gateClear(gate) != V1GateClear.none,
                null => false,
              },
        ),
  );

  /// Done / total lessons in a unit.
  (int, int) unitProgress(V1CourseUnit u) =>
      (u.lessons.where(isDone).length, u.lessons.length);
}
