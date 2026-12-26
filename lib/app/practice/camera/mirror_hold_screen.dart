import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../camera_session.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../design/widgets.dart';
import '../../sensitive_screen/sensitive_screen_guard.dart';
import '../../tuner/tuner_copy.dart';
import '../../ui_copy.dart';
import 'camera_hold_screen.dart' show cameraHoldStatusCopy;
import 'camera_lesson_copy.dart';
import 'mirror_camera.dart';

/// K8 hand lesson: hold the hand position for [holdSeconds] in front of a
/// mirror (the front camera's live preview). The mirror gives no hint and no
/// score and reads no frame; the lesson's checklist decides completion.
///
/// The camera is released when the hold ends, as soon as the screen starts to
/// close and when the app leaves the foreground; it reopens on return while time is
/// left. The countdown runs only while the mirror is live and the app is in
/// front. Not quite in front (the app switcher, Control Center, a system
/// question) the camera stays but its picture is covered (O2-078).
class MirrorHoldScreen extends StatefulWidget {
  const MirrorHoldScreen({
    super.key,
    required this.title,
    required this.holdSeconds,
    this.camera,
    this.liveLine = CameraLessonCopy.mirrorLive,
    this.timeUpLine = CameraLessonCopy.timeUp,
    this.deniedLine = CameraLessonCopy.denied,
    this.unavailableLine = CameraLessonCopy.unavailable,
    this.onRelease,
  });

  /// Gets every camera close, so the opener can wait for it.
  final ValueChanged<Future<void>>? onRelease;

  final String title;
  final int holdSeconds;

  /// Makes one camera per opening; defaults to [DeviceMirrorCamera].
  final MirrorCamera Function()? camera;

  /// The line under the live image; a rehearsal passes its own.
  final UiCopy liveLine;

  /// The end-of-time and failure lines; a rehearsal has no checklist to name.
  final UiCopy timeUpLine, deniedLine, unavailableLine;

  @override
  State<MirrorHoldScreen> createState() => _MirrorHoldScreenState();
}

