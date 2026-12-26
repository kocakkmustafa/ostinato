// OST-P0-08 — own-take lifetime (FK2). TEST_ONLY: in-process Dart evidence; no
// on-device proof. The recording is temporary only; the retention flag, policy
// and encrypted store were removed (B7). OST-024 (Ses): the practice screen
// observes the app lifecycle for the own take (RecorderBackgroundGuard).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_preference.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';
import 'support/pump_until.dart';

AudioChunk _chunk(int n) => AudioChunk(
  samples: List<double>.filled(n, .5),
  sampleRate: 48000,
  tStartUs: 0,
  clockDomain: AudioClockDomain.monotonic,
);

final class _Memory implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => const {};
  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _Pref implements OwnRecordingPreference {
  /// The screen reads the setting after its sweep of old takes has ended.
  final asked = Completer<void>();
  @override
  Future<bool> read() async {
    if (!asked.isCompleted) asked.complete();
    return true;
  }

  @override
  Future<void> write(bool enabled) async {}
}

/// Positive proof: [f] must be gone within 2 s (the delete is async). The
/// delete has several steps and needs a frame between them.
Future<void> _goesAway(WidgetTester tester, File f, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 2));
  while (f.existsSync()) {
    if (DateTime.now().isAfter(end)) fail('$what: ${f.path} was not deleted');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

/// Negative proof: [f] must still exist for the whole 300 ms window, long
/// enough for an (unwanted) async delete to have run.
///
/// A delete that did start is waited for, with the frames its steps need.
Future<void> _staysThere(
  WidgetTester tester,
  OwnRecorder rec,
  File f,
  String what,
) async {
  await pumpUntilEvent(tester, rec.settled, '$what: file work ends');
  final end = DateTime.now().add(const Duration(milliseconds: 300));
  while (DateTime.now().isBefore(end)) {
    if (!f.existsSync()) fail('$what: ${f.path} was deleted');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late Directory takes;
  OwnRecorder recorder() => OwnRecorder(temporaryRoot: () async => tmp);
  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    tmp = Directory.systemTemp.createTempSync('ost_p0_08');
    takes = Directory('${tmp.path}/own_recording');
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });
  List<FileSystemEntity> onDisk() =>
      takes.existsSync() ? takes.listSync() : const [];

  group('no persistent file in any path', () {
    const channel = MethodChannel('plugins.flutter.io/path_provider');

    test(
      'every input combination touches only the temporary directory',
      () async {
        final calls = <String>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return tmp.path;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        for (final enabled in [false, true]) {
          // The recorder is the only writer; nothing adds a second path.
          final r = OwnRecorder()..enabled = enabled;
          r.add(_chunk(4800));
          final f = await r.seal();
          if (f != null) {
            expect(f.path.startsWith(tmp.path), isTrue);
            expect(f.path, contains('/own_recording/'));
          }
          await r.discard();
          r.dispose();
        }
        expect(calls.toSet(), {'getTemporaryDirectory'}, reason: '$calls');
        expect(onDisk(), isEmpty);
        // Nothing but the own_recording folder was ever created.
        expect(tmp.listSync().map((e) => e.path).toList(), [takes.path]);
      },
    );

    test('source scan: the recorder uses no persistent directory', () {
      for (final f in ['lib/app/practice/own_recording/own_recording.dart']) {
        final src = File(f)
            .readAsLinesSync()
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        for (final banned in [
          'getApplicationDocumentsDirectory',
          'getApplicationSupportDirectory',
          'getLibraryDirectory',
          'getExternalStorage',
          'getDownloadsDirectory',
        ]) {
          expect(src.contains(banned), isFalse, reason: '$f $banned');
        }
      }
    });
  });

  group('ephemeral cleanup', () {
    test('session end: discard removes buffer and file', () async {
      final r = recorder()..enabled = true;
      r.add(_chunk(4800));
      final f = await r.seal();
      expect(f!.existsSync(), isTrue);
      await r.discard();
      expect(f.existsSync(), isFalse);
      expect(r.take, isNull);
      expect(onDisk(), isEmpty);
    });

    test(
      'cancel mid-run: buffered audio is dropped, nothing written',
      () async {
        final r = recorder()..enabled = true;
        r.add(_chunk(4800));
        expect(r.hasPendingAudio, isTrue);
        await r.discard();
        expect(r.hasPendingAudio, isFalse);
        expect(await r.seal(), isNull);
        expect(onDisk(), isEmpty);
      },
    );

    test('crash leftovers are swept', () async {
      takes.createSync(recursive: true);
      File('${takes.path}/take-7.wav').writeAsBytesSync([1, 2, 3]);
      File('${takes.path}/take-8.wav').writeAsBytesSync([4]);
      await recorder().sweep();
      expect(onDisk(), isEmpty);
    });

    test('delete all: current take and leftovers, folder ends empty', () async {
      final r = recorder()..enabled = true;
      r.add(_chunk(4800));
      final f = await r.seal();
      File('${takes.path}/take-99.wav').writeAsBytesSync([9, 9]);
      expect(onDisk(), hasLength(2));
      await r.deleteAll();
      expect(f!.existsSync(), isFalse);
      expect(onDisk(), isEmpty);
      expect(r.take, isNull);
    });
  });

  group('screen wiring', () {
    /// Pumps the practice screen, seeds a sealed take once it settled, runs [body] while it is mounted, then unmounts it.
    Future<void> withScreen(
      WidgetTester tester, {
      required Future<void> Function(OwnRecorder rec, File take) body,
      bool settle = true,
    }) async {
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final audio = AudioInputController(
        channel: FakeAudioCaptureChannel(),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final rec = recorder()..enabled = true;
      final setting = _Pref();
      await tester.pumpWidget(
        practiceHost(
          PracticeLoopScreen(
            lesson: V1Lesson.fromJson(
              jsonDecode(
                File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync(),
              ),
            ),
            progress: _Memory(),
            ownRecordingPreference: setting,
            controllerFactory: (score, tempo, criteria) =>
                PracticeSessionController(
                  score: score,
                  tempo: tempo,
                  audio: audio,
                  criteria: criteria,
                  analyzer: (r) async => judgeNote(r),
                  ownRecorder: rec,
                ),
          ),
        ),
      );
      if (settle) {
        await pumpUntilEvent(tester, setting.asked.future, 'the sweep');
        for (var i = 0; i < 25; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
      }
      // Seeded after the screen's lesson-open sweep, which deletes leftovers.
      final decided = rec.enabled;
      rec.enabled = true;
      rec.add(_chunk(4800));
      final take = (await tester.runAsync(rec.seal))!;
      rec.enabled = decided;
      await body(rec, take);
      await tester.pumpWidget(const SizedBox());
    }

    Future<void> lifecycle(WidgetTester tester, AppLifecycleState s) async {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    testWidgets('setting decides; legacy footer; observer registered', (
      tester,
    ) async {
      await withScreen(
        tester,
        body: (rec, take) async {
          expect(rec.enabled, isTrue);
          // (i) footer: the 1.0.2 text.
          expect(
            find.text(OwnRecordingCopy.practiceFooterOn.$1),
            findsOneWidget,
          );
          // (ii) observer registered: leaving the foreground deletes the
          // take; inactive and resumed do not.
          await lifecycle(tester, AppLifecycleState.inactive);
          await _staysThere(tester, rec, take, 'inactive');
          await lifecycle(tester, AppLifecycleState.resumed);
          await _staysThere(tester, rec, take, 'resumed');
          expect(rec.take, isNotNull);
          await lifecycle(tester, AppLifecycleState.paused);
          await _goesAway(tester, take, 'paused');
          expect(rec.take, isNull);
          await lifecycle(tester, AppLifecycleState.resumed);
        },
      );
    });

    testWidgets('hidden deletes the take too; closing the screen releases the '
        'observer', (tester) async {
      late OwnRecorder recRef;
      late File takeRef;
      await withScreen(
        tester,
        body: (rec, take) async {
          recRef = rec;
          takeRef = take;
          await lifecycle(tester, AppLifecycleState.hidden);
          await _goesAway(tester, take, 'hidden');
          expect(rec.take, isNull);
          // A hidden app draws no frames: the screen could not close.
          await lifecycle(tester, AppLifecycleState.resumed);
        },
      );
      expect(find.byType(PracticeLoopScreen), findsNothing);
      // withScreen unmounted the screen. A later paused event must neither
      // throw nor touch a recorder the screen no longer owns.
      recRef.enabled = true;
      recRef.add(_chunk(4800));
      takeRef = (await tester.runAsync<File?>(recRef.seal))!;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await _staysThere(tester, recRef, takeRef, 'screen closed');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
  });
}
