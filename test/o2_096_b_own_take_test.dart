// O2-096: "Listen to my own recording" plays the file the recorder wrote,
// through the one output the audio root permits, and leaves no copy behind.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/practice/own_recording/own_take_player.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/practice_host.dart';

/// The limits of the native output (both systems), over a real lease: a clip
/// is refused while another one holds the output.
final class _Output implements ReferencePlaybackPort {
  final lease = PracticeAudioLease(port: FakePracticeAudioPort());
  final clips = <(Float32List, int)>[];
  int asked = 0, opened = 0, released = 0;

  /// Set: opening waits for it.
  Completer<void>? opening;
  bool refuse = false;

  List<(Float32List, int)> get heard => [
    for (final c in clips)
      if (c.$1.length > 1) c,
  ];

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async {
    if (lease.phase != PracticeAudioLeasePhase.idle) {
      throw StateError('audio_busy');
    }
    if ((sampleRate != 44100 && sampleRate != 48000) ||
        samples.isEmpty ||
        samples.length > sampleRate * 40 ||
        samples.any((x) => !x.isFinite || x.abs() > 1)) {
      throw StateError('bad_args');
    }
    clips.add((samples, sampleRate));
    return 'clip-${clips.length}';
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) async {
    asked++;
    if (refuse || assetId != 'clip-${clips.length}') return null;
    final wait = opening?.future;
    final r = await lease.acquire(
      PracticeAudioSide.output,
      context: lease.captureContext(),
      assetId: assetId,
    );
    if (r.ticket != null) opened++;
    if (wait != null) await wait;
    return r.ticket;
  }

  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    released++;
    await lease.release(ticket);
  }
}

List<double> _tone(int from, int n, int rate) => [
  for (var i = from; i < from + n; i++)
    .5 * math.sin(2 * math.pi * 220 * i / rate),
];

final class _Take {
  _Take(this.recorder, this.file, this.dir);
  final OwnRecorder recorder;
  final File file;
  final Directory dir;
}

/// A real recorder that wrote a real file of [seconds].
Future<_Take> _record(
  WidgetTester t, {
  required int seconds,
  int rate = 48000,
}) async {
  final dir = Directory.systemTemp.createTempSync('o2_096_take');
  addTearDown(() => dir.existsSync() ? dir.deleteSync(recursive: true) : null);
  final recorder = OwnRecorder(temporaryRoot: () async => dir)..enabled = true;
  addTearDown(recorder.dispose);
  for (var s = 0; s < seconds; s++) {
    recorder.add(
      AudioChunk(
        samples: _tone(s * rate, rate, rate),
        sampleRate: rate,
        tStartUs: s * 1000000,
        clockDomain: AudioClockDomain.monotonic,
      ),
    );
  }
  final file = await t.runAsync(recorder.seal);
  return _Take(recorder, file!, dir);
}

final _button = find.byKey(const Key('own-take-toggle'));

/// The file is read on another isolate: real time, then a frame.
Future<void> _until(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump();
  }
  expect(done(), isTrue);
}

Future<void> _open(WidgetTester t, OwnRecorder r, _Output out) => t.pumpWidget(
  practiceHost(
    Scaffold(
      body: OwnTakeSection(recorder: r, port: out),
    ),
  ),
);

/// What the file holds, straight from its bytes.
Float32List _file(File f, int from, int to) {
  final d = ByteData.sublistView(f.readAsBytesSync());
  return Float32List.fromList([
    for (var i = from; i < to; i++)
      d.getInt16(44 + i * 2, Endian.little) / 32768,
  ]);
}

