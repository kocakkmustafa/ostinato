import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../audio/practice_audio_lease.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../ui_copy.dart';
import '../loop/reference_listen.dart';
import '../loop/reference_passage.dart';
import 'own_recording.dart';
import 'own_recording_copy.dart';
import 'own_take_part.dart';

/// FK2 on the result screen: shown only while [recorder] holds a take. The
/// first "Listen" reads the local file; nothing is streamed or sent.
///
/// O2-096: it sounds through the reference output ("Listen first"), the one
/// output the audio root admits, so the microphone and the speaker never hold
/// the audio session together. The video player this used before has no permit
/// in a shipping build and always failed.
class OwnTakeSection extends StatelessWidget {
  const OwnTakeSection({super.key, required this.recorder, this.port});
  final OwnRecorder recorder;

  /// Tests; null = the audio root above this route.
  final ReferencePlaybackPort? port;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: recorder,
    builder: (context, _) {
      final take = recorder.take;
      if (take == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: OstinatoSpace.md),
        child: _OwnTakePlayer(
          key: ValueKey(take.path),
          take: take,
          cut: recorder.cut,
          port: port,
        ),
      );
    },
  );
}

class _OwnTakePlayer extends StatefulWidget {
  const _OwnTakePlayer({
    super.key,
    required this.take,
    required this.cut,
    this.port,
  });
  final File take;

  /// The run was longer than the take.
  final bool cut;
  final ReferencePlaybackPort? port;

  @override
  State<_OwnTakePlayer> createState() => _OwnTakePlayerState();
}

class _OwnTakePlayerState extends State<_OwnTakePlayer> {
  final _out = ReferenceListenController();
  _TakeOutput? _port;

  /// The part being prepared or played, and how long it has sounded.
  OwnTakePart? _part;
  final _sounding = Stopwatch();

  /// Where the next "Listen" goes on.
  Duration _at = Duration.zero;
  bool _wanted = false, _failed = false, _inParts = false;
  int _turn = 0;

