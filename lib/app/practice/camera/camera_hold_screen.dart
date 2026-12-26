import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../camera_pose_source.dart';
import '../../camera_session.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../design/widgets.dart';
import '../../tuner/tuner_copy.dart';
import '../../ui_copy.dart';
import '../../screens/review_screen.dart' show SessionSummary;
import 'camera_lesson_copy.dart';
import 'camera_lesson_result.dart';

/// The guitar posture contract (trunk tilt band and cue threshold).
Future<PostureContract> loadGuitarPostureContract() async =>
    PostureContract.fromJson(
      await rootBundle.loadString('assets/config/posture-contract.json'),
      'guitar',
    );

/// K8: hold a position for [holdSeconds] while the camera watches the
/// trunk tilt. The hint is [LeanHintRule]'s (O2-077): the learner's own first
/// comfortable position is the reference, a clear and lasting lean from it
/// gives a hint, and anything uncertain gives none. [PostureEvaluator] only
/// counts frames for the summary; its cue is not used here. No score; only
/// the counts are saved, no frame kept: the lesson's checklist decides
/// completion.
class CameraHoldScreen extends StatefulWidget {
  const CameraHoldScreen({
    super.key,
    required this.title,
    required this.holdSeconds,
    required this.lessonId,
    this.source,
    this.contract,
    this.sessionStore,
  });

  final String title;
  final int holdSeconds;

  /// The v1 lesson id the result is saved under.
  final String lessonId;

  /// Defaults to the real [SessionStore].
  final SessionStoreFactory? sessionStore;

  /// Makes a camera; called again when the learner comes back to the app.
  /// Defaults to the device camera; permission is asked when it starts.
  final PoseSource Function()? source;

  /// Defaults to [loadGuitarPostureContract].
  final Future<PostureContract>? contract;

  @override
  State<CameraHoldScreen> createState() => _CameraHoldScreenState();
}

