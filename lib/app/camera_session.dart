import 'dart:async';

import 'package:camera/camera.dart' show availableCameras;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:motion_camera/motion_camera.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:permission_handler/permission_handler.dart';

import 'account_connection.dart';

typedef CameraPermissionRequest = Future<PermissionStatus> Function();
typedef CameraModelPathResolver = Future<String> Function();

/// Whether the device has a camera at all. Listing the lenses opens none and
/// needs no permission.
typedef CameraPresence = Future<bool> Function();

CameraPresence? _presenceForTesting;

/// The device's own answer. A failed or stuck (3 s) lookup is not "no camera": it returns
/// true so the start goes on as before and fails with its own state.
Future<bool> deviceHasCamera() async {
  final CameraPresence? scripted = _presenceForTesting;
  if (scripted != null) return scripted();
  try {
    return (await availableCameras().timeout(
      const Duration(seconds: 3),
    )).isNotEmpty;
  } on Object {
    return true;
  }
}

// This controller and its uncertainty survive route and account replacement.
final MotionCameraController processCameraController = MotionCameraController();
final Set<CameraCaptureOwner> _cameraOwners = <CameraCaptureOwner>{};
CameraCaptureOwner? _activeCameraOwner;
ValueListenable<bool>? _resourceAdmission;
int _cameraBoundaryRevision = 0;
int _cameraTestIsolation = 0;
bool _cameraUncertain = false;
Future<void>? _closing;

/// Closes that failed, each with its way to ask the device again. The answer
/// may only have been lost: the camera can be closed all the same.
final Set<Future<void> Function()> _failedCloses = <Future<void> Function()>{};

/// Deny-only app resource lifetime. Core remains the sole identity gate.
/// Retain this pointer when a gated subtree disappears; a disposed app epoch
/// returns false. A successor binding must explicitly supply its current epoch.
void bindCameraResourceAdmission(ValueListenable<bool>? resourceAdmission) {
  _resourceAdmission = resourceAdmission;
}

CameraCaptureOwner registerCameraOwner(
  MotionCameraController controller, {
  ValueListenable<AppLifecycleState>? lifecycle,
}) => CameraCaptureOwner._(controller, lifecycle);

/// Invalidates pending model/permission work before any route rebuild/await.
void retireAllCameraOwners() {
  ++_cameraBoundaryRevision;
  for (final CameraCaptureOwner owner in _cameraOwners.toList()) {
    owner.retire();
  }
  for (final VoidCallback release in _foreignHolders.toList()) {
    release();
  }
}

// K8 hand mirror: a second camera stack (the `camera` package) beside
// motion_camera. It never holds the camera together with motion_camera:
// it opens only when no capture owner is live and no closure is pending,
// and while it is open its release Future is installed as a closing barrier,
// so a motion_camera start ([requestAndStartCamera]) waits until the mirror
// has let the camera go. A failed release quarantines the process camera
// exactly like a failed native close.
final Set<VoidCallback> _foreignHolders = <VoidCallback>{};

/// Whether app resource admission currently allows a camera.
bool get cameraAdmitted => _resourceAdmission?.value ?? true;

/// Whether a motion_camera owner is live (not yet retired); its closure, once
/// retired, is covered by [awaitPendingClose].
bool get cameraOwnedElsewhere =>
    _cameraOwners.any((CameraCaptureOwner owner) => !owner.isRetired);

/// Whether a camera closure (either stack) is still recorded; it is cleared
/// by [awaitPendingClose] once drained.
bool get cameraClosingPending => _closing != null;

/// Installs [released] as a closing barrier for a foreign camera holder and
/// registers [release], which [retireAllCameraOwners] calls on an app
/// boundary. Call synchronously after [awaitPendingClose] saw no closure.
/// [closeAgain] closes the same camera once more after a failed release.
void holdCameraUntil(
  Future<void> released,
  VoidCallback release, {
  Future<void> Function()? closeAgain,
}) {
  _foreignHolders.add(release);
  _noteClosing(released, closeAgain);
  unawaited(
    released
        .then<void>((_) {}, onError: (Object _, StackTrace _) {})
        .whenComplete(() => _foreignHolders.remove(release)),
  );
}

/// Observe errors without replacing the original failing close Future.
void observeCameraWork(Future<void> work) {
  unawaited(work.then<void>((_) {}, onError: (Object _, StackTrace _) {}));
}