  /// The clip call before: one that was paused while it opened still gives the
  /// output back.
  Future<void> _last = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _out.addListener(_changed);
  }

  void _toggle() {
    if (_wanted) {
      _pause();
      return;
    }
    if (_port == null) {
      final port = widget.port ?? ReferenceRoutePort.of(context);
      if (port != null) _port = _TakeOutput(port);
    }
    setState(() {
      _wanted = true;
      _failed = false;
    });
    unawaited(_play());
  }

  Future<void> _play() async {
    final turn = ++_turn;
    final path = widget.take.path, from = _at;
    _part = null;
    _sounding.reset();
    // The clip before must be gone, or the output refuses the new one.
    await _last;
    await _port?.released;
    if (!mounted || turn != _turn) return;
    final clip = _last = _out.playClip(_port, () async {
      final part = await _read(path, from);
      if (turn == _turn) _part = part;
      return (samples: part.samples, sampleRate: part.sampleRate);
    });
    await clip;
    // Paused or left while it was being prepared: nothing of it stays behind.
    if (!mounted || !_wanted) await _port?.wipe();
    // Asked here and not in [_changed]: a second refusal in a row changes no
    // state and tells nobody.
    if (!mounted || turn != _turn) return;
    if (_out.state != ReferenceListenState.unavailable) return;
    setState(() {
      _wanted = false;
      _failed = true;
    });
    await _port?.wipe();
  }

  void _pause() {
    ++_turn;
    _sounding.stop();
    final part = _part;
    if (part != null && _out.state == ReferenceListenState.playing) {
      final at = part.start + _sounding.elapsed;
      _at = at < part.end ? at : _after(part);
    }
    setState(() => _wanted = false);
    _port?.goOn = false;
    unawaited(_out.stop());
  }

  /// The place after [part]; the beginning once the take is through.
  static Duration _after(OwnTakePart part) =>
      part.end < part.total ? part.end : Duration.zero;

  void _changed() {
    if (!mounted || !_wanted) return;
    final part = _part;
    switch (_out.state) {
      case ReferenceListenState.preparing || ReferenceListenState.unavailable:
        break;
      case ReferenceListenState.playing:
        _sounding.start();
        if (part != null &&
            part.total > const Duration(seconds: kMaxReferenceSeconds)) {
          setState(() => _inParts = true);
        }
      case ReferenceListenState.idle:
        // The part has sounded. The controller releases it right after this
        // call; the next part waits for that.
        if (part == null) return;
        _sounding.stop();
        _at = _after(part);
        final more = _at > Duration.zero;
        _port?.goOn = more;
        if (more) {
          scheduleMicrotask(() => mounted && _wanted ? _play() : null);
        } else {
          setState(() => _wanted = false);
        }
    }
  }

  @override
  void dispose() {
    ++_turn;
    _out.removeListener(_changed);
    final port = _port;
    if (port != null) {
      port.goOn = false;
      unawaited(_out.stop().then((_) => port.wipe()));
    }
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Container(
      key: const Key('own-take'),
      padding: const EdgeInsets.all(OstinatoSpace.lg),
      decoration: BoxDecoration(
        color: palette.controlSurface,
        borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          kicker(uiText(context, OwnRecordingCopy.takeTitle)),
          const SizedBox(height: OstinatoSpace.smPlus),
          OutlinedButton(
            key: const Key('own-take-toggle'),
            onPressed: _toggle,
            child: Text(
              uiText(
                context,
                _wanted ? OwnRecordingCopy.pause : OwnRecordingCopy.listen,
              ),
            ),
          ),
          const SizedBox(height: OstinatoSpace.sm),
          Semantics(
            liveRegion: _failed,
            container: true,
            child: Text(
              uiText(
                context,
                _failed
                    ? OwnRecordingCopy.playFailed
                    : OwnRecordingCopy.takeNote,
              ),
              style: hankenText(
                size: OstinatoType.caption,
                color: _failed ? palette.warnInk : palette.textMuted,
              ),
            ),
          ),
          if (widget.cut) ...[
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              uiText(context, OwnRecordingCopy.cut),
              key: const Key('own-take-cut'),
              style: hankenText(
                size: OstinatoType.caption,
                color: palette.textMuted,
              ),
            ),
          ],
          if (_inParts) ...[
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              uiText(context, OwnRecordingCopy.inParts),
              key: const Key('own-take-parts'),
              style: hankenText(
                size: OstinatoType.caption,
                color: palette.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Off the UI isolate. On its own, so the closure carries nothing but these two.
Future<OwnTakePart> _read(String path, Duration from) =>
    Isolate.run(() => readOwnTakeFile(path, from));

/// The part of the local file [path] that begins at [from].
OwnTakePart readOwnTakeFile(String path, Duration from) {
  final file = File(path).openSync();
  try {
    return readOwnTakePart(
      file.lengthSync(),
      (at, count) => (file..setPositionSync(at)).readSync(count),
      from,
    );
  } finally {
    file.closeSync();
  }
}

/// The reference output for a take. It keeps its last clip in memory until the
/// next one is staged, so a moment of silence replaces the recording as soon
/// as nothing more of it will be played.
final class _TakeOutput implements ReferencePlaybackPort {
  _TakeOutput(this._inner);
  final ReferencePlaybackPort _inner;

  /// Another part follows the one being released.
  bool goOn = false;

  /// The last release, the wipe included.
  Future<void> released = Future<void>.value();
  bool _holds = false;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) {
    _holds = true;
    return _inner.stage(samples, sampleRate);
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) => _inner.open(assetId);

  @override
  Future<void> release(PracticeAudioTicket ticket) =>
      released = _release(ticket);

  Future<void> _release(PracticeAudioTicket ticket) async {
    try {
      await _inner.release(ticket);
    } on Object {
      // The audio root keeps an unconfirmed close on its own.
    }
    if (!goOn) await wipe();
  }

  Future<void> wipe() async {
    if (!_holds) return;
    try {
      final id = await _inner.stage(Float32List(1), kReferenceSampleRate);
      if (id != null) _holds = false;
    } on Object {
      // The output is taken; the release that follows wipes it.
    }
  }
}
