import '../app_theme.dart';
import '../design/ostinato_theme.dart' show ostinatoAppBuilder;
import '../app_theme_preferences.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:motion_account/motion_account.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../design/ostinato_tokens.dart';
import 'audio_capture_channel.dart';
import 'native_audio_arbiter_channel.dart';
import 'practice_audio_lease.dart';
import 'practice_video_session_owner.dart';

/// FK1 staged reference asset ids (`ref-1`, `ref-2`, …), minted natively.
const String kReferenceAssetPrefix = 'ref-';

/// No production call may infer a native close receipt from this placeholder.
/// The input, output, and shared session need one native arbiter first.
final class _NoNativeAudioArbiter implements PracticeAudioLeasePort {
  const _NoNativeAudioArbiter();

  @override
  Future<NativeAllAudioState> readAllAudioState() =>
      Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAudioPermit> reserve(PracticeAudioSide side, String leaseId) =>
      Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAllAudioState> completeVideoDispose(
    NativeAudioPermit permit, {
    required bool confirmed,
  }) => Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAllAudioState> cancelVideoReservation(
    NativeAudioPermit permit,
  ) => Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAllAudioState> cancelUnclaimedVideoReservation({
    required String attemptOwnerToken,
    required int attemptEngineGeneration,
    required int attemptContextGeneration,
    required String leaseId,
    required int? leaseGeneration,
    required int expectedStateRevision,
  }) => Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAudioPermit> startOutput(
    NativeAudioPermit permit,
    String assetId,
  ) => Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAllAudioState> closeAll(
    NativeAudioPermit permit,
    NativeAudioCloseReason reason,
  ) => Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAllAudioState> recoverAll(int expectedStateRevision) =>
      Future.error(StateError('Native audio arbiter is not installed'));

  @override
  Future<NativeAllAudioState> fenceContext(NativeAudioContextReason reason) =>
      Future.error(StateError('Native audio arbiter is not installed'));
}

enum AudioRouteAcquireStatus {
  acquired,
  unavailable,
  staleGrant,
  busy,
  blockedUnconfirmed,
  cancelled,
  openFailed,
}

final class AudioRouteAcquireResult {
  const AudioRouteAcquireResult(this.status, [this.ticket]);

  final AudioRouteAcquireStatus status;
  final PracticeAudioTicket? ticket;
}

/// One explicit user action receives one context. A delayed callback can use
/// this object but cannot use it to capture a newer lease context.
final class PracticeAudioRouteGrant {
  PracticeAudioRouteGrant._(
    this._owner,
    this._route,
    this._observer,
    this._identityEpoch,
    this._routeEpoch,
    this._visibilityEpoch,
    this._leaseContext, {
    bool referenceOnly = false,
  }) : _referenceOnly = referenceOnly;

  final PracticeAudioRootOwner _owner;
  final Route<dynamic> _route;
  final PracticeAudioRouteObserver _observer;
  final int _identityEpoch;
  final int _routeEpoch;
  final int _visibilityEpoch;
  final PracticeAudioContext _leaseContext;

  /// FK1: may open only the output side, and only for a staged reference.
  final bool _referenceOnly;
  bool _consumed = false;

  /// A route action can spend its captured authority once. It cannot mint a
  /// fresh context after an account, route, or lifecycle transition.
  Future<AudioRouteAcquireResult> acquire(
    PracticeAudioSide side, {
    String? assetId,
  }) => _owner.acquire(this, side, assetId: assetId);
}

/// Reserved for the future verified-media route. The production root does not
/// issue these actions until the native player itself enforces video permits.
final class PracticeVideoStartAction {
  PracticeVideoStartAction._(
    this._owner,
    this._route,
    this._observer,
    this._identityEpoch,
    this._routeEpoch,
    this._visibilityEpoch,
  );

  final PracticeAudioRootOwner _owner;
  final Route<dynamic> _route;
  final PracticeAudioRouteObserver _observer;
  final int _identityEpoch;
  final int _routeEpoch;
  final int _visibilityEpoch;
  bool _consumed = false;

  Future<PracticeVideoOpenStatus> start(PracticeVideoPlayerPort player) =>
      _owner.startVideo(this, player);
}

/// A single user tap can authorize only the native context that was clear at
/// that tap. It is retired synchronously by route, identity, or visibility
/// changes, including while a permission prompt is still unanswered.
final class PracticeAudioCaptureAction {
  PracticeAudioCaptureAction._(
    this._owner,
    this._route,
    this._observer,
    this._identityEpoch,
    this._routeEpoch,
    this._visibilityEpoch,
    NativeAllAudioState nativeSnapshot,
  ) : _nativeSnapshot = nativeSnapshot,
      claim = AudioCaptureContextClaim(
        ownerToken: nativeSnapshot.ownerToken,
        engineGeneration: nativeSnapshot.engineGeneration,
        contextGeneration: nativeSnapshot.contextGeneration,
      );

  final PracticeAudioRootOwner _owner;
  final Route<dynamic> _route;
  final PracticeAudioRouteObserver _observer;
  final int _identityEpoch;
  final int _routeEpoch;
  final int _visibilityEpoch;
  final NativeAllAudioState _nativeSnapshot;
  final AudioCaptureContextClaim claim;
  VoidCallback? _cancel;
  bool _attached = false;
  bool _retired = false;

  bool get isCurrent => !_retired && _owner._validCapture(this);

  /// A capture source attaches before its first asynchronous boundary.
  bool attachCancellation(VoidCallback cancel) {
    if (_attached || !isCurrent) return false;
    _attached = true;
    _cancel = cancel;
    return true;
  }