void _noteClosing(Future<void> closing, Future<void> Function()? closeAgain) {
  final int isolation = _cameraTestIsolation;
  // Before the barrier below, so that whoever sees that fail finds this.
  unawaited(
    closing.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (isolation != _cameraTestIsolation) return;
        _failedCloses.add(closeAgain ?? () => Future<void>.error(error, stack));
      },
    ),
  );
  final Future<void>? previous = _closing;
  final Future<void> joined = previous == null
      ? closing
      : Future.wait<void>(<Future<void>>[previous, closing]).then<void>((_) {});
  _closing = joined;
  unawaited(
    joined.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {
        if (isolation == _cameraTestIsolation) _cameraUncertain = true;
      },
    ),
  );
}

@visibleForTesting
void noteClosing(Future<void> closing) => _noteClosing(closing, null);

/// A later barrier is never cleared by an earlier completion. Failed barriers
/// remain installed, and no successful native stop can reset uncertainty.
Future<void> awaitPendingClose() async {
  while (_closing != null) {
    final Future<void> observed = _closing!;
    await observed;
    if (identical(_closing, observed)) _closing = null;
  }
  if (_cameraUncertain) {
    throw const CameraException(
      CameraFailure.closeUncertain,
      'an earlier camera closure remains uncertain',
    );
  }
}

/// For the microphone, which never runs next to a camera: ends when every
/// camera is closed. A close that failed is asked of the device again; only its
/// own answer counts. For a camera nothing changes: after a failed close none
/// opens until the app is restarted ([awaitPendingClose]).
Future<void> confirmCamerasClosed() async {
  while (true) {
    final Future<void>? observed = _closing;
    try {
      return await awaitPendingClose();
    } on Object {
      while (_failedCloses.isNotEmpty) {
        final Future<void> Function() closeAgain = _failedCloses.first;
        await closeAgain();
        _failedCloses.remove(closeAgain);
      }
    }
    if (identical(_closing, observed)) return;
  }
}

@visibleForTesting
void resetCameraSessionForTesting() {
  // Test fixtures each own a disposable injected controller. Production never
  // calls this reset and never constructs a controller to bypass quarantine.
  for (final CameraCaptureOwner owner in _cameraOwners.toList()) {
    owner.retire();
  }
  ++_cameraTestIsolation;
  // No platform-channel round trip in tests that never script a lens list.
  _presenceForTesting = () async => true;
  _cameraOwners.clear();
  _foreignHolders.clear();
  _activeCameraOwner = null;
  _resourceAdmission = null;
  _cameraBoundaryRevision = 0;
  _cameraUncertain = false;
  _closing = null;
  _failedCloses.clear();
}

