import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_locale.dart';
import '../../app_translation_catalog.dart' show AppTranslationsDelegate;
import '../../app_theme.dart';
import '../../course_access.dart';
import '../../curriculum/v1_lesson.dart';
import '../../design/ostinato_theme.dart';
import '../../design/text_row.dart';
import '../../design/widgets.dart';
import '../../tuner/tuner_check_memory.dart';
import '../../tuner/tuner_guidance.dart' show kDefaultTunerToleranceCents;
import '../../tuner/tuner_screen.dart' show openTuner;
import '../../tuner/tunings.dart';
import '../../design/ostinato_tokens.dart';
import '../../midi/midi_keyboard_host.dart';
import '../../drill/drill_sound.dart';
import '../../piano/lesson_sounds.dart';
import '../../piano/piano_copy.dart';
import '../../piano/piano_reading_lines.dart';
import '../../piano/piano_task.dart';
import '../../piano/piano_task_screen.dart';
import '../../piano/piano_tuning_screen.dart';
import '../../retention/weekly_goal.dart';
import '../../retention/weekly_goal_store.dart';
import '../../screens/settings_copy.dart';
import '../../ostinato_release_policy.dart';
import '../../ui_copy.dart';
import '../../drill/drill_copy.dart';
import '../../drill/drill_generator.dart' show supportsDrill;
import '../../drill/drill_screen.dart';
import '../../drill/rust_drills.dart';
import '../../account_connection.dart';
import '../camera/camera_hold_screen.dart';
import '../camera/camera_lesson.dart';
import '../camera/camera_lesson_copy.dart';
import '../camera/camera_lesson_result.dart' show SessionStoreFactory;
import '../camera/mirror_camera.dart';
import '../camera/mirror_hold_screen.dart';

import 'package:ostinato_posture/ostinato_posture.dart' show PoseSource;

import '../../test_flow/test_flow_copy.dart';
import '../../test_flow/test_flow_screen.dart';
import '../../test_flow/test_flow_store.dart';
import '../../voice/ear_singing.dart';
import '../../voice/voice_copy.dart';
import '../../voice/voice_drill_copy.dart';
import '../../voice/voice_drill_screen.dart';
import '../../voice/voice_parts.dart';
import '../../voice/voice_parts_screen.dart';
import '../../voice/voice_rules.dart';
import '../../voice/voice_session.dart' show VoiceOutcome;
import '../../voice/voice_task.dart';
import '../../voice/voice_task_screen.dart';
import 'practice_progress_store.dart';
import 'practice_rhythm_copy.dart';
import 'practice_score.dart';
import 'practice_staff.dart';
import 'practice_staff_strip.dart';
import 'reference_listen.dart';
import 'reference_listen_bar.dart';
import 'sound_listen_bar.dart';
import 'v1_practice_catalog.dart';
import 'v1_course_catalog.dart';
import 'v1_course_copy.dart';
import 'v1_paywall_copy.dart';
import 'way_back.dart';

enum V1ReaderExit { closed, openNextLesson }

/// A v1 lesson this build cannot run in the measured practice loop: goal,
/// explanation, task, an honest note on what is not measured yet, and the
/// self-check (contract §3 Ö, §4.2). Tuner lessons open the tuner instead.
/// FK1: a single-note line plays as reference audio (target and open
/// tempo); other lines keep the honest "not in this build yet" note.
class V1LessonReaderScreen extends StatefulWidget {
  const V1LessonReaderScreen({
    super.key,
    required this.lesson,
    required this.checks,
    this.existing,
    this.hasNextLesson = false,
    this.tuner,
    this.port,
    this.testFlow,
    this.cameraSource,
    this.mirrorCamera,
    this.sessionStore,
    this.courseState,
    this.wayBack,
    this.voiceScreen,
    this.voiceDrillScreen,
    this.earSinging,
  });

  final V1CourseLesson lesson;
  final V1LessonChecks checks;
  final V1LessonCheck? existing;
  final bool hasNextLesson;

  /// Opens the tuner and returns today's check; defaults to [openTuner].
  final Future<TunerCheck?> Function(BuildContext context)? tuner;

  /// Where the single notes play; defaults to the audio root above this page.
  final ReferencePlaybackPort? Function(BuildContext context)? port;

  /// Section progress of test-flow checkpoints; defaults to the account's
  /// local store.
  final TestFlowProgress? testFlow;

  /// The camera lesson's pose source; defaults to the device camera.
  final PoseSource Function()? cameraSource;

  /// The hand lesson's mirror camera; defaults to the device front camera.
  final MirrorCamera Function()? mirrorCamera;

  /// Where a camera lesson's result is saved; defaults to the real store.
  final SessionStoreFactory? sessionStore;

  /// The course's unlock state when the lesson was opened; the done line says
  /// what finishing this lesson opened (O2-092-T3). Without it the line makes
  /// no claim about the next module.
  final V1CourseState? courseState;

  /// O2-096: opens the lessons a checkpoint names to practise first.
  final WayBack? wayBack;

  /// Opens the voice screen of a sung lesson (O2-155); defaults to the real
  /// one.
  final Future<VoiceOutcome?> Function(BuildContext context, VoiceTask task)?
  voiceScreen;

  /// Opens the questions of a voice lesson (O2-158) and says whether a round
  /// was passed; defaults to the real screen.
  final Future<bool?> Function(BuildContext context)? voiceDrillScreen;

