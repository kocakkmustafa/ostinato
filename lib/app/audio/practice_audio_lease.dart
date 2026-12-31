import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart' show PlatformException;

import 'native_audio_state.dart';

export 'native_audio_state.dart'
    show
        PracticeAudioSide,
        NativeAllAudioState,
        NativeAudioPermit,
        NativeVideoDisposeReceipt,
        NativeAudioCloseReason,
        NativeAudioContextReason;

/// An app-local ownership boundary for future lesson playback and optional
/// microphone capture. This file does not open either native resource itself.
enum PracticeAudioLeasePhase {
  idle,
  openingInput,
  inputActive,
  closingInput,
  openingOutput,
  outputActive,
  closingOutput,
  recovering,
  fencing,
  blockedUnconfirmed,
}

enum PracticeAudioInvalidationReason { routeChange, accountChange, background }

enum PracticeAudioAcquireStatus {
  acquired,
  busy,
  blockedUnconfirmed,
  staleContext,
  cancelled,
  openFailed,
}

enum PracticeAudioReleaseStatus {
  confirmedClosed,
  alreadyIdle,
  busy,
  blockedUnconfirmed,
  pendingNative,
  staleTicket,
}

/// A ticket can release only the particular successful acquisition that made
/// it. A previous screen cannot close a later screen's audio session.
final class PracticeAudioTicket {
  const PracticeAudioTicket._(
    this._owner,
    this.side,
    this.generation,
    this.permit,
  );

  final PracticeAudioLease _owner;
  final PracticeAudioSide side;
  final int generation;
  final NativeAudioPermit permit;
}

/// Captured by the current route/account owner before it schedules audio work.
/// An invalidated screen must not refresh this token for a delayed callback.
final class PracticeAudioContext {
  const PracticeAudioContext._(
    this._owner,
    this._leaseEpoch,
    this._isolateEpoch,
  );

  final PracticeAudioLease _owner;
  final int _leaseEpoch;
  final int _isolateEpoch;
}

final class PracticeAudioAcquireResult {
  const PracticeAudioAcquireResult._(this.status, this.ticket);

  final PracticeAudioAcquireStatus status;
  final PracticeAudioTicket? ticket;
}

/// The eventual native adapter must use one process owner for both sides.
/// The native implementation must cover existing capture, future output, and
/// their shared session. All replies are checked against a single owner.
abstract interface class PracticeAudioLeasePort {
  Future<NativeAllAudioState> readAllAudioState();
  Future<NativeAudioPermit> reserve(PracticeAudioSide side, String leaseId);
  Future<NativeAllAudioState> completeVideoDispose(
    NativeAudioPermit permit, {
    required bool confirmed,
  });
  Future<NativeAllAudioState> cancelVideoReservation(NativeAudioPermit permit);
  Future<NativeAllAudioState> cancelUnclaimedVideoReservation({
    required String attemptOwnerToken,
    required int attemptEngineGeneration,
    required int attemptContextGeneration,
    required String leaseId,
    required int? leaseGeneration,
    required int expectedStateRevision,
  });
  Future<NativeAudioPermit> startOutput(
    NativeAudioPermit permit,
    String assetId,
  );
  Future<NativeAllAudioState> closeAll(
    NativeAudioPermit permit,
    NativeAudioCloseReason reason,
  );
  Future<NativeAllAudioState> recoverAll(int expectedStateRevision);
  Future<NativeAllAudioState> fenceContext(NativeAudioContextReason reason);
}

/// Optional cached-engine handoff protocol. An implementation may only call
/// the write method after the owner retained success of the exact Dart player
/// dispose Future. Ordinary audio ports need no knowledge of this protocol.
abstract interface class PracticeVideoExactAckPort {
  Future<NativeVideoDisposeReceipt> completeRetiredVideoDispose(
    NativeAudioPermit permit,
  );
  Future<NativeVideoDisposeReceipt> readVideoDisposeReceipt(
    NativeAudioPermit permit,
  );

  /// Pins an explicit current-handler retry to this exact old video claim.
  /// A blocked snapshot is only a retry dispatch receipt, never release proof.
  Future<NativeAllAudioState> recoverRetiredVideo(
    NativeVideoDisposeReceipt receipt,
  );
  Future<NativeAllAudioState> refreshOwnerAfterExactVideoDispose(
    NativeVideoDisposeReceipt receipt,
  );
}

typedef PracticeVideoFenceSettler =
    Future<NativeAllAudioState> Function(NativeAllAudioState fenceReceipt);

/// The log of a debug build says why audio was blocked or unconfirmed: the page
/// a person sees and the test that fails name no cause. Nothing personal: fixed
/// words, and of an error only its type or its code.
void noteAudioBlock(String why) {
  assert(() {
    // ignore: avoid_print
    print('practice audio: blocked: $why');
    return true;
  }());
}

String audioErrorKind(Object error) => switch (error) {
  PlatformException() => 'platform ${error.code}',
  NativeAudioProtocolException() => error.message,
  _ => '${error.runtimeType}',
};