/// App ownership includes permission/model work that has no native session yet.
final class CameraCaptureOwner
    with WidgetsBindingObserver
    implements AccountResourceDrain {
  CameraCaptureOwner._(MotionCameraController controller, this._lifecycle)
    : _controller = controller,
      lease = controller.createCaptureLease(),
      _boundaryRevision = _cameraBoundaryRevision,
      _testIsolation = _cameraTestIsolation {
    _cameraOwners.add(this);
    if (_lifecycle != null) {
      _lifecycle.addListener(_onInjectedLifecycle);
    } else {
      WidgetsBinding.instance.addObserver(this);
    }
    final ValueListenable<bool>? admission = _resourceAdmission;
    if (admission != null && admission is AccountResourceDrainRegistry) {
      // This registry captures immutable namespace metadata before any await.
      // It can synchronously deny and retire this owner during registration.
      final AccountResourceDrainRegistration registration =
          (admission as AccountResourceDrainRegistry).registerResource(
            resource: this,
          );
      _resourceRegistration = registration;
      if (_retired) _observeResourceRetirement();
    }
    // Lifecycle hooks were attached before registration so immediate denial
    // could remove them. Do not attach or revive them after that retirement.
    if (!_retired) _onLifecycle(lifecycleState);
  }

  /// Far above the numbers the lease uses for its own questions.
  static int _closeNonce = 1 << 30;

  final MotionCameraController _controller;
  final CameraCaptureLease lease;
  Future<void>? _startSettled;
  final ValueListenable<AppLifecycleState>? _lifecycle;
  final int _boundaryRevision;
  final int _testIsolation;
  final Completer<void> _retiredSignal = Completer<void>();
  Completer<void>? _foregroundWake;
  Future<void>? _closeFuture;
  AccountResourceDrainRegistration? _resourceRegistration;
  Future<void>? _resourceDrainFuture;
  bool _retired = false;
  SurfaceState? _failure;
  bool _failureReported = false;
  AppLifecycleState _lastLifecycle = AppLifecycleState.resumed;

  bool get isContextCurrent =>
      _boundaryRevision == _cameraBoundaryRevision &&
      _testIsolation == _cameraTestIsolation;
  bool get isRetired => _retired || lease.isRetired;
  AppLifecycleState get lifecycleState =>
      _lifecycle?.value ??
      WidgetsBinding.instance.lifecycleState ??
      _lastLifecycle;
  bool get isForeground => lifecycleState == AppLifecycleState.resumed;
  bool get canObserveFrames =>
      !_retired &&
      !lease.isRetired &&
      !lease.isUncertain &&
      isContextCurrent &&
      isForeground &&
      (_resourceAdmission?.value ?? true) &&
      identical(_activeCameraOwner, this);

  void _onInjectedLifecycle() => _onLifecycle(_lifecycle!.value);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _onLifecycle(state);

  void _onLifecycle(AppLifecycleState state) {
    _lastLifecycle = state;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      retire();
    } else if (state == AppLifecycleState.resumed) {
      final Completer<void>? wake = _foregroundWake;
      _foregroundWake = null;
      if (wake != null && !wake.isCompleted) wake.complete();
    }
    // OS permission dialogs can transiently be inactive; await resumed rather
    // than retiring the pending initial permission owner or opening in inactive.
  }

  void ensureAdmission() {
    if (isRetired || !isContextCurrent) {
      throw const CameraException(
        CameraFailure.sessionInterrupted,
        'the captured camera lifetime has retired',
      );
    }
    if (_cameraUncertain) {
      throw const CameraException(
        CameraFailure.closeUncertain,
        'the process camera remains quarantined',
      );
    }
    if (!(_resourceAdmission?.value ?? true)) {
      throw const CameraException(
        CameraFailure.sessionInterrupted,
        'app resource admission is denied',
      );
    }
  }

  Future<void> waitForForeground() async {
    while (!isForeground) {
      ensureAdmission();
      final Completer<void> wake = _foregroundWake ??= Completer<void>();
      await Future.any<void>(<Future<void>>[
        wake.future,
        _retiredSignal.future,
      ]);
    }
    ensureAdmission();
  }

  void activate() {
    ensureAdmission();
    _activeCameraOwner = this;
  }

  void fail(SurfaceState state) {
    if (!_retired && isContextCurrent) _failure ??= state;
    retire();
  }

  /// Core v2 retires before delivering its transport error. App retirement is
  /// separate so the current owner can surface that typed denial exactly once.
  void failTransport(Object error) {
    if (_retired || !isContextCurrent || !identical(_activeCameraOwner, this)) {
      return;
    }
    _cameraUncertain = true;
    fail(const SetupFailed('close-uncertain'));
  }

  SurfaceState? takeFailure() {
    if (!isContextCurrent || _failureReported || _failure == null) return null;
    _failureReported = true;
    return _failure;
  }

  @override
  void retire() {
    if (_retired) return;
    _retired = true;
    lease.retire();
    if (!_retiredSignal.isCompleted) _retiredSignal.complete();
    if (_lifecycle != null) {
      _lifecycle.removeListener(_onInjectedLifecycle);
    } else {
      WidgetsBinding.instance.removeObserver(this);
    }
    if (identical(_activeCameraOwner, this)) _activeCameraOwner = null;
    final Future<void> closing = lease.close();
    _closeFuture = closing;
    _noteClosing(closing, _closeAgain);
    unawaited(
      closing.then<void>(
        (_) {
          _cameraOwners.remove(this);
        },
        onError: (Object _, StackTrace _) {
          if (_testIsolation == _cameraTestIsolation) _cameraUncertain = true;
        },
      ),
    );
    // Cache the exact original close before forwarding any reentrant hook.
    _observeResourceRetirement();
  }

  void _observeResourceRetirement() {
    final AccountResourceDrainRegistration? registration =
        _resourceRegistration;
    if (registration != null) {
      observeCameraWork(Future<void>.sync(registration.retireAndDrain));
    }
  }

  @override
  Future<void> waitForClosed() {
    final Future<void>? existing = _resourceDrainFuture;
    if (existing != null) return existing;
    final Completer<void> proof = Completer<void>();
    final Future<void> work = proof.future;
    // Publish before close(): natural retirement can reenter through registry.
    _resourceDrainFuture = work;
    observeCameraWork(work);
    try {
      final Future<void> exactClose = close();
      unawaited(
        _verifyResourceClosure(exactClose).then<void>(
          (_) {
            proof.complete();
          },
          onError: (Object error, StackTrace stack) {
            proof.completeError(error, stack);
          },
        ),
      );
    } on Object catch (error, stack) {
      proof.completeError(error, stack);
    }
    return work;
  }

  Future<void> _verifyResourceClosure(Future<void> exactClose) async {
    await exactClose;
    if (lease.isUncertain || _cameraUncertain) {
      throw const CameraException(
        CameraFailure.closeUncertain,
        'the captured camera resource closure remains uncertain',
      );
    }
  }

  Future<void> close() {
    retire();
    return _closeFuture!;
  }

  Future<CameraSessionInfo> _startLease({
    required String modelPath,
    required String modelId,
    required CameraLens lens,
    required PassPlan initialPlan,
  }) {
    final Future<CameraSessionInfo> start = lease.start(
      modelPath: modelPath,
      modelId: modelId,
      lens: lens,
      initialPlan: initialPlan,
    );
    _startSettled = start.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return start;
  }

  /// Stops this owner's camera once more and asks what the device sees, with
  /// the proof the lease itself asks for. A start that is still on its way
  /// comes first: it could open the camera behind the answer.
  Future<void> _closeAgain() async {
    await _startSettled;
    final CameraNativeReadback stopped = await _controller.stopOwned(
      ownerId: lease.ownerId,
    );
    final int nonce = ++_closeNonce;
    final CameraNativeReadback seen = await _controller.readback(
      ownerId: lease.ownerId,
      nonce: nonce,
    );
    final int? generation = lease.sessionInfo?.generation;
    bool mine(CameraNativeReadback answer) =>
        answer.ownerId == lease.ownerId &&
        answer.isClosed &&
        (generation == null ||
            answer.generation == 0 ||
            answer.generation == generation);
    if (!mine(stopped) ||
        !mine(seen) ||
        seen.nonce != nonce ||
        seen.closeSequence < stopped.closeSequence) {
      throw const CameraException(
        CameraFailure.closeUncertain,
        'the device did not confirm that this camera is closed',
      );
    }
  }
}