  /// Fresh native readback is required before requesting microphone consent.
  /// It checks the original claim, never mints a newer claim for this action.
  Future<bool> confirmPreflight() async {
    if (!isCurrent) return false;
    try {
      final state = await _owner._captureArbiter!.readAllAudioState().timeout(
        PracticeAudioRootOwner.captureReadTimeout,
      );
      return isCurrent &&
          state.allClear &&
          state.hasSameSnapshotAs(_nativeSnapshot);
    } on Object {
      return false;
    }
  }

  void retire() {
    if (_retired) return;
    _retired = true;
    _cancel = null;
    _owner._captureActions.remove(this);
  }

  void _invalidate() {
    if (_retired) return;
    _retired = true;
    final cancel = _cancel;
    _cancel = null;
    _owner._captureActions.remove(this);
    cancel?.call();
  }
}

/// One immutable resource period. Normal retirement binds its original close
/// before the registry observes it, so later UUID cleanup cannot select B.
final class _AccountAudioDrain implements AccountResourceDrain {
  _AccountAudioDrain(this.owner);

  final PracticeAudioRootOwner owner;
  AccountResourceDrainRegistration? registration;
  Future<PracticeAudioReleaseStatus>? _close;
  Completer<void>? _proof;
  bool _retired = false;
  bool _hadWork = false;

  void attach(AccountResourceDrainRegistration value) {
    registration = value;
    if (_retired) _observeRegistration();
  }

  void workStarted() => _hadWork = true;

  bool get neverDispatched =>
      !_hadWork &&
      !(owner._videoOwner?.busy ?? false) &&
      owner._captureActions.isEmpty;

  // This is local absence of work, not readback of another isolate owner.
  // Unknown lease state remains uncertain even when this actor never opened.
  bool get provablyEmpty =>
      neverDispatched && owner._lease.phase == PracticeAudioLeasePhase.idle;

  void closedBy(Future<PracticeAudioReleaseStatus> close) {
    _close ??= close;
    _retired = true;
    _observeRegistration();
  }

  void _observeRegistration() {
    final record = registration;
    if (record == null) return;
    // This only observes a derived outcome. The original stable drain Future
    // and its failure remain available to every confirmed UUID ticket.
    unawaited(
      record.retireAndDrain().then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {},
      ),
    );
  }

  @override
  void retire() {
    if (_retired) return;
    _retired = true;
    owner._retireAccountResource(this);
  }

  @override
  Future<void> waitForClosed() {
    final existing = _proof;
    if (existing != null) return existing.future;
    final proof = Completer<void>();
    _proof = proof;
    final close = _close;
    if (close == null) {
      proof.completeError(
        StateError('Audio resource has no captured close proof'),
      );
      return proof.future;
    }
    unawaited(
      close.then<void>(
        (status) async {
          if (status == PracticeAudioReleaseStatus.blockedUnconfirmed &&
              await owner._lateCloseConfirmed()) {
            proof.complete();
          } else if (status == PracticeAudioReleaseStatus.confirmedClosed ||
              (status == PracticeAudioReleaseStatus.alreadyIdle && !_hadWork)) {
            proof.complete();
          } else {
            proof.completeError(StateError('Unconfirmed audio close: $status'));
          }
        },
        onError: (Object error, StackTrace stack) =>
            proof.completeError(error, stack),
      ),
    );
    return proof.future;
  }
}

/// App-lifetime, isolate-local context boundary. It deliberately has no
/// player or microphone implementation. Production acquisition is disabled.
final class PracticeAudioRootOwner {
  PracticeAudioRootOwner({
    required ValueListenable<String?> userId,
    required ValueListenable<MotionIdentityPhase> phase,
    required PracticeAudioLease lease,
    ValueListenable<bool>? passwordRecovery,
    Listenable? identityBoundary,
    ValueListenable<bool>? resourceAdmission,
    NativeAudioArbiterChannel? captureArbiter,
    PracticeVideoSessionOwner? videoOwner,
    AppLifecycleState? initialLifecycleState,
    @visibleForTesting this.allowDetachedRouteEventsForTest = false,
    this.allowAcquisition = false,
    this.allowReferenceOutput = false,
    @visibleForTesting this.allowVideoAcquisitionForTest = false,
    this.nativeFenceEnabled = true,
    this.onStatusChanged,
  }) : _userIdListenable = userId,
       _phaseListenable = phase,
       _passwordRecoveryListenable = passwordRecovery,
       _identityBoundary = identityBoundary,
       _resourceAdmission = resourceAdmission,
       _lease = lease,
       _captureArbiter = captureArbiter,
       _videoOwner = videoOwner,
       _userId = userId.value,
       _phase = phase.value,
       _passwordRecovery = passwordRecovery?.value ?? false,
       _foreground = initialLifecycleState == AppLifecycleState.resumed {
    if (videoOwner != null) {
      if (!nativeFenceEnabled) {
        throw ArgumentError('Video owner requires native context fencing');
      }
      if (captureArbiter != null &&
          !identical(captureArbiter, videoOwner.port)) {
        throw ArgumentError('Capture and video must share one native channel');
      }
      _lease.attachVideoFenceSettler(
        videoOwner.port,
        videoOwner.settleAfterFence,
      );
    }
    // The root constructs this before building MotionIdentityGate or the
    // account-keyed Navigator; these listeners fence before either rebuilds.
    _userIdListenable.addListener(_onUserChanged);
    _phaseListenable.addListener(_onPhaseChanged);
    _passwordRecoveryListenable?.addListener(_onPasswordRecoveryChanged);
    _identityBoundary?.addListener(_onIdentityBoundaryChanged);
    if (!identical(_identityBoundary, _resourceAdmission)) {
      _resourceAdmission?.addListener(_onIdentityBoundaryChanged);
    }
    _registerAccountResource();
    _lease.onLateCloseEnded = _statusChanged;
  }

