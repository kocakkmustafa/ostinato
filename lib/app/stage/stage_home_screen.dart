import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:motion_account/motion_account.dart'
    show MotionAccountLocalizations, MotionAccountString;

import '../account_connection.dart';
import '../age_question_host.dart';
import '../app_theme.dart';
import '../content.dart' show Discipline;
import '../course_access.dart';
import '../curriculum/v1_lesson.dart' show V1Lesson;
import '../design/app_scope.dart' show ContentRepositoryScope;
import '../design/busy.dart';
import '../design/glass_layer.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart' show FocusRing;
import '../ostinato_release_policy.dart';
import '../pieces/piece_library_screen.dart';
import '../membership_recheck.dart';
import '../membership_resume.dart';
import '../practice/loop/practice_result_screen.dart';
import '../practice/loop/practice_loop_result_flow.dart';
import '../practice/loop/metronome_beat_view.dart';
import '../practice/loop/practice_loop_mirror_card.dart'
    show MirrorCameraFactory;
import '../practice/loop/practice_loop_screen.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/practice_score.dart';
import '../practice/loop/practice_transport.dart';
import '../practice/loop/practice_session_controller.dart';
import '../practice/loop/reference_listen.dart';
import '../practice/loop/v1_course_catalog.dart';
import '../practice/loop/v1_practice_catalog.dart';
import '../practice/loop/v1_practice_list_screen.dart';
import '../practice/loop/way_back.dart';
import '../recommended_update.dart' show RecommendedUpdateBanner;
import '../retention/retention_copy.dart';
import '../retention/weekly_goal.dart';
import '../retention/weekly_goal_store.dart';
import '../tuner/tuner_screen.dart' as tuner;
import '../practice/setup/setup_profile_store.dart';
import '../ui_copy.dart';
import '../audio/mic_permission_gate.dart';
import '../practice/practice_audio_input.dart' show PracticeStartHost;
import '../practice/setup/setup_wizard_screen.dart';
import '../screens/instrument_screen.dart';
import '../screens/library_screen.dart';
import '../screens/settings_copy.dart';
import '../screens/settings_screen.dart';
import '../tuner/session_tuning_gate.dart';
import '../tuner/tunings.dart';
import 'device_layer.dart';
import 'ghost_policy.dart';
import 'ghost_store.dart';
import 'listening_off_store.dart';
import 'next_day_repeat.dart';
import 'next_day_repeat_screen.dart';
import 'other_practice_layer.dart';

import 'package:permission_handler/permission_handler.dart'
    show PermissionStatus, PermissionStatusGetters, openAppSettings;

import 'path_layer.dart';
import 'path_summary.dart';
import 'stage_body_fit.dart';
import 'stage_copy.dart';
import 'stage_layer_chrome.dart';
import 'stage_layers.dart';
import 'stage_metronome.dart';
import 'stage_suggestion.dart';
import 'tool_shelf.dart';

/// How long the stage waits for the membership check.
const Duration stagePaidCheckTimeout = Duration(seconds: 4);

/// How long the stage waits for its data (records, checks, membership) before
/// it gives up and offers "Try again" (05h2). Local reads take milliseconds.
const Duration stageLoadTimeout = Duration(seconds: 10);

/// How long a result waits to learn whether a next lesson follows (O2-072).
const Duration stageNextLessonTimeout = Duration(seconds: 1);

/// The three handles of the stage (04-design.md section 5.1).
enum StageHandle { another, path, setup }

/// Builds a layer's content. Layer content and the layer manager are
/// OST-UX-05c; 05b only gives the hook (default null = no layer opens).
typedef StageLayerBuilder =
    Widget Function(
      BuildContext context,
      StageHandle handle,
      VoidCallback close,
    );

/// OST-UX-05b: the stage shell (ADR-UX-001 K1), the root of the app after the
/// welcome (O2-072). It shows the lesson the learner
/// continues (`V1CourseState.next`; else the first measured one), embeds the
/// existing practice screen (one "Play"), three text-labelled handles, an
/// opaque tool shelf and, while playing, the pinned opaque metronome.
///
/// While a run is going the handles are gone, nothing can open (the glass
/// budget is told `playing`) and the screen never stops on an error: the
/// practice screen shows its own failure line.
class StageHomeScreen extends StatefulWidget {
  const StageHomeScreen({
    super.key,
    this.catalog,
    this.progressFactory,
    this.checksFactory,
    this.controllerFactory,
    this.setupStore,
    this.paidFeaturesAvailable = ostinatoPaidFeaturesAvailable,
    this.paidAccessCheck,
    this.paidCheckTimeout = stagePaidCheckTimeout,
    this.onHandle,
    this.layerBuilder,
    this.budget,
    this.seed,
    this.layerManager,
    this.earScreenBuilder,
    this.tunerOpener,
    this.weeklyGoalLoader,
    this.weeklyGoalRecorder,
    this.micStatus,
    this.appSettingsOpener,
    this.listeningOffStore,
    this.setupOpener,
    this.settingsOpener,
    this.accountOpener,
    this.ghostStore,
    this.ghostStoreFactory,
    this.mirrorCamera,
    this.openLibraryOnStart = false,
    this.now = DateTime.now,
  });

  /// O2-079: decides whether the bar of an earlier day is due.
  final DateTime Function() now;

  /// O2-072: the "Home has changed" page's "Open the library": the library
  /// opens over the stage, so back leads to the stage.
  final bool openLibraryOnStart;

  /// O2-064: the practice screen's camera mirror card, the same one as in
  /// plain practice. Tests inject the camera.
  final MirrorCameraFactory? mirrorCamera;

  // OST-UX-05g: the local store of the Ghost (Help). Null store = the
  // account's own file; tests inject one (or a per-account factory).
  final GhostStore? ghostStore;
  final GhostStore Function(String? accountUserId)? ghostStoreFactory;

  // 05f seams (null = the real thing).
  final Future<PermissionStatus> Function()? micStatus;
  final Future<bool> Function()? appSettingsOpener;
  final ListeningOffStore? listeningOffStore;
  final Future<void> Function(BuildContext context)? setupOpener;
  final Future<void> Function(BuildContext context)? settingsOpener;
  final Future<void> Function(BuildContext context)? accountOpener;

  /// Which layer is open (null = the stage owns one). Tests drive it.
  final StageLayerManager? layerManager;

  /// The ear-training course screen (null = the course list, as on the old
  /// root).
  final WidgetBuilder? earScreenBuilder;

  /// Reads the weekly goal for the history (null = the account's own
  /// `WeeklyGoalStore`). A failure only hides that one line.
  final Future<WeeklyGoalStatus?> Function()? weeklyGoalLoader;

  /// Records a finished run toward the weekly goal and streak (null = the
  /// account's own `WeeklyGoalStore`). Tests inject one.
  final PracticeSessionRecorder Function(String? accountUserId)?
  weeklyGoalRecorder;

  /// Opens the tuner full screen (null = `openTuner`).
  final Future<void> Function(BuildContext context)? tunerOpener;

  /// Tests pass a catalog; production loads the bundled lessons.
  final V1CourseCatalog? catalog;
  final V1PracticeProgress Function(String? accountUserId)? progressFactory;
  final V1LessonChecks Function(String? accountUserId)? checksFactory;

  /// Forwarded to the practice screen (tests inject a fake channel).
  final PracticeSessionController Function(
    PracticeScore score,
    PracticeTempo tempo,
    PassCriteria criteria,
  )?
  controllerFactory;
  final SetupProfileStore? setupStore;
  final bool paidFeaturesAvailable;

  /// Side-effect free: does the signed-in account hold a membership? Null =
  /// the account's own check; none wired = treated as not a member.
  final Future<bool> Function()? paidAccessCheck;

  /// A check that hangs counts as "not a member" (fail closed): the stage
  /// falls back to the free lesson instead of waiting on the skeleton.
  final Duration paidCheckTimeout;
  final int? seed;

  /// A handle was tapped (default no-op). A host may push an exit screen
  /// here; back returns to the stage.
  final void Function(BuildContext context, StageHandle handle)? onHandle;

  /// Layer content for a handle (05c); null = the handle opens no layer.
  final StageLayerBuilder? layerBuilder;

  /// Glass budget; the stage feeds it `playing`. Null = the stage owns one.
  final GlassLayerBudget? budget;

  @override
  State<StageHomeScreen> createState() => _StageHomeScreenState();
}

/// The result of a stage read. A failed / timed-out read is `null` (the
/// "could not load" state, with a retry); a read that WORKED but found no
/// measured, admitted lesson is a [_StageLoad] without [data] (never the
/// error text, never a retry: nothing failed).
class _StageLoad {
  const _StageLoad(this.data, {this.memberUnknown = false});
  final _StageData? data;

  /// The membership could not be asked: a free lesson was picked for safety.
  final bool memberUnknown;
}

class _StageData {
  const _StageData(
    this.catalog,
    this.lesson,
    this.hasRecords,
    this.unit,
    this.miss,
    this.nextId, {
    required this.state,
    required this.done,
    required this.opensModule,
  });
  final V1CourseCatalog catalog;
  final V1CourseState state;
  final V1CourseLesson lesson;

  /// The lesson has been passed: it is here to be played again.
  final bool done;

  /// A measured pass of the lesson opens a module that is closed now.
  final bool opensModule;
  final bool hasRecords;
  final V1CourseUnit? unit;

  /// What the run before mostly missed (from the stored records).
  final StageMissKind miss;
  final String? nextId;
}

