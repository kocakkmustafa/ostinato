import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_locale.dart';
import '../../app_translation_catalog.dart' show AppTranslationsDelegate;
import '../../app_theme.dart';
import '../../curriculum/v1_lesson.dart';
import '../../account_connection.dart';
import '../../course/ear_review_schedule.dart';
import '../../course/ear_weak_points.dart';
import '../../course/ear_weak_points_copy.dart';
import '../../course/ear_weak_points_store.dart';
import '../../course/rust_ear_review_scheduler.dart';
import '../../course_access.dart';
import '../../design/large_text.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../design/widgets.dart';
import '../../ostinato_release_policy.dart';
import '../../screens/settings_copy.dart';
import '../../tuner/tuner_check_memory.dart';
import '../../ui_copy.dart';
import '../camera/camera_lesson.dart';
import '../camera/camera_lesson_copy.dart';
import '../setup/latency_calibration.dart';
import '../setup/setup_profile_store.dart';
import '../setup/setup_wizard_screen.dart';
import 'ear_review_due.dart';
import 'ear_weak_points_card.dart';
import 'practice_loop_screen.dart';
import 'practice_outcome.dart';
import 'practice_progress_store.dart';
import 'v1_course_catalog.dart';
import '../../drill/drill_copy.dart';
import '../../drill/rust_drills.dart';
import '../../test_flow/test_flow_copy.dart';
import '../../test_flow/test_flow_store.dart';
import 'v1_course_copy.dart';
import 'v1_lesson_reader_screen.dart';
import 'v1_paywall_copy.dart';
import 'way_back.dart';

/// The full v1 guitar course (levels → modules → lessons; contract §6.4,
/// §9). Measured lessons open the practice loop; the others open the lesson
/// reader (self-check, held checkpoint, tuner, drill-soon, camera checklist).
/// A module opens when the previous module's checkpoint clears; inside an
/// open module every lesson is open. Independently of that module gate,
/// lessons outside the free scope (`ostinatoV1FreeStages`) open only through
/// the paid-access guard; titles, chips and progress stay readable.
/// Satır/modül odak halkası köşesi (OST-098 r2).
final _tileRadius = OstinatoRadius.all(OstinatoRadius.lg);

class V1PracticeListScreen extends StatefulWidget {
  const V1PracticeListScreen({
    super.key,
    this.catalog,
    this.progressFactory,
    this.checksFactory,
    this.practiceScreenBuilder,
    this.onSessionFinished,
    this.setupStore,
    this.openSetup,
    this.tuner,
    this.startNext = false,
    this.openLessonId,
    this.paidFeaturesAvailable = ostinatoPaidFeaturesAvailable,
    this.course = 'gtr',
    this.listenTryFixRepeat = ostinatoListenTryFixRepeatOpen,
    this.weakPointsStoreFactory,
    this.earReviewScheduler,
  });

  /// OST-080: the device-only ear record behind the "tricky exercises" card
  /// (ear course only); tests pass a store on a temporary directory.
  final EarWeakPointsStore Function(String? accountId)? weakPointsStoreFactory;

  /// OST-080: orders those weak points by recall probability (FSRS in Rust);
  /// null = the shared Rust-backed scheduler. Any failure keeps today's order.
  final EarReviewScheduler? earReviewScheduler;

  /// OST-P0-06: forwarded to every practice screen (release policy flag).
  final bool listenTryFixRepeat;

  /// The v1 course shown: `gtr` (guitar) or `ear` (ear training).
  final String course;

  /// Whether the v1 paywall applies (release policy; tests turn it off).
  final bool paidFeaturesAvailable;

  /// Opens the first open lesson not yet done (course order) as soon as the
  /// course loads ("Start next lesson"); the course stays underneath.
  final bool startNext;

  /// Opens this lesson as soon as the course loads (O2-078); the module and
  /// membership gates still decide. The course stays underneath.
  final String? openLessonId;

  /// F4.2 setup results; defaults to the device store.
  final SetupProfileStore? setupStore;

  /// Opens the setup wizard; tests replace it.
  final Future<void> Function(BuildContext context)? openSetup;

  /// Forwarded to every practice screen (retention wiring, PR #12).
  final void Function(PracticeSessionFinished event)? onSessionFinished;

  /// Tests pass a catalog; production loads the bundled lessons.
  final Future<V1CourseCatalog>? catalog;
  final V1PracticeProgress Function(String? accountId)? progressFactory;
  final V1LessonChecks Function(String? accountId)? checksFactory;
  final Widget Function(
    V1Lesson lesson,
    V1PracticeProgress progress,
    bool hasNext,
  )?
  practiceScreenBuilder;

  /// Forwarded to tuner lessons; defaults to the real tuner.
  final Future<TunerCheck?> Function(BuildContext context)? tuner;

  @override
  State<V1PracticeListScreen> createState() => _V1PracticeListScreenState();
}

typedef _Progress = (
  Map<String, V1PracticeRecord> records,
  Map<String, V1LessonCheck> checks,
);