/// Reserves a side synchronously before its first asynchronous platform call.
/// Unknown release remains sticky until [recover] is explicitly requested. A
/// close that is only slow is no unknown release, see [closingLate].
/// The shared owner covers this Dart isolate only, not another Flutter engine,
/// isolate, or native process. This is not an audio player or lesson result.
final class PracticeAudioLease {
  PracticeAudioLease({
    required PracticeAudioLeasePort port,
    this.operationTimeout = const Duration(seconds: 3),
    this.closeSettle = const Duration(seconds: 2),
    this.closeSettlePoll = const Duration(milliseconds: 50),
    this.lateClosePoll = const Duration(milliseconds: 250),
    Duration? replyTimeout,
  }) : _port = port,
       replyTimeout = replyTimeout ?? operationTimeout {
    if (operationTimeout <= Duration.zero) {
      throw ArgumentError.value(operationTimeout, 'operationTimeout');
    }
    if (closeSettlePoll <= Duration.zero) {
      throw ArgumentError.value(closeSettlePoll, 'closeSettlePoll');
    }
  }

  final PracticeAudioLeasePort _port;
  PracticeAudioLeasePort get port => _port;
  final Duration operationTimeout;

  /// How long a fence waits for each native reply. A fence opens nothing and
  /// nothing can open while it runs, and a reply that is only late (seen on a
  /// loaded iPhone simulator, more than 3 s) is no failed close. After this the
  /// block is for good, as after [replyTimeout] elsewhere.
  Duration get fenceTimeout => operationTimeout * 7;

  /// [replyTimeout] on a device: as patient as a fence.
  static const Duration deviceReplyTimeout = Duration(seconds: 21);

  /// How long an opening or a close waits for each native reply; nothing else
  /// can open while one of them runs. [operationTimeout] unless given.
  final Duration replyTimeout;

  /// Native `fenceContext` and an output `closeAll` stop asynchronously, so
  /// their receipt can show that close still in flight. The lease re-reads
  /// the native state for up to [closeSettle] before it calls the close
  /// unconfirmed; a close that needs an explicit retry is never waited on.
  final Duration closeSettle;
  final Duration closeSettlePoll;

  /// How often a close that outlasted [closeSettle] is looked at again.
  final Duration lateClosePoll;

  /// Told once when a late close ended: confirmed, or blocked for good.
  void Function()? onLateCloseEnded;

  /// O2-057: identifies the late close being followed. The lease is blocked
  /// and opens nothing, but native still works on the close and asked for no
  /// retry, so its own all-clear lifts the block. Every other block is sticky.
  Object? _lateClose;

  /// The late close was asked for by [recover], see [_retryReceipt].
  bool _lateRetry = false;
  bool get closingLate =>
      phase == PracticeAudioLeasePhase.blockedUnconfirmed &&
      (_isolateOwner ?? this)._lateClose != null;
  static PracticeAudioLease? _isolateOwner;
  static int _isolateEpoch = 0;
  PracticeAudioLeasePhase _phase = PracticeAudioLeasePhase.idle;
  PracticeAudioSide? _side;
  PracticeAudioInvalidationReason? _lastInvalidationReason;
  Future<PracticeAudioAcquireResult>? _opening;
  Future<PracticeAudioReleaseStatus>? _closing;
  Future<PracticeAudioReleaseStatus>? _fencing;
  final List<NativeAudioContextReason> _fenceQueue = [];
  bool _fencingActive = false;
  int _generation = 0;
  int _contextEpoch = 0;
  int _nativePending = 0;
  NativeAudioPermit? _permit;
  NativeAllAudioState? _lastNativeState;
  PracticeVideoFenceSettler? _videoFenceSettler;

  /// The video owner must share this exact native channel. The root attaches
  /// it once before any video work; production currently attaches none.
  void attachVideoFenceSettler(
    PracticeAudioLeasePort port,
    PracticeVideoFenceSettler settler,
  ) {
    if (!identical(_port, port) || _videoFenceSettler != null) {
      throw StateError('Video fence owner must share the native audio port');
    }
    _videoFenceSettler = settler;
  }

  PracticeAudioLeasePhase get phase {
    final owner = _isolateOwner;
    if (owner != null &&
        !identical(owner, this) &&
        owner._phase == PracticeAudioLeasePhase.blockedUnconfirmed) {
      return PracticeAudioLeasePhase.blockedUnconfirmed;
    }
    return _phase;
  }

  /// A native-empty owner transition may clear a local retry latch only if
  /// this isolate retained no ticket, opening, close, fence or native call.
  bool get canRefreshQuiescentOwner =>
      _permit == null &&
      _side == null &&
      _opening == null &&
      _closing == null &&
      _nativePending == 0 &&
      !_fencingActive &&
      _fenceQueue.isEmpty &&
      (_isolateOwner == null || identical(_isolateOwner, this));