class _StageHomeScreenState extends State<StageHomeScreen>
    with WidgetsBindingObserver {
  late final GlassLayerBudget _ownBudget = GlassLayerBudget();
  GlassLayerBudget get _budget => widget.budget ?? _ownBudget;
  final ReferenceListenController _listen = ReferenceListenController();
  late final StageMetronome _metronome = StageMetronome(
    _listen,
    () => ReferenceRoutePort.of(context),
  );

  Future<bool> Function()? _paidCheck;
  bool _tuningSeen = false;

  // 05f: the microphone was refused on the last start -> "Listening is off".
  bool _micOff = false;
  // The failure the last notification carried (the mode is entered on the
  // TRANSITION to 'permission', so a later unrelated notification does not
  // bring it back after the learner allowed the microphone).
  String? _lastFailure;
  // null = not read yet (the link stays hidden until the store answers).
  bool? _hintMuted;
  ListeningOffStore? _ownOffStore;
  ListeningOffStore get _offStore =>
      widget.listeningOffStore ?? (_ownOffStore ??= FileListeningOffStore());
  String? _accountId;
  bool _inited = false;
  V1PracticeProgress? _progress;
  V1LessonChecks? _checks;
  Future<_StageLoad?>? _data;

  /// O2-072: a newer read than [_data] (after the library, a lesson list or
  /// Settings). It replaces what is shown in place, without the loading state.
  _StageLoad? _fresh;

  /// O2-072: from the end of a run until its result is closed. The lesson and
  /// its result belong together until then.
  bool _inResult = false;

  /// What follows the lesson just passed; shown when its result is closed.
  _StageLoad? _upNext;

  /// Something newer waits to be read (it could not be shown during a run).
  bool _owed = false;
  int _refreshTurn = 0;

  /// A [_refresh] waits for its answer.
  bool _refreshing = false;

  /// The result of a passed run waits for [_findNext]: nothing opens now.
  bool _finding = false;

  /// The last sound answer of this account was "a member". Only used to find
  /// the next lesson without a wait; Play asks again.
  bool _memberSeen = false;
  int _membershipReturns = 0;

  /// The handle whose layer gave way to a page: it gets the focus back.
  StageHandle? _leftFrom;

  PracticeSessionController? _pc;
  bool _playing = false;

  /// OST-UX-05g3: the Recalling 3 s preview is on, or the camera mirror opens
  /// or is open (O2-064); it locks the stage like a run (shelf, handles, help,
  /// lesson change) until it ends or is cancelled.
  bool _previewLock = false;
  bool get _busy => _playing || _previewLock;

  /// O2-057: Play was tapped and the run is not there yet.
  final _startUnderWay = ValueNotifier<bool>(false);

  /// The lesson shown must not be replaced now: a run (also one paused by a
  /// call or an app switch, which can go on), a preview or an open result.
  bool get _occupied =>
      _busy || _inResult || _pc?.phase == PracticePhase.paused;

  void _onPreview(bool v) {
    if (!mounted || v == _previewLock) return;
    _budget.playing = v || _playing;
    _layers.locked = v || _playing;
    setState(() {
      _previewLock = v;
      if (v) {
        _shelfOpen = false;
        _helpOpen = false;
        _notice = false;
      }
    });
  }

  bool _shelfOpen = false;
  final GlobalKey _shelfKey = GlobalKey();

  // OST-UX-05g: the help (Ghost) level, kept in its own store. Only exists
  // while the flag is open.
  bool _helpOpen = false;
  GhostState _ghost = const GhostState();

  /// False until the store's first read ends: until then the practice
  /// screen gets no level (as without the flag), never a guessed one.
  bool _ghostLoaded = false;
  GhostStore? _ghostStore;
  Future<void>? _ghostReady;
  V1CourseCatalog? _ghostCatalog;
  bool _pinned = false;
  bool _notice = false;

  /// O2-087: the account's saved progress is a newer app's file / was damaged
  /// and set aside ([_noteFiles]).
  bool _newerFile = false, _damagedFile = false;

  /// O2-087-T2: the same for a damaged weekly-goal file ([_noteWeekly]).
  bool _damagedWeekly = false;
  bool _startUnverified = false;

  /// O2-059: nobody could say whether this account is a member. The stage says
  /// so and asks again by itself ([MembershipRecheck]).
  bool get _memberUnchecked => _recheck.wanted;
  late final MembershipRecheck _recheck;

  /// Play was tapped and the run has not begun yet.
  bool _startWaits = false;
  ValueListenable<int>? _opened;
  late final StageLayerManager _ownLayers = StageLayerManager();
  StageLayerManager get _layers => widget.layerManager ?? _ownLayers;
  final Map<StageHandle, FocusNode> _handleFocus = <StageHandle, FocusNode>{
    for (final h in StageHandle.values)
      h: FocusNode(debugLabel: 'handle-${h.name}'),
  };
  final FocusScopeNode _layerScope = FocusScopeNode(debugLabel: 'stage-layer');
  final FocusNode _closeFocus = FocusNode(debugLabel: 'stage-layer-close');
  StageLayer? _lastTop;
  // What the stored records say after a run of this session (05d ek B/E):
  // the same `missFromRecord` rule as a fresh open, read from the store.
  StageMissKind? _sessionMiss;
  bool _ranThisSession = false;

  /// Play was tapped on the lesson shown now (also while its start still waits
  /// for the membership or the microphone question, or is paused).
  bool _startedHere = false;

  /// The lesson on the stage now (null: loading, failed or none).
  String? _shownLessonId;
  int _epoch = 0;

  static StageHandle _handleOf(StageLayer l) => switch (l) {
    StageLayer.other => StageHandle.another,
    StageLayer.path => StageHandle.path,
    StageLayer.setup => StageHandle.setup,
  };

  @override
  void initState() {
    super.initState();
    _layers.addListener(_onLayers);
    WidgetsBinding.instance.addObserver(this);
    _recheck = MembershipRecheck(_askMemberAgain);
    _listen.addListener(_afterListening);
    progressMerged.addListener(_afterMerge);
    unawaited(_readMuted());
    if (widget.openLibraryOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openLibrary());
      });
    }
  }

  Future<void> _readMuted() async {
    var muted = false;
    try {
      muted = await _offStore.settingsHintMuted();
    } on Object {
      muted = false;
    }
    if (!mounted) return;
    setState(() => _hintMuted = muted);
  }

  /// Bumped on every account change: a read (or a counted run) that finishes
  /// after the account changed must not touch the new account's state.
  int _ghostEpoch = 0;

  Future<void> _readGhost(GhostStore store, int epoch) async {
    final g = await store.load();
    if (!mounted || epoch != _ghostEpoch) return;
    setState(() {
      _ghost = g;
      _ghostLoaded = true;
    });
  }

  /// Settings were within reach: "Reset lesson progress" also clears the bar
  /// that comes back.
  Future<void> _rereadGhost() async {
    if (_ghostStore case final store? when mounted) {
      await _readGhost(store, _ghostEpoch);
    }
  }

  bool _isRhythmOnly(String lessonId) {
    final catalog = _ghostCatalog;
    if (catalog == null) return false;
    for (final u in catalog.units) {
      for (final l in u.lessons) {
        if (l.lesson.id == lessonId) {
          return V1PracticeCatalog.scoreOf(l.lesson)?.isRhythmOnly ?? false;
        }
      }
    }
    return false;
  }

  /// A run finished on the stage (H-8/2): it counts toward the weekly goal
  /// and the streak exactly as a library run does
  /// (`guitar_practice_cards.dart`; the rules live in `WeeklyGoalStore`), and
  /// then the Ghost counts it.
  Future<void> _onSessionFinished(PracticeSessionFinished e) async {
    _inResult = true;
    _recordWeekly(
      e,
      e.course == 'ear' ? PracticeCourse.ear : PracticeCourse.guitar,
    );
    await _ghostAfterRun(e);
  }

  /// One recorder call per finished run. A failed write (thrown at once or
  /// later) never reaches the stage, the Ghost or the result screen.
  void _recordWeekly(PracticeSessionFinished e, PracticeCourse course) {
    try {
      final id = _accountId;
      final recorder =
          widget.weeklyGoalRecorder?.call(id) ??
          WeeklyGoalStore(accountUserId: id);
      recorder
          .recordPracticeSession(
            MeasuredPracticeSession(
              course: course,
              activeDuration: e.activeDuration,
              heardEvents: e.heardEvents,
              lessonId: e.lessonId,
            ),
          )
          .then<void>((_) => _noteWeekly(recorder, id), onError: (_) {});
    } on Object {
      // A failed weekly write only loses that one count.
    }
  }

  /// O2-087-T2: tells once that this account's damaged weekly-goal file was
  /// set aside, until a run starts. Called after every read of the file.
  void _noteWeekly(Object? store, String? id) {
    if (!mounted || id != _accountId || store is! V1ProgressFileState) return;
    _weeklyFile = store;
    if (_onTop && store.takeSetAside()) setState(() => _damagedWeekly = true);
  }

  /// The stage lives on under other screens (a run from the lesson list ends
  /// there); what a file has to say waits until the stage is seen again.
  bool _onTop = true;
  V1ProgressFileState? _weeklyFile;

  /// The last whole read found a lesson: the stage has a place for a notice.
  bool _hasLesson = false;

  void _noteOnTop() {
    final before = _onTop;
    _onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (!_onTop || before || !_hasLesson) return;
    final id = _accountId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _noteFiles(id);
      _noteWeekly(_weeklyFile, id);
    });
  }

  /// The Ghost counts a finished run (never changes the level) and keeps it
  /// in its own store. Ear / rhythm-only runs are left out by the policy.
  Future<void> _ghostAfterRun(PracticeSessionFinished e) async {
    final store = _ghostStore;
    if (store == null) return;
    final epoch = _ghostEpoch;
    await _ghostReady;
    if (!mounted || epoch != _ghostEpoch) return;
    final next = _repeatAfterRun(
      GhostPolicy.afterRun(_ghost, e, rhythmOnly: _isRhythmOnly(e.lessonId)),
      e,
    );
    if (identical(next, _ghost)) return;
    setState(() => _ghost = next);
    await store.save(next);
  }

  String get _today => NextDayRepeatPolicy.dayOf(widget.now());

  /// The line of a lesson one bar can come back from: a written guitar line.
  PracticeScore? _repeatScore(String lessonId) {
    final lesson = _ghostCatalog?.lesson(lessonId)?.lesson;
    if (lesson == null || _isRhythmOnly(lessonId)) return null;
    return V1PracticeCatalog.scoreOf(lesson);
  }

  /// O2-079: the run may set or go on with the bar that comes back.
  GhostState _repeatAfterRun(GhostState s, PracticeSessionFinished e) {
    final score = e.course == 'ear' ? null : _repeatScore(e.lessonId);
    if (score == null) return s;
    final repeats = NextDayRepeatPolicy.afterRun(
      s.repeats,
      e.summary,
      lessonId: e.lessonId,
      score: score,
      today: _today,
    );
    return identical(repeats, s.repeats) ? s : s.copyWith(repeats: repeats);
  }

  /// The waiting bar, when this build still has its lesson and the bar.
  NextDayRepeat? get _repeatItem {
    final item = _ghost.repeats.item;
    if (item == null) return null;
    final score = _repeatScore(item.lessonId);
    final there = score?.events.any((e) => e.bar == item.bar) ?? false;
    return there ? item : null;
  }

  /// O2-079: opens the bar that comes back. While nothing can be measured it
  /// begins one with the lesson on the stage, for "I practised on my own".
  Future<void> _openRepeat(_StageData data) async {
    // A start of the stage that still waits would open its microphone below.
    if (_busy || _startWaits || _finding || !_ghostLoaded) return;
    if (_listen.busy) unawaited(_listen.stop());
    var repeats = _ghost.repeats;
    if (_micOff && (_repeatItem?.closed ?? true)) {
      final score = _repeatScore(data.lesson.id);
      if (score == null) return;
      repeats = NextDayRepeatPolicy.startWithoutMeasure(
        _repeatItem == null ? RepeatState(log: repeats.log) : repeats,
        lessonId: data.lesson.id,
        score: score,
        bpm: data.lesson.lesson.practice.practiceTempo?.open ?? 60,
        today: _today,
      );
    }
    final item = repeats.item;
    final lesson = item == null
        ? null
        : _ghostCatalog?.lesson(item.lessonId)?.lesson;
    final score = item == null ? null : _repeatScore(item.lessonId);
    if (lesson == null || score == null) return;
    final epoch = _ghostEpoch;
    final store = _ghostStore;
    void keep(RepeatState next) {
      // Another account now: its own file stays as it is.
      if (!mounted || epoch != _ghostEpoch) return;
      setState(() => _ghost = _ghost.copyWith(repeats: next));
      if (store != null) unawaited(store.save(_ghost));
    }

    if (!identical(repeats, _ghost.repeats)) keep(repeats);
    await _openAbove(
      (_) => NextDayRepeatScreen(
        lesson: lesson,
        score: score,
        state: repeats,
        onChanged: keep,
        progress: _progress!,
        controllerFactory: widget.controllerFactory,
        setupStore: widget.setupStore,
        beforeStart: _isFree(lesson.id)
            ? null
            : (page) => _admitRepeat(page, lesson.id),
        onSessionFinished: (e) {
          if (epoch == _ghostEpoch) _recordWeekly(e, PracticeCourse.guitar);
        },
        openSetup:
            widget.setupOpener ??
            (c) => openSetupWizard(c, store: widget.setupStore),
        now: widget.now,
      ),
    );
  }

  /// As [_admitPaid], for a run away from the stage: a check that fails or
  /// hangs throws, and the [page] there says so.
  Future<bool> _admitRepeat(BuildContext page, String lessonId) async {
    await _paidCheck?.call().timeout(widget.paidCheckTimeout);
    if (!page.mounted || !isTopPage(page)) return false;
    return admitV1Lesson(
      page,
      lessonId,
      paidFeaturesAvailable: widget.paidFeaturesAvailable,
    );
  }

  Future<void> _selectGhost(GhostLevel l) async {
    final store = _ghostStore;
    if (_busy || store == null) return;
    final next = GhostPolicy.select(_ghost, l);
    setState(() => _ghost = next);
    await store.save(next);
  }

  Future<void> _muteHint() async {
    setState(() => _hintMuted = true);
    try {
      await _offStore.muteSettingsHint();
    } on Object {
      // The mute is for this run of the app at least.
    }
  }

  Future<void> _goToSettings() async {
    try {
      await (widget.appSettingsOpener ?? openAppSettings)();
    } on Object {
      // Nothing to show: the link stays.
    }
  }

  @override
  void didUpdateWidget(StageHomeScreen old) {
    super.didUpdateWidget(old);
    if (old.layerManager != widget.layerManager) {
      (old.layerManager ?? _ownLayers).removeListener(_onLayers);
      _layers.addListener(_onLayers);
    }
  }

  /// A layer opened: focus its first item; it closed: focus its handle.
  void _onLayers() {
    if (!mounted) return;
    final top = _layers.top;
    final before = _lastTop;
    _lastTop = top;
    setState(() {});
    if (top != null && top != before) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusFirst(top));
    } else if (top == null && before != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _layers.isOpen || _busy) return;
        // A page took the layer's place: the focus belongs to that page.
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
          _leftFrom = _handleOf(before);
          return;
        }
        _handleFocus[_handleOf(before)]!.requestFocus();
      });
    }
  }

  /// Focus the first real item of the open layer (else the layer itself).
  /// The Close button is a real stop for Tab but never the opening focus.
  void _focusFirst(StageLayer layer) {
    if (!mounted || _layers.top != layer) return;
    final first = _layerScope.traversalDescendants
        .where((n) => n.canRequestFocus && !n.skipTraversal && n != _closeFocus)
        .firstOrNull;
    (first ?? _layerScope).requestFocus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noteOnTop();
    final id = AccountScope.maybeOf(context)?.currentUserId;
    _paidCheck =
        widget.paidAccessCheck ??
        AccountScope.maybeOf(context)?.connection?.hasPaidAccess;
    final opened = AccountScope.maybeOf(context)?.connection?.membershipOpened;
    if (opened != _opened) {
      _opened?.removeListener(_afterOpened);
      _opened = opened?..addListener(_afterOpened);
    }
    final returns = MembershipReturn.of(context);
    final returned = _inited && returns != _membershipReturns;
    _membershipReturns = returns;
    if (returned && id == _accountId) unawaited(_refresh());
    if (!_inited || id != _accountId) {
      _inited = true;
      _inResult = _owed = _memberSeen = _refreshing = _startedHere = false;
      _startWaits = _startUnverified = false;
      _recheck.wanted = false;
      _upNext = null;
      _accountId = id;
      _shelfOpen = false;
      _newerFile = _damagedFile = _damagedWeekly = false;
      _weeklyFile = null;
      _hasLesson = false;
      _checks = null;
      if (_previewLock) {
        // The practice screen is rebuilt for the new account.
        _previewLock = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _previewLock) return;
          _budget.playing = _playing;
          _layers.locked = _playing;
        });
      }
      _progress =
          widget.progressFactory?.call(id) ??
          V1PracticeProgressStore(accountUserId: id);
      _fresh = null;
      _data = _loadBounded(id);
      // The Ghost file sits in the account's own data directory.
      final epoch = ++_ghostEpoch;
      final store =
          widget.ghostStore ??
          widget.ghostStoreFactory?.call(id) ??
          FileGhostStore(accountUserId: id);
      _ghostStore = store;
      _ghost = const GhostState();
      _ghostLoaded = false;
      _helpOpen = false;
      _ghostReady = _readGhost(store, epoch);
    }
  }

  /// [_load] with a deadline: a read that never answers becomes the same
  /// "could not load" state as a failed one. A late answer of the old future
  /// is never looked at (the FutureBuilder follows the newest future only).
  /// The deadline ends with the stage: a closed one leaves no timer behind.
  Future<_StageLoad?> _loadBounded(String? id) =>
      _bounded(_load(id), stageLoadTimeout);

  Future<_StageLoad?> _bounded(Future<_StageLoad?> load, Duration limit) {
    final answer = Completer<_StageLoad?>();
    late final Timer deadline;
    void settle(void Function() complete) {
      deadline.cancel();
      _deadlines.remove(deadline);
      if (!answer.isCompleted) complete();
    }

    deadline = Timer(limit, () => settle(answer.complete));
    _deadlines.add(deadline);
    unawaited(
      load.then(
        (value) => settle(() => answer.complete(value)),
        onError: (Object e, StackTrace s) =>
            settle(() => answer.completeError(e, s)),
      ),
    );
    return answer.future;
  }

  final Set<Timer> _deadlines = <Timer>{};

  /// The files are told after a read that found a lesson to show: otherwise
  /// the stage shows no notice, and an event taken then could be lost.
  Future<_StageLoad?> _load(String? id) async {
    final load = await _read(id);
    if (id == _accountId) _hasLesson = load?.data != null;
    if (load?.data != null) _noteFiles(id);
    return load;
  }

  /// [afterRun]: a result waits, so the catalog of the first read is used and
  /// a member seen before is not asked again.
  Future<_StageLoad?> _read(String? id, {bool afterRun = false}) async {
    try {
      final catalog =
          widget.catalog ??
          (afterRun ? _ghostCatalog : null) ??
          await V1CourseCatalog.load();
      _ghostCatalog = catalog;
      final records = await _progress!.load();
      final checksStore =
          widget.checksFactory?.call(id) ??
          V1LessonCheckStore(accountUserId: id);
      if (id == _accountId) _checks = checksStore;
      final checks = await checksStore.load();
      final state = V1CourseState(catalog, records, checks);
      // Same rule as `admitV1Lesson` (free lessons open; a paid one needs a
      // membership), asked WITHOUT its sign-in / membership-page side effects.
      var member = false;
      var memberAsked = false;
      // The membership question failed or timed out: `member=false` is then a
      // guess, so an empty pick must stay a FAILURE (never "no lesson").
      var memberUnknown = false;
      Future<void> askMember() async {
        if (memberAsked) return;
        memberAsked = true;
        if (afterRun && _memberSeen) {
          member = true;
          return;
        }
        try {
          member = await (_paidCheck?.call() ?? Future<bool>.value(false))
              .timeout(
                widget.paidCheckTimeout,
                onTimeout: () {
                  memberUnknown = true;
                  return false;
                },
              );
        } on Object {
          member = false;
          memberUnknown = true;
        }
        if (id != _accountId) return;
        if (!memberUnknown) _memberSeen = member;
        _noteUnchecked(memberUnknown);
      }

      bool measured(V1CourseLesson l) =>
          l.availability == V1LessonAvailability.measured;
      bool free(V1CourseLesson l) => isFreeV1Lesson(
        l.id,
        paidFeaturesAvailable: widget.paidFeaturesAvailable,
      );
      final next = state.next;
      final lessons = catalog.lessons.where(measured);
      bool waits(V1CourseLesson l) => state.isOpen(l.id) && !state.isDone(l);
      // The learner's place: in the level of the last lesson they did, or
      // after it, the first open measured lesson not done; else that last one.
      // A lesson left out in an earlier level stays in the list and does not
      // pull them back. Beyond the free lessons it needs a membership.
      int level(V1CourseLesson l) => catalog.unitOf(l.id).level;
      final last = lessons.where(state.isDone).lastOrNull;
      final place =
          lessons
              .where((l) => last == null || level(l) >= level(last))
              .where(waits)
              .firstOrNull ??
          last;
      if (place != null && !free(place)) {
        await askMember();
      } else if (id == _accountId) {
        _noteUnchecked(false);
      }
      // Without one the same rule among the free lessons; with the whole
      // course done, or nothing done and nothing open, the first of them.
      V1CourseLesson? pick = place != null && member ? place : null;
      pick ??= lessons.where((l) => free(l) && waits(l)).firstOrNull;
      if (next != null) {
        pick ??= lessons.where((l) => free(l) && state.isDone(l)).lastOrNull;
      }
      pick ??= lessons.where(free).firstOrNull;
      if (pick == null) {
        // "No measured lesson" only when the catalog has none, or the
        // membership answer was sound (a real "not a member"). A failed
        // membership question stays the error (null) with its retry.
        final anyMeasured = catalog.lessons.any(measured);
        return anyMeasured && memberUnknown ? null : const _StageLoad(null);
      }
      final unit = catalog.units.where((u) => u.id == pick!.unitId).firstOrNull;
      final hasRecords =
          records.values.any((r) => r.runs > 0) || checks.isNotEmpty;
      return _StageLoad(
        _StageData(
          catalog,
          pick,
          hasRecords,
          unit,
          missFromRecord(lastRunRecord(records.values)),
          next?.id,
          state: state,
          done: state.isDone(pick),
          opensModule: state.passOpensUnit(pick),
        ),
        memberUnknown: memberUnknown,
      );
    } on Object {
      return null;
    }
  }

  /// O2-087: tells what the account's own two files are, the same sentences as
  /// the course list. Called after every read of them, so a newer file is told
  /// as long as it is there and a damaged one once, until a run starts.
  void _noteFiles(String? id) {
    // Another account (or a rebuilt stage) now: its own reads tell it.
    if (!mounted || id != _accountId) return;
    var newer = false;
    var damaged = false;
    for (final store in <Object?>[_progress, _checks]) {
      if (store is! V1ProgressFileState) continue;
      newer |= store.fileIsNewer;
      damaged |= _onTop && store.takeSetAside();
    }
    if (newer == _newerFile && !damaged) return;
    setState(() {
      _newerFile = newer;
      _damagedFile |= damaged;
    });
  }

  /// Settings can delete both files (reset progress): the stage must not go on
  /// about a newer file that is gone, nor about a start the learner has made
  /// themselves; the damaged files have been told by then.
  Future<void> _recheckFiles() async {
    if (mounted && _damagedWeekly) setState(() => _damagedWeekly = false);
    if (!mounted || !(_newerFile || _damagedFile)) return;
    final id = _accountId;
    try {
      await _progress?.load();
      await _checks?.load();
      if (!mounted || id != _accountId) return;
      setState(() => _damagedFile = false);
      _noteFiles(id);
    } on Object {
      // Keep what the stage already shows.
    }
  }

  /// A run was written (or failed to be): read the records again and derive
  /// the suggestion and the headline from them, exactly as `_load` does.
  Future<void> _afterRun() async {
    final progress = _progress;
    if (progress == null) return;
    try {
      final records = await progress.load();
      if (!mounted || !identical(progress, _progress)) return;
      setState(() {
        _sessionMiss = missFromRecord(lastRunRecord(records.values));
        _ranThisSession = records.values.any((r) => r.runs > 0);
      });
      _noteFiles(_accountId);
    } on Object {
      // Keep what the stage already shows.
    }
  }

  /// Back from a screen that can finish lessons, count runs or reset progress:
  /// read everything again, so the stage moves on to the lesson that is next
  /// now (O2-072). A read that fails keeps what the stage already shows.
  Future<void> _refresh() async {
    final id = _accountId;
    final turn = ++_refreshTurn;
    _owed = false;
    _refreshing = true;
    final load = await _loadBounded(id);
    if (!mounted || id != _accountId || turn != _refreshTurn) return;
    _refreshing = false;
    if (load?.data == null) return;
    // A run that started meanwhile keeps its lesson: asked again when it ends.
    if (_occupied) {
      _owed = true;
      return;
    }
    // Not knowing is no reason to take a member's lesson away.
    final shown = _shownLessonId;
    if (load!.memberUnknown && shown != null && !_isFree(shown)) return;
    _show(load);
  }

  bool _isFree(String lessonId) => isFreeV1Lesson(
    lessonId,
    paidFeaturesAvailable: widget.paidFeaturesAvailable,
  );

  void _show(_StageLoad load) {
    final moves = _shownLessonId != load.data?.lesson.id;
    setState(() {
      if (moves) _epoch++;
      _fresh = load;
      _sessionMiss = null;
      _ranThisSession = _startedHere = _startWaits = false;
    });
    // The sound of the lesson that leaves does not play on under the next one.
    if (moves && _listen.busy) unawaited(_listen.stop());
  }

  /// Play was tapped: an answer still on its way must not rebuild the screen
  /// under the start (the microphone question may be open). It is asked again
  /// when the run ends.
  void _holdRefresh() {
    _lostStart?.cancel();
    _startedHere = _startWaits = true;
    if (!_refreshing) return;
    _refreshing = false;
    _refreshTurn++;
    _owed = true;
  }

  /// A run ended without a result: what it held back is read now.
  void _settleOwed() {
    if (!_owed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _owed && !_occupied) unawaited(_refresh());
    });
    // A timer or a sound that ended draws no frame by itself.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// O2-072: a lesson was passed on the stage; is there one to go on with?
  /// Bounded shortly, because the result waits for the answer.
  Future<bool> _findNext() async {
    final id = _accountId;
    _upNext = null;
    _finding = true;
    final load = await _bounded(
      _read(id, afterRun: true),
      stageNextLessonTimeout,
    );
    _finding = false;
    if (!mounted || id != _accountId) return false;
    final data = load?.data;
    if (data == null || load!.memberUnknown) {
      _owed = true; // asked again when the result is closed
      return false;
    }
    if (data.done || data.lesson.id == _shownLessonId) return false;
    _upNext = load;
    return true;
  }

  /// Closed, or "next lesson": the stage moves on. Every other action is about
  /// the lesson just played, so it stays.
  void _onResultClosed(ResultAction? action) {
    if (!mounted) return;
    setState(() => _inResult = false); // the age question waits for it
    final next = _upNext;
    _upNext = null;
    if (action != null && action is! ResultActionNextLesson) return;
    if (_busy) {
      _owed = true; // never under a run
    } else if (next != null) {
      _refreshTurn++; // an older answer on its way does not undo this
      _show(next);
    } else if (_owed) {
      unawaited(_refresh());
    }
  }

  /// Syncing brought results of another phone. A lesson that is being played,
  /// or was started in this visit, stays on the stage; an untouched one gives
  /// way in place, so a start on its way is never rebuilt.
  void _afterMerge() {
    if (_upNext != null) {
      _upNext = null; // read again when the result is closed
      _owed = true;
    }
    if (_occupied || _startedHere || _ranThisSession) {
      unawaited(_afterRun());
    } else {
      unawaited(_refresh());
    }
  }

  void _noteUnchecked(bool unknown) {
    // An answer also ends the notice of a refused Play.
    if (!unknown) _setStartUnverified(false);
    if (!mounted || unknown == _memberUnchecked) return;
    setState(() => _recheck.wanted = unknown);
  }

  /// One quiet question while the membership could not be checked. [asked]:
  /// the learner tapped "Try again", so the answer moves the stage at once.
  Future<void> _askMemberAgain({bool asked = false}) async {
    final check = _paidCheck;
    final id = _accountId;
    if (check == null || _playing) return;
    final bool member;
    try {
      member = await check().timeout(widget.paidCheckTimeout);
    } on Object {
      return; // Still not known.
    }
    if (!mounted || id != _accountId) return;
    _memberSeen = member;
    _noteUnchecked(false);
    _moveOn(asked: asked);
  }

  /// A purchase opened the membership while the stage was there (a parent can
  /// approve much later).
  void _afterOpened() {
    if (mounted) _moveOn();
  }

  /// Reads again. A lesson that is played, listened to or was started in this
  /// visit stays until its next pause, as in [_afterMerge].
  void _moveOn({bool asked = false}) {
    final inUse = _startedHere || _ranThisSession || _listen.busy;
    if (_occupied || _startWaits || (inUse && !asked)) {
      _owed = true;
    } else {
      unawaited(_refresh());
    }
  }

  void _retry() {
    // A block body: an arrow would hand `setState` the future (it asserts).
    setState(() {
      _fresh = null;
      _data = _loadBounded(_accountId);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Not in front: a start may still wait for the way back (O2-065).
    if (state != AppLifecycleState.resumed) return _lostStart?.cancel();
    if (_micOff) unawaited(_recheckMic());
    _endLostStart();
    // The day may have changed: the bar that comes back is due now.
    if (mounted && _repeatItem != null) setState(() {});
  }

  /// The microphone question can end without a start and without a word (the
  /// app was away for too long). What waited for that start goes on.
  void _endLostStart() {
    _lostStart?.cancel();
    if (!_startWaits || _admitting) return;
    _lostStart = Timer(const Duration(seconds: 10), () {
      if (mounted && _startWaits && !_busy) _notStarted();
    });
  }

  Timer? _lostStart;

  /// Play on a paid lesson waits for the membership answer or its page.
  bool _admitting = false;

  /// The reference sound ended: what it held back is read now.
  void _afterListening() {
    if (_listen.busy || _startWaits || _startedHere || _ranThisSession) return;
    _settleOwed();
  }

  /// Read only (never asks): the learner may have allowed the microphone in
  /// the system Settings; then the mode closes.
  Future<void> _recheckMic() async {
    PermissionStatus? status;
    try {
      status = await (widget.micStatus ?? MicPermissionGate.status)();
    } on Object {
      return;
    }
    if (!mounted || !_micOff) return;
    if (status.isGranted || status.isLimited || status.isProvisional) {
      setState(() => _micOff = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recheck.dispose();
    _lostStart?.cancel();
    _opened?.removeListener(_afterOpened);
    progressMerged.removeListener(_afterMerge);
    _layers.removeListener(_onLayers);
    for (final deadline in _deadlines) {
      deadline.cancel();
    }
    for (final n in _handleFocus.values) {
      n.dispose();
    }
    _layerScope.dispose();
    _closeFocus.dispose();
    _pc?.removeListener(_onRun);
    _metronome.dispose();
    _listen.dispose();
    _startUnderWay.dispose();
    _ownBudget.dispose();
    super.dispose();
  }

  void _gotController(PracticeSessionController c, V1Lesson lesson) {
    // Called from the practice screen's initState (mid build): defer.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pc?.removeListener(_onRun);
      _inResult = false;
      _lastFailure = null; // a new screen's run decides on its own
      _pc = c..addListener(_onRun);
      _metronome.attach(c, tempoSign: lesson.tempoSign);
      // A new screen starts idle: an old one that was disposed mid-preview
      // cannot leave the lock behind.
      _releasePreviewLock();
      setState(() {});
    });
  }

  void _releasePreviewLock() {
    if (!_previewLock) return;
    _previewLock = false;
    _budget.playing = _playing;
    _layers.locked = _playing;
  }

  void _onRun() {
    if (!mounted) return;
    final failure = _pc?.failure;
    final entered = failure == 'permission' && _lastFailure != 'permission';
    // Another failure than the refusal now stands (a retry that fails for a
    // different reason): the mode would say a reason that is no longer true.
    final other = failure != null && failure != 'permission';
    _lastFailure = failure;
    // Entered on a new refusal; left only when the microphone really runs
    // (a retry's reset must not flash the counters), or on resume (above).
    final listening = _pc?.phase == PracticePhase.running;
    if (entered && !_micOff) {
      setState(() => _micOff = true);
    } else if ((listening || other) && _micOff) {
      setState(() => _micOff = false);
    }
    final playing = _pc?.running ?? false;
    if (playing || failure != null) _startWaits = false;
    if (playing == _playing) return;
    _budget.playing = playing;
    _layers.locked = playing;
    setState(() {
      _playing = playing;
      if (playing) {
        _shelfOpen = false;
        _helpOpen = false;
        _notice = false;
        _damagedFile = _damagedWeekly = false;
      }
    });
    if (!playing) _settleOwed();
  }

  void _tapHandle(StageHandle h) {
    if (_busy || _finding) return;
    widget.onHandle?.call(context, h);
    _layers.openLayer(switch (h) {
      StageHandle.another => StageLayer.other,
      StageHandle.path => StageLayer.path,
      StageHandle.setup => StageLayer.setup,
    });
  }

  void _closeLayer() => _layers.close();

  void _setStartUnverified(bool v) {
    if (!mounted || _startUnverified == v) return;
    setState(() => _startUnverified = v);
  }

  /// Play on a paid lesson (05d ek A). The read-only membership check is
  /// bounded by [StageHomeScreen.paidCheckTimeout]; a hang or an error means
  /// "could not verify": fail closed, say so, Play can be tried again. The
  /// membership page / sign-in that [admitV1Lesson] may open is the learner's
  /// own step and is NEVER timed out. A plain refusal (false) is silent.
  Future<bool> _admitPaid(String lessonId) async {
    _setStartUnverified(false);
    _holdRefresh();
    _admitting = true;
    try {
      final check = _paidCheck;
      if (check != null) {
        await check().timeout(widget.paidCheckTimeout);
      }
      if (!mounted) return false;
      // Gone on to a page or a layer: no membership page over it (O2-065).
      if (!isTopPage(context) || _layers.isOpen) {
        _notStarted();
        return false;
      }
      final admitted = await admitV1Lesson(
        context,
        lessonId,
        paidFeaturesAvailable: widget.paidFeaturesAvailable,
      );
      if (admitted) _noteUnchecked(false);
      if (!admitted) _notStarted();
      return admitted;
    } on Object {
      _setStartUnverified(true);
      _noteUnchecked(true);
      _notStarted();
      return false;
    } finally {
      _admitting = false;
    }
  }

  /// The start was refused, or dropped because the learner went on (O2-065):
  /// nothing runs, so what it held back is read now.
  void _notStarted() {
    _lostStart?.cancel();
    _startedHere = _startWaits = false;
    if (mounted) setState(() {}); // what waited for the start is shown again
    _settleOwed();
  }

  /// The layer's accessible name: the title the layer itself shows.
  String _layerName(BuildContext context, StageLayer l) =>
      uiText(context, switch (l) {
        StageLayer.other => StageCopy.handleOther,
        StageLayer.path => StageCopy.handlePath,
        StageLayer.setup => StageCopy.deviceTitle,
      });

  /// [data] is null while the stage loads, failed to load or has no measured
  /// lesson: every way out (library, tuner, Settings) works then too (O2-072).
  Widget _layerContent(BuildContext context, _StageData? data, StageLayer l) {
    final h = _handleOf(l);
    final custom = widget.layerBuilder;
    if (custom != null) return custom(context, h, _closeLayer);
    if (l == StageLayer.path) {
      return PathLayer(
        key: const Key('stage-path-layer'),
        load: () => _loadPath(data),
        onReady: () => _focusFirst(StageLayer.path),
        onOpenLesson: (_) => _openLessonList(),
      );
    }
    if (l == StageLayer.setup) return _deviceLayer(context);
    return OtherPracticeLayer(
      suggestion: data == null
          ? null
          : stageSuggestion(
              hasRecords: data.hasRecords || _ranThisSession,
              nextLessonId: data.nextId,
              miss: _sessionMiss ?? data.miss,
            ),
      close: _closeLayer,
      openEar: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: widget.earScreenBuilder ?? (_) => _earScreen(),
          ),
        );
        if (mounted) await _refresh();
      },
      openCourse: (course) async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => _courseScreen(course)),
        );
        if (mounted) await _refresh();
      },
      openRepeat:
          data != null &&
              _ghostLoaded &&
              (_repeatItem != null ||
                  _micOff && _repeatScore(data.lesson.id) != null)
          ? () => _openRepeat(data)
          : null,
      openLibrary: _library() == null ? null : _openLibrary,
      openPieces: ostinatoPieceLibraryAvailable ? _openPieces : null,
      openGuitarCourses: _guitar() == null ? null : _openGuitarCourses,
      openTuner: () =>
          (widget.tunerOpener ?? (c) => tuner.openTuner(c))(context),
    );
  }

  /// 05f: the Setup / Device layer. Exits open the existing full screens.
  Widget _deviceLayer(BuildContext context) {
    final account = AccountScope.maybeOf(context)?.connection;
    final accountOpen =
        widget.accountOpener ??
        (account == null
            ? null
            : (BuildContext c) => Navigator.of(c).push<void>(
                MaterialPageRoute<void>(builder: account.pageBuilder),
              ));
    final membership = account?.membershipPageBuilder;
    return DeviceLayer(
      key: const Key('stage-device-layer-host'),
      micStatus: widget.micStatus ?? () => MicPermissionGate.status(),
      profile: () => (widget.setupStore ?? FileSetupProfileStore.device).load(),
      openAppSettings: _goToSettings,
      openLatency: () =>
          (widget.setupOpener ??
          (c) => openSetupWizard(c, store: widget.setupStore))(context),
      openSettings: () async {
        await (widget.settingsOpener ??
            (c) => Navigator.of(c).push<void>(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ))(context);
        await _recheckFiles();
        await _rereadGhost();
        if (mounted) await _refresh();
      },
      openAccount: accountOpen == null
          ? null
          : () async {
              await accountOpen(context);
              if (mounted) await _refresh();
            },
      openMembership: widget.accountOpener != null || membership == null
          ? null
          : () async {
              await Navigator.of(
                context,
              ).push<void>(MaterialPageRoute<void>(builder: membership));
              if (mounted) await _refresh();
            },
    );
  }

  /// 05f: "Listening is off". Says plainly that nothing is measured and why,
  /// keeps Go to phone settings in view (until hidden) and the tuning card in
  /// reach. With the tool shelf open it shrinks to one line so the play area
  /// keeps its room; otherwise the block scrolls inside a bounded height.
  Widget _listeningOff(BuildContext context, _StageData data) {
    final p = OstinatoPalette.of(context);
    final height = MediaQuery.sizeOf(context).height;
    final compact = _shelfOpen;
    final large = stageLargeText(context);
    // O2-072: what works without the microphone starts here. A short screen has
    // no height to give: its button stands beside the links, at large text
    // beside the title. Large text on a taller one: under the bounded block,
    // which would scroll it out of reach.
    final short = height <= 700;
    final under = large && !short;
    // Its own node: the band is a live region, and the beats would have it
    // read out again on every click.
    final metronome = Semantics(
      container: true,
      explicitChildNodes: true,
      child: StageMetronomeBar(
        metronome: _metronome,
        enabled: !_busy,
        toggle: !short,
      ),
    );
    Widget besideToggle(Widget child) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: child),
        StageMetronomeToggle(
          metronome: _metronome,
          enabled: !_busy,
          short: true,
        ),
      ],
    );
    final button = TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.sm),
    );
    final title = Text(
      uiText(context, StageCopy.listeningOff),
      style: hankenText(size: OstinatoType.body, weight: FontWeight.w600),
    );
    final links = <Widget>[
      if (_hintMuted == false) ...<Widget>[
        TextButton(
          key: const Key('stage-open-settings'),
          style: button,
          onPressed: _goToSettings,
          child: Text(uiText(context, StageCopy.goToSettings)),
        ),
        TextButton(
          key: const Key('stage-open-settings-mute'),
          style: button,
          onPressed: _muteHint,
          child: Text(uiText(context, StageCopy.muteHint)),
        ),
      ],
    ];
    final band = Semantics(
      container: true,
      liveRegion: true,
      label: uiText(context, StageCopy.listeningOff),
      child: Container(
        key: const Key('stage-listening-off'),
        padding: compact
            ? EdgeInsets.zero
            : const EdgeInsets.all(OstinatoSpace.md),
        decoration: compact
            ? null
            : BoxDecoration(
                color: p.surface,
                border: Border.all(color: p.ink.withValues(alpha: 0.3)),
                borderRadius: BorderRadius.circular(OstinatoRadius.md),
              ),
        child: compact
            ? ExcludeSemantics(
                // Tool shelf open: the title takes the headline's one line
                // (no extra height); Go to phone settings and the tuning card are
                // in the band (shelf closed) and in the Setup layer.
                child: Text(
                  uiText(context, StageCopy.listeningOff),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hankenText(
                    size: OstinatoType.body,
                    weight: FontWeight.w600,
                  ),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (short && large)
                    besideToggle(ExcludeSemantics(child: title))
                  else
                    ExcludeSemantics(child: title),
                  if (!short && !under) metronome,
                  // The way to Settings sits right under the title: it must
                  // never be the part that scrolls out of the bounded block.
                  if (short && !large)
                    besideToggle(
                      Wrap(spacing: OstinatoSpace.sm, children: links),
                    )
                  else if (links.isNotEmpty)
                    Wrap(spacing: OstinatoSpace.sm, children: links),
                  if (short) metronome,
                  Text(
                    uiText(context, StageCopy.listeningOffWhy),
                    style: hankenText(size: OstinatoType.small),
                  ),
                ],
              ),
      ),
    );
    final card = !compact && data.lesson.lesson.course == 'gtr'
        ? Padding(
            padding: const EdgeInsets.only(top: OstinatoSpace.sm),
            child: SessionTuningGateCard(
              preset: TuningPresets.guitarStandard,
              // Off while the camera mirror opens or closes (O2-064).
              onTune: _previewLock
                  ? null
                  : (c) => (widget.tunerOpener ?? (c) => tuner.openTuner(c))(c),
            ),
          )
        : null;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[band, ?card],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        OstinatoSpace.lg,
        compact ? OstinatoSpace.smPlus : OstinatoSpace.xsPlus,
        OstinatoSpace.lg,
        0,
      ),
      child: compact
          ? content
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ConstrainedBox(
                  constraints: BoxConstraints(
                    // Short screens: the band takes at most 17% so the body and Play
                    // keep their room (05h-1; taller screens unchanged).
                    // Large text: 30%, or the exercise has no line left (O2-072).
                    maxHeight: short
                        ? height * 0.17
                        : large
                        ? height * 0.3
                        : 340,
                  ),
                  child: SingleChildScrollView(child: content),
                ),
                if (under) metronome,
              ],
            ),
    );
  }

  /// Read only: the stored records, the lesson checks and the weekly goal.
  /// A failure of records / checks throws (the layer shows an honest error
  /// and a retry, never the empty text); the weekly line alone may be absent.
  Future<PathLayerData> _loadPath(_StageData? data) async {
    final catalog =
        data?.catalog ?? widget.catalog ?? await V1CourseCatalog.load();
    final records = await _progress!.load();
    final id = _accountId;
    final checksStore =
        widget.checksFactory?.call(id) ?? V1LessonCheckStore(accountUserId: id);
    final checks = await checksStore.load();
    if (mounted && id == _accountId) {
      _checks = checksStore;
      _noteFiles(id);
    }
    WeeklyGoalStatus? weekly;
    try {
      final loader = widget.weeklyGoalLoader;
      if (loader != null) {
        weekly = await loader();
      } else {
        final store = WeeklyGoalStore(accountUserId: id);
        weekly = await store.load();
        _noteWeekly(store, id);
      }
    } on Object {
      weekly = null;
    }
    return PathLayerData(
      catalog,
      pathSummary(
        catalog,
        records,
        checks,
        paidFeaturesAvailable: widget.paidFeaturesAvailable,
      ),
      weekly,
      repeats: _ghost.repeats.log,
    );
  }

  /// OST-168 (H-17): an open "My path" row leads to the guitar lesson list
  /// (the list the library path uses); the layer closes behind it and back
  /// returns to the stage. Runs from the list count toward the weekly goal like
  /// stage runs, and the stage re-reads its progress on return.
  /// O2-096: [startWith] opens that lesson on top of the list.
  Future<void> _openLessonList({String? startWith}) async {
    final catalog = widget.catalog;
    await _openAbove(
      (_) => V1PracticeListScreen(
        catalog: catalog == null ? null : Future.value(catalog),
        openLessonId: startWith,
        progressFactory: widget.progressFactory,
        checksFactory: widget.checksFactory,
        setupStore: widget.setupStore,
        paidFeaturesAvailable: widget.paidFeaturesAvailable,
        onSessionFinished: (e) => _recordWeekly(
          e,
          e.course == 'ear' ? PracticeCourse.ear : PracticeCourse.guitar,
        ),
      ),
    );
  }

  /// A page in place of the open layer. The layer closes once the page is
  /// there: closing it first would throw the focus back to the covered stage.
  /// On the way back the focus is on the layer's handle and the progress is
  /// read again.
  Future<void> _openAbove(
    WidgetBuilder page, {
    bool withSettings = false,
  }) async {
    final closed = Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: page));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _closeLayer();
    });
    await closed;
    if (!mounted) return;
    final left = _leftFrom;
    _leftFrom = null;
    if (left != null && !_layers.isOpen && !_busy) {
      _handleFocus[left]!.requestFocus();
    }
    if (withSettings) await _rereadGhost();
    if (mounted) await _refresh();
  }

  ContentRepositoryScope? _library() =>
      context.getInheritedWidgetOfExactType<ContentRepositoryScope>();

  /// O2-072: the library (the root until 2.0) with the old lessons, the note
  /// tool and the weekly goal. Back returns to the stage.
  Future<void> _openLibrary() async {
    final content = _library();
    if (content == null || _busy) return;
    await _openAbove(
      (_) => LibraryScreen(repo: content.repo, cueText: content.cueText),
      withSettings: true,
    );
  }

  /// OS-48: the piece library, behind its switch.
  Future<void> _openPieces() async {
    if (_busy) return;
    await _openAbove((_) => const PieceLibraryScreen());
  }

  Discipline? _guitar() => _library()?.repo.disciplines
      .where((d) => d.id == 'guitar' && d.courses.isNotEmpty)
      .firstOrNull;

  /// O2-072: the guitar page with the old courses, without the way through the
  /// library, so that each old lesson stays within three steps of the stage.
  Future<void> _openGuitarCourses() async {
    final guitar = _guitar();
    if (guitar == null || _busy) return;
    await _openAbove(
      (_) => InstrumentScreenRoute(discipline: guitar, fromLibrary: false),
    );
  }

  Widget _earScreen() => _courseScreen('ear');

  Widget _courseScreen(String course) => V1PracticeListScreen(
    course: course,
    // The stage's own stores (when injected) like the guitar list: without
    // them the list opens the device's real stores, whose async failure in a
    // test lands in whatever case runs at that moment.
    progressFactory: widget.progressFactory,
    checksFactory: widget.checksFactory,
    setupStore: widget.setupStore,
    onSessionFinished: (e) =>
        _recordWeekly(e, PracticeCourse.forLessonCourse(course)),
  );

  /// Back: a layer closes first, then the open Tools; during a run the run
  /// ends and is NOT recorded (the practice screen is rebuilt, its listener is
  /// removed before it stops the session, so no result and no store write
  /// follow).
  void _onBack() {
    if (_layers.isOpen) {
      _closeLayer();
      return;
    }
    if (_shelfOpen) {
      setState(() => _shelfOpen = false);
      // With large text Tools may be below the screen: show what closed.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final shelf = _shelfKey.currentContext;
        if (shelf != null) unawaited(Scrollable.ensureVisible(shelf));
      });
      return;
    }
    if (_previewLock && !_playing) {
      // Back during the preview: the run never starts (the practice screen is
      // rebuilt, its timer is cancelled with it).
      _budget.playing = false;
      _layers.locked = false;
      setState(() {
        _previewLock = false;
        _epoch++;
      });
      _settleOwed();
      return;
    }
    if (_playing) {
      _pc?.removeListener(_onRun);
      _pc = null;
      _budget.playing = false;
      // The listener is gone, so `_onRun` never reports the end: unlock here.
      _layers.locked = false;
      setState(() {
        _playing = false;
        _notice = true;
        _epoch++;
      });
      _settleOwed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    // The metronome never sounds without its Stop on the stage.
    bool noStop() => _layers.isOpen || !_micOff && !_shelfOpen;
    if (_metronome.on && noStop()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && noStop()) _metronome.stop();
      });
    }
    return PopScope(
      canPop: !_layers.isOpen && !_busy && !_shelfOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        key: const Key('stage-home'),
        backgroundColor: palette.surface,
        body: ListenableBuilder(
          listenable: Listenable.merge([_startUnderWay, _listen]),
          builder: (context, child) => AgeQuestionHost(
            idle:
                !_layers.isOpen &&
                !_occupied &&
                !_startUnderWay.value &&
                !_listen.busy,
            child: child!,
          ),
          child: SafeArea(
            child: FutureBuilder<_StageLoad?>(
              future: _data,
              builder: (context, snap) {
                final loading =
                    _fresh == null &&
                    snap.connectionState != ConnectionState.done;
                final load = _fresh ?? (loading ? null : snap.data);
                final data = load?.data;
                _shownLessonId = data?.lesson.id;
                // Failed or timed out: the honest error and a retry. The read
                // worked and there is no measured lesson: not an error.
                final body = data != null
                    ? _stage(context, data)
                    : StageBodyFit(
                        child: _skeleton(
                          context,
                          failed: !loading && load == null,
                          empty: load != null,
                        ),
                      );
                return _withLayers(context, data, body);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _skeleton(
    BuildContext context, {
    required bool failed,
    bool empty = false,
  }) => Column(
    children: <Widget>[
      const Spacer(),
      if (failed) ...<Widget>[
        // One live-region node: the screen reader says it once, on arrival.
        Semantics(
          container: true,
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.lg),
            child: Text(
              uiText(context, StageCopy.loadFailed),
              key: const Key('stage-load-error'),
              textAlign: TextAlign.center,
              style: hankenText(size: OstinatoType.body),
            ),
          ),
        ),
        TextButton(
          key: const Key('stage-retry'),
          onPressed: _retry,
          child: Text(uiText(context, StageCopy.tryAgain)),
        ),
      ] else if (empty)
        Semantics(
          container: true,
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.lg),
            child: Text(
              uiText(context, StageCopy.noMeasuredLesson),
              key: const Key('stage-no-lesson'),
              textAlign: TextAlign.center,
              style: hankenText(size: OstinatoType.body),
            ),
          ),
        )
      else
        // The loading state is one node ("Loading…"); Play stays disabled.
        Semantics(
          container: true,
          label: uiText(context, StageCopy.loading),
          child: const ExcludeSemantics(
            child: SizedBox(
              key: Key('stage-loading'),
              width: OstinatoSpace.xl,
              height: OstinatoSpace.xl,
              child: OstinatoBusy(strokeWidth: 2),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.all(OstinatoSpace.lg),
        child: FilledButton(
          key: const Key('stage-play-pending'),
          onPressed: null,
          child: Text(uiText(context, StageCopy.play)),
        ),
      ),
      _handles(context),
    ],
  );

  Widget _uncheckedNotice(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      OstinatoSpace.lg,
      OstinatoSpace.xsPlus,
      OstinatoSpace.lg,
      0,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          container: true,
          child: Text(
            MotionAccountLocalizations.of(
              context,
            ).text(MotionAccountString.membershipVerificationFailed),
            key: const Key('stage-member-unchecked'),
            style: hankenText(size: OstinatoType.small),
          ),
        ),
        TextButton(
          key: const Key('stage-member-retry'),
          onPressed: () => unawaited(_askMemberAgain(asked: true)),
          child: Text(uiText(context, StageCopy.tryAgain)),
        ),
      ],
    ),
  );

  Widget _stage(BuildContext context, _StageData data) {
    final unit = data.unit;
    final headline =
        (data.hasRecords || _ranThisSession) && unit?.module != null
        ? uiText(
            context,
            StageCopy.continueLine,
            values: {'v0': unit!.level, 'v1': unit.module},
          )
        : uiText(context, StageCopy.justStarting);
    final height = MediaQuery.sizeOf(context).height;
    // OST-158: scrolls only when the body does not fit.
    return StageBodyFit(
      // A run keeps the whole screen, with the pinned metronome on it.
      roomy: stageLargeText(context) && !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // OST-205: the update notice (nothing while there is none).
          if (!_busy)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: OstinatoSpace.lg),
              child: RecommendedUpdateBanner(),
            ),
          if (!(_micOff && _shelfOpen))
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OstinatoSpace.lg,
                OstinatoSpace.smPlus,
                OstinatoSpace.lg,
                0,
              ),
              child: Text(
                headline,
                key: const Key('stage-headline'),
                style: hankenText(size: OstinatoType.small),
              ),
            ),
          // O2-079: one bar of an earlier day, only when it is due.
          if (!_busy &&
              !_startWaits &&
              !_shelfOpen &&
              _ghostLoaded &&
              NextDayRepeatPolicy.due(_ghost.repeats.item, _today) &&
              _repeatItem != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.sm),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('stage-repeat-due'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => unawaited(_openRepeat(data)),
                  icon: const Icon(Icons.replay, size: 20),
                  label: Text(uiText(context, NextDayRepeatCopy.title)),
                ),
              ),
            ),
          if ((_newerFile || _damagedFile || _damagedWeekly) && !_busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OstinatoSpace.lg,
                OstinatoSpace.xsPlus,
                OstinatoSpace.lg,
                0,
              ),
              child: Semantics(
                key: const Key('stage-file-notice'),
                liveRegion: true,
                container: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final line in <UiCopy>[
                      if (_newerFile) ...SettingsCopy.newerVersionLines,
                      if (_damagedFile) SettingsCopy.progressQuarantined,
                      if (_damagedWeekly) RetentionCopy.goalQuarantined,
                    ])
                      Text(
                        uiText(context, line),
                        style: hankenText(size: OstinatoType.small),
                      ),
                  ],
                ),
              ),
            ),
          if (_micOff) _listeningOff(context, data),
          if (_notice)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OstinatoSpace.lg,
                OstinatoSpace.xsPlus,
                OstinatoSpace.lg,
                0,
              ),
              // OST-UX-05h1: one live-region node, read once.
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Text(
                  uiText(context, StageCopy.runNotCompleted),
                  key: const Key('stage-run-not-completed'),
                  style: hankenText(size: OstinatoType.small),
                ),
              ),
            ),
          if (_startUnverified)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OstinatoSpace.lg,
                OstinatoSpace.xsPlus,
                OstinatoSpace.lg,
                0,
              ),
              // OST-UX-05h1: one live-region node, read once.
              child: Semantics(
                liveRegion: true,
                container: true,
                child: Text(
                  uiText(context, StageCopy.startNotVerified),
                  key: const Key('stage-start-unverified'),
                  style: hankenText(size: OstinatoType.small),
                ),
              ),
            ),
          // O2-059: the lesson shown is a free one because nobody could say
          // whether the account is a member. Play starts it, so the way to ask
          // again is its own button.
          if (_memberUnchecked &&
              !_startUnverified &&
              !_startWaits &&
              !_busy &&
              !_inResult)
            _uncheckedNotice(context),
          // Keyed: a notice above appears and goes; the practice screen
          // (and its run) must never be rebuilt because of it.
          Expanded(
            key: const Key('stage-practice-slot'),
            child: Semantics(
              sortKey: const OrdinalSortKey(0),
              child: PracticeLoopScreen(
                key: ValueKey<int>(_epoch),
                lesson: data.lesson.lesson,
                progress: _progress!,
                stageMode: true,
                opensModule: data.opensModule,
                mirrorCamera: widget.mirrorCamera,
                // OST-UX-05g2: the chosen help level shapes the line and
                // beat; ear/rhythm-only lessons never enter the Ghost.
                ghostLevel: _ghostLoaded && !_isRhythmOnly(data.lesson.id)
                    ? _ghost.level
                    : null,
                onController: (c) => _gotController(c, data.lesson.lesson),
                listenController: _listen,
                controllerFactory: widget.controllerFactory,
                setupStore: widget.setupStore,
                seed: widget.seed,
                listeningOff: _micOff,
                tuningCardSeen: _tuningSeen,
                onStarted: () {
                  _tuningSeen = true;
                  _holdRefresh();
                },
                onStarting: (v) {
                  if (mounted) _startUnderWay.value = v;
                },
                onPreviewChanged: _onPreview,
                onRunRecorded: _afterRun,
                resultHost: PracticeResultHost(
                  findNext: _findNext,
                  onClosed: _onResultClosed,
                ),
                wayBack: WayBack(
                  state: data.state,
                  onOpen: (l) {
                    Navigator.of(context).pop(); // the result page
                    unawaited(_openLessonList(startWith: l.id));
                  },
                ),
                onSessionFinished: _onSessionFinished,
                startHost: PracticeStartHost(
                  wanted: () =>
                      !_layers.isOpen &&
                      (ModalRoute.of(context)?.isCurrent ?? true),
                  dropped: _notStarted,
                ),
                beforeStart:
                    isFreeV1Lesson(
                      data.lesson.id,
                      paidFeaturesAvailable: widget.paidFeaturesAvailable,
                    )
                    ? null
                    : () => _admitPaid(data.lesson.id),
              ),
            ),
          ),
          if (_playing && _pinned && _pc != null) _pinnedMetronome(),
          if (!_busy) ...<Widget>[
            Semantics(
              sortKey: const OrdinalSortKey(1),
              child: _handles(context),
            ),
            Semantics(
              sortKey: const OrdinalSortKey(2),
              child: ToolShelf(
                key: _shelfKey,
                // OST-UX-05h1: short screens (<=700): shelf 17% (10% with the
                // mic band) so the safety line and Play stay whole;
                // taller screens are unchanged. With large text the page
                // itself scrolls and the exercise keeps its share, so the
                // shelf is as high as its rows: in a window of its own, lower
                // than one row, no control was ever seen whole (O2-080).
                maxContentHeight: stageLargeText(context)
                    ? null
                    : height <= 700
                    ? height * (_micOff ? 0.1 : 0.17)
                    : height * (_micOff ? 0.2 : 0.34),
                open: _shelfOpen,
                onToggle: () => setState(() => _shelfOpen = !_shelfOpen),
                controller: _pc,
                listen: _listen,
                metronome: _metronome,
                pinned: _pinned,
                onPinned: (v) => setState(() => _pinned = v),
                ghost: _ghost,
                onGhostSelect: _selectGhost,
                helpOpen: _helpOpen,
                onHelp: () => setState(() => _helpOpen = !_helpOpen),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The open layers over [body]: the stage, or its loading / error state.
  Widget _withLayers(BuildContext context, _StageData? data, Widget body) {
    final open = _layers.open;
    return Stack(
      children: <Widget>[
        Positioned.fill(
          // OST-097: with a layer open the stage below is out of the screen
          // reader's tree (as before) and now also out of the focus order.
          child: ExcludeFocus(
            excluding: open.isNotEmpty,
            child: ExcludeSemantics(excluding: open.isNotEmpty, child: body),
          ),
        ),
        if (open.isNotEmpty)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: <Widget>[
                  PositionedDirectional(
                    start: 0,
                    end: 0,
                    top: 0,
                    height: box.maxHeight * 0.4,
                    // The tap area around the layer: it closes it by touch and
                    // stays out of the semantics tree. The one accessible way
                    // out is the layer's visible Close (OST-097; before it
                    // was this area, labelled with Flutter's localized
                    // "Close", OST-UX-05h1).
                    child: GestureDetector(
                      key: const Key('stage-layer-scrim'),
                      excludeFromSemantics: true,
                      behavior: HitTestBehavior.opaque,
                      onTap: _closeLayer,
                    ),
                  ),
                  for (final l in open)
                    GlassLayer(
                      key: ValueKey<StageLayer>(l),
                      budget: _budget,
                      // OST-097: name + route scope, the screen reader's
                      // dismiss gesture (iOS two-finger Z) from any row, and
                      // the one visible Close.
                      child: StageLayerChrome(
                        name: _layerName(context, l),
                        onClose: _closeLayer,
                        scope: _layerScope,
                        closeFocus: _closeFocus,
                        child: _layerContent(context, data, l),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Opaque, tiny, outside the glass budget (design section 6).
  Widget _pinnedMetronome() {
    final palette = OstinatoPalette.of(context);
    final c = _pc!;
    return Material(
      key: const Key('stage-pinned-metronome'),
      color: palette.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.lg),
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) =>
              MetronomeBeatView(state: c.beat, beatsPerBar: c.clicksAtEntry),
        ),
      ),
    );
  }

  /// The three buttons share one row, in thirds or, when a word is wider than
  /// its third, by the width of their words. When large words do not fit in
  /// one row, the first button takes its own row, and then each: no word is
  /// broken (O2-072).
  Widget _handles(BuildContext context) {
    final room = EdgeInsets.symmetric(
      horizontal: OstinatoSpace.sm,
      // Two lines of huge text stay inside the round ends.
      vertical: hugeText(context) ? OstinatoSpace.sm : OstinatoSpace.xs,
    );
    final style = hankenText(size: OstinatoType.body, weight: FontWeight.w500);
    Widget handle(String key, UiCopy label, StageHandle h) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: FocusRing(
        borderRadius: OstinatoRadius.all(OstinatoRadius.pill),
        child: OutlinedButton(
          key: Key(key),
          focusNode: _handleFocus[h],
          style: OutlinedButton.styleFrom(padding: room),
          onPressed: _busy ? null : () => _tapHandle(h),
          child: Text(
            uiText(context, label),
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
      ),
    );
    final handles = <Widget>[
      handle('stage-handle-other', StageCopy.handleOther, StageHandle.another),
      handle('stage-handle-path', StageCopy.handlePath, StageHandle.path),
      handle('stage-handle-setup', StageCopy.handleSetup, StageHandle.setup),
    ];
    final large = stageLargeText(context);
    final needs = <double>[
      for (final label in <UiCopy>[
        StageCopy.handleOther,
        StageCopy.handlePath,
        StageCopy.handleSetup,
      ])
        _widestWord(context, style, uiText(context, label)) + room.horizontal,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OstinatoSpace.lg,
        OstinatoSpace.xsPlus,
        OstinatoSpace.lg,
        OstinatoSpace.sm,
      ),
      child: LayoutBuilder(
        key: const Key('stage-handles'),
        builder: (context, box) {
          const gap = OstinatoSpace.sm;
          final third = (box.maxWidth - gap * 2) / 3;
          bool fits(int from) =>
              needs.skip(from).fold(-gap, (sum, n) => sum + n + gap) <=
              box.maxWidth;
          final thirds = needs.every((n) => n <= third) || !large && !fits(0);
          Widget row(int from) => Row(
            children: <Widget>[
              for (var i = from; i < handles.length; i++) ...<Widget>[
                if (i > from) const SizedBox(width: gap),
                Expanded(flex: thirds ? 1 : needs[i].ceil(), child: handles[i]),
              ],
            ],
          );
          // Up to 1.3x the shipped words fit from 360 wide on, and the room
          // belongs to the safety line and Play: never a second row.
          if (!large || fits(0)) return row(0);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              handles[0],
              const SizedBox(height: gap),
              if (fits(1))
                row(1)
              else ...<Widget>[
                handles[1],
                const SizedBox(height: gap),
                handles[2],
              ],
            ],
          );
        },
      ),
    );
  }

  /// The width of the widest word of [label] as a button draws it: on the
  /// theme's button text, and bold, which the phone may ask for. A label
  /// without spaces, as in Japanese, is one word.
  static double _widestWord(
    BuildContext context,
    TextStyle style,
    String label,
  ) {
    final drawn = (Theme.of(context).textTheme.labelLarge ?? style)
        .merge(style)
        .copyWith(fontWeight: FontWeight.bold);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    var widest = 0.0;
    for (final word in label.split(' ')) {
      painter
        ..text = TextSpan(text: word, style: drawn)
        ..layout();
      widest = math.max(widest, painter.width);
    }
    painter.dispose();
    return widest.ceilToDouble();
  }
}