  /// How long a start waits for the native state. The audio controller bounds
  /// its native calls the same way.
  static const Duration captureReadTimeout = Duration(seconds: 3);

  final ValueListenable<String?> _userIdListenable;
  final ValueListenable<MotionIdentityPhase> _phaseListenable;
  final ValueListenable<bool>? _passwordRecoveryListenable;
  final Listenable? _identityBoundary;
  final ValueListenable<bool>? _resourceAdmission;
  final PracticeAudioLease _lease;
  final NativeAudioArbiterChannel? _captureArbiter;
  final PracticeVideoSessionOwner? _videoOwner;
  final Set<PracticeAudioCaptureAction> _captureActions = {};

  /// Test seam only. The production root always keeps this false.
  final bool allowAcquisition;

  /// FK1: the one production acquisition — output of Dart-synthesized,
  /// natively staged reference audio (`ref-` asset ids). No input, no media.
  final bool allowReferenceOutput;

  /// Test-only admission until the native video plugin validates each permit.
  @visibleForTesting
  final bool allowVideoAcquisitionForTest;
  final bool nativeFenceEnabled;

  /// Unit tests may drive a NavigatorObserver without mounting a Navigator.
  /// The production root never enables detached observer events.
  @visibleForTesting
  final bool allowDetachedRouteEventsForTest;
  final VoidCallback? onStatusChanged;

  String? _userId;
  MotionIdentityPhase _phase;
  bool _passwordRecovery;
  PracticeAudioRouteObserver? _observer;
  Route<dynamic>? _topRoute;
  int _identityEpoch = 0;
  int _routeEpoch = 0;
  int _visibilityEpoch = 0;
  int _fenceSerial = 0;
  bool _foreground;
  bool _barrier = false;
  bool _recovering = false;
  bool _disposed = false;
  PracticeAudioReleaseStatus? _lastRecoveryStatus;
  Future<PracticeAudioReleaseStatus>? _lastFence;
  _AccountAudioDrain? _accountResource;

  PracticeAudioLeasePhase get leasePhase => _lease.phase;
  bool get blocked =>
      _lease.phase == PracticeAudioLeasePhase.blockedUnconfirmed ||
      (_videoOwner?.blocked ?? false);

  /// O2-057: blocked only until the native side has finished closing.
  bool get closingLate =>
      _lease.closingLate && !(_videoOwner?.blocked ?? false);

  /// O2-057: waits for a sound that is closing right now. False: the app shows
  /// or is about to show that page; no system question or camera over it.
  Future<bool> audioClosed() async {
    const poll = Duration(milliseconds: 50);
    var waited = Duration.zero;
    while (!_disposed && !blocked && _closing && waited < captureReadTimeout) {
      await Future<void>.delayed(poll);
      waited += poll;
    }
    return !_disposed && !_closing && !blocked;
  }

  /// A close that is only late has no answer yet: true once native has closed
  /// it, false when the block is for good or was no late close. Bounded by the
  /// lease's own reads, which end a late close that cannot be read.
  Future<bool> _lateCloseConfirmed() async {
    if (!_lease.closingLate) return false;
    // A retry of the learner's may follow a failed late close at once; it is
    // no proof before it has ended.
    while (_lease.closingLate ||
        _lease.phase == PracticeAudioLeasePhase.recovering) {
      await Future<void>.delayed(_lease.lateClosePoll);
    }
    return !blocked;
  }

  /// Also a clip that is still opening: a stop at that moment closes it as
  /// soon as it is open.
  bool get _closing =>
      _barrier ||
      _lease.phase == PracticeAudioLeasePhase.openingOutput ||
      _lease.phase == PracticeAudioLeasePhase.closingOutput ||
      _lease.phase == PracticeAudioLeasePhase.closingInput;

  /// The page stays while its retry works: an app mounted in the middle would
  /// send a screen change into that retry and block it again.
  bool get showsBlocked =>
      blocked || _lease.phase == PracticeAudioLeasePhase.recovering;
  bool get recovering => _recovering;
  bool get nativeReplyPending =>
      _lastRecoveryStatus == PracticeAudioReleaseStatus.pendingNative;
  Route<dynamic>? get topRoute => _topRoute;
  @visibleForTesting
  Future<PracticeAudioReleaseStatus>? get lastFenceForTest => _lastFence;

  bool get _identityReady =>
      (_resourceAdmission?.value ?? true) &&
      !_passwordRecovery &&
      ((_phase == MotionIdentityPhase.verified && _userId != null) ||
          (_phase == MotionIdentityPhase.signedOut && _userId == null));

  void _registerAccountResource() {
    if (_disposed || _accountResource != null) return;
    final registry = _resourceAdmission;
    if (registry == null || registry is! AccountResourceDrainRegistry) return;
    final resource = _AccountAudioDrain(this);
    // Install the actor before registration: denial may call retire immediately.
    _accountResource = resource;
    resource.attach(
      (registry as AccountResourceDrainRegistry).registerResource(
        resource: resource,
      ),
    );
  }

  void _retireAccountResource(_AccountAudioDrain resource) {
    if (!identical(_accountResource, resource)) return;
    if (resource.neverDispatched) {
      _retireLocalResource(resource);
    } else {
      _fence(PracticeAudioInvalidationReason.accountChange, retireRoute: true);
    }
  }

