// OST-024 (Ses) — the own take is temporary and honest about it.
// TEST_ONLY: in-process Dart evidence; no on-device proof (device test needed).
//
// (a) app-start sweep, (b) background guard wired unconditionally,
// (c) crash simulation, (d) 13-17 rule (pure; wired by OST-085, not here).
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
import 'package:ostinato/app/practice/own_recording/own_recording_audience.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_launch_sweep.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_preference.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';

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
  _Pref(this.value);
  final bool value;
  @override
  Future<bool> read() async => value;
  @override
  Future<void> write(bool enabled) async {}
}

Future<void> _goesAway(FileSystemEntity f, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 2));
  while (f.existsSync()) {
    if (DateTime.now().isAfter(end)) fail('$what: ${f.path} was not deleted');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<void> _staysThere(File f, String what) async {
  final end = DateTime.now().add(const Duration(milliseconds: 300));
  while (DateTime.now().isBefore(end)) {
    if (!f.existsSync()) fail('$what: ${f.path} was deleted');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// A 44-byte WAV header with 100 bytes of data.
List<int> _wav() =>
    encodeWav(Uint8List.fromList(List<int>.filled(100, 1)), 48000);

/// Notes the usual ways to the disk: file, folder, link, look-up.
final class _TouchedFiles extends IOOverrides {
  final touched = <String>[];

  T _note<T>(String path, T answer) {
    touched.add(path);
    return answer;
  }

  @override
  Directory createDirectory(String path) =>
      _note(path, super.createDirectory(path));

  @override
  File createFile(String path) => _note(path, super.createFile(path));

  @override
  Link createLink(String path) => _note(path, super.createLink(path));

  @override
  Directory getCurrentDirectory() =>
      _note('current folder', super.getCurrentDirectory());

  @override
  Directory getSystemTempDirectory() =>
      _note('temporary folder', super.getSystemTempDirectory());

  @override
  Future<FileStat> stat(String path) => _note(path, super.stat(path));

  @override
  FileStat statSync(String path) => _note(path, super.statSync(path));

  @override
  Future<FileSystemEntityType> fseGetType(String path, bool followLinks) =>
      _note(path, super.fseGetType(path, followLinks));

  @override
  FileSystemEntityType fseGetTypeSync(String path, bool followLinks) =>
      _note(path, super.fseGetTypeSync(path, followLinks));
}

/// The source of [path] without comment lines.
String _code(String path) => File(
  path,
).readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');

const _screen = 'lib/app/practice/loop/practice_loop_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late Directory takes;
  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    tmp = Directory.systemTemp.createTempSync('ost_024');
    takes = Directory('${tmp.path}/own_recording');
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  void seedCrashLeftovers() {
    takes.createSync(recursive: true);
    File('${takes.path}/take-1.wav').writeAsBytesSync(_wav());
    // A half-written take: header only, data missing.
    File('${takes.path}/take-2.wav').writeAsBytesSync(_wav().sublist(0, 44));
    File('${takes.path}/stray.bin').writeAsBytesSync([7, 7, 7]);
  }

  group('launch sweep', () {
    test('leftovers are gone without any lesson opening; nothing else is '
        'touched', () async {
      seedCrashLeftovers();
      File('${tmp.path}/keep.txt').writeAsStringSync('keep');
      await OwnRecorder.sweepLeftovers(temporaryRoot: () async => tmp);
      expect(takes.existsSync() ? takes.listSync() : const [], isEmpty);
      expect(File('${tmp.path}/keep.txt').existsSync(), isTrue);
    });

    test('the wrapper returns at once and sweeps in the background', () async {
      seedCrashLeftovers();
      final gate = Completer<Directory>();
      // "At once" is what it does before it returns: it asks for the folder
      // once and goes to the disk for nothing. A stopwatch here measured the
      // machine; what this does not notice: long computing before the return.
      var asked = 0;
      final files = _TouchedFiles();
      IOOverrides.runWithIOOverrides(
        () => sweepOwnRecordingOnLaunch(
          temporaryRoot: () {
            asked++;
            return gate.future;
          },
        ),
        files,
      );
      expect(asked, 1);
      expect(files.touched, isEmpty);
      // The root is still pending: nothing may have been deleted yet.
      expect(takes.listSync(), isNotEmpty);
      gate.complete(tmp);
      await _goesAway(takes, 'wrapper sweep');
      expect(files.touched, [takes.path], reason: 'the notes do see the sweep');
    });

    test('a failing temporary root is swallowed', () async {
      await expectLater(
        OwnRecorder.sweepLeftovers(
          temporaryRoot: () async => throw StateError('no temp dir'),
        ),
        completes,
      );
      await expectLater(
        OwnRecorder.sweepLeftovers(
          temporaryRoot: () async => throw MissingPluginException(),
        ),
        completes,
      );
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        sweepOwnRecordingOnLaunch(
          temporaryRoot: () async => throw StateError('no temp dir'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }, (e, _) => uncaught.add(e));
      expect(uncaught, isEmpty);
    });

    test('no own_recording folder yet is fine', () async {
      expect(takes.existsSync(), isFalse);
      await expectLater(
        OwnRecorder.sweepLeftovers(temporaryRoot: () async => tmp),
        completes,
      );
      expect(tmp.existsSync(), isTrue);
    });

    test('main.dart calls the sweep once, right after the binding and '
        'before the first await', () {
      final src = _code('lib/main.dart');
      expect('sweepOwnRecordingOnLaunch('.allMatches(src), hasLength(1));
      expect(RegExp(r"import '.*own_recording").allMatches(src), hasLength(1));
      expect(src.contains('await sweepOwnRecordingOnLaunch'), isFalse);
      final binding = src.indexOf('WidgetsFlutterBinding.ensureInitialized();');
      final call = src.indexOf('sweepOwnRecordingOnLaunch(');
      final firstAwait = src.indexOf('await ');
      expect(binding, greaterThanOrEqualTo(0));
      expect(call, greaterThan(binding));
      expect(call, lessThan(firstAwait));
    });

    test('the new files import no dart:io (egress list unchanged)', () {
      for (final f in [
        'lib/app/practice/own_recording/own_recording_launch_sweep.dart',
        'lib/app/practice/own_recording/own_recording_audience.dart',
      ]) {
        expect(_code(f).contains("'dart:io'"), isFalse, reason: f);
      }
    });
  });

  group('crash simulation', () {
    test('a recorder that never disposed left files; the next start sweeps '
        'them without a lesson', () async {
      final dead = OwnRecorder(temporaryRoot: () async => tmp)..enabled = true;
      dead.add(_chunk(4800));
      final full = (await dead.seal())!;
      File('${takes.path}/take-9.wav').writeAsBytesSync(_wav().sublist(0, 44));
      expect(full.existsSync(), isTrue);
      // No dispose: the process died. A new process starts:
      await OwnRecorder.sweepLeftovers(temporaryRoot: () async => tmp);
      expect(takes.existsSync() ? takes.listSync() : const [], isEmpty);
    });

    test('same through the wrapper', () async {
      seedCrashLeftovers();
      sweepOwnRecordingOnLaunch(temporaryRoot: () async => tmp);
      await _goesAway(takes, 'wrapper after crash');
    });

    test('the lesson-open sweep still works the same way', () async {
      seedCrashLeftovers();
      await OwnRecorder(temporaryRoot: () async => tmp).sweep();
      expect(takes.existsSync() ? takes.listSync() : const [], isEmpty);
    });
  });

  group('background guard, unconditional', () {
    Future<void> withScreen(
      WidgetTester tester, {
      required bool preference,
      required Future<void> Function(OwnRecorder rec) body,
      bool seedEnabled = true,
    }) async {
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final audio = AudioInputController(
        channel: FakeAudioCaptureChannel(),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final rec = OwnRecorder(temporaryRoot: () async => tmp);
      await tester.pumpWidget(
        practiceHost(
          PracticeLoopScreen(
            lesson: V1Lesson.fromJson(
              jsonDecode(
                File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync(),
              ),
            ),
            progress: _Memory(),
            ownRecordingPreference: _Pref(preference),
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
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      // The setting is off here on purpose: the guard must not depend on it.
      rec.enabled = seedEnabled;
      await body(rec);
      await tester.pumpWidget(const SizedBox());
    }

    Future<File> seed(WidgetTester tester, OwnRecorder rec) async {
      rec.add(_chunk(4800));
      return (await tester.runAsync<File?>(rec.seal))!;
    }

    Future<void> lifecycle(WidgetTester tester, AppLifecycleState s) async {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    testWidgets('paused deletes even when the stored setting says off', (
      tester,
    ) async {
      await withScreen(
        tester,
        preference: false,
        body: (rec) async {
          final take = await seed(tester, rec);
          await lifecycle(tester, AppLifecycleState.paused);
          await tester.runAsync(() => _goesAway(take, 'setting off'));
          expect(rec.take, isNull);
        },
      );
    });

    testWidgets('paused while a take is still being written leaves no file', (
      tester,
    ) async {
      await withScreen(
        tester,
        preference: true,
        body: (rec) async {
          // The pause arrives while the take is still being written.
          File? file;
          await tester.runAsync(() async {
            rec.add(_chunk(4800));
            final sealing = rec.seal();
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.paused,
            );
            file = await sealing;
            await rec.settled;
          });
          await tester.pump();
          expect(rec.take, isNull);
          final sealed = file;
          if (sealed != null) expect(sealed.existsSync(), isFalse);
          expect(takes.existsSync() ? takes.listSync() : const [], isEmpty);
        },
      );
    });

    testWidgets('inactive keeps the take', (tester) async {
      await withScreen(
        tester,
        preference: true,
        body: (rec) async {
          final take = await seed(tester, rec);
          await lifecycle(tester, AppLifecycleState.inactive);
          await tester.runAsync(() => _staysThere(take, 'inactive'));
          await lifecycle(tester, AppLifecycleState.resumed);
          await tester.runAsync(() => _staysThere(take, 'resumed'));
          expect(rec.take, isNotNull);
        },
      );
    });

    testWidgets('after the screen closes, a paused event leaves the recorder '
        'alone and throws nothing', (tester) async {
      late OwnRecorder ref;
      await withScreen(
        tester,
        preference: true,
        body: (rec) async => ref = rec,
      );
      ref.enabled = true;
      final take = await seed(tester, ref);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.runAsync(() => _staysThere(take, 'screen closed'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    test('the screen attaches the guard with no condition on the setting or '
        'an audience', () {
      final lines = File(_screen).readAsLinesSync();
      final at = lines.indexWhere(
        (l) => l.contains('RecorderBackgroundGuard('),
      );
      expect(at, greaterThan(2), reason: 'guard is not wired in $_screen');
      final bare = RegExp(
        r'retention|audience|enabled|preference',
        caseSensitive: false,
      );
      for (var i = at - 3; i <= at; i++) {
        expect(bare.hasMatch(lines[i]), isFalse, reason: '$_screen:${i + 1}');
      }
      expect(
        lines.any((l) => l.contains('_guard?.detach()')),
        isTrue,
        reason: 'dispose must detach the guard',
      );
    });
  });

  group('age band rule (wired by OST-085, not here)', () {
    test('under 13 sees no card; nobody starts with it on', () {
      expect(ownRecordingCardFor(OwnRecordingAgeBand.under13), (
        cardVisible: false,
        defaultOn: false,
      ));
      for (final band in [
        OwnRecordingAgeBand.teen13to17,
        OwnRecordingAgeBand.adult,
        OwnRecordingAgeBand.unknown,
      ]) {
        expect(ownRecordingCardFor(band), (
          cardVisible: true,
          defaultOn: false,
        ), reason: '$band');
      }
      for (final band in OwnRecordingAgeBand.values) {
        expect(ownRecordingCardFor(band).defaultOn, isFalse, reason: '$band');
      }
    });

    test('a new band forces a new decision', () {
      expect(OwnRecordingAgeBand.values, hasLength(4));
    });

    test('lib does not call the rule yet (OST-085 wires it)', () {
      final users = <String>[
        for (final f in Directory('lib').listSync(recursive: true))
          if (f is File &&
              f.path.endsWith('.dart') &&
              !f.path.endsWith('own_recording_audience.dart') &&
              f.readAsStringSync().contains('ownRecordingCardFor('))
            f.path,
      ];
      expect(users, isEmpty);
    });
  });
}