sealed class CameraStartResult {
  const CameraStartResult();
}

final class CameraStarted extends CameraStartResult {
  const CameraStarted(this.info);
  final CameraSessionInfo info;
}

final class CameraStartFailed extends CameraStartResult {
  const CameraStartFailed(this.state);
  final SurfaceState state;
}

SurfaceState permissionState(PermissionStatus perm) {
  if (perm.isPermanentlyDenied || perm.isRestricted) {
    return const PermissionDeniedPermanent();
  }
  return const PermissionDeniedRetriable();
}

SurfaceState cameraFailureState(CameraFailure failure) =>
    failure == CameraFailure.permissionDenied
    ? const PermissionDeniedRetriable()
    : SetupFailed(failure.code);

Future<CameraStartResult> requestAndStartCamera(
  CameraCaptureOwner owner, {
  required CameraModelPathResolver resolveModelPath,
  required String modelId,
  CameraLens lens = CameraLens.front,
  PassPlan initialPlan = PassPlan.uprightOnly,
  CameraPermissionRequest? requestPermission,
  CameraPresence? hasCamera,
}) async {
  try {
    owner.ensureAdmission();
    await awaitPendingClose();
    owner.ensureAdmission();
    // O2-063-T1: a device without a camera is told so, without a permission
    // prompt and without the pointer to Settings (the mirror does the same).
    if (!await (hasCamera ?? deviceHasCamera)()) {
      owner.ensureAdmission();
      const SurfaceState none = CameraUnavailable('no-camera');
      owner.fail(none);
      return const CameraStartFailed(none);
    }
    owner.ensureAdmission();
    final PermissionStatus permission =
        await (requestPermission ?? Permission.camera.request)();
    owner.ensureAdmission();
    if (!permission.isGranted) {
      final SurfaceState denied = permissionState(permission);
      owner.fail(denied);
      return CameraStartFailed(denied);
    }
    await owner.waitForForeground();
    final String modelPath = await resolveModelPath();
    owner.ensureAdmission();
    await owner.waitForForeground();
    while (true) {
      // Permission, model and foreground waits can admit a newer closure.
      // Drain it, then check synchronously before the owned native start RPC.
      await awaitPendingClose();
      owner.ensureAdmission();
      if (!owner.isForeground) {
        await owner.waitForForeground();
        continue;
      }
      if (_closing != null) continue;
      final CameraSessionInfo info = await owner._startLease(
        modelPath: modelPath,
        modelId: modelId,
        lens: lens,
        initialPlan: initialPlan,
      );
      // Native ACK may arrive during a transient OS permission interruption.
      // Keep this original start pending; background retirement still denies it.
      do {
        await owner.waitForForeground();
        owner.ensureAdmission();
      } while (!owner.isForeground);
      owner.activate();
      return CameraStarted(info);
    }
  } on CameraException catch (error) {
    final SurfaceState failure = cameraFailureState(error.failure);
    owner.fail(failure);
    return CameraStartFailed(failure);
  } on Object {
    const SurfaceState failure = SetupFailed('model-load-failed');
    owner.fail(failure);
    return const CameraStartFailed(failure);
  }
}