  void _retireLocalResource(_AccountAudioDrain resource) {
    _observer = null;
    _topRoute = null;
    ++_routeEpoch;
    _accountResource = null;
    if (!resource.provablyEmpty) {
      noteAudioBlock(
        'a retired account resource cannot be proven empty, '
        'lease ${_lease.phase.name}',
      );
    }
    final close = Future.value(
      resource.provablyEmpty
          ? PracticeAudioReleaseStatus.alreadyIdle
          : PracticeAudioReleaseStatus.blockedUnconfirmed,
    );
    _lastFence = close;
    resource.closedBy(close);
  }

  void _onUserChanged() {
    final next = _userIdListenable.value;
    if (next == _userId) return;
    _userId = next;
    ++_identityEpoch;
    _fence(PracticeAudioInvalidationReason.accountChange, retireRoute: true);
  }

  void _onPhaseChanged() {
    final next = _phaseListenable.value;
    if (next == _phase) return;
    _phase = next;
    ++_identityEpoch;
    _fence(PracticeAudioInvalidationReason.accountChange, retireRoute: true);
  }

  void _onPasswordRecoveryChanged() {
    final next = _passwordRecoveryListenable!.value;
    if (next == _passwordRecovery) return;
    _passwordRecovery = next;
    ++_identityEpoch;
    _fence(PracticeAudioInvalidationReason.accountChange, retireRoute: true);
  }

  void _onIdentityBoundaryChanged() {
    if (_disposed) return;
    ++_identityEpoch;
    _fence(PracticeAudioInvalidationReason.accountChange, retireRoute: true);
  }

  void attachNavigator(PracticeAudioRouteObserver observer) {
    if (_disposed || identical(_observer, observer)) return;
    _observer = observer;
    _topRoute = null;
    _fence(PracticeAudioInvalidationReason.routeChange);
  }

  void detachNavigator(PracticeAudioRouteObserver observer) {
    if (!identical(_observer, observer)) return;
    _observer = null;
    _topRoute = null;
    _fence(PracticeAudioInvalidationReason.routeChange);
  }

  void routeChanged(
    PracticeAudioRouteObserver observer,
    Route<dynamic>? route,
  ) {
    if (!identical(_observer, observer) || identical(_topRoute, route)) return;
    if (!allowDetachedRouteEventsForTest &&
        (observer.navigator == null ||
            (route != null &&
                (!identical(route.navigator, observer.navigator) ||
                    !route.isCurrent)))) {
      return;
    }
    _topRoute = route;
    _fence(PracticeAudioInvalidationReason.routeChange);
  }

