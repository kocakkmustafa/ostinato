import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:path_provider/path_provider.dart';

/// Where the temporary files live; the app's temporary directory by default.
typedef TemporaryRoot = Future<Directory> Function();

/// FK2 — "listen to my own recording" (founder, 2026-11-01): off by default.
/// When on, one practice run is kept in RAM and, once the run has a summary,
/// written as a plain (unencrypted) WAV into the app's temporary directory so
/// the result screen can play it. The take is deleted when the next run
/// starts, when the run fails or is abandoned, when the lesson screen closes
/// and when the app leaves the foreground (the background guard). A crash
/// or force close skips all of these: leftovers are swept when the app starts
/// and again when a lesson opens. It is never uploaded and never handed
/// to analysis or training: this file imports no network API, and the judge
/// reads [CaptureBuffer], not this recorder.
final class OwnRecorder extends ChangeNotifier {
  OwnRecorder({
    TemporaryRoot? temporaryRoot,
    this.maxSeconds = 180,
    @visibleForTesting Future<void> Function(File file)? deleteFile,
  }) : _root = temporaryRoot ?? getTemporaryDirectory,
       _deleteFile = deleteFile ?? _deleteQuietly;

  final TemporaryRoot _root;
  final Future<void> Function(File file) _deleteFile;

  /// RAM bound: a take keeps at most [maxSeconds], from the start of the run
  /// or, after a pause, from where it went on.
  final int maxSeconds;

  /// Follows the setting; while false [add] keeps nothing.
  bool enabled = false;

  final BytesBuilder _pcm = BytesBuilder(copy: false);
  int _sampleRate = 0;
  int _samples = 0;
  File? _take;
  int _generation = 0;
  bool _disposed = false;

  /// The sealed WAV of the last finished run, until it is deleted.
  File? get take => _take;
  bool get hasPendingAudio => _samples > 0;

  /// The run went on after [maxSeconds]; the result screen says so.
  bool get cut => _cut;
  bool _cut = false;

  Future<Directory> _folder() async =>
      Directory('${(await _root()).path}/own_recording');

  /// Deletes every take left on disk (a crash skips [discard]). Called when a
  /// lesson opens; a failure is retried at the next start or lesson.
  Future<void> sweep() => sweepLeftovers(temporaryRoot: _root);

  /// Deletes the own_recording folder under [temporaryRoot] without a recorder
  /// (app start, before any lesson). Only that sub-folder; never throws.
  static Future<void> sweepLeftovers({TemporaryRoot? temporaryRoot}) async {
    try {
      final root = await (temporaryRoot ?? getTemporaryDirectory)();
      final dir = Directory('${root.path}/own_recording');
      if (await dir.exists()) await dir.delete(recursive: true);
    } on Object {
      // No temporary directory (tests, OS refusal): nothing to sweep.
    }
  }

  /// A new run: drops the previous take and anything buffered.
  Future<void> reset() => discard();

  void add(AudioChunk c) {
    if (!enabled || _disposed) return;
    if (_sampleRate != 0 && c.sampleRate != _sampleRate) return;
    _sampleRate = c.sampleRate;
    final room = maxSeconds * _sampleRate - _samples;
    if (c.samples.length > room) _cut = true;
    if (room <= 0) return;
    final n = c.samples.length < room ? c.samples.length : room;
    final out = Int16List(n);
    for (var i = 0; i < n; i++) {
      out[i] = (c.samples[i].clamp(-1.0, 1.0) * 32767).round();
    }
    _pcm.add(out.buffer.asUint8List());
    _samples += n;
  }

  /// The run finished: writes the buffered audio as the take.
  Future<File?> seal() {
    final done = Completer<File?>();
    _track(_seal().then(done.complete, onError: done.completeError));
    return done.future;
  }

  Future<File?> _seal() async {
    final generation = ++_generation;
    if (_samples == 0 || _disposed) return null;
    final pcm = _pcm.takeBytes();
    final rate = _sampleRate;
    _samples = 0;
    _sampleRate = 0;
    final File file;
    try {
      final dir = await _folder();
      await dir.create(recursive: true);
      file = File('${dir.path}/take-$generation.wav');
      await file.writeAsBytes(encodeWav(pcm, rate), flush: true);
    } on Object {
      // No take this run; the result screen simply shows no player.
      return null;
    }
    if (generation != _generation || _disposed) {
      // A reset or dispose came while writing: this take is already stale.
      await _delete(file);
      return null;
    }
    _take = file;
    notifyListeners();
    return file;
  }

  /// "Delete all": drops the buffer and the take, then empties the whole
  /// temporary own_recording folder (leftovers of earlier runs or crashes).
  Future<void> deleteAll() async {
    await discard();
    await sweep();
  }

  /// Drops the RAM buffer and deletes the take.
  Future<void> discard() async {
    ++_generation;
    _pcm.clear();
    _samples = 0;
    _sampleRate = 0;
    _cut = false;
    final file = _take;
    _take = null;
    if (file != null) {
      if (!_disposed) notifyListeners();
      await _delete(file);
    }
  }

  final Set<Future<void>> _inFlight = <Future<void>>{};

  Future<void> _delete(File f) => _track(_deleteFile(f));

  Future<void> _track(Future<void> work) {
    late final Future<void> tracked;
    tracked = work.whenComplete(() => _inFlight.remove(tracked));
    _inFlight.add(tracked);
    return tracked;
  }

  /// Completes when every file write and delete started so far has finished
  /// (including ones begun by [dispose]). Lets tests wait on the work itself
  /// instead of on the clock.
  @visibleForTesting
  Future<void> get settled async {
    while (_inFlight.isNotEmpty) {
      await Future.wait(_inFlight.toList());
    }
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } on FileSystemException {
      // The temporary directory is the OS's; sweep() retries next lesson.
    } on Object catch (e) {
      // Not a file-system failure: never an unhandled async error.
      // The type only: a message can carry a path.
      debugPrint('OwnRecorder: take delete failed: ${e.runtimeType}');
    }
  }

  @override
  void dispose() {
    unawaited(discard());
    _disposed = true;
    super.dispose();
  }
}

/// 16-bit mono PCM (little endian) wrapped in a RIFF/WAVE header.
@visibleForTesting
Uint8List encodeWav(Uint8List pcm16, int sampleRate) {
  final header = ByteData(44);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      header.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  header.setUint32(4, 36 + pcm16.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, pcm16.length, Endian.little);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(pcm16))
      .takeBytes();
}
