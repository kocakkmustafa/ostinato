// RecorderBackgroundGuard in isolation (B7: own file; OST-024 wires it to the
// practice screen, see ost_024_gecici_kayit_test). The cases moved here unchanged from test/ost_ayar_own_recording_audience_test.dart
// (detach) and test/ost_p0_08_recording_retention_test.dart (background,
// resumed, lifecycle states).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/practice/own_recording/recorder_background_guard.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

AudioChunk _chunk(int n) => AudioChunk(
  samples: List<double>.filled(n, .5),
  sampleRate: 48000,
  tStartUs: 0,
  clockDomain: AudioClockDomain.monotonic,
);

/// The guard deletes asynchronously (`unawaited(discard())`): poll real time,
/// at most 2 s at 10 ms steps, until [f] is gone; a clear failure otherwise.
Future<void> _waitGone(File f, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 2));
  while (f.existsSync()) {
    if (DateTime.now().isAfter(end)) {
      fail('$what: ${f.path} still exists after 2 s');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// Negative proof: [f] must still exist for the whole 300 ms window, long
/// enough for an (unwanted) async delete to have run.
Future<void> _staysThere(File f, String what) async {
  final end = DateTime.now().add(const Duration(milliseconds: 300));
  while (DateTime.now().isBefore(end)) {
    if (!f.existsSync()) fail('$what: ${f.path} was deleted');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  OwnRecorder recorder() => OwnRecorder(temporaryRoot: () async => tmp);
  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    tmp = Directory.systemTemp.createTempSync('b7_guard_unit');
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('RecorderBackgroundGuard.detach', () {
    test('after detach, a lifecycle event never calls discard', () async {
      final r = recorder()..enabled = true;
      final guard = RecorderBackgroundGuard(r)..attach();
      r.add(_chunk(4800));
      final take = (await r.seal())!;
      guard.detach();
      for (final s in [
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.detached,
      ]) {
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(s);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(take.existsSync(), isTrue, reason: s.name);
        expect(r.take, isNotNull, reason: s.name);
      }
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await r.discard();
    });

    test('control: while attached, paused does discard', () async {
      final r = recorder()..enabled = true;
      final guard = RecorderBackgroundGuard(r)..attach();
      addTearDown(guard.detach);
      r.add(_chunk(4800));
      final take = (await r.seal())!;
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(take.existsSync(), isFalse);
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
    });
  });

  group('RecorderBackgroundGuard.attached', () {
    test('app to background: take and buffer are discarded', () async {
      final r = recorder()..enabled = true;
      final guard = RecorderBackgroundGuard(r)..attach();
      addTearDown(guard.detach);
      r.add(_chunk(4800));
      final f = await r.seal();
      r.add(_chunk(4800)); // next run's buffer
      expect(f!.existsSync(), isTrue);
      expect(r.hasPendingAudio, isTrue);
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      await _waitGone(f, 'background');
      expect(r.take, isNull);
      expect(r.hasPendingAudio, isFalse);
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
    });

    test('resumed alone keeps the take (guard acts only on leaving)', () async {
      final r = recorder()..enabled = true;
      final guard = RecorderBackgroundGuard(r)..attach();
      addTearDown(guard.detach);
      r.add(_chunk(4800));
      final f = await r.seal();
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await _staysThere(f!, 'resumed');
      await r.discard();
    });
  });

  group('guard states', () {
    for (final (state, deletes) in [
      (AppLifecycleState.inactive, false),
      (AppLifecycleState.resumed, false),
      (AppLifecycleState.paused, true),
      (AppLifecycleState.hidden, true),
      (AppLifecycleState.detached, true),
    ]) {
      test(
        '${state.name} ${deletes ? 'discards' : 'keeps'} the take',
        () async {
          final r = recorder()..enabled = true;
          final guard = RecorderBackgroundGuard(r);
          r.add(_chunk(4800));
          final f = await r.seal();
          guard.didChangeAppLifecycleState(state);
          if (deletes) {
            await _waitGone(f!, state.name);
          } else {
            await _staysThere(f!, state.name);
          }
          await r.discard();
        },
      );
    }
  });
}