  /// `inactive` can be a permission sheet: stop granting new work but do not
  /// falsely claim native close. Real background states close the lease.
  void lifecycleChanged(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _foreground = true;
        ++_visibilityEpoch;
      case AppLifecycleState.inactive:
        _foreground = false;
        ++_visibilityEpoch;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _foreground = false;
        ++_visibilityEpoch;
        _fence(PracticeAudioInvalidationReason.background);
    }
  }

  PracticeAudioRouteGrant? grantFor(
    Route<dynamic> route, {
    bool referenceOnly = false,
  }) {
    final observer = _observer;
    if (_disposed ||
        !(allowAcquisition || (referenceOnly && allowReferenceOutput)) ||
        !_identityReady ||
        !_foreground ||
        _barrier ||
        (_videoOwner?.busy ?? false) ||
        observer == null ||
        !identical(_topRoute, route) ||
        blocked) {
      return null;
    }
    _registerAccountResource();
    if (!_identityReady || _barrier || !identical(_topRoute, route)) {
      return null;
    }
    return PracticeAudioRouteGrant._(
      this,
      route,
      observer,
      _identityEpoch,
      _routeEpoch,
      _visibilityEpoch,
      _lease.captureContext(),
      referenceOnly: referenceOnly,
    );
  }

  /// FK1: stages Dart-synthesized PCM natively (memory only) and returns its
  /// asset id for a reference-only grant. Null without the native arbiter.
  Future<String?> stageReference(
    Float32List samples,
    int sampleRate, {
    bool loop = false,
  }) async {
    final arbiter = _captureArbiter;
    if (_disposed || !allowReferenceOutput || arbiter == null) return null;
    return arbiter.stageReference(samples, sampleRate, loop: loop);
  }

  /// [PracticeAudioLease.stillPlaying]; no answer counts as closed.
  Future<bool> stillPlaying(PracticeAudioTicket ticket) async {
    if (_disposed) return false;
    try {
      return await _lease.stillPlaying(ticket);
    } on Object {
      return false;
    }
  }

  /// This seam proves Dart ordering with a fake player. Shipping lessons never
  /// request an action; their media slot remains empty.
  @visibleForTesting
  PracticeVideoStartAction? videoActionFor(Route<dynamic> route) {
    final observer = _observer;
    if (_disposed ||
        !allowVideoAcquisitionForTest ||
        _videoOwner == null ||
        _videoOwner.busy ||
        !_identityReady ||
        !_foreground ||
        _barrier ||
        observer == null ||
        !identical(_topRoute, route) ||
        blocked) {
      return null;
    }
    _registerAccountResource();
    if (!_identityReady || _barrier || !identical(_topRoute, route)) {
      return null;
    }
    return PracticeVideoStartAction._(
      this,
      route,
      observer,
      _identityEpoch,
      _routeEpoch,
      _visibilityEpoch,
    );
  }

  bool _validVideoAction(PracticeVideoStartAction action) =>
      identical(action._owner, this) &&
      !_disposed &&
      allowVideoAcquisitionForTest &&
      _videoOwner != null &&
      _identityReady &&
      _foreground &&
      !_barrier &&
      !blocked &&
      identical(action._observer, _observer) &&
      identical(action._route, _topRoute) &&
      action._identityEpoch == _identityEpoch &&
      action._routeEpoch == _routeEpoch &&
      action._visibilityEpoch == _visibilityEpoch;

  Future<PracticeVideoOpenStatus> startVideo(
    PracticeVideoStartAction action,
    PracticeVideoPlayerPort player,
  ) async {
    if (action._consumed || !_validVideoAction(action)) {
      return PracticeVideoOpenStatus.staleContext;
    }
    action._consumed = true;
    final video = _videoOwner!;
    _accountResource?.workStarted();
    final status = await video.open(
      player,
      isCurrent: () => _validVideoAction(action),
    );
    if (status == PracticeVideoOpenStatus.ready && !_validVideoAction(action)) {
      return await video.close()
          ? PracticeVideoOpenStatus.staleContext
          : PracticeVideoOpenStatus.blockedUnconfirmed;
    }
    return status;
  }

  /// Legacy microphone capture remains separate from practice-lease
  /// acquisition. The latter is still disabled in production.
  PracticeAudioCaptureAction? captureActionFor(Route<dynamic> route) {
    final observer = _observer;
    final native = _captureArbiter?.capturePreflightSnapshot;
    if (_disposed ||
        !_identityReady ||
        !_foreground ||
        _barrier ||
        observer == null ||
        !identical(_topRoute, route) ||
        blocked ||
        native == null) {
      return null;
    }
    _registerAccountResource();
    if (!_identityReady || _barrier || !identical(_topRoute, route)) {
      return null;
    }
    _accountResource?.workStarted();
    final action = PracticeAudioCaptureAction._(
      this,
      route,
      observer,
      _identityEpoch,
      _routeEpoch,
      _visibilityEpoch,
      native,
    );
    _captureActions.add(action);
    return action;
  }

  /// Reads the native state a NEW capture action is made from. The native owner
  /// moves on without a word from here: on iOS its revision with every capture
  /// that starts or ends, on both platforms its context, for example when a
  /// headset comes or goes. An action made from the last snapshot read before
  /// that fails its preflight, so the first tap after a stop was refused. An
  /// open route fence is waited for as well.
  ///
  /// True: make the action now (a state that could not be read is reported by
  /// the start). False: the app lost the foreground, or the route or account
  /// changed while waiting; that tap is over. Null: nothing to read. There is
  /// no native owner, or a capture already holds its action, and a newer
  /// snapshot would end it.
  Future<bool>? refreshCaptureSnapshot() {
    final arbiter = _captureArbiter;
    if (_disposed ||
        arbiter == null ||
        _captureActions.any((action) => action._attached && action.isCurrent)) {
      return null;
    }
    final visibility = _visibilityEpoch;
    final route = _routeEpoch;
    final identity = _identityEpoch;
    return () async {
      try {
        await () async {
          await audioClosed();
          await arbiter.readAllAudioState();
        }().timeout(captureReadTimeout);
      } on Object {
        // Nothing is granted here: the preflight reads again and refuses.
      }
      return !_disposed &&
          !blocked &&
          visibility == _visibilityEpoch &&
          route == _routeEpoch &&
          identity == _identityEpoch;
    }();
  }

  bool _validCapture(PracticeAudioCaptureAction action) {
    final native = _captureArbiter?.capturePreflightSnapshot;
    return identical(action._owner, this) &&
        !_disposed &&
        _identityReady &&
        _foreground &&
        !_barrier &&
        !blocked &&
        identical(action._observer, _observer) &&
        identical(action._route, _topRoute) &&
        action._identityEpoch == _identityEpoch &&
        action._routeEpoch == _routeEpoch &&
        action._visibilityEpoch == _visibilityEpoch &&
        native != null &&
        native.hasSameSnapshotAs(action._nativeSnapshot);
  }

  bool _valid(PracticeAudioRouteGrant grant) =>
      identical(grant._owner, this) &&
      !_disposed &&
      (allowAcquisition || (grant._referenceOnly && allowReferenceOutput)) &&
      _identityReady &&
      _foreground &&
      !_barrier &&
      identical(grant._observer, _observer) &&
      identical(grant._route, _topRoute) &&
      grant._identityEpoch == _identityEpoch &&
      grant._routeEpoch == _routeEpoch &&
      grant._visibilityEpoch == _visibilityEpoch;

  Future<AudioRouteAcquireResult> acquire(
    PracticeAudioRouteGrant grant,
    PracticeAudioSide side, {
    String? assetId,
  }) async {
    if (grant._consumed || !_valid(grant)) {
      return const AudioRouteAcquireResult(AudioRouteAcquireStatus.staleGrant);
    }
    if (grant._referenceOnly &&
        (side != PracticeAudioSide.output ||
            !(assetId?.startsWith(kReferenceAssetPrefix) ?? false))) {
      return const AudioRouteAcquireResult(AudioRouteAcquireStatus.unavailable);
    }
    // This synchronous assignment precedes the first await, so concurrent
    // continuations cannot spend the same action twice.
    grant._consumed = true;
    _accountResource?.workStarted();
    final result = await _lease.acquire(
      side,
      context: grant._leaseContext,
      assetId: assetId,
    );
    if (result.status == PracticeAudioAcquireStatus.blockedUnconfirmed) {
      _statusChanged();
    }
    if (!_valid(grant)) {
      if (result.ticket != null) {
        await _lease.release(result.ticket!);
        _statusChanged();
      }
      return const AudioRouteAcquireResult(AudioRouteAcquireStatus.staleGrant);
    }
    return AudioRouteAcquireResult(switch (result.status) {
      PracticeAudioAcquireStatus.acquired => AudioRouteAcquireStatus.acquired,
      PracticeAudioAcquireStatus.busy => AudioRouteAcquireStatus.busy,
      PracticeAudioAcquireStatus.blockedUnconfirmed =>
        AudioRouteAcquireStatus.blockedUnconfirmed,
      PracticeAudioAcquireStatus.staleContext =>
        AudioRouteAcquireStatus.staleGrant,
      PracticeAudioAcquireStatus.cancelled => AudioRouteAcquireStatus.cancelled,
      PracticeAudioAcquireStatus.openFailed =>
        AudioRouteAcquireStatus.openFailed,
    }, result.ticket);
  }

  Future<PracticeAudioReleaseStatus> release(PracticeAudioTicket ticket) async {
    final resource = _accountResource;
    final before = _lease.phase;
    final close = _lease.release(ticket);
    final after = _lease.phase;
    final startedClose =
        resource != null &&
        ((before == PracticeAudioLeasePhase.inputActive &&
                after == PracticeAudioLeasePhase.closingInput) ||
            (before == PracticeAudioLeasePhase.outputActive &&
                after == PracticeAudioLeasePhase.closingOutput));
    if (startedClose) {
      // A stale ticket can arrive while a different close is already pending.
      // Only this active-to-closing transition captures the original Future.
      if (identical(_accountResource, resource)) _accountResource = null;
      _lastFence = close;
      resource.closedBy(close);
    }
    final result = await close;
    if (!startedClose &&
        result == PracticeAudioReleaseStatus.confirmedClosed &&
        resource != null) {
      if (identical(_accountResource, resource)) _accountResource = null;
      resource.closedBy(close);
    }
    _statusChanged();
    return result;
  }

  /// This explicit retry only closes and reads native state; never opens audio.
  Future<PracticeAudioReleaseStatus> recover() async {
    if (_recovering) return PracticeAudioReleaseStatus.busy;
    _recovering = true;
    _lastRecoveryStatus = null;
    _statusChanged();
    try {
      final quiescentPort =
          _captureArbiter ??
          (_videoOwner?.port is NativeAudioArbiterChannel
              ? _videoOwner!.port as NativeAudioArbiterChannel
              : null);
      if (quiescentPort != null &&
          identical(_lease.port, quiescentPort) &&
          _lease.canRefreshQuiescentOwner &&
          (_videoOwner?.canRefreshQuiescentOwner ?? true)) {
        if (!quiescentPort.needsQuiescentOwnerRefresh) {
          try {
            await quiescentPort.readAllAudioState();
          } on Object {
            if (!quiescentPort.needsQuiescentOwnerRefresh) {
              _lastRecoveryStatus =
                  PracticeAudioReleaseStatus.blockedUnconfirmed;
              return _lastRecoveryStatus!;
            }
          }
        }
        if (quiescentPort.needsQuiescentOwnerRefresh) {
          try {
            if (!_lease.canRefreshQuiescentOwner ||
                !(_videoOwner?.canRefreshQuiescentOwner ?? true)) {
              throw StateError('Owner changed during quiescent recovery');
            }
            final proof = await quiescentPort.refreshQuiescentOwner();
            if (!_lease.canRefreshQuiescentOwner ||
                !(_videoOwner?.canRefreshQuiescentOwner ?? true)) {
              throw StateError('Owner changed after quiescent readback');
            }
            _videoOwner?.settleQuiescentOwnerRefresh(proof);
            _lease.settleQuiescentOwnerRefresh(proof);
            _lastRecoveryStatus = PracticeAudioReleaseStatus.confirmedClosed;
            return _lastRecoveryStatus!;
          } on Object {
            _lastRecoveryStatus = PracticeAudioReleaseStatus.blockedUnconfirmed;
            return _lastRecoveryStatus!;
          }
        }
      }
      final videoResult = await _videoOwner?.recover();
      if (videoResult == PracticeVideoRecoveryStatus.busy ||
          videoResult == PracticeVideoRecoveryStatus.blockedUnconfirmed) {
        _lastRecoveryStatus = videoResult == PracticeVideoRecoveryStatus.busy
            ? PracticeAudioReleaseStatus.busy
            : PracticeAudioReleaseStatus.blockedUnconfirmed;
        return _lastRecoveryStatus!;
      }
      final leaseResult = await _lease.recover();
      final result =
          videoResult == PracticeVideoRecoveryStatus.confirmedClosed &&
              leaseResult == PracticeAudioReleaseStatus.alreadyIdle
          ? PracticeAudioReleaseStatus.confirmedClosed
          : leaseResult;
      _lastRecoveryStatus = result;
      return result;
    } finally {
      _recovering = false;
      _statusChanged();
    }
  }

  void _fence(
    PracticeAudioInvalidationReason reason, {
    bool retireRoute = false,
  }) {
    if (_resourceAdmission?.value == true) _registerAccountResource();
    final resource = _accountResource;
    // A denied owner which never dispatched work must not forward invalidate
    // through the isolate's unrelated current owner. Any older pending close
    // already has its immutable registry record and continues independently.
    if (_resourceAdmission is AccountResourceDrainRegistry &&
        _resourceAdmission?.value == false &&
        (resource == null || resource.neverDispatched)) {
      if (resource != null) {
        _retireLocalResource(resource);
      } else {
        if (retireRoute) {
          _observer = null;
          _topRoute = null;
        }
        ++_routeEpoch;
      }
      return;
    }
    // Stop a pending or running legacy microphone synchronously before the
    // shared native fence advances the context. A late permission reply can
    // only carry its now-stale original claim.
    for (final action in _captureActions.toList()) {
      action._invalidate();
    }
    _videoOwner?.invalidate();
    if (retireRoute) {
      _observer = null;
      _topRoute = null;
    }
    ++_routeEpoch;
    _barrier = true;
    final serial = ++_fenceSerial;
    // `invalidate` increments the lease epoch before returning its Future.
    if (nativeFenceEnabled) resource?.workStarted();
    final close = nativeFenceEnabled
        ? _lease.invalidateAndFence(reason)
        : _lease.invalidate(reason);
    _lastFence = close;
    _accountResource = null;
    resource?.closedBy(close);
    unawaited(
      close.then((result) {
        if (_disposed) return;
        if (serial == _fenceSerial) _barrier = false;
        if (result == PracticeAudioReleaseStatus.blockedUnconfirmed) {
          _statusChanged();
        }
      }, onError: (Object _, StackTrace _) => _statusChanged()),
    );
  }

  void _statusChanged() {
    if (!_disposed) onStatusChanged?.call();
  }

  void dispose() {
    if (_disposed) return;
    _userIdListenable.removeListener(_onUserChanged);
    _phaseListenable.removeListener(_onPhaseChanged);
    _passwordRecoveryListenable?.removeListener(_onPasswordRecoveryChanged);
    _identityBoundary?.removeListener(_onIdentityBoundaryChanged);
    if (!identical(_identityBoundary, _resourceAdmission)) {
      _resourceAdmission?.removeListener(_onIdentityBoundaryChanged);
    }
    _observer = null;
    _topRoute = null;
    _fence(PracticeAudioInvalidationReason.routeChange);
    _disposed = true;
  }
}