void main() {
  testWidgets('plays the written file, then lets go and leaves no copy', (
    t,
  ) async {
    final take = await _record(t, seconds: 2);
    final out = _Output();
    await _open(t, take.recorder, out);
    await t.tap(_button);
    await _until(t, () => out.opened == 1);
    expect(find.text(OwnRecordingCopy.pause.$1), findsOneWidget);
    expect(find.text(OwnRecordingCopy.playFailed.$1), findsNothing);
    final (samples, rate) = out.heard.single;
    expect(rate, 48000);
    expect(samples, _file(take.file, 0, 96000));
    expect(samples.reduce(math.max), greaterThan(.4), reason: 'not silence');
    expect(out.lease.phase, PracticeAudioLeasePhase.outputActive);

    await t.pump(const Duration(milliseconds: 2400));
    await _until(t, () => out.clips.length == 2);
    await t.pump();
    expect(find.text(OwnRecordingCopy.listen.$1), findsOneWidget);
    expect(out.released, 1);
    expect(out.lease.phase, PracticeAudioLeasePhase.idle);
    expect(out.clips.last.$1, [0], reason: 'silence took its place');
    expect(find.byKey(const Key('own-take-parts')), findsNothing);
    expect(take.file.existsSync(), isTrue, reason: 'it can be heard again');
  });

  testWidgets('a long recording goes on by itself, part by part', (t) async {
    final take = await _record(t, seconds: 45, rate: 44100);
    final out = _Output();
    await _open(t, take.recorder, out);
    await t.tap(_button);
    await _until(t, () => out.opened == 1);
    await t.pump();
    expect(find.byKey(const Key('own-take-parts')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 40400));
    await _until(t, () => out.opened == 2);
    expect(find.text(OwnRecordingCopy.pause.$1), findsOneWidget);
    const cut = 40 * 44100;
    expect(out.heard, hasLength(2));
    expect(out.heard[0].$1, _file(take.file, 0, cut));
    expect(out.heard[1].$1, _file(take.file, cut, 45 * 44100));
    await t.pump(const Duration(milliseconds: 5400));
    await _until(t, () => out.clips.last.$1.length == 1);
    expect(out.released, 2);
    expect(find.text(OwnRecordingCopy.listen.$1), findsOneWidget);

    // From the beginning again.
    await t.tap(_button);
    await _until(t, () => out.opened == 3);
    expect(out.heard.last.$1, hasLength(cut));
    await t.tap(_button);
    await _until(t, () => out.released == 3);
  });

  testWidgets('a run longer than the take says how much was kept', (t) async {
    // The sentence names the number.
    final most = OwnRecorder().maxSeconds;
    expect(OwnRecordingCopy.cut.$1, contains('Only ${most ~/ 60} minutes'));
    final whole = await _record(t, seconds: most, rate: 100);
    await _open(t, whole.recorder, _Output());
    expect(find.byKey(const Key('own-take-cut')), findsNothing);
    final long = await _record(t, seconds: most + 1, rate: 100);
    await t.pumpWidget(const SizedBox());
    await _open(t, long.recorder, _Output());
    expect(find.text(OwnRecordingCopy.cut.$1), findsOneWidget);
  });

  testWidgets('pause stops the sound and "Listen" goes on from there', (
    t,
  ) async {
    final take = await _record(t, seconds: 3);
    final out = _Output();
    await _open(t, take.recorder, out);
    await t.tap(_button);
    await _until(t, () => out.opened == 1);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.tap(_button);
    await _until(t, () => out.clips.length == 2);
    expect(out.released, 1);
    expect(find.text(OwnRecordingCopy.listen.$1), findsOneWidget);
    await t.tap(_button);
    await _until(t, () => out.opened == 2);
    final rest = out.heard.last.$1.length;
    expect(rest, lessThanOrEqualTo(144000 - 14000), reason: 'goes on');
    expect(rest, greaterThan(0));
    await t.pump();
    expect(
      find.byKey(const Key('own-take-parts')),
      findsNothing,
      reason: 'the rest of a short take is no part of a long one',
    );
    await t.tap(_button);
    await _until(t, () => out.released == 2);
  });

  testWidgets('paused before it sounds: nothing stays, and it plays again', (
    t,
  ) async {
    final take = await _record(t, seconds: 2);
    final out = _Output()..opening = Completer<void>();
    await _open(t, take.recorder, out);
    await t.tap(_button);
    await _until(t, () => out.asked == 1);
    await t.tap(_button);
    await t.pump();
    await t.tap(_button);
    await t.pump();
    // The second tap waits until the first clip has given the output back.
    expect(out.heard, hasLength(1));
    out.opening!.complete();
    out.opening = null;
    await _until(t, () => out.opened == 2);
    expect(out.released, 1);
    expect(find.text(OwnRecordingCopy.playFailed.$1), findsNothing);
    expect(find.text(OwnRecordingCopy.pause.$1), findsOneWidget);
    await t.tap(_button);
    await _until(t, () => out.released == 2);

    // Paused for good while it opens.
    out.opening = Completer<void>();
    await t.tap(_button);
    await _until(t, () => out.asked == 3);
    await t.tap(_button);
    out.opening!.complete();
    out.opening = null;
    await _until(t, () => out.released == 3 && out.clips.last.$1.length == 1);
    expect(out.lease.phase, PracticeAudioLeasePhase.idle);
  });

  testWidgets('leaving the result while it plays stops and clears it', (
    t,
  ) async {
    final take = await _record(t, seconds: 3);
    final out = _Output();
    await _open(t, take.recorder, out);
    await t.tap(_button);
    await _until(t, () => out.opened == 1);
    await t.pumpWidget(const SizedBox());
    await _until(t, () => out.clips.length == 2);
    expect(out.released, 1);
    expect(out.lease.phase, PracticeAudioLeasePhase.idle);
    expect(out.clips.last.$1, [0]);
  });

  testWidgets('a refused output says so, and the next tap plays', (t) async {
    final take = await _record(t, seconds: 1);
    final out = _Output()..refuse = true;
    await _open(t, take.recorder, out);
    await t.tap(_button);
    final failed = find.text(OwnRecordingCopy.playFailed.$1);
    await _until(t, () => failed.evaluate().isNotEmpty);
    expect(out.clips.last.$1, [0], reason: 'nothing stays behind either');
    expect(
      t.getSemantics(failed),
      matchesSemantics(
        label: OwnRecordingCopy.playFailed.$1,
        isLiveRegion: true,
      ),
      reason: 'a screen reader says it by itself',
    );
    out.refuse = false;
    await t.tap(_button);
    await _until(t, () => out.opened == 1);
    expect(failed, findsNothing);
    await t.tap(_button);
    await _until(t, () => out.released == 1);
  });

  testWidgets('a deleted recording takes its card with it', (t) async {
    final take = await _record(t, seconds: 1);
    final out = _Output();
    await _open(t, take.recorder, out);
    await t.tap(_button);
    await _until(t, () => out.opened == 1);
    await t.runAsync(take.recorder.discard);
    await t.pump();
    expect(find.byKey(const Key('own-take')), findsNothing);
    await _until(t, () => out.released == 1 && out.clips.length == 2);
    expect(take.file.existsSync(), isFalse);
  });

  group('reading a part', () {
    File wav(List<int> pcm, int rate) {
      final dir = Directory.systemTemp.createTempSync('o2_096_part');
      addTearDown(() => dir.deleteSync(recursive: true));
      return File('${dir.path}/x.wav')..writeAsBytesSync(
        encodeWav(Int16List.fromList(pcm).buffer.asUint8List(), rate),
      );
    }

    test('full scale stays inside the limits of the output', () {
      final p = readOwnTakeFile(
        wav([-32768, 32767, 0], 48000).path,
        Duration.zero,
      );
      expect(p.samples, [-1, closeTo(1, 1e-4), 0]);
    });

    test('another rate becomes one the output takes, equally long', () {
      for (final rate in [8000, 16000, 24000, 32000]) {
        final f = wav([for (var i = 0; i < rate; i++) i % 100], rate);
        final p = readOwnTakeFile(f.path, Duration.zero);
        expect(p.sampleRate, 48000, reason: '$rate');
        expect(p.samples, hasLength(48000), reason: '$rate');
        expect(p.end, p.total);
        expect(p.total, const Duration(seconds: 1));
      }
    });

    test('something else than a take is refused', () {
      final dir = Directory.systemTemp.createTempSync('o2_096_bad');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/x.wav')..writeAsBytesSync(List.filled(90, 7));
      expect(
        () => readOwnTakeFile(f.path, Duration.zero),
        throwsFormatException,
      );
      expect(
        () => readOwnTakeFile(wav([], 48000).path, Duration.zero),
        throwsFormatException,
      );
    });
  });
}
