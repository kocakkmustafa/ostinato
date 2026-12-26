import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../curriculum/v1_lesson.dart';
import '../design/busy.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../drill/drill_copy.dart';
import '../drill/drill_generator.dart';
import '../drill/drill_screen.dart';
import '../drill/rust_drills.dart';
import '../midi/midi_keyboard_host.dart';
import '../ostinato_release_policy.dart';
import '../piano/piano_line_maker.dart';
import '../piano/piano_task.dart';
import '../piano/piano_task_screen.dart';
import '../practice/loop/practice_loop_screen.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/v1_course_catalog.dart';
import '../practice/loop/v1_course_copy.dart';
import '../practice/loop/way_back.dart';
import '../retention/weekly_goal.dart';
import '../retention/weekly_goal_store.dart';
import '../screens/settings_copy.dart';
import '../ui_copy.dart';
import '../voice/ear_singing.dart';
import 'test_flow_copy.dart';
import 'test_flow_store.dart';

/// AppBar başlığı tek satırdır (AppBar kendi `softWrap: false` + üç nokta
/// stilini uygular) ve uzun dil/büyük yazıda metni KIRPAR. Metin hiç
/// kırpılmasın diye başlık sığacak kadar küçülür (`scaleDown`; büyütmez).
Widget _fitTitle(String text) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: AlignmentDirectional.centerStart,
  child: Text(text),
);

/// Runs a checkpoint part by part (Yönetim 2026-11-03): each part uses an
/// existing measured path (drill screen, clapping practice loop) or an
/// unmeasured self-check (singing). A failed part is repeated alone; results
/// are kept locally, so the flow resumes at the first unfinished part. When
/// every required part has passed the lesson is recorded as `test_pass`.
///
/// O2-116 P3: a test whose parts are all the learner's own check runs the same
/// way; done, it is their own word (`self_report`) and never a passed test.
class TestFlowScreen extends StatefulWidget {
  const TestFlowScreen({
    super.key,
    required this.lesson,
    required this.store,
    required this.checks,
    this.runPart,
    this.wayBack,
    this.earSinging,
  });

  final V1Lesson lesson;
  final TestFlowProgress store;
  final V1LessonChecks checks;

  /// Runs one part and reports whether it passed (tests replace it).
  final Future<bool?> Function(BuildContext context, V1TestSection part)?
  runPart;

  /// Opens the lessons a part names when it did not pass.
  final WayBack? wayBack;

  /// The age answer in a sung ear test, kept by the page below. Without a yes
  /// its sung parts are not shown. They never decide the test, and a result
  /// they have is kept.
  final EarSinging? earSinging;

  @override
  State<TestFlowScreen> createState() => _TestFlowScreenState();
}

class _TestFlowScreenState extends State<TestFlowScreen> {
  Map<int, TestSectionResult>? _results;
  bool _loadFailed = false;

  /// O2-087: the saved parts belong to a newer app; nothing is written.
  bool _newerFile = false;

  /// O2-087: the part result that could not be written (a full disk); the
  /// screen says so and Retry writes the same result again.
  ({int index, bool passed, bool answered})? _unsaved;
  bool _saving = false;

  /// O2-087-T3: the missing test pass could not be written again.
  bool _passUnsaved = false;

  List<V1TestSection> get _parts => widget.lesson.practice.sections;

  @override
  void initState() {
    super.initState();
    widget.earSinging?.addListener(_earChanged);
    unawaited(_load());
  }