typedef _WeakCard = (List<EarWeakPoint> points, Set<String> due, UiCopy? file);

class _V1PracticeListScreenState extends State<V1PracticeListScreen> {
  late Future<V1CourseCatalog> _catalog =
      widget.catalog ?? V1CourseCatalog.load(course: widget.course);
  bool get _ear => widget.course == 'ear';

  @override
  void dispose() {
    progressMerged.removeListener(_reload);
    super.dispose();
  }

  /// YENİ-13: the course's language file opens when the course opens.
  @override
  void initState() {
    super.initState();
    progressMerged.addListener(_reload);
    AppTranslationsDelegate.ensureCourse(widget.course).then((_) {
      if (mounted) setState(() {});
    });
  }

  V1PracticeProgress? _progress;
  V1LessonChecks? _checks;
  String? _accountId;
  Future<_Progress>? _state;

  /// OST-080: the ear course's weak points (empty = no card). Never read for
  /// another course; any read problem is simply "no card".
  Future<_WeakCard>? _weak;

  /// Bumped by every [_loadWeak]: only the newest one is shown, so only it may
  /// take the set-aside event.
  int _weakEpoch = 0;

  /// The event was taken: told as long as this list is open for the account,
  /// also when a reload or a slow [_loadWeak] drops the read that took it.
  bool _weakSetAside = false;

  /// The weak points and (OST-080 dilim 3) which of them are due again,
  /// returned together so a stale load can never mix with a newer one. The
  /// scheduler is time-bounded: a stuck one costs the note and the ranking,
  /// never the card.
  Future<_WeakCard> _loadWeak() async {
    const _WeakCard none = (<EarWeakPoint>[], <String>{}, null);
    if (!_ear) return none;
    final epoch = ++_weakEpoch;
    try {
      final catalog = await _catalog;
      final store =
          widget.weakPointsStoreFactory?.call(_accountId) ??
          EarWeakPointsStore(accountUserId: _accountId);
      final scheduler = BoundedEarReviewScheduler(
        widget.earReviewScheduler ?? defaultEarReviewScheduler,
      );
      final points = await store.weakPoints(
        knownLessonIds: {for (final l in catalog.lessons) l.id},
        scheduler: scheduler,
      );
      // Which of those lessons are due again; any problem is "no note".
      var due = const <String>{};
      try {
        due = await earDueLessonIds(
          points,
          await store.load(),
          scheduler,
          DateTime.now(),
        );
      } on Object {
        // No note.
      }
      // O2-087-T2: what became of the file, said above the card. A set-aside
      // event waits for its own account's newest read.
      if (mounted && epoch == _weakEpoch && store.takeSetAside()) {
        _weakSetAside = true;
      }
      final file = store.fileIsNewer
          ? EarWeakPointsCopy.listNewerVersion
          : _weakSetAside || store.fileIsDamaged
          ? EarWeakPointsCopy.listDamaged
          : null;
      return (points, due, file);
    } on Object {
      return none;
    }
  }

  late final SetupProfileStore _setup =
      widget.setupStore ?? FileSetupProfileStore.device;
  late Future<SetupProfile> _profile = _loadProfile();

  Future<SetupProfile> _loadProfile() =>
      _setup.load().catchError((Object _) => SetupProfile.empty);

  Future<_Progress> _loadState() async {
    final (id, progress, checks) = (_accountId, _progress!, _checks!);
    // OST-131: both futures are observed together; a failure of the second
    // one while the first is still pending must not become an unhandled
    // error. The first failure surfaces with its own type and stack.
    final _Progress loaded;
    // Asked first: on the account's one queue it is there before the others.
    unawaited(_loadStartedTests(id));
    try {
      loaded = await (progress.load(), checks.load()).wait;
    } on ParallelWaitError<Object?, Object?> catch (e) {
      final errors = e.errors as (AsyncError?, AsyncError?);
      final first = (errors.$1 ?? errors.$2)!;
      Error.throwWithStackTrace(first.error, first.stackTrace);
    }
    // OST-270: a file written by a NEWER app is not damage; it gets its own
    // notice (queued first) and the "damaged" text is never used for it.
    // O2-087-T2: asked of this account's own stores. Left or signed out
    // meanwhile: the event waits for the next read of its own account.
    if (!mounted || id != _accountId) return loaded;
    final files = [progress, checks].whereType<V1ProgressFileState>().toList();
    if (files.any((f) => f.fileIsNewer)) _announceNewerSchema();
    // One notice for the two of them, so both are asked (no short cut).
    final setAside = [for (final f in files) f.takeSetAside()];
    if (setAside.contains(true)) {
      _announceQuarantine(SettingsCopy.progressQuarantined);
    }
    return loaded;
  }

  /// O2-142: a test in the middle stays open. The list does not wait for this
  /// answer: until it is there, and when the file cannot be read, no test
  /// counts as begun.
  Set<String> _startedTests = const {};