/// Exposes only a one-shot capture action to route widgets, never the root
/// owner or an unrestricted practice-audio lease grant.
class PracticeAudioCaptureScope extends InheritedWidget {
  const PracticeAudioCaptureScope._({
    required this.owner,
    required super.child,
  });

  final PracticeAudioRootOwner owner;

  /// FK1: a reference-only grant for the calling route (output side only).
  static PracticeAudioRouteGrant? referenceGrantFor(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<PracticeAudioCaptureScope>();
    final route = ModalRoute.of(context);
    if (scope == null || route == null) return null;
    return scope.owner.grantFor(route, referenceOnly: true);
  }

  /// FK1: see [PracticeAudioRootOwner.stageReference].
  static PracticeAudioRootOwner? referenceOwnerOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PracticeAudioCaptureScope>()
          ?.owner;

  /// O2-065: see [PracticeAudioRootOwner.refreshCaptureSnapshot].
  static Future<bool>? refreshFor(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PracticeAudioCaptureScope>()
      ?.owner
      .refreshCaptureSnapshot();

  /// O2-057: see [PracticeAudioRootOwner.audioClosed].
  static Future<bool>? closedFor(BuildContext context) =>
      referenceOwnerOf(context)?.audioClosed();

  static PracticeAudioCaptureAction? actionFor(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<PracticeAudioCaptureScope>();
    final route = ModalRoute.of(context);
    if (scope == null || route == null) return null;
    return scope.owner.captureActionFor(route);
  }

  @override
  bool updateShouldNotify(PracticeAudioCaptureScope oldWidget) =>
      !identical(owner, oldWidget.owner);
}

final class PracticeAudioRouteObserver extends NavigatorObserver {
  PracticeAudioRouteObserver(this._owner);