class _MirrorHoldScreenState extends State<MirrorHoldScreen>
    with WidgetsBindingObserver {
  MirrorCamera? _camera;
  SurfaceState _state = const Starting();
  bool _live = false;
  bool _leaving = false; // the route is closing: never reopen
  late bool _inFront; // false: no picture on the page, no time
  bool _away = false; // left the app since the last opening
  late int _left = widget.holdSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final life = WidgetsBinding.instance.lifecycleState;
    _inFront = life == null || life == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  void _open() {
    final camera = _camera = (widget.camera ?? DeviceMirrorCamera.new)();
    _state = const Starting();
    _away = false;
    unawaited(
      camera.open().then((failure) {
        if (!mounted || !identical(_camera, camera)) {
          _close(camera);
          return;
        }
        setState(() {
          if (failure == null) {
            _live = true;
            _timer ??= Timer.periodic(const Duration(seconds: 1), _tick);
          } else {
            _state = failure;
            _release();
          }
        });
      }),
    );
  }

  void _release() {
    final camera = _camera;
    _camera = null;
    _live = false;
    if (camera != null) _close(camera);
  }

  void _close(MirrorCamera camera) {
    final closing = camera.close();
    observeCameraWork(closing);
    widget.onRelease?.call(closing);
  }

  /// The route starts to close (any way back): the camera goes now, not at
  /// the end of the exit animation.
  void _onPop(bool didPop, void _) {
    if (!didPop || _leaving) return;
    setState(() {
      _leaving = true;
      _release();
    });
  }

  void _tick(Timer t) {
    if (!mounted || !_live || !_inFront) return;
    setState(() => _left = (_left - 1).clamp(0, widget.holdSeconds));
    if (_left == 0) {
      t.cancel();
      setState(_release);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => _inFront = state == AppLifecycleState.resumed);
    switch (state) {
      // Not `inactive`: the permission dialog makes the app inactive.
      case AppLifecycleState.paused ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        _away = true;
        if (_camera != null) setState(_release);
      case AppLifecycleState.resumed:
        // Back from Settings, a denied or busy camera is tried again; a
        // first refusal is not asked again on every return. A refusal for good
        // only after the app was left: Android opens and closes its question
        // unseen then, and that return alone would ask for ever.
        if (_camera == null &&
            !_leaving &&
            _left > 0 &&
            _state is! PermissionDeniedRetriable &&
            (_away || _state is! PermissionDeniedPermanent)) {
          setState(_open);
        }
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final body = hankenText(size: OstinatoType.body, height: 1.45);
    final camera = _camera;
    final screen = Scaffold(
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
                  ? uiText(context, widget.timeUpLine)
                  : uiText(
                      context,
                      CameraLessonCopy.timeLeft,
                      values: {'v0': _left},
                    ),
              key: const Key('mirror-hold-time'),
              style: hankenText(
                size: OstinatoType.display,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: OstinatoSpace.md),
            if (_live && camera != null) ...[
              ClipRRect(
                key: const Key('mirror-preview'),
                borderRadius: BorderRadius.circular(OstinatoRadius.lg),
                // Covered, it keeps its place and its camera: nothing jumps.
                child: ColoredBox(
                  color: palette.controlSurface,
                  child: Visibility.maintain(
                    visible: _inFront,
                    child: camera.preview(),
                  ),
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              Text(uiText(context, widget.liveLine), style: body),
            ] else if (_left > 0 && !_leaving)
              GlassCard(
                key: const Key('mirror-hold-status'),
                padding: const EdgeInsets.all(OstinatoSpace.mdPlus),
                child: Text(
                  uiText(context, switch (_state) {
                    PermissionDenied() => widget.deniedLine,
                    CameraUnavailable() ||
                    SetupFailed() => widget.unavailableLine,
                    _ => cameraHoldStatusCopy(_state),
                  }),
                  style: body,
                ),
              ),
            if (_state is PermissionDeniedPermanent) ...[
              const SizedBox(height: OstinatoSpace.md),
              OutlinedButton(
                key: const Key('mirror-hold-settings'),
                onPressed: () => unawaited(openAppSettings()),
                child: Text(uiText(context, TunerCopy.openSettings)),
              ),
            ],
            const SizedBox(height: OstinatoSpace.lg),
            FilledButton(
              key: const Key('mirror-hold-back'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(uiText(context, CameraLessonCopy.back)),
            ),
          ],
        ),
      ),
    );
    // The system keeps a picture of the last screen for the app switcher; the
    // guard keeps the mirror out of it (O2-078: the image is never saved).
    // Android's switcher shows the live page first: the cover above is for it.
    return SensitiveScreenGuard(
      child: PopScope<void>(onPopInvokedWithResult: _onPop, child: screen),
    );
  }
}

/// How long the opener waits for one camera close.
const Duration mirrorCloseWait = Duration(seconds: 3);

/// Opens [MirrorHoldScreen]; the hand lesson's entry point. Completes when the
/// route has closed AND its camera is released (O2-064: the caller may start
/// the microphone only then). The wait ends when a close fails or hangs: the
/// camera session keeps its own record of it, and a microphone start checks
/// that record itself.
Future<void> openMirrorHold(
  BuildContext context, {
  required String title,
  required int holdSeconds,
  MirrorCamera Function()? camera,
  UiCopy liveLine = CameraLessonCopy.mirrorLive,
  UiCopy timeUpLine = CameraLessonCopy.timeUp,
  UiCopy deniedLine = CameraLessonCopy.denied,
  UiCopy unavailableLine = CameraLessonCopy.unavailable,
}) async {
  final closes = <Future<void>>[];
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MirrorHoldScreen(
        title: title,
        holdSeconds: holdSeconds,
        camera: camera,
        liveLine: liveLine,
        timeUpLine: timeUpLine,
        deniedLine: deniedLine,
        unavailableLine: unavailableLine,
        onRelease: closes.add,
      ),
    ),
  );
  // By index: a camera left while it opens adds its close a second time.
  for (var i = 0; i < closes.length; i++) {
    try {
      await closes[i].timeout(mirrorCloseWait);
    } on Object {
      // Failed or hung: see above.
    }
  }
}