  /// The age answer behind the sung part of an ear lesson; defaults to the one
  /// kept on this device. The page starts and disposes it.
  final EarSinging Function()? earSinging;

  @override
  State<V1LessonReaderScreen> createState() => _V1LessonReaderScreenState();
}

class _V1LessonReaderScreenState extends State<V1LessonReaderScreen> {
  late V1LessonCheck? _check = widget.existing;

  /// YENİ-13: the course's language file opens when the course opens.
  @override
  void initState() {
    super.initState();
    AppTranslationsDelegate.ensureCourse(_l.lesson.course).then((_) {
      if (mounted) setState(() {});
    });
    // O2-143: without the Rust bridge these lessons stay read and self-check.
    if (_rustDrill) {
      RustDrills.shared.load().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  /// The age question of a sung ear lesson; null in every other lesson.
  EarSinging? _ear;
  String? _earAccount;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!isSungEarLesson(_l.lesson)) return;
    final account = AccountScope.maybeOf(context);
    if (_ear != null && account?.currentUserId == _earAccount) return;
    _earAccount = account?.currentUserId;
    _ear?.dispose();
    _ear = (widget.earSinging?.call() ?? EarSinging.of(account))
      ..addListener(_earChanged);
    unawaited(_ear!.start());
  }

  void _earChanged() {
    if (mounted) setState(() {});
  }

  /// Without a yes to the age question a sung lesson is its on-screen version:
  /// no line of the page asks for singing, and its questions finish it.
  bool get _unsung => !(_ear?.allowed ?? true);

  /// What is ticked, by [_itemKeys]: the list changes when a drill closes or
  /// opens again while the page is shown (O2-143).
  final Set<Object> _ticked = {};
  bool _saving = false;
  bool _saveFailed = false;
  bool _tunerMissed = false;

  /// The question part of a camera (K8) or voice lesson passed here.
  bool _drillPassed = false;

  /// O2-155: the sung part of a voice lesson, behind its safety gate.
  late final VoiceTask? _voice = VoiceTask.of(_l.lesson);

  /// It was sung from this page and felt fine.
  bool _sung = false;

  /// "Go on without singing" was chosen: the singing is settled, the questions
  /// of the lesson are not.
  bool _withoutSinging = false;

  Future<void> _openVoice(VoiceTask task) async {
    final open = widget.voiceScreen;
    final VoiceOutcome? outcome;
    if (open != null) {
      outcome = await open(context, task);
    } else if (!ostinatoVoiceInBuild) {
      return;
    } else {
      final checks = await widget.checks.load();
      if (!mounted) return;
      outcome = await Navigator.of(context).push<VoiceOutcome>(
        MaterialPageRoute(
          builder: (_) {
            final signals =
                checks[kVoiceBeforeFirstHum]?.evidence ==
                V1CheckEvidence.drillPass;
            return VoiceTestPart.of(_l.id).isEmpty
                ? VoiceTaskScreen(
                    task: task,
                    stopSignalsPassed: signals,
                    questionsLeft: _check == null && _drillStillNeeded,
                  )
                : VoicePartsScreen(
                    lesson: _l.lesson,
                    stopSignalsPassed: signals,
                  );
          },
        ),
      );
    }
    if (!mounted) return;
    switch (outcome) {
      case VoiceOutcome.sung:
        // Sung after all: the earlier "without singing" no longer counts.
        setState(() {
          _sung = true;
          _withoutSinging = false;
        });
      case VoiceOutcome.withoutSinging when _check == null:
        setState(() => _withoutSinging = true);
        await _doneWithoutSinging();
      case _:
        break;
    }
  }

  /// It counts as done, as the person's own word, once no question is left.
  Future<void> _doneWithoutSinging() async {
    if (!_withoutSinging || _drillStillNeeded || _check != null) return;
    await _record(V1CheckEvidence.selfReport);
  }

  /// O2-164: the written keys of a piano lesson, played on a page of their own.
  late final PianoTask? _piano = ostinatoPianoInBuild
      ? PianoTask.of(_l.lesson)
      : null;

  /// O2-166: a lesson that asks for new lines to read.
  late final bool _reads =
      ostinatoPianoInBuild && _l.lesson.practice.line != null;