  final PracticeAudioRootOwner _owner;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _owner.routeChanged(this, route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _owner.routeChanged(this, previousRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(_owner.topRoute, route)) {
      _owner.routeChanged(this, previousRoute);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (identical(_owner.topRoute, oldRoute)) {
      _owner.routeChanged(this, newRoute);
    }
  }
}

/// App-shell-only wrapper: no raw owner or grant minting is inherited by a
/// route widget. The shell retains this host in a private field.
final class PracticeAudioNavigatorHost {
  const PracticeAudioNavigatorHost._(this._owner);

  final PracticeAudioRootOwner _owner;

  Widget wrap({
    Key? key,
    required Widget Function(NavigatorObserver observer) builder,
  }) => _OstinatoObservedNavigator(key: key, owner: _owner, builder: builder);
}

/// One observer belongs to one account-keyed Navigator lifetime.
class _OstinatoObservedNavigator extends StatefulWidget {
  const _OstinatoObservedNavigator({
    super.key,
    required PracticeAudioRootOwner owner,
    required Widget Function(NavigatorObserver observer) builder,
  }) : _owner = owner,
       _builder = builder;

  final PracticeAudioRootOwner _owner;
  final Widget Function(NavigatorObserver observer) _builder;

  @override
  State<_OstinatoObservedNavigator> createState() =>
      _OstinatoObservedNavigatorState();
}

class _OstinatoObservedNavigatorState
    extends State<_OstinatoObservedNavigator> {
  late PracticeAudioRouteObserver _observer;

  @override
  void initState() {
    super.initState();
    _observer = PracticeAudioRouteObserver(widget._owner);
    widget._owner.attachNavigator(_observer);
  }

  @override
  void didUpdateWidget(_OstinatoObservedNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget._owner, widget._owner)) {
      oldWidget._owner.detachNavigator(_observer);
      _observer = PracticeAudioRouteObserver(widget._owner);
      widget._owner.attachNavigator(_observer);
    }
  }

  @override
  void dispose() {
    widget._owner.detachNavigator(_observer);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PracticeAudioCaptureScope._(
    owner: widget._owner,
    child: widget._builder(_observer),
  );
}

/// Persists above MotionIdentityGate while its child is removed. The optional
/// injected lease is for tests; mobile production uses the shared native
/// arbiter for closure while acquisition remains denied.
class OstinatoAudioRoot extends StatefulWidget {
  const OstinatoAudioRoot({
    super.key,
    required this.userId,
    required this.phase,
    this.passwordRecovery,
    this.identityBoundary,
    this.resourceAdmission,
    this.disposeAccountBinding,
    this.child,
    this.builder,
    this.testLease,
    this.testCaptureArbiter,
    this.allowTestAcquisition = false,
    this.onTestOwnerCreated,
  }) : assert(child != null || builder != null);