  /// The account may tell the age while the test is open.
  void _earChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.earSinging?.removeListener(_earChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await widget.store.load(widget.lesson.id);
      final passUnsaved = !await _restoreTestPass(r);
      if (mounted) {
        setState(() {
          _results = r;
          _loadFailed = false;
          _passUnsaved = passUnsaved;
        });
        if (_takeSetAside()) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 10),
              content: Text(uiText(context, TestFlowCopy.partsQuarantined)),
            ),
          );
        }
      }
    } on NewerSchemaFile {
      if (mounted) setState(() => _newerFile = true);
    } on Object {
      // Unreadable file (I/O failure): show an error view instead of an
      // endless busy indicator. Nothing is written back.
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  /// O2-087-T3: every required part of this test is stored as passed, but the
  /// passed test is not (its write failed and the learner left): writes it.
  /// Only between the files of one account, and never beside a newer app's or
  /// a damaged file. False when the write failed.
  Future<bool> _restoreTestPass(Map<int, TestSectionResult> parts) async {
    final store = widget.store;
    final checks = widget.checks;
    if (!mounted ||
        store is! TestFlowStore ||
        checks is! V1LessonCheckStore ||
        store.accountUserId != checks.accountUserId) {
      return true;
    }
    final pass = testPassOf(parts, _neededParts);
    if (pass == null) return true;
    try {
      if (!await checks.lacksMeasuredCheck(widget.lesson.id)) return true;
    } on Object {
      return true; // Not readable now: nothing is known, nothing is written.
    }
    try {
      // The pass was earned with its last part and by its rules, not now.
      await _recordTestPass(pass);
      return true;
    } on Object {
      return false;
    }
  }

  /// Starts from the files again: they may have changed meanwhile.
  void _retryRestore() {
    setState(() {
      _results = null;
      _passUnsaved = false;
    });
    unawaited(_load());
  }

  /// The damaged file is told once, and only to the account it belongs to
  /// (the signed-in account may have changed while this screen is open).
  bool _takeSetAside() {
    final store = widget.store;
    return store is TestFlowStore &&
        store.accountUserId == AccountScope.maybeOf(context)?.currentUserId &&
        store.takeSetAside();
  }

  void _retryLoad() {
    setState(() => _loadFailed = false);
    unawaited(_load());
  }

  Widget _loadError(BuildContext context) => _errorView(
    context,
    name: 'load',
    message: localized(
      context,
      'Your practice could not be loaded.',
      'Çalışman yüklenemedi.',
    ),
    onRetry: _retryLoad,
  );

  Widget _saveError(BuildContext context, VoidCallback onRetry) => _errorView(
    context,
    name: 'save',
    message: localized(
      context,
      'This result could not be saved on the device.',
      'Bu sonuç cihaza kaydedilemedi.',
    ),
    onRetry: onRetry,
  );

  Widget _errorView(
    BuildContext context, {
    required String name,
    required String message,
    required VoidCallback onRetry,
  }) => Center(
    key: Key('test-flow-$name-error'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(OstinatoSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(message, textAlign: TextAlign.center),
          ),
          const SizedBox(height: OstinatoSpace.md),
          OutlinedButton(
            key: Key('test-flow-$name-retry'),
            onPressed: onRetry,
            child: Text(localized(context, 'Retry', 'Yeniden dene')),
          ),
        ],
      ),
    ),
  );

  Widget _newerFileNotice() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(OstinatoSpace.xl),
      child: uiLines(context, SettingsCopy.newerVersionLines),
    ),
  );

  bool _passed(int i) => _results?[i]?.passed ?? false;

  late final _needed = V1CourseLesson.neededPartsOf(_parts);

  /// The parts this test is made of: the ones that decide it, or all of them.
  List<int> get _neededParts => _needed.parts;

  /// O2-116 P3: every part is the learner's own check.
  bool get _own => _needed.own;

  int? get _next {
    for (final i in _neededParts) {
      if (!_passed(i)) return i;
    }
    return null;
  }

  Future<void> _run(int index) async {
    final part = _parts[index];
    var answered = part.kind != V1SectionKind.selfCheck;
    final bool? passed;
    if (widget.runPart case final run?) {
      passed = await run(context, part);
    } else if (part.kind != V1SectionKind.selfCheck) {
      passed = await _runJudged(context, part);
    } else {
      final done = await _runSelfCheck(context, part);
      passed = done == null ? null : true;
      answered = done == _SelfDone.answered;
    }
    if (passed == null || !mounted) return;
    await _save(index, passed: passed, answered: answered);
  }

  /// Writes one part result and, with the last part, the passed test. Writing
  /// the same result twice changes nothing, so Retry may repeat all of it.
  Future<void> _save(
    int index, {
    required bool passed,
    required bool answered,
  }) async {
    // Busy until the write and the read are done: no second part meanwhile,
    // whose failed write would hide this one's.
    setState(() {
      _unsaved = null;
      _loadFailed = false;
      _saving = true;
    });
    try {
      final saved = await _recordPart(
        index,
        passed: passed,
        answered: answered,
      );
      // The learner may have left the screen, or the read may fail: the passed
      // test is written all the same, then from what this screen knows.
      Map<int, TestSectionResult> parts;
      try {
        parts = await widget.store.load(widget.lesson.id);
      } on NewerSchemaFile {
        rethrow;
      } on Object {
        parts = {...?_results, index: saved};
      }
      final pass = testPassOf(parts, _neededParts);
      if (pass != null) await _recordTestPass(pass);
      await _load();
      // The older parts would hide the load error.
      if (mounted && _loadFailed) setState(() => _results = null);
    } on NewerSchemaFile {
      if (mounted) {
        setState(() {
          _results = null;
          _newerFile = true;
        });
      }
    } on Object {
      if (mounted) {
        setState(
          () => _unsaved = (index: index, passed: passed, answered: answered),
        );
      }
    } finally {
      if (mounted && _saving) setState(() => _saving = false);
    }
  }

  /// A self-check is not [answered] or measured: it carries no criteria
  /// version.
  Future<TestSectionResult> _recordPart(
    int index, {
    required bool passed,
    required bool answered,
  }) {
    final store = widget.store;
    final id = widget.lesson.id;
    return store is TestFlowStore && !answered
        ? store.record(id, index, passed: passed, criteria: null)
        : store.record(id, index, passed: passed);
  }

  /// The passed test carries the time and criteria of its parts, so that a
  /// second phone with the same parts writes the same record.
  Future<void> _recordTestPass(({DateTime at, int? criteria}) pass) {
    final checks = widget.checks;
    final id = widget.lesson.id;
    final evidence = _own
        ? V1CheckEvidence.selfReport
        : V1CheckEvidence.testPass;
    return checks is V1LessonCheckStore
        ? checks.record(id, evidence, at: pass.at, criteria: pass.criteria)
        : checks.record(id, evidence, at: pass.at);
  }

  Future<bool?> _runJudged(BuildContext context, V1TestSection part) =>
      switch (part.kind) {
        V1SectionKind.drill => Navigator.of(context).push<bool>(
          MaterialPageRoute(
            // OST-080: no `lessonId` here on purpose. A level test holds
            // several different drills under ONE lesson id; their results
            // would pool into one misleading "weak point" row, so a test
            // section leaves no weak-point record.
            // The course alone: the set still counts for the weekly goal.
            builder: (_) => DrillScreen(
              drill: part.drill!,
              title: part.title.of(context),
              passNote: DrillPassNote.testPart,
              course: widget.lesson.course,
            ),
          ),
        ),
        V1SectionKind.clap => _runClap(context, part),
        V1SectionKind.keys => _runKeys(context, part),
        // Nobody judges a self-check: [_runSelfCheck].
        V1SectionKind.selfCheck => Future.value(),
      };

  WeeklyGoalStore _weeklyGoal(BuildContext context) => WeeklyGoalStore(
    accountUserId: AccountScope.maybeOf(context)?.currentUserId,
  );

  PracticeCourse get _course =>
      PracticeCourse.forLessonCourse(widget.lesson.course);

  Future<_SelfDone?> _runSelfCheck(
    BuildContext context,
    V1TestSection part,
  ) async {
    final goal = _weeklyGoal(context);
    final done = await Navigator.of(context).push<_SelfDone>(
      MaterialPageRoute(
        builder: (_) => _SelfCheckPart(
          lesson: widget.lesson,
          part: part,
          wayBack: widget.wayBack,
        ),
      ),
    );
    // Answered questions have counted their own set.
    if (done == _SelfDone.ticked) {
      recordSelfMarkedPracticeInBackground(goal, _course);
    }
    return done;
  }

  /// O2-166: a part at the piano. A made line is new at every try.
  Future<bool?> _runKeys(BuildContext context, V1TestSection part) async {
    if (!ostinatoPianoInBuild) return null;
    final made = switch (part.line) {
      final line? => makePianoLine(line, math.Random()),
      null => (hands: part.hands!, sequence: part.sequence!, notation: null),
    };
    final task = PianoTask.of(
      widget.lesson.forKeys(part, hands: made.hands, sequence: made.sequence),
      notation: made.notation,
    );
    if (task == null) return null;
    final goal = _weeklyGoal(context);
    bool? passed;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => PianoTaskScreen(
          task: task,
          keyboard: MidiKeyboardHost.maybeOf(context),
          bluetooth: MidiKeyboardHost.bluetoothOf(context),
          test: PianoTestTry(
            hearFirst: part.line == null,
            onResult: (v) => passed = v,
          ),
        ),
      ),
    );
    if (passed != null) recordLessonPracticeInBackground(goal, _course);
    return passed;
  }

  Future<bool?> _runClap(BuildContext context, V1TestSection part) async {
    final capture = _CapturedRun();
    final goal = _weeklyGoal(context);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PracticeLoopScreen(
          lesson: widget.lesson.forSection(part),
          progress: capture,
          testTry: _course == PracticeCourse.piano,
          mirrorCard: false,
          // O2-144: a measured run, by the same rule as one in a lesson.
          onSessionFinished: (e) => goal
              .recordPracticeSession(
                MeasuredPracticeSession(
                  course: _course,
                  activeDuration: e.activeDuration,
                  heardEvents: e.heardEvents,
                  lessonId: e.lessonId,
                ),
              )
              .then<void>((_) {}, onError: (_) {}),
        ),
      ),
    );
    return capture.ran ? capture.passed : null;
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final results = _results;
    final next = _next;
    final unsaved = _unsaved;
    return Scaffold(
      backgroundColor: palette.surface,
      appBar: AppBar(title: _fitTitle(widget.lesson.title.of(context))),
      body: SafeArea(
        child: _saving
            ? const Center(child: OstinatoBusy())
            : unsaved != null
            ? _saveError(
                context,
                () => unawaited(
                  _save(
                    unsaved.index,
                    passed: unsaved.passed,
                    answered: unsaved.answered,
                  ),
                ),
              )
            : _passUnsaved
            ? _saveError(context, _retryRestore)
            : results == null
            ? (_newerFile
                  ? _newerFileNotice()
                  : _loadFailed
                  ? _loadError(context)
                  : const Center(child: OstinatoBusy()))
            : ListView(
                // Same place again after the busy view of a write.
                key: const PageStorageKey('test-flow-list'),
                padding: const EdgeInsets.fromLTRB(
                  OstinatoSpace.lg,
                  OstinatoSpace.sm,
                  OstinatoSpace.lg,
                  OstinatoSpace.xl,
                ),
                children: [
                  Text(
                    uiText(context, TestFlowCopy.title),
                    style: hankenText(
                      size: OstinatoType.titlePlus,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: OstinatoSpace.xsPlus),
                  Text(
                    uiText(
                      context,
                      _own ? TestFlowCopy.own : TestFlowCopy.intro,
                    ),
                    style: hankenText(
                      size: OstinatoType.smallPlus,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: OstinatoSpace.md),
                  Text(
                    next == null
                        ? _resultPassed(context)
                        : uiText(
                            context,
                            _own
                                ? TestFlowCopy.ownProgress
                                : TestFlowCopy.resultProgress,
                            values: {
                              'v0': _neededParts.where(_passed).length,
                              'v1': _neededParts.length,
                            },
                          ),
                    key: const Key('test-flow-result'),
                    style: hankenText(
                      size: OstinatoType.body,
                      weight: FontWeight.w600,
                      color: next == null && !_own
                          ? palette.success
                          : palette.textBody,
                    ),
                  ),
                  const SizedBox(height: OstinatoSpace.md),
                  for (var i = 0; i < _parts.length; i++)
                    if ((widget.earSinging?.allowed ?? true) ||
                        _parts[i].kind != V1SectionKind.selfCheck)
                      _partTile(context, i),
                  if (next != null) ...[
                    const SizedBox(height: OstinatoSpace.md),
                    FilledButton(
                      key: const Key('test-flow-continue'),
                      onPressed: () => unawaited(_run(next)),
                      child: Text(
                        uiText(
                          context,
                          TestFlowCopy.continueWith,
                          values: {'v0': _parts[next].title.of(context)},
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  String _resultPassed(BuildContext context) => _own
      ? uiText(context, V1CourseCopy.readerDoneSelf)
      : switch (V1CourseLesson.requiredPartsOf(_parts)) {
          (measured: 0, answered: _) => uiText(
            context,
            TestFlowCopy.resultAnswered,
          ),
          (:final measured, :final answered) => uiText(
            context,
            TestFlowCopy.resultPassed,
            values: {'v0': measured, 'v1': answered},
          ),
        };

  Widget _partTile(BuildContext context, int i) {
    final palette = OstinatoPalette.of(context);
    final part = _parts[i];
    final result = _results![i];
    final status = !part.required
        ? (result == null
              ? TestFlowCopy.partSelfCheck
              // Its questions were answered: only those carry a version.
              : part.drill != null && result.passed && result.criteria != null
              ? DrillCopy.statusPassed
              : TestFlowCopy.partSelfDone)
        : result == null
        ? TestFlowCopy.partToDo
        : result.passed
        ? (part.kind == V1SectionKind.drill
              ? DrillCopy.statusPassed
              : TestFlowCopy.partPassed)
        : TestFlowCopy.partNotYet;
    final passed = part.required && (result?.passed ?? false);
    final done = passed || _own && (result?.passed ?? false);
    // Answered and clapped parts alike: a clapped run that was hardly heard is
    // no result (`_CapturedRun`), so nobody is sent away for a silent one.
    final missed = part.required && result != null && !result.passed;
    final tile = Card(
      child: textTile(
        context,
        key: Key('test-flow-part-$i'),
        leading: Icon(switch (part.kind) {
          _ when _own => Icons.music_note_outlined,
          V1SectionKind.drill => Icons.quiz_outlined,
          V1SectionKind.clap => Icons.front_hand_outlined,
          V1SectionKind.keys => Icons.piano,
          V1SectionKind.selfCheck => Icons.record_voice_over_outlined,
        }),
        title: Text(part.title.of(context)),
        subtitle: Text(
          uiText(context, status),
          key: Key('test-flow-status-$i'),
          style: monoText(
            size: OstinatoType.caption,
            color: passed ? palette.success : palette.textMono,
          ),
        ),
        trailing: done
            ? Icon(
                Icons.check_circle,
                color: passed ? palette.success : palette.textMono,
              )
            : const Icon(Icons.chevron_right),
        // A passed required part is done; anything else may be (re)run.
        onTap: done ? null : () => unawaited(_run(i)),
      ),
    );
    if (!missed) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: OstinatoSpace.lg,
            bottom: OstinatoSpace.sm,
          ),
          child: WayBackCard(
            key: Key('test-flow-way-back-$i'),
            wayBack: widget.wayBack,
            ids: part.goBack,
            heading: V1CourseCopy.wayBackFailed,
          ),
        ),
      ],
    );
  }
}

/// Records nothing durable: the practice loop's run result for one part. A run
/// that was hardly heard (O2-070), cannot count (stopped early, a loop) or only
/// was slower than the part asks for is no result: the part stays as it was.
final class _CapturedRun implements V1PracticeProgress {
  bool ran = false;
  bool passed = false;

  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async {
    final record = V1PracticeRecord(
      lessonId: id,
    ).withRun(s, at ?? DateTime.now());
    final missed = s.gate.checks.any((c) => c.judgesPlaying && !c.ok);
    ran =
        ran || record.passed || !s.verdictWithheld && s.gate.eligible && missed;
    passed = passed || record.passed;
    return record;
  }
}

/// How a part the learner checks was done.
enum _SelfDone { ticked, answered }

class _SelfCheckPart extends StatefulWidget {
  const _SelfCheckPart({
    required this.lesson,
    required this.part,
    this.wayBack,
  });
  final V1Lesson lesson;
  final V1TestSection part;
  final WayBack? wayBack;

  @override
  State<_SelfCheckPart> createState() => _SelfCheckPartState();
}

class _SelfCheckPartState extends State<_SelfCheckPart> {
  late final List<bool> _ticks = List.filled(widget.part.items.length, false);

  /// Questions that can do this part instead of the learner's own check.
  late final V1Drill? _drill = switch (widget.part.drill) {
    final drill? when supportsDrill(drill) || isRustDrill(drill) => drill,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    if (_drill case final drill? when isRustDrill(drill)) {
      RustDrills.shared.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  /// Too few right answers decide nothing: the part stays as it was.
  Future<void> _answer(V1Drill drill) async {
    final passed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DrillScreen(
          drill: drill,
          title: widget.part.title.of(context),
          passNote: DrillPassNote.testPart,
          course: widget.lesson.course,
          minCorrect: widget.lesson.practice.pass.minCorrect,
        ),
      ),
    );
    if (!mounted) return;
    if (passed ?? false) return Navigator.of(context).pop(_SelfDone.answered);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      appBar: AppBar(title: _fitTitle(widget.part.title.of(context))),
      body: ListView(
        padding: const EdgeInsets.all(OstinatoSpace.lg),
        children: [
          Text(
            uiText(context, TestFlowCopy.partSelfCheck),
            style: monoText(
              size: OstinatoType.caption,
              color: palette.textMono,
            ),
          ),
          if (_drill case final drill? when !RustDrills.shared.closes(drill))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.sm),
              child: OutlinedButton.icon(
                key: const Key('test-flow-self-drill'),
                onPressed: () => unawaited(_answer(drill)),
                icon: const Icon(Icons.quiz_outlined),
                label: Text(
                  uiText(context, DrillCopy.start, values: {'v0': drill.count}),
                ),
              ),
            ),
          for (var i = 0; i < _ticks.length; i++)
            textCheckTile(
              context,
              key: Key('test-flow-self-$i'),
              value: _ticks[i],
              onChanged: (v) => setState(() => _ticks[i] = v),
              title: Text(widget.part.items[i].of(context)),
            ),
          WayBackCard(
            wayBack: widget.wayBack,
            ids: widget.part.goBack,
            heading: V1CourseCopy.wayBackHard,
          ),
          const SizedBox(height: OstinatoSpace.md),
          FilledButton(
            key: const Key('test-flow-self-done'),
            onPressed: _ticks.every((t) => t)
                ? () => Navigator.of(context).pop(_SelfDone.ticked)
                : null,
            child: Text(uiText(context, TestFlowCopy.selfCheckDone)),
          ),
        ],
      ),
    );
  }
}