  void _openReading() {
    if (!ostinatoPianoInBuild) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => PianoReadingLines(
            lesson: _l.lesson,
            keyboard: MidiKeyboardHost.maybeOf(context),
            bluetooth: MidiKeyboardHost.bluetoothOf(context),
          ),
        ),
      ),
    );
  }

  /// O2-164: the lesson that measures how far the piano is from standard pitch.
  late final bool _tunesPiano =
      ostinatoPianoInBuild && _l.id == kPianoTuningLesson;

  Future<void> _openPianoTuning() async {
    if (!_tunesPiano) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => PianoTuningScreen(lesson: _l.lesson)),
    );
  }

  void _openPiano(PianoTask task) {
    if (!ostinatoPianoInBuild) return;
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => PianoTaskScreen(
            task: task,
            keyboard: MidiKeyboardHost.maybeOf(context),
            bluetooth: MidiKeyboardHost.bluetoothOf(context),
          ),
        ),
      ),
    );
  }

  V1CourseLesson get _l => widget.lesson;
  bool get _isTuner => _l.availability == V1LessonAvailability.tuner;

  /// F2.6: a `D` lesson whose drill this build can generate.
  bool get _hasDrill =>
      (_l.drillReady || _cameraDrill) &&
      !(_rustDrill && RustDrills.shared.closes(_l.lesson.practice.anyDrill));

  /// The questions of a voice lesson have a page of their own (O2-158).
  bool get _rustDrill => switch (_l.lesson.practice.anyDrill) {
    final drill? => _l.lesson.course != 'voc' && isRustDrill(drill),
    null => false,
  };

  /// YENİ-14: a drill-only lesson (measurement all `D`) whose drill this build
  /// cannot generate. Its task text describes on-screen questions, which
  /// contradicts the banner, so the task section is hidden.
  bool get _taskContradictsBanner =>
      _l.availability == V1LessonAvailability.drillSoon &&
      !_hasDrill &&
      _l.lesson.practice.measurement.every((c) => c == 'D');

  /// YENİ-59: a mixed lesson (measurement beyond `D`) whose drill is closed.
  /// Its task still names on-screen questions, so a note says to skip them.
  bool get _taskNamesClosedDrill =>
      _l.availability == V1LessonAvailability.drillSoon &&
      !_hasDrill &&
      !_taskContradictsBanner &&
      _l.lesson.practice.measurement.contains('D');

  /// K8: the question part of a camera lesson (finger numbers). Passing it
  /// is one half of the lesson; the checklist is the other, so it does not
  /// complete the lesson on its own.
  bool get _cameraDrill =>
      _l.availability == V1LessonAvailability.camera &&
      switch (_l.lesson.practice.anyDrill) {
        final drill? => supportsDrill(drill),
        null => false,
      };

  /// O2-158: the questions of a voice lesson; ticking its list is not enough.
  bool get _voiceDrill => _l.lesson.course == 'voc' && _l.drillReady;

  bool get _drillStillNeeded => (_cameraDrill || _voiceDrill) && !_drillPassed;

  /// The questions are the whole lesson: a passed round completes it.
  bool get _drillIsAll =>
      !_cameraDrill &&
      (!_voiceDrill ||
          _l.lesson.practice.measurement.every((code) => code == 'D'));

  /// The page of a camera lesson whose camera part this build does not run.
  V1WithoutCamera? get _withoutCamera =>
      _l.availability == V1LessonAvailability.camera && _camera == null
      ? _l.lesson.practice.withoutCamera
      : null;

  /// K8: the camera part this build runs for this lesson, if any.
  CameraLesson? get _camera => _l.availability == V1LessonAvailability.camera
      ? v1CameraLessons[_l.id]
      : null;

  /// The optional mirror rehearsal of a lesson whose practice this build does
  /// not measure yet: the practice screen, which carries the same card, does
  /// not open for it (O2-078, `gtr-s2-m06-01`).
  MirrorRehearsal? get _rehearsal => v1MirrorRehearsals[_l.id];
  bool _mirrorOpening = false;

  Future<void> _openRehearsal(MirrorRehearsal rehearsal) async {
    if (_mirrorOpening) return;
    _mirrorOpening = true;
    try {
      // The reference audio and the camera screen never overlap.
      if (_listen.busy) await _listen.stop();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await openMirrorHold(
        context,
        title: _l.lesson.title.of(context),
        holdSeconds: rehearsal.holdSeconds,
        camera: widget.mirrorCamera,
        liveLine: rehearsal.focus.liveLine,
        timeUpLine: CameraLessonCopy.rehearsalTimeUp,
        deniedLine: CameraLessonCopy.rehearsalDenied,
        unavailableLine: CameraLessonCopy.rehearsalUnavailable,
      );
    } finally {
      _mirrorOpening = false;
    }
  }

  /// A lesson that is only a drill: no playing or singing part.
  bool get _drillOnly => _l.lesson.practice.measurement.every((m) => m == 'D');

  DrillPassNote get _passNote => _cameraDrill
      ? DrillPassNote.cameraLesson
      : _drillOnly || _unsung
      ? DrillPassNote.lesson
      : _l.lesson.course == 'ear'
      ? DrillPassNote.singing
      : DrillPassNote.playing;

  /// A checkpoint run part by part by the test flow.
  bool get _hasTestFlow => _l.lesson.practice.sections.isNotEmpty;

  /// O2-166: a test the app judges at the keys. Its parts bring their own
  /// listening, and no checklist can stand in for playing them.
  bool get _playedTest =>
      _l.lesson.practice.sections.any((s) => s.kind == V1SectionKind.keys);

  Future<void> _openTestFlow() async {
    final store =
        widget.testFlow ??
        TestFlowStore(
          accountUserId: AccountScope.maybeOf(context)?.currentUserId,
        );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TestFlowScreen(
          lesson: _l.lesson,
          store: store,
          checks: widget.checks,
          wayBack: widget.wayBack,
          earSinging: _ear,
        ),
      ),
    );
    final checks = await widget.checks.load();
    if (mounted) setState(() => _check = checks[_l.id] ?? _check);
  }

  /// A singing lesson whose on-screen version decides it, by answers.
  bool get _singingAlternative =>
      _hasDrill && _l.lesson.practice.alternative != null;

  Future<void> _openDrill() async {
    if (_voiceDrill) {
      final open = widget.voiceDrillScreen;
      return _drillClosed(
        await (open != null
            ? open(context)
            : !ostinatoVoiceInBuild
            ? null
            : Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => VoiceDrillScreen(lesson: _l.lesson),
                ),
              )),
      );
    }
    final drill = _l.lesson.practice.anyDrill!;
    final passed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DrillScreen(
          drill: drill,
          title: _l.lesson.title.of(context),
          lessonId: _l.lesson.id,
          course: _l.lesson.course,
          minCorrect: _l.lesson.practice.pass.minCorrect,
          passNote: _passNote,
          wayBack: WayBackCard(
            wayBack: widget.wayBack,
            ids: _l.lesson.practice.goBack,
            heading: V1CourseCopy.wayBackFailed,
          ),
        ),
      ),
    );
    await _drillClosed(passed);
  }

  Future<void> _drillClosed(bool? passed) async {
    if (!mounted) return;
    // The bridge may have failed on the way: show the closed state then.
    if (passed != true) return setState(() {});
    setState(() => _drillPassed = true);
    if (_drillIsAll) return _record(V1CheckEvidence.drillPass);
    await _doneWithoutSinging();
  }

  /// FK1: only a written single-note line has a reference to synthesize
  /// (chord charts and technique lines would sound misleading).
  late final PracticeScore? _referenceScore = () {
    if (_l.lesson.course != 'gtr' || _l.lesson.practice.sequence == null) {
      return null;
    }
    if (V1PracticeCatalog.technique.hasMatch(_l.lesson.practice.sequence!)) {
      return null;
    }
    final score = V1PracticeCatalog.scoreOf(_l.lesson);
    return score != null && score.hasPitches ? score : null;
  }();

  /// O2-164: the single notes this page plays to compare with. A lesson that
  /// has none shows no reference section and names no reference.
  late final ({List<int> midis, DrillSound sound})? _noteRow = lessonNoteRow(
    _l.lesson,
  );
  late final ReferenceListenController _listen = ReferenceListenController();

  @override
  void dispose() {
    _listen.dispose();
    _ear?.dispose();
    super.dispose();
  }

  List<Object> get _itemKeys => _l.lesson.selfCheck.isNotEmpty
      ? _l.lesson.selfCheck
      : [for (final (copy, _) in _genericItems) copy];

  List<(UiCopy, Map<String, Object?>)> get _genericItems {
    final target = _l.lesson.practice.tempo?.target;
    // Only the guitar course has a guitar in hand.
    if (_l.lesson.course != 'gtr') {
      return [
        // The task is hidden on a drill-only lesson; do not point at it.
        if (!_taskContradictsBanner) (V1CourseCopy.earTaskDone, const {}),
        if (_l.availability == V1LessonAvailability.drillSoon)
          (V1CourseCopy.earExplain, const {})
        else
          target == null
              ? (V1CourseCopy.earSteady, const {})
              : (V1CourseCopy.earTempo, {'v0': target}),
      ];
    }
    if (_l.availability == V1LessonAvailability.drillSoon) {
      return [
        if (!_taskContradictsBanner) (V1CourseCopy.genericTaskDone, const {}),
        (V1CourseCopy.genericExplain, const {}),
      ];
    }
    return [
      (V1CourseCopy.genericPlayedThrough, const {}),
      target == null
          ? (V1CourseCopy.genericSteady, const {})
          : (V1CourseCopy.genericTempo, {'v0': target}),
      (V1CourseCopy.genericClear, const {}),
    ];
  }

  List<String> _items(BuildContext context) => _l.lesson.selfCheck.isNotEmpty
      ? [for (final t in _l.lesson.selfCheck) t.of(context)]
      : [
          for (final (copy, values) in _genericItems)
            _l.lesson.tempoSign(uiText(context, copy, values: values)),
        ];

  /// O2-092-T3: what the lesson's record opened, from the real unlock state.
  V1ReaderUnlock get _unlock {
    final state = widget.courseState;
    final check = _check;
    if (state == null || check == null) return V1ReaderUnlock.opensNothing;
    return V1CourseState(state.catalog, state.records, {
      ...state.checks,
      _l.id: check,
    }, startedTests: state.startedTests).readerUnlock(_l);
  }

  /// What a passed test shows: how many parts were measured and answered.
  String _testPassed(BuildContext context) {
    final parts = _l.requiredParts;
    return parts.measured == 0
        ? uiText(context, TestFlowCopy.resultAnswered)
        : uiText(
            context,
            TestFlowCopy.resultPassed,
            values: {'v0': parts.measured, 'v1': parts.answered},
          );
  }

  /// At the end of the free level: what opened still needs a membership.
  String _doneText(BuildContext context) {
    final done = _doneOnly(context);
    final level = v1FreeLevel(_l.lesson.course);
    final opened = const {
      V1ReaderUnlock.openedMeasured,
      V1ReaderUnlock.openedNotMeasured,
    }.contains(_unlock);
    if (!ostinatoPaidFeaturesAvailable ||
        !opened ||
        level == null ||
        _l.id != '${_l.lesson.course}-s$level-test') {
      return done;
    }
    final scope = uiText(
      context,
      V1PaywallCopy.freeScope,
      values: {'v0': level},
    );
    return '$done\n$scope';
  }

  String _doneOnly(BuildContext context) {
    if (_check?.evidence != V1CheckEvidence.testPass) {
      return uiText(context, _doneCopy);
    }
    final passed = _testPassed(context);
    final opened = switch (_unlock) {
      V1ReaderUnlock.openedMeasured => V1CourseCopy.readerModuleOpen,
      V1ReaderUnlock.openedNotMeasured => V1CourseCopy.readerModuleOpenAnswered,
      _ => null,
    };
    return opened == null ? passed : '$passed ${uiText(context, opened)}';
  }

  UiCopy get _doneCopy {
    final evidence = _check?.evidence;
    final drill = evidence == V1CheckEvidence.drillPass;
    final held = _l.availability == V1LessonAvailability.held;
    switch (_unlock) {
      case V1ReaderUnlock.openedMeasured:
        return V1CourseCopy.readerOpenedMeasured;
      case V1ReaderUnlock.needsPass:
        return V1CourseCopy.readerStillNeeded;
      case V1ReaderUnlock.openedNotMeasured:
        if (drill) return V1CourseCopy.readerOpenedDrill;
        if (held) return V1CourseCopy.readerHeldDone;
      case V1ReaderUnlock.opensNothing:
        break;
    }
    if (drill) return _passNote.saved;
    return V1CourseCopy.readerDoneSelf;
  }

  Future<void> _record(V1CheckEvidence evidence) async {
    final accountId = AccountScope.maybeOf(context)?.currentUserId;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      final saved = await widget.checks.record(_l.id, evidence);
      // O2-144: "done" is practice. A drill has already counted its set, and
      // tuning is not practice.
      if (evidence == V1CheckEvidence.selfReport) {
        final goal = WeeklyGoalStore(accountUserId: accountId);
        final course = PracticeCourse.forLessonCourse(_l.lesson.course);
        // O2-155: sung on the voice screen is practice in the app; a tick
        // alone is the learner's own mark.
        _sung
            ? recordLessonPracticeInBackground(goal, course)
            : recordSelfMarkedPracticeInBackground(goal, course);
      }
      if (!mounted) return;
      setState(() {
        _check = saved;
        _saving = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
    }
  }

  bool _tunerOpening = false;

  Future<void> _tune() async {
    if (_tunerOpening) return;
    _tunerOpening = true;
    final TunerCheck? check;
    try {
      // The strings of this page must not sound into the tuner.
      if (_listen.busy) await _listen.stop();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      check = await (widget.tuner ?? (c) => openTuner(c))(context);
    } finally {
      _tunerOpening = false;
    }
    if (!mounted) return;
    final tuned =
        check != null &&
        check.allInTune &&
        check.presetId == TuningPresets.guitarStandard.id;
    setState(() {
      _tunerMissed = !tuned;
    });
    if (tuned) await _record(V1CheckEvidence.tunerCheck);
  }

  UiCopy get _banner => switch (_l.availability) {
    _ when _unsung =>
      _hasTestFlow ? TestFlowCopy.intro : DrillCopy.bannerReadyDrillOnly,
    // Test flow and singing alternatives come before the generic banners.
    _ when _playedTest => TestFlowCopy.bannerPlayed,
    _ when _l.isOwnCheckTest => TestFlowCopy.own,
    _ when _hasTestFlow =>
      _l.requiredParts.measured == 0
          ? TestFlowCopy.bannerAnswers
          : TestFlowCopy.banner,
    _ when _voice != null => VoiceCopy.banner,
    _ when _voiceDrill => VoiceDrillCopy.banner,
    _ when _piano != null || _reads => PianoCopy.banner,
    _ when _tunesPiano => PianoTuningCopy.banner,
    // Its on-screen questions pass this checkpoint; a tick opens nothing.
    _ when _l.passable => V1CourseCopy.bannerHeldDrill,
    _ when _singingAlternative => DrillCopy.bannerSingingAlternative,
    V1LessonAvailability.selfCheck => V1CourseCopy.bannerSelfCheck,
    V1LessonAvailability.selfCheckLesson => V1CourseCopy.bannerSelfCheckLesson,
    V1LessonAvailability.camera when _camera?.part == CameraPart.mirror =>
      CameraLessonCopy.mirrorBanner,
    V1LessonAvailability.camera when _camera != null =>
      CameraLessonCopy.bannerHint,
    V1LessonAvailability.camera => V1CourseCopy.bannerCamera,
    V1LessonAvailability.drillSoon =>
      !_hasDrill
          ? V1CourseCopy.bannerDrill
          : _drillOnly
          ? DrillCopy.bannerReadyDrillOnly
          : _l.lesson.course != 'ear'
          ? DrillCopy.bannerReady
          : DrillCopy.bannerReadySinging,
    V1LessonAvailability.held => V1CourseCopy.bannerHeld,
    V1LessonAvailability.tuner ||
    V1LessonAvailability.measured => V1CourseCopy.bannerTuner,
  };

  UiCopy? get _reason => switch (_l.reason) {
    // Its banner says how the lesson runs; the others speak of a guitar line.
    _
        when _voice != null ||
            _piano != null ||
            _reads ||
            _tunesPiano ||
            _playedTest =>
      null,
    V1PendingReason.chords => V1CourseCopy.reasonChords,
    V1PendingReason.pitchTrack => V1CourseCopy.reasonPitchTrack,
    V1PendingReason.piano => V1CourseCopy.reasonPianoNow(),
    V1PendingReason.technique => V1CourseCopy.reasonTechnique,
    V1PendingReason.notation => V1CourseCopy.reasonNotation,
    // The camera and drill banners already say what is missing.
    V1PendingReason.camera ||
    V1PendingReason.drill ||
    V1PendingReason.none => null,
  };

  late final _twoVoices = twoVoiceLine(
    _l.lesson.id,
    _l.lesson.practice.sequence,
  );

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final lesson = _l.lesson;
    final tempo = lesson.practice.tempo;
    final done = _check != null;
    final heading = hankenText(
      size: OstinatoType.bodyPlus,
      weight: FontWeight.w600,
    );
    final body = hankenText(size: OstinatoType.smallPlus, height: 1.45);
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: heading),
          const SizedBox(height: OstinatoSpace.xsPlus),
          ...children,
        ],
      ),
    );
    final items = _items(context);
    final goal = _withoutCamera?.goal ?? lesson.goal;
    final points = [
      for (final (i, point) in lesson.explanation.indexed)
        if (!(_withoutCamera?.hide.contains(i) ?? false) &&
            !(_unsung && speaksOfSinging(point)))
          point,
    ];
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.lg,
            OstinatoSpace.smPlus,
            OstinatoSpace.lg,
            OstinatoSpace.xxlMinus,
          ),
          children: [
            TextRow(
              children: [
                GlassIconButton(
                  icon: '‹',
                  semanticLabel: localized(context, 'Back', 'Geri'),
                  onTap: () => Navigator.of(context).pop(V1ReaderExit.closed),
                ),
                const SizedBox(width: OstinatoSpace.md),
                Expanded(
                  child: Text(
                    lesson.title.of(context),
                    style: hankenText(
                      size: OstinatoType.titlePlus,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (lesson.expertPending) ...[
              // OST-017: the honest label, on every lesson whose content has
              // not been signed off by an expert yet.
              const SizedBox(height: OstinatoSpace.sm),
              Text(
                uiText(context, SettingsCopy.expertReviewPending),
                key: const Key('v1-reader-expert-pending'),
                style: hankenText(
                  size: OstinatoType.caption,
                  color: palette.textMuted,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: OstinatoSpace.md),
            GlassCard(
              key: const Key('v1-reader-banner'),
              padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // An answer to the age question changes it.
                  Semantics(
                    container: _ear != null,
                    liveRegion: _ear?.answered ?? false,
                    child: Text(
                      // Only the tuner banner has {v0}. A value the message
                      // does not use trips the catalog's placeholder check and
                      // the banner falls back to English (12 locales).
                      _banner == V1CourseCopy.bannerTuner
                          ? uiText(
                              context,
                              _banner,
                              values: {
                                'v0': kDefaultTunerToleranceCents.round(),
                              },
                            )
                          : uiText(context, _banner),
                      style: body,
                    ),
                  ),
                  if (_reason != null) ...[
                    const SizedBox(height: OstinatoSpace.xsPlus),
                    Text(
                      uiText(context, _reason!),
                      key: const Key('v1-reader-reason'),
                      style: hankenText(
                        size: OstinatoType.captionPlus,
                        color: palette.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_ear case final ear? when EarAgeCard.shows(ear)) ...[
              const SizedBox(height: OstinatoSpace.md),
              EarAgeCard(singing: ear),
            ],
            if (!(_unsung && speaksOfSinging(goal)))
              section(uiText(context, V1CourseCopy.readerGoal), [
                Text(goal.of(context), style: body),
              ]),
            if (points.isNotEmpty || !_unsung)
              section(uiText(context, V1CourseCopy.readerExplanation), [
                for (final point in points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OstinatoSpace.xs),
                    child: Text('• ${point.of(context)}', style: body),
                  ),
              ]),
            if (!_taskContradictsBanner && !_unsung)
              section(uiText(context, V1CourseCopy.readerTask), [
                if (_taskNamesClosedDrill) ...[
                  Text(
                    uiText(context, V1CourseCopy.taskDrillClosed),
                    style: body.copyWith(fontStyle: FontStyle.italic),
                  ),
                  const SizedBox(height: OstinatoSpace.xs),
                ],
                Text(
                  (_withoutCamera?.task ?? lesson.practice.task).of(context),
                  style: body,
                ),
                if (tempo != null) ...[
                  const SizedBox(height: OstinatoSpace.xs),
                  Text(
                    lesson.tempoSign(
                      uiText(
                        context,
                        V1CourseCopy.readerTempo,
                        values: {'v0': tempo.open, 'v1': tempo.target},
                      ),
                    ),
                    style: monoText(
                      size: OstinatoType.caption,
                      color: palette.textMono,
                    ),
                  ),
                ],
              ]),
            if (_twoVoices case final bars?)
              section(uiText(context, PracticeStaffCopy.bothVoices), [
                TwoVoiceStaff(bars: bars),
              ]),
            if (_voice case final voice?)
              section(uiText(context, VoiceCopy.section), [
                FilledButton.icon(
                  key: const Key('v1-reader-voice'),
                  onPressed: _saving
                      ? null
                      : () => unawaited(_openVoice(voice)),
                  icon: const Icon(Icons.graphic_eq),
                  label: Text(uiText(context, VoiceCopy.open)),
                ),
              ]),
            if (_reads)
              section(uiText(context, PianoCopy.section), [
                FilledButton.icon(
                  key: const Key('v1-reader-piano-lines'),
                  onPressed: _saving ? null : _openReading,
                  icon: const Icon(Icons.piano),
                  label: Text(uiText(context, PianoCopy.openLines)),
                ),
              ]),
            if (_piano case final piano?)
              section(uiText(context, PianoCopy.section), [
                FilledButton.icon(
                  key: const Key('v1-reader-piano'),
                  onPressed: _saving ? null : () => _openPiano(piano),
                  icon: const Icon(Icons.piano),
                  label: Text(uiText(context, PianoCopy.open)),
                ),
              ]),
            if (_tunesPiano)
              section(uiText(context, PianoTuningCopy.section), [
                FilledButton.icon(
                  key: const Key('v1-reader-piano-tuning'),
                  onPressed: _saving
                      ? null
                      : () => unawaited(_openPianoTuning()),
                  icon: const Icon(Icons.piano),
                  label: Text(uiText(context, PianoTuningCopy.open)),
                ),
              ]),
            if (_hasTestFlow)
              section(uiText(context, TestFlowCopy.title), [
                if (pianoTestRule(lesson) case final rule?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
                    child: Text(
                      rule.of(context),
                      key: const Key('v1-reader-pass-rule'),
                      style: body,
                    ),
                  ),
                FilledButton.icon(
                  key: const Key('v1-reader-test-flow'),
                  onPressed: () => unawaited(_openTestFlow()),
                  icon: const Icon(Icons.checklist),
                  label: Text(uiText(context, TestFlowCopy.open)),
                ),
              ])
            else if (_hasDrill)
              section(uiText(context, DrillCopy.section), [
                FilledButton.icon(
                  key: const Key('v1-reader-drill'),
                  onPressed: _saving ? null : () => unawaited(_openDrill()),
                  icon: const Icon(Icons.quiz_outlined),
                  label: Text(
                    !_voiceDrill && lesson.practice.anyDrill!.type == 'ordering'
                        ? uiText(context, DrillCopy.startOne)
                        : uiText(
                            context,
                            DrillCopy.start,
                            values: {'v0': lesson.practice.anyDrill!.count},
                          ),
                  ),
                ),
              ]),
            if (_camera case final camera?)
              switch (camera.part) {
                CameraPart.trunkHint =>
                  section(uiText(context, CameraLessonCopy.section), [
                    Text(uiText(context, CameraLessonCopy.intro), style: body),
                    const SizedBox(height: OstinatoSpace.sm),
                    FilledButton.icon(
                      key: const Key('v1-reader-camera'),
                      onPressed: () => unawaited(
                        openCameraHold(
                          context,
                          title: lesson.title.of(context),
                          holdSeconds: camera.holdSeconds,
                          lessonId: lesson.id,
                          source: widget.cameraSource,
                          sessionStore: widget.sessionStore,
                        ),
                      ),
                      icon: const Icon(Icons.videocam_outlined),
                      label: Text(uiText(context, CameraLessonCopy.start)),
                    ),
                  ]),
                CameraPart.mirror =>
                  section(uiText(context, CameraLessonCopy.mirrorSection), [
                    Text(
                      uiText(context, CameraLessonCopy.mirrorIntro),
                      style: body,
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    FilledButton.icon(
                      key: const Key('v1-reader-mirror'),
                      onPressed: () => unawaited(
                        openMirrorHold(
                          context,
                          title: lesson.title.of(context),
                          holdSeconds: camera.holdSeconds,
                          camera: widget.mirrorCamera,
                        ),
                      ),
                      icon: const Icon(Icons.videocam_outlined),
                      label: Text(
                        uiText(context, CameraLessonCopy.mirrorStart),
                      ),
                    ),
                  ]),
              },
            if (_rehearsal case final rehearsal?)
              section(uiText(context, CameraLessonCopy.mirrorSection), [
                Text(
                  uiText(
                    context,
                    rehearsal.focus.intro,
                    values: {'v0': rehearsal.holdSeconds},
                  ),
                  style: body,
                ),
                const SizedBox(height: OstinatoSpace.sm),
                OutlinedButton.icon(
                  key: const Key('v1-reader-mirror-rehearsal'),
                  onPressed: () => unawaited(_openRehearsal(rehearsal)),
                  icon: const Icon(Icons.videocam_outlined),
                  label: Text(uiText(context, CameraLessonCopy.mirrorStart)),
                ),
              ]),
            if (_noteRow case final row?)
              section(uiText(context, V1CourseCopy.readerReference), [
                SoundListenBar(
                  key: const Key('v1-reader-reference'),
                  controller: _listen,
                  sound: row.sound,
                  port: widget.port,
                  label: uiText(
                    context,
                    PianoTuningCopy.listen,
                    values: {
                      'v0': [
                        for (final midi in row.midis)
                          musicPitch(context, midiNoteName(midi)),
                      ].join(', '),
                    },
                  ),
                ),
              ])
            else if (_referenceScore case final score?
                when lesson.referenceAudio.kinds.isNotEmpty && !_isTuner)
              section(uiText(context, V1CourseCopy.readerReference), [
                ReferenceListenBar(
                  key: const Key('v1-reader-reference'),
                  controller: _listen,
                  score: score,
                  tempoSign: lesson.tempoSign,
                  tempos: [
                    _l.lesson.practice.tempo?.target ?? 60,
                    _l.lesson.practice.tempo?.open ?? 60,
                  ],
                ),
              ]),
            // Nothing was judged on a page without a drill or test: offered,
            // not asked for. A drill or test part says it after a miss.
            if (!done && !_hasTestFlow && !_hasDrill)
              WayBackCard(
                wayBack: widget.wayBack,
                ids: lesson.practice.goBack,
                heading: V1CourseCopy.wayBackHard,
              ),
            if (_isTuner)
              ..._tunerPart(context, body)
            else
              ..._selfCheckPart(context, items, done, body),
            if (_saveFailed)
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.sm),
                child: Text(
                  uiText(context, V1CourseCopy.readerSaveFailed),
                  style: hankenText(
                    size: OstinatoType.captionPlus,
                    color: palette.warnInk,
                  ),
                ),
              ),
            if (done && widget.hasNextLesson)
              Padding(
                padding: const EdgeInsets.only(top: OstinatoSpace.md),
                child: OutlinedButton(
                  key: const Key('v1-reader-next'),
                  onPressed: () =>
                      Navigator.of(context).pop(V1ReaderExit.openNextLesson),
                  child: Text(uiText(context, V1CourseCopy.readerNext)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _tunerPart(BuildContext context, TextStyle body) {
    final palette = OstinatoPalette.of(context);
    final tuned = _check?.evidence == V1CheckEvidence.tunerCheck;
    return [
      const SizedBox(height: OstinatoSpace.lg),
      FilledButton.icon(
        key: const Key('v1-reader-tuner'),
        onPressed: _saving ? null : () => unawaited(_tune()),
        icon: const Icon(Icons.tune),
        label: Text(uiText(context, V1CourseCopy.readerOpenTuner)),
      ),
      if (tuned)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text(
            uiText(context, V1CourseCopy.readerTuned),
            key: const Key('v1-reader-status'),
            style: hankenText(size: OstinatoType.small, color: palette.success),
          ),
        )
      else if (_tunerMissed)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text(
            uiText(context, V1CourseCopy.readerNotTuned),
            key: const Key('v1-reader-status'),
            style: body,
          ),
        ),
    ];
  }

  List<Widget> _selfCheckPart(
    BuildContext context,
    List<String> items,
    bool done,
    TextStyle body,
  ) {
    final palette = OstinatoPalette.of(context);
    final keys = _itemKeys;
    final allTicked = _ticked.containsAll(keys);
    final status = Text(
      _doneText(context),
      key: const Key('v1-reader-status'),
      style: hankenText(
        size: OstinatoType.small,
        color: palette.textMuted,
        height: 1.4,
      ),
    );
    if (_playedTest || _l.isOwnCheckTest) return [if (done) status];
    // Its list asks how the singing went. What was done before stays done.
    if (_unsung) {
      return [
        if (done) ...[const SizedBox(height: OstinatoSpace.lg), status],
      ];
    }
    // Passed by answers or a test: no list of ticks the learner never made.
    final passed =
        _check?.evidence == V1CheckEvidence.drillPass ||
        _check?.evidence == V1CheckEvidence.testPass;
    // A sung lesson is also done without singing, with no box ticked; the
    // record does not say which way it was. Only ticks made here are shown.
    final untold = done && _voice != null && !keys.any(_ticked.contains);
    final noList = passed || untold;
    return [
      if (noList)
        const SizedBox(height: OstinatoSpace.lg)
      else
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.lg),
          child: Text(
            uiText(context, V1CourseCopy.chipSelfCheckLesson),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
        ),
      for (var i = 0; !noList && i < items.length; i++)
        CheckboxListTile(
          key: Key('v1-reader-check-$i'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: done && _voice == null || _ticked.contains(keys[i]),
          onChanged: done
              ? null
              : (v) => setState(
                  () => v ?? false
                      ? _ticked.add(keys[i])
                      : _ticked.remove(keys[i]),
                ),
          title: Text(items[i], style: body),
        ),
      if (done)
        status
      else ...[
        if (!allTicked)
          Text(
            uiText(context, V1CourseCopy.readerTickAll),
            style: hankenText(
              size: OstinatoType.captionPlus,
              color: palette.textMuted,
            ),
          ),
        if (_drillStillNeeded)
          Text(
            uiText(
              context,
              _voiceDrill
                  ? VoiceDrillCopy.drillFirst
                  : CameraLessonCopy.drillFirst,
            ),
            key: const Key('v1-reader-drill-first'),
            style: hankenText(
              size: OstinatoType.captionPlus,
              color: palette.textMuted,
            ),
          ),
        // After a failed save the way there is open again.
        if (_voice != null && !_sung && !(_withoutSinging && _drillStillNeeded))
          Text(
            uiText(context, VoiceCopy.openFirst),
            key: const Key('v1-reader-voice-first'),
            style: hankenText(
              size: OstinatoType.captionPlus,
              color: palette.textMuted,
            ),
          ),
        const SizedBox(height: OstinatoSpace.sm),
        FilledButton(
          key: const Key('v1-reader-mark-done'),
          onPressed:
              allTicked &&
                  !_saving &&
                  !_drillStillNeeded &&
                  (_voice == null || _sung)
              ? () => unawaited(_record(V1CheckEvidence.selfReport))
              : null,
          child: Text(uiText(context, V1CourseCopy.readerMarkDone)),
        ),
      ],
    ];
  }
}