  final ValueListenable<String?> userId;
  final ValueListenable<MotionIdentityPhase> phase;
  final ValueListenable<bool>? passwordRecovery;
  final Listenable? identityBoundary;
  final ValueListenable<bool>? resourceAdmission;
  final VoidCallback? disposeAccountBinding;
  final Widget? child;
  final Widget Function(PracticeAudioNavigatorHost host)? builder;
  @visibleForTesting
  final PracticeAudioLease? testLease;
  @visibleForTesting
  final NativeAudioArbiterChannel? testCaptureArbiter;
  @visibleForTesting
  final bool allowTestAcquisition;
  @visibleForTesting
  final ValueChanged<PracticeAudioRootOwner>? onTestOwnerCreated;

  @override
  State<OstinatoAudioRoot> createState() => _OstinatoAudioRootState();
}

class _OstinatoAudioRootState extends State<OstinatoAudioRoot>
    with WidgetsBindingObserver {
  late final PracticeAudioRootOwner _owner;
  late final PracticeAudioNavigatorHost _navigatorHost;
  bool _appUp = true;

  @override
  void initState() {
    super.initState();
    final mobileNative =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final nativeArbiter =
        widget.testCaptureArbiter ??
        (widget.testLease == null && mobileNative
            ? NativeAudioArbiterChannel()
            : null);
    _owner = PracticeAudioRootOwner(
      userId: widget.userId,
      phase: widget.phase,
      passwordRecovery: widget.passwordRecovery,
      identityBoundary: widget.identityBoundary,
      resourceAdmission: widget.resourceAdmission,
      lease:
          widget.testLease ??
          PracticeAudioLease(
            port: nativeArbiter ?? const _NoNativeAudioArbiter(),
            replyTimeout: PracticeAudioLease.deviceReplyTimeout,
          ),
      captureArbiter: nativeArbiter,
      initialLifecycleState: WidgetsBinding.instance.lifecycleState,
      allowAcquisition: widget.allowTestAcquisition,
      allowReferenceOutput: mobileNative || widget.allowTestAcquisition,
      nativeFenceEnabled: widget.testLease != null || mobileNative,
      onStatusChanged: _refreshAfterFrame,
    );
    _navigatorHost = PracticeAudioNavigatorHost._(_owner);
    widget.onTestOwnerCreated?.call(_owner);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _owner.lifecycleChanged(state);

  /// The hidden app is asked after this state: "back" must not leave its
  /// screens unseen while the page is up.
  @override
  Future<bool> didPopRoute() async => _owner.closingLate;

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) =>
      _owner.closingLate;

  void _refreshAfterFrame() {
    // NavigatorObserver callbacks may run while a route is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    // An asynchronous native result can arrive with no frame in flight.
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _owner.dispose();
    widget.disposeAccountBinding?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _owner.showsBlocked;
    // A late close ends by itself: the app waits under the page and the
    // learner is back in the same place. Any other block takes it down, and
    // it comes back only when the block is over.
    _appUp = !blocked || (_appUp && _owner.closingLate);
    final app = _appUp
        ? widget.builder?.call(_navigatorHost) ?? widget.child!
        : null;
    return Stack(
      // Above the app there is no reading direction yet, and every child fills
      // the stack, so the alignment has to be one that needs none.
      alignment: Alignment.center,
      fit: StackFit.expand,
      children: [
        if (app != null)
          KeyedSubtree(
            key: const ValueKey('app'),
            child: TickerMode(
              enabled: !blocked,
              child: Offstage(
                offstage: blocked,
                child: ExcludeFocus(excluding: blocked, child: app),
              ),
            ),
          ),
        if (blocked)
          KeyedSubtree(
            key: const ValueKey('blocked'),
            child: _blockedPage(context),
          ),
      ],
    );
  }

  Widget _blockedPage(BuildContext context) {
    return MaterialApp(
      theme: OstinatoThemes.light,
      darkTheme: OstinatoThemes.dark,
      themeMode: AppThemeScope.modeOf(context),
      themeAnimationDuration: Duration.zero,
      debugShowCheckedModeBanner: false,
      // The app under a late close stays the one that told Android whether it
      // takes "back"; it does not tell again when it is shown.
      onNavigationNotification: _owner.closingLate ? (_) => true : null,
      locale: Localizations.maybeLocaleOf(context),
      localeListResolutionCallback: resolveAppLocales,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: ostinatoAppBuilder,
      home: Builder(
        builder: (statusContext) => Scaffold(
          body: SafeArea(
            child: Center(
              // Large text is higher than a small phone (O2-080).
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(OstinatoSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      localized(
                        statusContext,
                        'Audio shutdown could not be confirmed. Tap “Retry shutdown”.',
                        'Ses kaynağının kapandığı doğrulanamadı. “Kapanmayı yeniden dene”ye dokun.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_owner.nativeReplyPending) ...[
                      const SizedBox(height: OstinatoSpace.md),
                      Text(
                        localized(
                          statusContext,
                          'A previous device reply is still pending. Wait a moment, then tap “Retry shutdown”.',
                          'Önceki cihaz yanıtı hâlâ bekleniyor. Biraz bekle, sonra “Kapanmayı yeniden dene”ye dokun.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: OstinatoSpace.lg),
                    FilledButton(
                      key: const Key('ostinato-audio-root-recover'),
                      onPressed: _owner.recovering
                          ? null
                          : () => unawaited(_owner.recover()),
                      child: Text(
                        localized(
                          statusContext,
                          'Retry shutdown',
                          'Kapanmayı yeniden dene',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