  void settleQuiescentOwnerRefresh(NativeAllAudioState proof) {
    if (!canRefreshQuiescentOwner || !proof.allClear) {
      throw StateError('Audio lease still owns an uncertain claim');
    }
    ++_generation;
    ++_contextEpoch;
    ++_isolateEpoch;
    _lateClose = null;
    _phase = PracticeAudioLeasePhase.recovering;
    _idle();
  }

  PracticeAudioInvalidationReason? get lastInvalidationReason =>
      _lastInvalidationReason;

  PracticeAudioContext captureContext() =>
      PracticeAudioContext._(this, _contextEpoch, _isolateEpoch);

  Future<PracticeAudioAcquireResult> acquire(
    PracticeAudioSide side, {
    required PracticeAudioContext context,
    String? assetId,
  }) {
    // The generic audio lease cannot prove video_player disposal. Native
    // video admission uses a separate reserve/completeVideoDispose handshake
    // and remains unavailable to the shipping lesson route.
    if (side == PracticeAudioSide.video) {
      return Future.value(
        const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.openFailed,
          null,
        ),
      );
    }
    if (!identical(context._owner, this) ||
        context._leaseEpoch != _contextEpoch ||
        context._isolateEpoch != _isolateEpoch) {
      return Future.value(
        const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.staleContext,
          null,
        ),
      );
    }
    if (_phase == PracticeAudioLeasePhase.blockedUnconfirmed) {
      return Future.value(
        const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.blockedUnconfirmed,
          null,
        ),
      );
    }
    if (_phase != PracticeAudioLeasePhase.idle) {
      return Future.value(
        const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.busy,
          null,
        ),
      );
    }
    if (side == PracticeAudioSide.output &&
        (assetId == null || assetId.isEmpty)) {
      return Future.value(
        const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.openFailed,
          null,
        ),
      );
    }
    final owner = _isolateOwner;
    if (owner != null && !identical(owner, this)) {
      return Future.value(
        PracticeAudioAcquireResult._(
          owner._phase == PracticeAudioLeasePhase.blockedUnconfirmed
              ? PracticeAudioAcquireStatus.blockedUnconfirmed
              : PracticeAudioAcquireStatus.busy,
          null,
        ),
      );
    }

    // Both process-isolate ownership and local phase are reserved before
    // readAllAudioState or reserve can yield, including another instance.
    _isolateOwner = this;
    final generation = ++_generation;
    _side = side;
    _permit = null;
    _phase = switch (side) {
      PracticeAudioSide.input => PracticeAudioLeasePhase.openingInput,
      PracticeAudioSide.output => PracticeAudioLeasePhase.openingOutput,
      PracticeAudioSide.video => throw StateError('Video lease is separate'),
    };
    final completion = Completer<PracticeAudioAcquireResult>();
    _opening = completion.future;
    unawaited(
      _acquireReserved(side, generation, assetId).then<void>(
        completion.complete,
        onError: (Object error, StackTrace _) {
          _block('open: ${audioErrorKind(error)}');
          completion.complete(
            const PracticeAudioAcquireResult._(
              PracticeAudioAcquireStatus.blockedUnconfirmed,
              null,
            ),
          );
        },
      ),
    );
    unawaited(
      completion.future.then<void>((_) {
        if (identical(_opening, completion.future)) _opening = null;
      }),
    );
    return completion.future;
  }

  Future<PracticeAudioAcquireResult> _acquireReserved(
    PracticeAudioSide side,
    int generation,
    String? assetId,
  ) async {
    late NativeAllAudioState preflight;
    try {
      preflight = await _native(_port.readAllAudioState, replyTimeout);
      // A microphone that has just been stopped may still be closing.
      final closing = preflight.inputPhase == 'closing';
      if (closing) {
        preflight = await _settleClosing(preflight, within: replyTimeout);
      }
      _lastNativeState = preflight;
      if (!preflight.allClear) {
        const why = 'open: not all clear before it';
        closing ? _blockAfter(preflight, why) : _block(why);
        return const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.blockedUnconfirmed,
          null,
        );
      }
    } on Object catch (error) {
      _block('open: the first read failed, ${audioErrorKind(error)}');
      return const PracticeAudioAcquireResult._(
        PracticeAudioAcquireStatus.blockedUnconfirmed,
        null,
      );
    }
    if (generation != _generation) {
      if (_fencingActive) {
        return const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.cancelled,
          null,
        );
      }
      _idle();
      return const PracticeAudioAcquireResult._(
        PracticeAudioAcquireStatus.cancelled,
        null,
      );
    }

    try {
      final leaseId = _newLeaseId();
      final permit = await _native(
        () => _port.reserve(side, leaseId),
        replyTimeout,
      );
      if (permit.leaseId != leaseId ||
          permit.side != side ||
          permit.ownerToken != preflight.ownerToken ||
          permit.engineGeneration != preflight.engineGeneration ||
          permit.contextGeneration != preflight.contextGeneration ||
          permit.stateRevision <= preflight.stateRevision) {
        _block('open: the reservation does not match');
        return const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.blockedUnconfirmed,
          null,
        );
      }
      _permit = permit;
      if (generation != _generation) {
        if (_fencingActive) {
          return const PracticeAudioAcquireResult._(
            PracticeAudioAcquireStatus.cancelled,
            null,
          );
        }
        final closed = await _beginClose();
        return PracticeAudioAcquireResult._(
          closed == PracticeAudioReleaseStatus.confirmedClosed
              ? PracticeAudioAcquireStatus.cancelled
              : PracticeAudioAcquireStatus.blockedUnconfirmed,
          null,
        );
      }
      if (side == PracticeAudioSide.output) {
        final playing = await _native(
          () => _port.startOutput(permit, assetId!),
          replyTimeout,
        );
        if (playing.leaseId != permit.leaseId ||
            playing.leaseGeneration != permit.leaseGeneration ||
            playing.ownerToken != permit.ownerToken ||
            playing.engineGeneration != permit.engineGeneration ||
            playing.contextGeneration != permit.contextGeneration ||
            playing.side != PracticeAudioSide.output ||
            playing.stateRevision <= permit.stateRevision) {
          _block('open: the output receipt does not match');
          return const PracticeAudioAcquireResult._(
            PracticeAudioAcquireStatus.blockedUnconfirmed,
            null,
          );
        }
        _permit = playing;
      }
    } on TimeoutException {
      // The native operation may still allocate hardware after this reply. Do
      // not race it with close or reset; explicit recovery waits for settling.
      _block('open: no native answer in time');
      return const PracticeAudioAcquireResult._(
        PracticeAudioAcquireStatus.blockedUnconfirmed,
        null,
      );
    } on Object {
      if (_fencingActive) {
        return const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.cancelled,
          null,
        );
      }
      final closed = await _beginClose();
      final cleared = closed == PracticeAudioReleaseStatus.confirmedClosed;
      return PracticeAudioAcquireResult._(
        cleared
            ? generation == _generation
                  ? PracticeAudioAcquireStatus.openFailed
                  : PracticeAudioAcquireStatus.cancelled
            : PracticeAudioAcquireStatus.blockedUnconfirmed,
        null,
      );
    }

    if (generation != _generation) {
      if (_fencingActive) {
        return const PracticeAudioAcquireResult._(
          PracticeAudioAcquireStatus.cancelled,
          null,
        );
      }
      final closed = await _beginClose();
      final cleared = closed == PracticeAudioReleaseStatus.confirmedClosed;
      return PracticeAudioAcquireResult._(
        cleared
            ? PracticeAudioAcquireStatus.cancelled
            : PracticeAudioAcquireStatus.blockedUnconfirmed,
        null,
      );
    }
    _phase = switch (side) {
      PracticeAudioSide.input => PracticeAudioLeasePhase.inputActive,
      PracticeAudioSide.output => PracticeAudioLeasePhase.outputActive,
      PracticeAudioSide.video => throw StateError('Video lease is separate'),
    };
    return PracticeAudioAcquireResult._(
      PracticeAudioAcquireStatus.acquired,
      PracticeAudioTicket._(this, side, generation, _permit!),
    );
  }

  /// [ticket] is the sound that is open now.
  bool holds(PracticeAudioTicket ticket) =>
      identical(ticket._owner, this) &&
      ticket.generation == _generation &&
      ticket.side == _side &&
      (_phase == PracticeAudioLeasePhase.inputActive ||
          _phase == PracticeAudioLeasePhase.outputActive);

  /// O2-072: whether the output of [ticket] still sounds. Native closes one by
  /// itself (a call, unplugged headphones) and tells nobody, and a sound that
  /// repeats has no end to wait for. Only reads; the owner releases it then.
  Future<bool> stillPlaying(PracticeAudioTicket ticket) async {
    if (!holds(ticket)) return false;
    final state = await _native(_port.readAllAudioState);
    if (!holds(ticket)) return false;
    if (state.outputPhase == 'playing' &&
        state.contextGeneration == ticket.permit.contextGeneration &&
        state.activeLeaseGeneration == ticket.permit.leaseGeneration) {
      return true;
    }
    _closedByNative = ticket.generation;
    return false;
  }

  /// The generation whose output native was seen to have closed. Its permit is
  /// void since, so its release reads the close instead of asking for one.
  int? _closedByNative;

  Future<PracticeAudioReleaseStatus> release(PracticeAudioTicket ticket) {
    if (!identical(ticket._owner, this) ||
        ticket.generation != _generation ||
        ticket.side != _side) {
      return Future.value(PracticeAudioReleaseStatus.staleTicket);
    }
    if (_phase == PracticeAudioLeasePhase.blockedUnconfirmed) {
      return Future.value(PracticeAudioReleaseStatus.blockedUnconfirmed);
    }
    if (_phase != PracticeAudioLeasePhase.inputActive &&
        _phase != PracticeAudioLeasePhase.outputActive) {
      return Future.value(PracticeAudioReleaseStatus.busy);
    }
    final closed = _closedByNative == ticket.generation;
    ++_generation;
    return _beginClose(
      reason: NativeAudioCloseReason.userStop,
      closedByNative: closed,
    );
  }

  /// Invalidates an in-flight start or closes the active side. A late open
  /// cannot turn an invalidated route/account into an active audio session.
  Future<PracticeAudioReleaseStatus> invalidate(
    PracticeAudioInvalidationReason reason,
  ) {
    _lastInvalidationReason = reason;
    ++_contextEpoch;
    ++_isolateEpoch;
    final owner = _isolateOwner;
    if (owner != null && !identical(owner, this)) {
      // An account/route event observed through any app-local instance must
      // also fence the one that currently owns hardware.
      owner._lastInvalidationReason = reason;
      ++owner._contextEpoch;
      return owner._invalidateOwned(reason);
    }
    return _invalidateOwned(reason);
  }

  /// Root-level context transition. The native process fence is the single
  /// close authority for an active side; sending closeAll concurrently would
  /// race its newly advanced context against an old permit. Acquisition stays
  /// denied while every queued fence and late opening is reconciled.
  Future<PracticeAudioReleaseStatus> invalidateAndFence(
    PracticeAudioInvalidationReason reason,
  ) {
    _lastInvalidationReason = reason;
    ++_contextEpoch;
    ++_isolateEpoch;
    final owner = _isolateOwner;
    if (owner != null && !identical(owner, this)) {
      owner._lastInvalidationReason = reason;
      ++owner._contextEpoch;
      return owner._fenceOwned(reason);
    }
    return _fenceOwned(reason);
  }

  Future<PracticeAudioReleaseStatus> _fenceOwned(
    PracticeAudioInvalidationReason reason,
  ) {
    final wasBlocked = _phase == PracticeAudioLeasePhase.blockedUnconfirmed;
    _fenceQueue.add(switch (reason) {
      PracticeAudioInvalidationReason.routeChange =>
        NativeAudioContextReason.routeChange,
      PracticeAudioInvalidationReason.accountChange =>
        NativeAudioContextReason.accountChange,
      PracticeAudioInvalidationReason.background =>
        NativeAudioContextReason.background,
    });
    if (_fencingActive) return _fencing!;

    final opening = _opening;
    final closing = _closing;
    _fencingActive = true;
    _isolateOwner = this;
    ++_generation;
    if (!wasBlocked) _phase = PracticeAudioLeasePhase.fencing;
    final completion = Completer<PracticeAudioReleaseStatus>();
    _fencing = completion.future;
    unawaited(
      _fenceAndVerify(
        opening: opening,
        closing: closing,
        wasBlocked: wasBlocked,
      ).then<void>(
        completion.complete,
        onError: (Object error, StackTrace _) {
          _block('the fence failed, ${audioErrorKind(error)}');
          _fencingActive = false;
          completion.complete(PracticeAudioReleaseStatus.blockedUnconfirmed);
        },
      ),
    );
    unawaited(
      completion.future.then<void>((_) {
        if (identical(_fencing, completion.future)) _fencing = null;
      }),
    );
    return completion.future;
  }

  /// A non-video close that native still works on and that needs no retry.
  /// During a [retry] iOS keeps saying that one is required until it is done.
  static bool _stillClosing(NativeAllAudioState s, {bool retry = false}) =>
      !s.allClear &&
      s.nativeOperationInFlight &&
      (retry || !s.requiresExplicitRetry) &&
      s.activeSide != PracticeAudioSide.video;

  /// Whether [fresh] can speak for the close that [before] belongs to. A newer
  /// context is fine: a screen change moves it on, opens nothing, and all-clear
  /// covers the whole process.
  static bool _follows(NativeAllAudioState fresh, NativeAllAudioState before) =>
      fresh.ownerToken == before.ownerToken &&
      fresh.engineGeneration == before.engineGeneration &&
      fresh.contextGeneration >= before.contextGeneration &&
      fresh.stateRevision >= before.stateRevision;

  /// [receipt] itself, or the first fresh state of the same owner in which
  /// a non-video close is no longer in flight (bounded by [closeSettle]).
  Future<NativeAllAudioState> _settleClosing(
    NativeAllAudioState receipt, {
    bool retry = false,
    Duration? within,
  }) async {
    var state = receipt;
    var waited = Duration.zero;
    while (_stillClosing(state, retry: retry) && waited < closeSettle) {
      await Future<void>.delayed(closeSettlePoll);
      waited += closeSettlePoll;
      final fresh = await _native(_port.readAllAudioState, within);
      if (!_follows(fresh, receipt)) return receipt;
      state = fresh;
    }
    return state;
  }

  /// Blocks because of [state]: until native has closed when it still works on
  /// it, for good otherwise.
  void _blockAfter(
    NativeAllAudioState state,
    String why, {
    bool retry = false,
  }) => _stillClosing(state, retry: retry)
      ? _blockLate('$why, native still closes', retry: retry)
      : _block(why);

  void _blockLate(String why, {bool retry = false}) {
    if (_lateClose == null) noteAudioBlock(why);
    _phase = PracticeAudioLeasePhase.blockedUnconfirmed;
    if (_lateClose != null) return;
    _lateRetry = retry;
    final late = _lateClose = Object();
    unawaited(_followLateClose(late));
  }

  Future<void> _followLateClose(Object late) async {
    while (identical(_lateClose, late)) {
      await Future<void>.delayed(lateClosePoll);
      await _readLateClose(late);
    }
  }

  /// A retry that ended after its own reply. The channel gives up a failed
  /// fence only for a retry that answers "closed", so it is asked once more;
  /// native has nothing left to close then.
  Future<NativeAllAudioState> _retryReceipt(NativeAllAudioState clear) =>
      _native(() => _port.recoverAll(clear.stateRevision));

  /// Only reads, one call at a time, and leaves a running fence alone.
  Future<void> _readLateClose(Object late) async {
    bool over() => !identical(_lateClose, late) || _fencingActive;
    if (over() || _nativePending != 0) return;
    NativeAllAudioState fresh;
    try {
      fresh = await _native(_port.readAllAudioState);
      if (_lateRetry && fresh.allClear && !over()) {
        fresh = await _retryReceipt(fresh);
      }
    } on TimeoutException {
      return; // The next read waits for this reply.
    } on Object catch (error) {
      if (!over()) _endLateClose('the read failed, ${audioErrorKind(error)}');
      return;
    }
    if (over()) return;
    final previous = _lastNativeState;
    if (previous != null && !_follows(fresh, previous)) {
      return _endLateClose('the state belongs to another owner');
    }
    _lastNativeState = fresh;
    if (!_stillClosing(fresh, retry: _lateRetry)) {
      _endLateClose(fresh.allClear ? null : 'ended but not all clear');
    }
  }

  /// [failure] is null when native has closed everything.
  void _endLateClose(String? failure) {
    if (failure != null) {
      _block('late close: $failure');
    } else {
      _lateClose = null;
      ++_contextEpoch;
      ++_isolateEpoch;
      ++_generation;
      _phase = PracticeAudioLeasePhase.recovering;
      _idle();
    }
    onLateCloseEnded?.call();
  }

  Future<PracticeAudioReleaseStatus> _fenceAndVerify({
    required Future<PracticeAudioAcquireResult>? opening,
    required Future<PracticeAudioReleaseStatus>? closing,
    required bool wasBlocked,
  }) async {
    // Late only: every close behind this fence is one native still works on.
    var late = wasBlocked && _lateClose != null;
    var mustRemainBlocked = wasBlocked && !late;
    final causes = <String>{};
    try {
      // Native closeAll validates its exact permit and old context. A context
      // event must fence immediately, even when that close later times out;
      // the old close receipt remains read-only reconciliation afterward.
      Future<void> drainFences() async {
        while (_fenceQueue.isNotEmpty) {
          final reason = _fenceQueue.removeAt(0);
          final receipt = await _settleClosing(
            await _native(() => _port.fenceContext(reason), fenceTimeout),
            within: fenceTimeout,
          );
          _lastNativeState = receipt;
          final videoSettler = _videoFenceSettler;
          final videoPending = receipt.activeSide == PracticeAudioSide.video;
          if (!receipt.allClear && !videoPending) {
            // Existing capture/output uncertainty remains sticky. Only the
            // exact video owner may turn a pending video close into a clear.
            if (_stillClosing(receipt)) {
              late = true;
            } else {
              mustRemainBlocked = true;
              causes.add('a fence left something held');
            }
            continue;
          }
          if (videoPending && videoSettler == null) {
            mustRemainBlocked = true;
            causes.add('a video close has no owner');
            continue;
          }
          if (videoSettler != null) {
            // Also wait for a video reserve that was in flight when the fence
            // arrived, even if its first native receipt looked empty.
            final settled = await _native(() => videoSettler(receipt));
            _lastNativeState = settled;
            if (!settled.allClear ||
                settled.ownerToken != receipt.ownerToken ||
                settled.engineGeneration != receipt.engineGeneration ||
                settled.contextGeneration != receipt.contextGeneration ||
                settled.stateRevision < receipt.stateRevision ||
                (videoPending &&
                    settled.stateRevision <= receipt.stateRevision)) {
              mustRemainBlocked = true;
              causes.add('the video close was not confirmed');
              continue;
            }
          }
          final fresh = await _native(_port.readAllAudioState, fenceTimeout);
          _lastNativeState = fresh;
          // A native route change may land between the two replies and move
          // the context on; all clear still covers the whole process. A video
          // close stays bound to the exact context of its receipt.
          if (!fresh.allClear ||
              !_follows(fresh, receipt) ||
              (videoPending &&
                  (fresh.contextGeneration != receipt.contextGeneration ||
                      fresh.stateRevision <= receipt.stateRevision))) {
            mustRemainBlocked = true;
            causes.add('the state read after a fence is not all clear');
          }
        }
      }

      await drainFences();
      if (closing != null &&
          await closing != PracticeAudioReleaseStatus.confirmedClosed) {
        if (_lateClose != null) {
          late = true;
        } else {
          mustRemainBlocked = true;
        }
      }
      if (opening != null) await opening;
      // A new route/account event can enqueue a reason between an async
      // drain's completion and this continuation. Check again synchronously
      // before releasing the isolate owner or the root barrier.
      do {
        await drainFences();
      } while (_fenceQueue.isNotEmpty);
      if (mustRemainBlocked ||
          (_phase == PracticeAudioLeasePhase.blockedUnconfirmed &&
              _lateClose == null) ||
          (_nativePending != 0 && !late)) {
        _block(
          'fence unconfirmed: ${causes.isEmpty ? 'an earlier or native '
                    'call did not end' : causes.join(', ')}',
        );
        return PracticeAudioReleaseStatus.blockedUnconfirmed;
      }
      if (late || _phase == PracticeAudioLeasePhase.blockedUnconfirmed) {
        _blockLate('a close is still running after the fence');
        return PracticeAudioReleaseStatus.blockedUnconfirmed;
      }
      _fencingActive = false;
      _idle();
      return PracticeAudioReleaseStatus.confirmedClosed;
    } on Object catch (error) {
      _block('the fence failed, ${audioErrorKind(error)}');
      return PracticeAudioReleaseStatus.blockedUnconfirmed;
    } finally {
      _fencingActive = false;
      if (_phase == PracticeAudioLeasePhase.blockedUnconfirmed) {
        _fenceQueue.clear();
      }
    }
  }

  Future<PracticeAudioReleaseStatus> _invalidateOwned(
    PracticeAudioInvalidationReason reason,
  ) {
    if (_phase == PracticeAudioLeasePhase.idle) {
      return Future.value(PracticeAudioReleaseStatus.alreadyIdle);
    }
    if (_phase == PracticeAudioLeasePhase.blockedUnconfirmed) {
      return Future.value(PracticeAudioReleaseStatus.blockedUnconfirmed);
    }
    if (_phase == PracticeAudioLeasePhase.openingInput ||
        _phase == PracticeAudioLeasePhase.openingOutput) {
      ++_generation;
      return _opening!.then(
        (_) => _phase == PracticeAudioLeasePhase.idle
            ? PracticeAudioReleaseStatus.confirmedClosed
            : PracticeAudioReleaseStatus.blockedUnconfirmed,
      );
    }
    if (_phase == PracticeAudioLeasePhase.inputActive ||
        _phase == PracticeAudioLeasePhase.outputActive) {
      ++_generation;
      return _beginClose(
        reason: switch (reason) {
          PracticeAudioInvalidationReason.routeChange =>
            NativeAudioCloseReason.routeChange,
          PracticeAudioInvalidationReason.accountChange =>
            NativeAudioCloseReason.accountChange,
          PracticeAudioInvalidationReason.background =>
            NativeAudioCloseReason.routeChange,
        },
      );
    }
    return _closing ?? Future.value(PracticeAudioReleaseStatus.busy);
  }

  Future<PracticeAudioReleaseStatus> _beginClose({
    bool recovery = false,
    NativeAudioCloseReason reason = NativeAudioCloseReason.userStop,
    bool closedByNative = false,
  }) {
    final completion = Completer<PracticeAudioReleaseStatus>();
    _phase = recovery
        ? PracticeAudioLeasePhase.recovering
        : switch (_side) {
            PracticeAudioSide.input => PracticeAudioLeasePhase.closingInput,
            PracticeAudioSide.output => PracticeAudioLeasePhase.closingOutput,
            PracticeAudioSide.video => throw StateError(
              'Video lease is separate',
            ),
            null => PracticeAudioLeasePhase.recovering,
          };
    _closing = completion.future;
    unawaited(
      _closeAndVerify(
        recovery: recovery,
        reason: reason,
        closedByNative: closedByNative,
      ).then<void>(
        (confirmed) => completion.complete(
          confirmed
              ? PracticeAudioReleaseStatus.confirmedClosed
              : PracticeAudioReleaseStatus.blockedUnconfirmed,
        ),
        onError: (Object error, StackTrace _) {
          _block('close: ${audioErrorKind(error)}');
          completion.complete(PracticeAudioReleaseStatus.blockedUnconfirmed);
        },
      ),
    );
    unawaited(
      completion.future.then<void>((_) {
        if (identical(_closing, completion.future)) _closing = null;
      }),
    );
    return completion.future;
  }

  /// User-triggered recovery never starts audio. It can release the sticky
  /// latch only after a fresh close request and an explicit all-clear receipt.
  Future<PracticeAudioReleaseStatus> recover() {
    final owner = _isolateOwner;
    if (owner != null && !identical(owner, this)) {
      return owner._phase == PracticeAudioLeasePhase.blockedUnconfirmed
          ? owner.recover()
          : Future.value(PracticeAudioReleaseStatus.busy);
    }
    if (_fencingActive) {
      return Future.value(PracticeAudioReleaseStatus.busy);
    }
    if (_phase == PracticeAudioLeasePhase.idle) {
      return Future.value(PracticeAudioReleaseStatus.alreadyIdle);
    }
    if (_phase != PracticeAudioLeasePhase.blockedUnconfirmed) {
      return Future.value(PracticeAudioReleaseStatus.busy);
    }
    final late = _lateClose;
    if (late != null) return _awaitLateClose(late);
    if (_nativePending != 0) {
      return Future.value(PracticeAudioReleaseStatus.pendingNative);
    }
    ++_contextEpoch;
    ++_isolateEpoch;
    ++_generation;
    return _beginClose(recovery: true);
  }

  /// A retry during a late close: native already works on it, a second request
  /// adds nothing. Waits up to [closeSettle], and retries when it failed.
  Future<PracticeAudioReleaseStatus> _awaitLateClose(Object late) async {
    var waited = Duration.zero;
    while (true) {
      await _readLateClose(late);
      if (!identical(_lateClose, late) || waited >= closeSettle) break;
      await Future<void>.delayed(closeSettlePoll);
      waited += closeSettlePoll;
    }
    if (_phase != PracticeAudioLeasePhase.blockedUnconfirmed) {
      return PracticeAudioReleaseStatus.confirmedClosed;
    }
    if (_lateClose == null) return recover();
    return _nativePending != 0
        ? PracticeAudioReleaseStatus.pendingNative
        : PracticeAudioReleaseStatus.blockedUnconfirmed;
  }

  Future<bool> _closeAndVerify({
    required bool recovery,
    required NativeAudioCloseReason reason,
    bool closedByNative = false,
  }) async {
    try {
      if (recovery) {
        // Read a new revision after any late native operation has settled.
        // recoverAll never starts audio or closes a newer lease.
        final before = await _native(_port.readAllAudioState);
        final previous = _lastNativeState;
        if (previous != null &&
            (before.ownerToken != previous.ownerToken ||
                before.engineGeneration != previous.engineGeneration ||
                before.contextGeneration < previous.contextGeneration ||
                before.stateRevision < previous.stateRevision)) {
          _block('retry: the state belongs to another owner');
          return false;
        }
        _lastNativeState = before;
        // The retry may close on the native worker again, like closeAll.
        final reply = await _native(
          () => _port.recoverAll(before.stateRevision),
        );
        var receipt = await _settleClosing(reply, retry: true);
        if (receipt.allClear && !reply.allClear) {
          receipt = await _retryReceipt(receipt);
        }
        _lastNativeState = receipt;
        if (!receipt.allClear) {
          _blockAfter(receipt, 'retry: not all clear', retry: true);
          return false;
        }
      } else {
        final permit = _permit;
        if (permit == null) {
          _block('close: no permit to close');
          return false;
        }
        // Output stops on a native worker, so its close receipt may still be
        // in flight ("pending"); settle like a fence before judging it.
        final receipt = await _settleClosing(
          await _native(
            closedByNative
                ? _port.readAllAudioState
                : () => _port.closeAll(permit, reason),
            replyTimeout,
          ),
          within: replyTimeout,
        );
        _lastNativeState = receipt;
        if (receipt.ownerToken != permit.ownerToken ||
            receipt.engineGeneration != permit.engineGeneration ||
            receipt.stateRevision <= permit.stateRevision) {
          _block('close: the receipt does not match');
          return false;
        }
        if (!receipt.allClear) {
          _blockAfter(receipt, 'close: not all clear');
          return false;
        }
      }
      final finalState = await _native(_port.readAllAudioState, replyTimeout);
      _lastNativeState = finalState;
      if (!finalState.allClear) {
        _block('close: the last read is not all clear');
        return false;
      }
    } on Object catch (error) {
      _block('close: ${audioErrorKind(error)}');
      return false;
    }
    _idle();
    return true;
  }

  Future<T> _native<T>(Future<T> Function() operation, [Duration? within]) {
    final pending = Future<T>.sync(operation);
    ++_nativePending;
    unawaited(
      pending.then<void>(
        (_) => --_nativePending,
        onError: (Object _, StackTrace _) => --_nativePending,
      ),
    );
    return pending.timeout(within ?? operationTimeout);
  }

  void _idle() {
    if (_phase == PracticeAudioLeasePhase.blockedUnconfirmed) return;
    if (_fencingActive) {
      _phase = PracticeAudioLeasePhase.fencing;
      _side = null;
      _permit = null;
      return;
    }
    _phase = PracticeAudioLeasePhase.idle;
    _side = null;
    _permit = null;
    _lastNativeState = null;
    if (identical(_isolateOwner, this)) _isolateOwner = null;
  }

  /// The only two places that block, so that none is silent. A line is written
  /// when the block begins, and when a late one turns out to be for good.
  void _block(String why) {
    if (_phase != PracticeAudioLeasePhase.blockedUnconfirmed ||
        _lateClose != null) {
      noteAudioBlock(why);
    }
    _phase = PracticeAudioLeasePhase.blockedUnconfirmed;
    _lateClose = null;
  }
}

String _newLeaseId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