  Future<void> _loadStartedTests(String? id) async {
    final flow = TestFlowStore(accountUserId: id);
    final started = await flow.startedTests(); // Never fails.
    if (!mounted || id != _accountId) return;
    // Only parts of a test: the lesson progress is whole.
    if (flow.takeSetAside()) _announceQuarantine(TestFlowCopy.partsQuarantined);
    setState(() => _startedTests = started);
  }

  /// OST-270: says progress is not saved in this version (long enough to read).
  void _announceNewerSchema() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 10),
          content: uiLines(context, SettingsCopy.newerVersionLines),
        ),
      );
    });
  }

  /// One notice per quarantine event (the damaged file stays on the device).
  void _announceQuarantine(UiCopy copy) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(uiText(context, copy))));
    });
  }

  Future<void> _openSetup() async {
    final open = widget.openSetup;
    if (open != null) {
      await open(context);
    } else {
      await openSetupWizard(context, store: _setup);
    }
    if (!mounted) return;
    final next = _loadProfile();
    setState(() {
      _profile = next;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = AccountScope.maybeOf(context)?.currentUserId;
    if (_progress == null || id != _accountId) {
      _accountId = id;
      _startedTests = const {};
      _progress =
          widget.progressFactory?.call(id) ??
          V1PracticeProgressStore(accountUserId: id);
      _checks =
          widget.checksFactory?.call(id) ??
          V1LessonCheckStore(accountUserId: id);
      _state = _loadState();
      _weakSetAside = false;
      _weak = _loadWeak();
      if (widget.startNext && !_startedNext) {
        _startedNext = true;
        unawaited(_openNext());
      }
      if (widget.openLessonId case final wanted? when !_startedNext) {
        _startedNext = true;
        unawaited(_openLesson(wanted));
      }
    }
  }

  bool _startedNext = false;

  /// Units the learner opened or that held the next lesson; kept across
  /// reloads.
  final Set<String> _expanded = {};

  Future<V1CourseState?> _courseState() async {
    final id = _accountId;
    try {
      final catalog = await _catalog;
      final (records, checks) = await _state!;
      if (id != _accountId) return null; // Never two accounts in one state.
      return V1CourseState(
        catalog,
        records,
        checks,
        startedTests: _startedTests,
      );
    } on Object {
      return null; // The course shows the error and a retry.
    }
  }

  /// OST-P0-06: the course's measured lessons (only filled when the flag is
  /// on), where a "next exercise" is taken from.
  List<V1Lesson> _suggestionPool = const [];

  Future<void> _openNext() async {
    final state = await _courseState();
    if (!mounted || state == null) return;
    final next = state.startNext;
    if (next != null) await _open(state.catalog, next);
  }

  Future<void> _openLesson(String wanted) async {
    final state = await _courseState();
    if (!mounted || state == null || !state.isOpen(wanted)) return;
    for (final lesson in state.catalog.lessons) {
      if (lesson.id == wanted) return _open(state.catalog, lesson);
    }
  }

  /// The way from a lesson page to another lesson of this list. Back to the
  /// list first, so the lesson opens as if it was picked here (membership gate
  /// included).
  WayBack? _wayBack(V1CourseState? state) {
    if (state == null) return null;
    final list = ModalRoute.of(context);
    return WayBack(
      state: state,
      onOpen: (target) {
        Navigator.of(context).popUntil((r) => r == list || r.isFirst);
        unawaited(_open(state.catalog, target));
      },
    );
  }

  void _reload() {
    final next = _loadState();
    final weak = _loadWeak();
    setState(() {
      _state = next;
      _weak = weak;
    });
  }

  bool _asking = false;

  /// One question about a paid lesson at a time: a second tap before the answer
  /// would open a second membership page (O2-065). Free lessons never wait.
  Future<bool> _admit(String lessonId) async {
    final sold = widget.paidFeaturesAvailable;
    if (isFreeV1Lesson(lessonId, paidFeaturesAvailable: sold)) return true;
    if (_asking) return false;
    _asking = true;
    try {
      return await admitV1Lesson(
        context,
        lessonId,
        paidFeaturesAvailable: sold,
      );
    } finally {
      _asking = false;
    }
  }

  /// Opens nothing once another page lies on the list (O2-065).
  Future<void> _open(V1CourseCatalog catalog, V1CourseLesson lesson) async {
    if (!isTopPage(context)) return;
    // Paywall gate (independent of the module gate the caller checked).
    if (!await _admit(lesson.id) || !mounted) return;
    final next = catalog.nextAfter(lesson.id);
    if (widget.listenTryFixRepeat) {
      _suggestionPool = [
        for (final l in catalog.lessons)
          if (l.availability == V1LessonAvailability.measured) l.lesson,
      ];
    }
    final bool openNext;
    if (lesson.availability == V1LessonAvailability.measured) {
      final state = await _courseState();
      if (!mounted || !isTopPage(context)) return;
      openNext = await _openPractice(
        lesson.lesson,
        next != null,
        opensModule: state?.passOpensUnit(lesson) ?? false,
        wayBack: _wayBack(state),
      );
    } else {
      final (_, checks) = await _state!.catchError(
        (Object _) => (<String, V1PracticeRecord>{}, <String, V1LessonCheck>{}),
      );
      final courseState = await _courseState();
      if (!mounted || !isTopPage(context)) return;
      final wayBack = _wayBack(courseState);
      final exit = await Navigator.of(context).push<V1ReaderExit>(
        MaterialPageRoute(
          builder: (_) => V1LessonReaderScreen(
            lesson: lesson,
            checks: _checks!,
            existing: checks[lesson.id],
            hasNextLesson: next != null,
            tuner: widget.tuner,
            courseState: courseState,
            wayBack: wayBack,
          ),
        ),
      );
      openNext = exit == V1ReaderExit.openNextLesson;
    }
    if (!mounted) return;
    _reload();
    if (openNext && next != null) {
      final state = await _courseState();
      if (!mounted || state == null) return;
      if (state.isOpen(next.id)) unawaited(_open(catalog, next));
    }
  }

  /// Returns whether the learner asked for the next lesson.
  Future<bool> _openPractice(
    V1Lesson lesson,
    bool hasNext, {
    required bool opensModule,
    required WayBack? wayBack,
  }) async {
    // YENİ-20: no wizard in front of the first measured lesson. Setup stays
    // reachable inside the lesson (PracticeLoopScreen's own setup entry) and
    // from the list's setup line; defaults apply until then.
    final progress = _progress!;
    final exit = await Navigator.of(context).push<PracticeExit>(
      MaterialPageRoute(
        builder: (_) =>
            widget.practiceScreenBuilder?.call(lesson, progress, hasNext) ??
            PracticeLoopScreen(
              lesson: lesson,
              progress: progress,
              hasNextLesson: hasNext,
              opensModule: opensModule,
              wayBack: wayBack,
              onSessionFinished: widget.onSessionFinished,
              setupStore: _setup,
              listenTryFixRepeat: widget.listenTryFixRepeat,
              suggestionPool: _suggestionPool,
            ),
      ),
    );
    if (!mounted) return false;
    final profile = _loadProfile();
    setState(() {
      _profile = profile;
    });
    return exit == PracticeExit.openNextLesson;
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        child: FutureBuilder<V1CourseCatalog>(
          future: _catalog,
          builder: (context, catalogSnap) {
            if (catalogSnap.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      localized(
                        context,
                        'Lessons could not be loaded.',
                        'Dersler yüklenemedi.',
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        final next = V1CourseCatalog.load(
                          course: widget.course,
                        );
                        setState(() {
                          _catalog = next;
                          _state = _loadState();
                          _weak = _loadWeak();
                        });
                      },
                      child: Text(localized(context, 'Retry', 'Yeniden dene')),
                    ),
                  ],
                ),
              );
            }
            if (!catalogSnap.hasData) {
              return const Center(child: OstinatoBusy());
            }
            final catalog = catalogSnap.data!;
            return FutureBuilder<_Progress>(
              future: _state,
              builder: (context, snap) {
                // A reload keeps the previous data on screen (no flash).
                if (snap.connectionState != ConnectionState.done &&
                    !snap.hasData) {
                  return const Center(child: OstinatoBusy());
                }
                final (records, checks) =
                    snap.data ??
                    (
                      const <String, V1PracticeRecord>{},
                      const <String, V1LessonCheck>{},
                    );
                final state = V1CourseState(
                  catalog,
                  records,
                  checks,
                  startedTests: _startedTests,
                );
                final next = state.startNext;
                final nextUnit = next?.unitId;
                if (nextUnit != null) _expanded.add(nextUnit);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    OstinatoSpace.lg,
                    OstinatoSpace.smPlus,
                    OstinatoSpace.lg,
                    OstinatoSpace.xl,
                  ),
                  children: [
                    TextRow(
                      children: [
                        GlassIconButton(
                          icon: '‹',
                          semanticLabel: localized(context, 'Back', 'Geri'),
                          onTap: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: OstinatoSpace.md),
                        Expanded(
                          child: Text(
                            uiText(
                              context,
                              V1CourseCopy.titleOf(widget.course),
                            ),
                            style: hankenText(
                              size: OstinatoType.titlePlus,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    Text(
                      uiText(
                        context,
                        V1CourseCopy.introOf(widget.course),
                        values: V1CourseCopy.introValues(catalog),
                      ),
                      style: hankenText(size: OstinatoType.small, height: 1.45),
                    ),
                    if (snap.hasError)
                      Text(
                        localized(
                          context,
                          'Progress unknown',
                          'İlerleme bilinmiyor',
                        ),
                        style: monoText(color: palette.warnInk),
                      ),
                    if (widget.paidFeaturesAvailable &&
                        v1FreeLevel(widget.course) != null) ...[
                      const SizedBox(height: OstinatoSpace.sm),
                      Text(
                        uiText(
                          context,
                          V1PaywallCopy.freeScope,
                          values: {'v0': v1FreeLevel(widget.course)},
                        ),
                        key: const Key('v1-course-free-scope'),
                        style: monoText(size: OstinatoType.caption),
                      ),
                    ],
                    const SizedBox(height: OstinatoSpace.md),
                    _setupCard(context),
                    const SizedBox(height: OstinatoSpace.sm),
                    FutureBuilder<_WeakCard>(
                      // Another account: never the old one's card or notice.
                      key: ValueKey(('ear-weak', _accountId)),
                      future: _weak,
                      builder: (context, weakSnap) {
                        final points =
                            weakSnap.data?.$1 ?? const <EarWeakPoint>[];
                        final file = weakSnap.data?.$3;
                        final notice = file == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(
                                  bottom: OstinatoSpace.sm,
                                ),
                                child: EarWeakPointsNotice(copy: file),
                              );
                        if (points.isEmpty) return notice;
                        final card = Padding(
                          padding: const EdgeInsets.only(
                            bottom: OstinatoSpace.sm,
                          ),
                          child: EarWeakPointsCard(
                            points: points,
                            dueLessonIds: weakSnap.data!.$2,
                            titleOf: (id) =>
                                catalog.lesson(id)?.lesson.title.of(context) ??
                                id,
                            onPractice: (id) {
                              final lesson = catalog.lesson(id);
                              if (lesson != null) {
                                unawaited(_open(catalog, lesson));
                              }
                            },
                          ),
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [notice, card],
                        );
                      },
                    ),
                    if (catalog.lessons.isEmpty)
                      Text(
                        localized(
                          context,
                          'No lessons in this version.',
                          'Bu sürümde ders yok.',
                        ),
                      ),
                    for (final level in catalog.levels) ...[
                      _levelHeader(context, state, level),
                      for (final unit in level.units)
                        _unit(
                          context,
                          state,
                          unit,
                          unit.id == nextUnit,
                          next?.id,
                        ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _levelHeader(
    BuildContext context,
    V1CourseState state,
    V1CourseLevel level,
  ) {
    var done = 0, total = 0, own = 0;
    for (final u in level.units) {
      final (d, t) = state.unitProgress(u);
      done += d;
      total += t;
      own += state.ownCount(u);
    }
    return Padding(
      key: Key('v1-course-level-${level.level}'),
      padding: const EdgeInsets.fromLTRB(
        OstinatoSpace.xs,
        OstinatoSpace.lgPlus,
        OstinatoSpace.xs,
        OstinatoSpace.sm,
      ),
      child: TextRow(
        children: [
          Expanded(
            child: Text(
              uiText(
                context,
                V1CourseCopy.levelTitle,
                values: {'v0': level.level},
              ),
              style: hankenText(
                size: OstinatoType.leadPlus,
                weight: FontWeight.w600,
              ),
            ),
          ),
          // Two short lines: beside the title there is no room for one.
          Flexible(
            child: Column(
              crossAxisAlignment: hugeText(context)
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                Text(
                  uiText(
                    context,
                    V1CourseCopy.levelProgress,
                    values: {'v0': done, 'v1': total},
                  ),
                  textAlign: TextAlign.end,
                  style: monoText(size: OstinatoType.caption),
                ),
                if (own > 0)
                  Text(
                    uiText(context, V1CourseCopy.ownCount, values: {'v0': own}),
                    key: Key('v1-course-level-own-${level.level}'),
                    textAlign: TextAlign.end,
                    style: monoText(size: OstinatoType.caption),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _unitTitle(BuildContext context, V1CourseUnit u) {
    final module = u.module;
    if (module == null) {
      return uiText(
        context,
        switch (u.track) {
          'a' => V1CourseCopy.levelTestAcoustic,
          'b' => V1CourseCopy.levelTestElectric,
          _ => V1CourseCopy.levelTest,
        },
        values: {'v0': u.level},
      );
    }
    return uiText(
      context,
      switch (u.track) {
        'a' => V1CourseCopy.trackAcoustic,
        'b' => V1CourseCopy.trackElectric,
        _ => V1CourseCopy.moduleTitle,
      },
      values: {'v0': '$module${u.track?.toUpperCase() ?? ''}'},
    );
  }

  Widget _unit(
    BuildContext context,
    V1CourseState state,
    V1CourseUnit unit,
    bool expanded,
    String? nextId,
  ) {
    final palette = OstinatoPalette.of(context);
    final open = state.units[unit.id] ?? V1UnitOpen.locked;
    final (done, total) = state.unitProgress(unit);
    final values = {'v0': done, 'v1': total};
    final own = state.ownCount(unit);
    final line = switch (open) {
      V1UnitOpen.locked => uiText(context, V1CourseCopy.unitLocked),
      V1UnitOpen.openNotMeasured => uiText(
        context,
        V1CourseCopy.unitNotMeasured,
        values: values,
      ),
      V1UnitOpen.open || V1UnitOpen.openEarlierProgress => uiText(
        context,
        V1CourseCopy.unitOpen,
        values: values,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          // Halka yalnız modül BAŞLIĞINI sarar; içindeki ders odaklıyken
          // modül halkası yanmaz (iç içe iki halka yok).
          child: _UnitTile(
            key: PageStorageKey('v1-course-unit-${unit.id}'),
            initiallyExpanded: expanded || _expanded.contains(unit.id),
            onExpansionChanged: (open) =>
                open ? _expanded.add(unit.id) : _expanded.remove(unit.id),
            leading: Icon(
              open == V1UnitOpen.locked
                  ? Icons.lock_outline
                  : done == total
                  ? (own > 0 ? Icons.task_alt : Icons.check_circle)
                  : Icons.menu_book_outlined,
            ),
            title: Text(
              _unitTitle(context, unit),
              key: Key('v1-course-unit-${unit.id}'),
            ),
            subtitle: Text(
              own == 0
                  ? line
                  : '$line · ${uiText(context, V1CourseCopy.ownCount, values: {'v0': own})}',
              key: Key('v1-course-unit-status-${unit.id}'),
              style: monoText(
                color: open == V1UnitOpen.openNotMeasured
                    ? palette.warnInk
                    : null,
              ),
            ),
            children: [
              if (open == V1UnitOpen.openNotMeasured)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    OstinatoSpace.lg,
                    0,
                    OstinatoSpace.lg,
                    OstinatoSpace.sm,
                  ),
                  child: Text(
                    uiText(
                      context,
                      state.openedByAnswers(unit)
                          ? V1CourseCopy.answeredNote
                          : V1CourseCopy.notMeasuredNote,
                    ),
                    key: Key('v1-course-unit-note-${unit.id}'),
                    style: hankenText(
                      size: OstinatoType.captionPlus,
                      color: palette.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
            lessons: () => [
              for (final lesson in unit.lessons)
                _tile(context, state, lesson, isNext: lesson.id == nextId),
            ],
          ),
        ),
      ),
    );
  }

  UiCopy _chip(V1CourseLesson lesson) => switch (lesson.availability) {
    V1LessonAvailability.measured => V1CourseCopy.chipMeasured,
    V1LessonAvailability.tuner => V1CourseCopy.chipTuner,
    V1LessonAvailability.selfCheck => V1CourseCopy.chipSelfCheck,
    V1LessonAvailability.selfCheckLesson => V1CourseCopy.chipSelfCheckLesson,
    V1LessonAvailability.camera => switch (v1CameraLessons[lesson.id]?.part) {
      CameraPart.trunkHint => CameraLessonCopy.chipHint,
      CameraPart.mirror => CameraLessonCopy.mirrorChip,
      null => V1CourseCopy.chipCamera,
    },
    V1LessonAvailability.drillSoon =>
      lesson.drillReady &&
              !RustDrills.shared.closes(lesson.lesson.practice.anyDrill)
          ? V1CourseCopy.chipDrillReady
          : V1CourseCopy.chipDrill,
    V1LessonAvailability.held =>
      lesson.hasTestFlow
          ? TestFlowCopy.title
          : lesson.drillReady
          ? V1CourseCopy.chipDrillReady
          : V1CourseCopy.chipHeld,
  };

  String _status(
    BuildContext context,
    V1CourseLesson lesson,
    V1LessonStatus status,
    V1PracticeRecord? record,
  ) {
    final target = lesson.lesson.practice.tempo?.target;
    return switch (status) {
      V1LessonStatus.completed => lesson.lesson.tempoSign(
        localized(
          context,
          'MEASURED · COMPLETED · ♩={v0}',
          'ÖLÇÜLDÜ · TAMAMLANDI · ♩={v0}',
          values: {'v0': record?.completedBpm ?? 0},
        ),
      ),
      V1LessonStatus.passed =>
        target == null
            ? lesson.lesson.tempoSign(
                localized(
                  context,
                  'MEASURED · PASSED · ♩={v0}',
                  'ÖLÇÜLDÜ · GEÇİLDİ · ♩={v0}',
                  values: {'v0': record?.passedBpm ?? 0},
                ),
              )
            : lesson.lesson.tempoSign(
                localized(
                  context,
                  'MEASURED · PASSED · ♩={v0} · completes at ♩={v1}',
                  'ÖLÇÜLDÜ · GEÇİLDİ · ♩={v0} · ♩={v1} ile tamamlanır',
                  values: {'v0': record?.passedBpm ?? 0, 'v1': target},
                ),
              ),
      V1LessonStatus.played => localized(
        context,
        'TRIED ×{v0}',
        'DENENDİ ×{v0}',
        values: {'v0': record?.runs ?? 0},
      ),
      V1LessonStatus.open => localized(context, 'OPEN', 'AÇIK'),
      V1LessonStatus.locked => uiText(context, V1CourseCopy.statusLocked),
      V1LessonStatus.tuned => uiText(context, V1CourseCopy.statusTuned),
      V1LessonStatus.selfReported => uiText(
        context,
        V1CourseCopy.statusSelfReported,
      ),
      V1LessonStatus.drillPassed => uiText(context, DrillCopy.statusPassed),
      V1LessonStatus.testPassed => switch (lesson.requiredParts) {
        (measured: 0, answered: _) => uiText(
          context,
          TestFlowCopy.statusPassedAnswers,
        ),
        (:final measured, :final answered) => uiText(
          context,
          TestFlowCopy.statusPassedCounts,
          values: {'v0': measured, 'v1': answered},
        ),
      },
      V1LessonStatus.repeatWithMeasurement => uiText(
        context,
        V1CourseCopy.statusRepeat,
      ),
      V1LessonStatus.held => uiText(context, V1CourseCopy.statusHeld),
      V1LessonStatus.heldSelfReported => uiText(
        context,
        V1CourseCopy.statusHeldSelfReported,
      ),
    };
  }

  Widget _tile(
    BuildContext context,
    V1CourseState state,
    V1CourseLesson lesson, {
    bool isNext = false,
  }) {
    final palette = OstinatoPalette.of(context);
    final record = state.records[lesson.id];
    final status = state.status(lesson);
    final open = state.isOpen(lesson.id);
    final paid = !isFreeV1Lesson(
      lesson.id,
      paidFeaturesAvailable: widget.paidFeaturesAvailable,
    );
    // A paid lesson in a module that is not open yet still opens the
    // membership page, so the paid scope is reachable before the checkpoints
    // (App Review); after that the module gate applies as usual.
    final previewPaid = !open && paid;
    return FocusRing(
      borderRadius: _tileRadius,
      child: textTile(
        context,
        key: Key('v1-practice-${lesson.id}'),
        enabled: open || previewPaid,
        leading: Icon(switch (status) {
          // Answers only: not the check mark of a measurement.
          V1LessonStatus.testPassed when lesson.requiredParts.measured == 0 =>
            Icons.fact_check_outlined,
          V1LessonStatus.completed ||
          V1LessonStatus.tuned ||
          V1LessonStatus.testPassed => Icons.check_circle,
          V1LessonStatus.passed => Icons.check_circle_outline,
          V1LessonStatus.drillPassed => Icons.fact_check_outlined,
          V1LessonStatus.selfReported ||
          V1LessonStatus.heldSelfReported => Icons.task_alt,
          V1LessonStatus.locked => Icons.lock_outline,
          V1LessonStatus.held => Icons.pause_circle_outline,
          _ =>
            lesson.availability == V1LessonAvailability.measured
                ? Icons.play_circle_outline
                : Icons.menu_book_outlined,
        }),
        title: Text(lesson.lesson.title.of(context)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              uiText(context, _chip(lesson)),
              key: Key('v1-course-chip-${lesson.id}'),
              style: hankenText(
                size: OstinatoType.caption,
                color: lesson.availability == V1LessonAvailability.measured
                    ? palette.success
                    : palette.textMuted,
              ),
            ),
            Text(
              _status(context, lesson, status, record),
              key: Key('v1-course-status-${lesson.id}'),
              style: monoText(),
            ),
          ],
        ),
        // The suggested next lesson ("Start next lesson" rule); the others in
        // an open module stay tappable. A paid lesson also carries its
        // membership mark.
        wordsAtEnd: true,
        trailing: switch ((isNext, paid)) {
          (true, true) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _nextChip(context, lesson),
              const SizedBox(height: OstinatoSpace.xs),
              _membershipMark(context, lesson.id),
            ],
          ),
          (true, false) => _nextChip(context, lesson),
          (false, true) => _membershipMark(context, lesson.id),
          (false, false) => null,
        },
        onTap: open
            ? () => unawaited(_open(state.catalog, lesson))
            : previewPaid
            ? () => unawaited(_previewPaid(lesson))
            : null,
      ),
    );
  }

  /// Closed paid lesson: the paid-access guard first (sign-in, membership
  /// page); a member then hears why the lesson is still closed.
  Future<void> _previewPaid(V1CourseLesson lesson) async {
    if (!await _admit(lesson.id) || !mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(uiText(context, V1CourseCopy.unitLocked))),
    );
  }

  /// Small mark on a lesson that needs a membership to open.
  Widget _membershipMark(BuildContext context, String id) {
    final palette = OstinatoPalette.of(context);
    return Row(
      key: Key('v1-course-paid-$id'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.lock_outline, size: 15, color: palette.textMuted),
        const SizedBox(width: OstinatoSpace.hairPlus),
        Text(
          uiText(context, V1PaywallCopy.membershipMark),
          style: monoText(size: OstinatoType.caption, color: palette.textMuted),
        ),
      ],
    );
  }

  Widget _nextChip(BuildContext context, V1CourseLesson lesson) {
    final palette = OstinatoPalette.of(context);
    return Semantics(
      label: uiText(context, V1CourseCopy.nextChipSemantics),
      child: ExcludeSemantics(
        child: Container(
          key: Key('v1-course-next-${lesson.id}'),
          padding: const EdgeInsets.symmetric(
            horizontal: OstinatoSpace.smPlus,
            vertical: OstinatoSpace.xs,
          ),
          decoration: BoxDecoration(
            // The hue's chip/ink pair (contrast-checked in both themes).
            color: palette.guitar.chip,
            border: Border.all(color: palette.guitar.ink),
            borderRadius: BorderRadius.circular(OstinatoRadius.pill),
          ),
          child: Text(
            uiText(context, V1CourseCopy.nextChip),
            style: hankenText(
              size: OstinatoType.caption,
              weight: FontWeight.w600,
              color: palette.guitar.ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _setupCard(BuildContext context) => FutureBuilder<SetupProfile>(
    future: _profile,
    builder: (context, snap) {
      final p = snap.data;
      final latency = p?.latencyFor(p.lastRoute);
      final line = p == null || !p.visited
          ? localized(
              context,
              'Placement, room, latency and tuning — about two minutes.',
              'Yerleşim, oda, gecikme ve akort — yaklaşık iki dakika.',
            )
          : latency == null
          ? localized(
              context,
              'Latency not measured on this output: timing is limited until you calibrate.',
              'Bu çıkışta gecikme ölçülmedi: kalibrasyona kadar zamanlama sınırlı gösterilir.',
            )
          : localized(
              context,
              'Latency {v0} ms ({v1}); timing is shown.',
              'Gecikme {v0} ms ({v1}); zamanlama gösterilir.',
              values: {
                'v0': (latency.roundTripUs / 1000).round(),
                'v1': switch (p.lastRoute!) {
                  CalibrationRoute.speaker => localized(
                    context,
                    'speaker',
                    'hoparlör',
                  ),
                  CalibrationRoute.wiredHeadset => localized(
                    context,
                    'wired headphones',
                    'kablolu kulaklık',
                  ),
                  CalibrationRoute.bluetooth => localized(
                    context,
                    'Bluetooth',
                    'Bluetooth',
                  ),
                },
              },
            );
      return GlassCard(
        padding: EdgeInsets.zero,
        child: FocusRing(
          borderRadius: _tileRadius,
          child: textTile(
            context,
            key: const Key('v1-practice-setup'),
            leading: const Icon(Icons.tune),
            title: Text(localized(context, 'Setup', 'Kurulum')),
            subtitle: Text(line, key: const Key('v1-practice-setup-status')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => unawaited(_openSetup()),
          ),
        ),
      );
    },
  );
}

/// Modül kartı: açılır başlık + dersler. [FocusRing] yalnız BAŞLIĞI sarar;
/// gövdedeki ders odaklıyken modül halkası yanmaz (`ExpansionTile` başlığı
/// dışarıdan sarılamadığı için aynı davranış burada kurulur).
class _UnitTile extends StatefulWidget {
  const _UnitTile({
    super.key,
    required this.initiallyExpanded,
    required this.onExpansionChanged,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.children,
    required this.lessons,
  });

  final bool initiallyExpanded;
  final ValueChanged<bool> onExpansionChanged;
  final Widget leading;
  final Widget title;
  final Widget subtitle;
  final List<Widget> children;

  /// The lesson rows under [children], built only while the module is open.
  final List<Widget> Function() lessons;

  @override
  State<_UnitTile> createState() => _UnitTileState();
}

class _UnitTileState extends State<_UnitTile> {
  late bool _open = widget.initiallyExpanded;

  @override
  void initState() {
    super.initState();
    // ExpansionTile ile aynı: kullanıcının seçimi PageStorage'dan okunur.
    final saved = PageStorage.maybeOf(context)?.readState(context);
    if (saved is bool) _open = saved;
  }

  void _toggle() {
    setState(() => _open = !_open);
    PageStorage.maybeOf(context)?.writeState(context, _open);
    widget.onExpansionChanged(_open);
  }

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    // ExpansionTile ile aynı: açıkken başlık ve ikonlar primary renk.
    final accent = _open ? Theme.of(context).colorScheme.primary : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FocusRing(
          borderRadius: _tileRadius,
          child: Semantics(
            expanded: _open,
            onTapHint: _open
                ? loc.expandedIconTapHint
                : loc.collapsedIconTapHint,
            child: textTile(
              context,
              textColor: accent,
              iconColor: accent,
              leading: widget.leading,
              title: widget.title,
              subtitle: widget.subtitle,
              trailing: AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: motionDuration(context, OstinatoMotion.base),
                child: const Icon(Icons.expand_more),
              ),
              onTap: _toggle,
            ),
          ),
        ),
        if (_open) Column(children: [...widget.children, ...widget.lessons()]),
      ],
    );
  }
}
