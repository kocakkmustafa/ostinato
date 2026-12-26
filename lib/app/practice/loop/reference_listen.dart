import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../audio/practice_audio_lease.dart';
import '../../audio/practice_audio_root.dart';
import 'practice_score.dart';
import 'reference_passage.dart';

/// FK1 "Listen first" (`docs/design/fk1-referans-ses.md`): synthesizes a
/// lesson line off the UI isolate, stages it natively and plays it through a
/// reference-only output grant of the calling route. Playback releases itself
/// when the line has sounded; a route, account or lifecycle change fences it
/// at the audio root like any other lease.
enum ReferenceListenState { idle, preparing, playing, unavailable }

/// The three steps the controller needs from the audio root. Production uses
/// [ReferenceRoutePort.of]; tests use a fake.
abstract interface class ReferencePlaybackPort {
  Future<String?> stage(Float32List samples, int sampleRate);
  Future<PracticeAudioTicket?> open(String assetId);
  Future<void> release(PracticeAudioTicket ticket);
}

/// O2-072: a port that can also repeat a clip until it is released.
abstract interface class LoopingPlaybackPort implements ReferencePlaybackPort {
  Future<String?> stageLoop(Float32List samples, int sampleRate);

  /// False once native has closed it on its own. Only reads.
  Future<bool> stillPlaying(PracticeAudioTicket ticket);
}

/// [ReferenceListenController.tag] of the stage's metronome (O2-072).
const Object metronomeTag = 'metronome';

/// Sample rate of the synthesized line; the native mixer resamples.
const int kReferenceSampleRate = 44100;

/// The longest clip the native player takes (`PracticeAudioArbiter`): a voice
/// line of 16 bars. A passage of the practice loop stays shorter
/// (`kMaxReferenceSeconds`).
const int kMaxStagedSeconds = 90;

final class ReferenceListenController extends ChangeNotifier {
  ReferenceListenController({
    Future<ReferencePassage> Function(PracticeScore score, int bpm)? render,
  }) : _render = render ?? _renderOffIsolate;

  final Future<ReferencePassage> Function(PracticeScore score, int bpm) _render;

  ReferenceListenState state = ReferenceListenState.idle;

  /// Tempo of the passage being prepared or played.
  int? bpm;

  /// The passage last played; [ReferencePassage.truncated] is shown.
  ReferencePassage? passage;

  /// Which clip [playClip] is preparing or playing (caller-defined).
  Object? tag;

  ReferencePlaybackPort? _port;
  PracticeAudioTicket? _ticket;
  Timer? _ended;
  int _epoch = 0;
  bool _disposed = false;

  /// O2-065: a microphone start is under way, the permission included. One
  /// owner at a time: nothing plays until it is through. Counted per screen,
  /// because the stage keeps one controller across rebuilt practice screens
  /// and a late end of the old one must not free the new one.
  bool get microphoneStarting => _starting.isNotEmpty;
  final Set<Object> _starting = Set<Object>.identity();
  void microphoneStart(Object owner, {required bool underWay}) {
    final changed = underWay ? _starting.add(owner) : _starting.remove(owner);
    if (changed && !_disposed) notifyListeners();
  }

  bool get busy =>
      state == ReferenceListenState.preparing ||
      state == ReferenceListenState.playing;

  Future<void> play(
    ReferencePlaybackPort? port,
    PracticeScore score,
    int bpm,
  ) => playClip(port, () async {
    final rendered = await _render(score, bpm);
    passage = rendered;
    return (samples: rendered.samples, sampleRate: rendered.sampleRate);
  }, bpm: bpm);