class _CameraHoldScreenState extends State<CameraHoldScreen>
    with WidgetsBindingObserver {
  PoseSource? _source; // null: not opened yet, or let go
  final LeanHintRule _rule = LeanHintRule();
  PostureEvaluator? _evaluator;
  StreamSubscription<SurfaceState>? _statusSub;
  StreamSubscription<PoseFrame>? _frameSub;
  int _opening = 0; // an older open that comes back late is dropped
  bool _leaving = false;

  SurfaceState _state = const Starting();
  LeanPhase _phase = LeanPhase.takingReference;
  late int _left = widget.holdSeconds;
  Timer? _timer;
  bool _frameSinceTick = false;
  int _sampleCount = 0;
  int _outCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  /// In the background the camera is let go and the time stands still; back in
  /// the app it opens again and takes a new first position (as the mirror).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_leaving) return;
    switch (state) {
      // Not `inactive`: the permission dialog makes the app inactive.
      case AppLifecycleState.paused ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        _release();
        // A refusal stays on the screen and is not asked again on return.
        if (_state is! PermissionDeniedRetriable) {
          setState(() => _show(const Starting()));
        }
      case AppLifecycleState.resumed:
        if (_source == null && _state is! PermissionDeniedRetriable) {
          unawaited(_open());
        }
      case AppLifecycleState.inactive:
        // The camera gives no reading now; the last one starts no second.
        _frameSinceTick = false;
    }
  }

  void _show(SurfaceState state) {
    _state = state;
    _rule.restart();
    _phase = LeanPhase.takingReference;
  }

  Future<void> _open() async {
    final int opening = ++_opening;
    final PostureContract contract;
    try {
      contract = await (widget.contract ?? loadGuitarPostureContract());
    } on Object {
      if (mounted && opening == _opening) {
        setState(() => _state = const SetupFailed('no-contract'));
      }
      return;
    }
    if (!mounted || opening != _opening) return;
    _evaluator ??= PostureEvaluator(contract: contract);
    final PoseSource source = widget.source?.call() ?? CameraPoseSource();
    _source = source;
    _statusSub = source.status.listen((s) {
      if (!mounted || !identical(source, _source)) return;
      if (source is CameraPoseSource && !source.canObserveStatus) return;
      setState(() => _show(s));
    });
    _frameSub = source.frames.listen((f) {
      if (!mounted || !identical(source, _source)) return;
      if (source is CameraPoseSource && !source.canObserveFrames) return;
      final phase = _rule.add(f);
      // What is not clearly in view, or moved, is not counted either.
      final s = phase == LeanPhase.hidden
          ? const NoPersonVisible()
          : _evaluator!.evaluate(f);
      if (s is Measuring && !_rule.moving) {
        _sampleCount++;
        if (!s.inBand) _outCount++;
      }
      setState(() {
        _state = s;
        _phase = phase;
        _frameSinceTick = true;
        _timer ??= Timer.periodic(const Duration(seconds: 1), _tick);
      });
    });
    observeCameraWork(source.start());
  }

  void _tick(Timer t) {
    if (!mounted) return;
    // No picture for a second (Control Center open, camera failed): the time
    // stands still, and a hint may no longer be true.
    if (!_frameSinceTick) {
      if (_phase == LeanPhase.hint) setState(() => _phase = _rule.pause());
      return;
    }
    setState(() {
      _left = (_left - 1).clamp(0, widget.holdSeconds);
      _frameSinceTick = false;
    });
    if (_left == 0) {
      _leave();
      finishCameraLesson(
        context,
        lessonId: widget.lessonId,
        title: widget.title,
        sessionStore: widget.sessionStore,
        summary: SessionSummary(
          elapsedSeconds: widget.holdSeconds,
          sampleCount: _sampleCount,
          outCount: _outCount,
        ),
      );
    }
  }

  /// No tick may follow: while the screen slides away it would still end the
  /// lesson, on the page below.
  void _leave() {
    _leaving = true;
    _release();
  }

  void _release() {
    ++_opening;
    _timer?.cancel();
    _timer = null;
    final source = _source;
    if (source == null) return;
    _source = null;
    // Stop first (it retires the camera lease), then drop the listeners.
    observeCameraWork(
      Future.wait<void>([
        source.stop(),
        ?_statusSub?.cancel(),
        ?_frameSub?.cancel(),
      ]),
    );
    _statusSub = null;
    _frameSub = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final body = hankenText(size: OstinatoType.body, height: 1.45);
    final hint = _phase == LeanPhase.hint;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leave();
      },
      child: Scaffold(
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
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: OstinatoSpace.md),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: hankenText(
                        size: OstinatoType.titlePlus,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: OstinatoSpace.lg),
              Text(
                _left == 0
                    ? uiText(context, CameraLessonCopy.timeUp)
                    : uiText(
                        context,
                        CameraLessonCopy.timeLeft,
                        values: {'v0': _left},
                      ),
                key: const Key('camera-hold-time'),
                style: hankenText(
                  size: OstinatoType.display,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              // The hint replaces the status line.
              if (_left > 0 && !hint)
                GlassCard(
                  key: const Key('camera-hold-status'),
                  padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
                  child: Text(_statusText(context), style: body),
                ),
              if (_left > 0 && hint)
                GlassCard(
                  key: const Key('camera-hold-hint'),
                  padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
                  child: Text(
                    uiText(context, CameraLessonCopy.hintSitUp),
                    style: body,
                  ),
                ),
              if (_state is PermissionDeniedPermanent) ...[
                const SizedBox(height: OstinatoSpace.md),
                OutlinedButton(
                  key: const Key('camera-hold-settings'),
                  onPressed: () => unawaited(openAppSettings()),
                  child: Text(uiText(context, TunerCopy.openSettings)),
                ),
              ],
              const SizedBox(height: OstinatoSpace.lg),
              FilledButton(
                key: const Key('camera-hold-back'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(uiText(context, CameraLessonCopy.back)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusText(BuildContext context) =>
      uiText(context, cameraHoldStatusCopy(_state, _phase));
}

/// Opens [CameraHoldScreen]; the lesson screen's entry point.
Future<void> openCameraHold(
  BuildContext context, {
  required String title,
  required int holdSeconds,
  required String lessonId,
  PoseSource Function()? source,
  SessionStoreFactory? sessionStore,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => CameraHoldScreen(
      title: title,
      holdSeconds: holdSeconds,
      lessonId: lessonId,
      sessionStore: sessionStore,
      source: source,
    ),
  ),
);

/// The status line for a camera state; while it measures, the rule's.
UiCopy cameraHoldStatusCopy(
  SurfaceState state, [
  LeanPhase phase = LeanPhase.watching,
]) => switch (state) {
  Starting() => CameraLessonCopy.starting,
  PermissionDenied() => CameraLessonCopy.denied,
  CameraUnavailable() || SetupFailed() => CameraLessonCopy.unavailable,
  NoPersonVisible() => CameraLessonCopy.notVisible,
  Measuring() => switch (phase) {
    LeanPhase.takingReference => CameraLessonCopy.takingReference,
    LeanPhase.quietAfterHint => CameraLessonCopy.quietAfterHint,
    LeanPhase.hidden => CameraLessonCopy.notVisible,
    LeanPhase.watching || LeanPhase.hint => CameraLessonCopy.watching,
  },
};