  /// F2.6: plays any synthesized clip through the same staged reference path
  /// (drill sounds, "play my answer"). [tag] tells listeners which clip is
  /// sounding. With [loop] the clip repeats until [stop], or until native has
  /// closed it.
  Future<void> playClip(
    ReferencePlaybackPort? port,
    Future<({Float32List samples, int sampleRate})> Function() render, {
    int? bpm,
    Object? tag,
    bool loop = false,
  }) async {
    if (microphoneStarting) return;
    unawaited(_halt());
    final epoch = _epoch;
    this.bpm = bpm;
    final other = this.tag != tag;
    this.tag = tag;
    if (port == null) return _set(ReferenceListenState.unavailable);
    if (other && state == ReferenceListenState.preparing) notifyListeners();
    _set(ReferenceListenState.preparing);
    // One sound at a time in native too: the last one is still opening or
    // closing after a quick tap, and it would refuse this one.
    if (_native case final busy?) await busy;
    if (epoch != _epoch) return;
    if (microphoneStarting) return _set(ReferenceListenState.idle);
    try {
      final clip = await render();
      if (epoch != _epoch) return;
      final looping = port is LoopingPlaybackPort ? port : null;
      if (loop && looping == null) {
        return _set(ReferenceListenState.unavailable);
      }
      final id = loop
          ? await looping!.stageLoop(clip.samples, clip.sampleRate)
          : await port.stage(clip.samples, clip.sampleRate);
      if (epoch != _epoch) return;
      final ticket = id == null ? null : await _open(port, id, epoch);
      if (epoch != _epoch) return;
      if (ticket == null) return _set(ReferenceListenState.unavailable);
      _port = port;
      _ticket = ticket;
      if (loop) {
        _watch(looping!, ticket, epoch);
        return _set(ReferenceListenState.playing);
      }
      final duration = Duration(
        microseconds: clip.samples.length * 1000000 ~/ clip.sampleRate,
      );
      // Release a little after the tail so the last note is not cut.
      _ended = Timer(
        duration + const Duration(milliseconds: 300),
        () => unawaited(stop()),
      );
      _set(ReferenceListenState.playing);
    } on Object {
      if (epoch == _epoch) _set(ReferenceListenState.unavailable);
    }
  }

  /// Nothing says that a repeated clip was closed from outside, so it is
  /// looked at twice a second, one look at a time.
  void _watch(LoopingPlaybackPort port, PracticeAudioTicket ticket, int epoch) {
    var looking = false;
    _ended = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (looking) return;
      looking = true;
      final on = await port.stillPlaying(ticket);
      looking = false;
      if (!on && epoch == _epoch) await stop();
    });
  }

  /// The open or close that native still works on. Never fails.
  Future<void>? _native;
  Future<void> _working(Future<void> work) {
    late final Future<void> busy;
    return _native = busy = work.catchError((Object _) {}).whenComplete(() {
      if (identical(_native, busy)) _native = null;
    });
  }

  /// Opens [id]; one that nobody waits for any more is released at once.
  Future<PracticeAudioTicket?> _open(
    ReferencePlaybackPort port,
    String id,
    int epoch,
  ) {
    final opening = port.open(id);
    unawaited(
      _working(
        opening.then<void>((ticket) async {
          if (ticket != null && epoch != _epoch) await port.release(ticket);
        }),
      ),
    );
    return opening;
  }

  /// Stops and releases; completes once the release was requested.
  Future<void> stop() {
    final released = _halt();
    if (state != ReferenceListenState.unavailable) {
      _set(ReferenceListenState.idle);
    }
    return released;
  }

  Future<void> _halt() async {
    ++_epoch;
    _ended?.cancel();
    _ended = null;
    final port = _port, ticket = _ticket;
    _port = null;
    _ticket = null;
    if (port == null || ticket == null) return;
    // The audio root keeps an unconfirmed close sticky on its own.
    await _working(Future<void>.sync(() => port.release(ticket)));
  }

  void _set(ReferenceListenState next) {
    if (_disposed || state == next) return;
    state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(stop());
    _disposed = true;
    super.dispose();
  }
}

Future<ReferencePassage> _renderOffIsolate(PracticeScore score, int bpm) =>
    Isolate.run(
      () => renderReferencePassage(
        score,
        bpm: bpm,
        sampleRate: kReferenceSampleRate,
      ),
    );

/// The production port: the audio root above [context]'s route.
final class ReferenceRoutePort implements LoopingPlaybackPort {
  ReferenceRoutePort._(this._context, this._owner);

  /// Null outside an Ostinato audio root (tests, web).
  static ReferenceRoutePort? of(BuildContext context) {
    final owner = PracticeAudioCaptureScope.referenceOwnerOf(context);
    return owner == null ? null : ReferenceRoutePort._(context, owner);
  }

  final BuildContext _context;
  final PracticeAudioRootOwner _owner;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) =>
      _owner.stageReference(samples, sampleRate);

  @override
  Future<String?> stageLoop(Float32List samples, int sampleRate) =>
      _owner.stageReference(samples, sampleRate, loop: true);

  @override
  Future<bool> stillPlaying(PracticeAudioTicket ticket) =>
      _owner.stillPlaying(ticket);

  @override
  Future<PracticeAudioTicket?> open(String assetId) async {
    if (!_context.mounted) return null;
    final grant = PracticeAudioCaptureScope.referenceGrantFor(_context);
    if (grant == null) return null;
    final result = await grant.acquire(
      PracticeAudioSide.output,
      assetId: assetId,
    );
    return result.status == AudioRouteAcquireStatus.acquired
        ? result.ticket
        : null;
  }

  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    await _owner.release(ticket);
  }
}
