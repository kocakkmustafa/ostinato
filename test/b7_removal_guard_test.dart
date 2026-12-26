// B7 (OST-024, flag part): the RecordingRetention flag, policy, copy, encrypted
// take store and key store are gone; the background guard lives in its own
// file. OST-024 (Ses) wires it to the practice screen's own-recording path, so
// the take is deleted when the app leaves the foreground. What the user sees
// stays as in 1.0.2: the own-recording card for everyone, the setting alone
// decides, the footer is OwnRecordingCopy.practiceFooterOn.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_preference.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/pump_until.dart';

const _guardFile =
    'lib/app/practice/own_recording/recorder_background_guard.dart';
const _guardUserScreen = 'lib/app/practice/loop/practice_loop_screen.dart';

final _removedSymbols = RegExp(
  'RetentionAudience|RecordingRetentionPolicy|EncryptedTakeStore|'
  'SecureKeyStore|retentionOpen',
);

List<File> _libDartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .toList();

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

  /// The screen reads the setting after its sweep of old takes has ended.
  final asked = Completer<void>();
  @override
  Future<bool> read() async {
    if (!asked.isCompleted) asked.complete();
    return value;
  }

  @override
  Future<void> write(bool enabled) async {}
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('removal (i)-(iii)', () {
    test('(i) the release policy no longer declares the flag', () {
      final src = File(
        'lib/app/ostinato_release_policy.dart',
      ).readAsStringSync();
      expect(src.contains('ostinatoRecordingRetentionOpen'), isFalse);
      for (final f in _libDartFiles()) {
        expect(
          f.readAsStringSync().contains('ostinatoRecordingRetentionOpen'),
          isFalse,
          reason: f.path,
        );
      }
    });

    test('(ii) the four lib files and the content json are gone', () {
      for (final p in [
        'lib/app/practice/own_recording/recording_retention_policy.dart',
        'lib/app/practice/own_recording/recording_retention_copy.dart',
        'lib/app/practice/own_recording/encrypted_take_store.dart',
        'lib/app/practice/own_recording/secure_key_store.dart',
        'content/ui/recording-retention.json',
      ]) {
        expect(File(p).existsSync(), isFalse, reason: p);
      }
    });

    test('(iii) no removed symbol is left anywhere in lib', () {
      final hits = <String>[];
      for (final f in _libDartFiles()) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (_removedSymbols.hasMatch(lines[i])) {
            hits.add('${f.path}:${i + 1}');
          }
        }
      }
      expect(hits, isEmpty);
    });
  });

  group(
    'guard (v): own file, wired to the own-recording session path only',
    () {
      test(
        '(v) the guard class appears in its file and the practice screen',
        () {
          expect(File(_guardFile).existsSync(), isTrue);
          final users = <String>[
            for (final f in _libDartFiles())
              if (f.readAsStringSync().contains('RecorderBackgroundGuard'))
                f.path,
          ];
          expect(users.toSet(), {_guardFile, _guardUserScreen});
        },
      );
    },
  );

  group('behaviour kept (iv)', () {
    Future<void> pumpSettings(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = (await tester.runAsync(ContentRepository.load))!;
      final cue = (await tester.runAsync(CueTextResolver.load))!;
      await tester.pumpWidget(
        ContentRepositoryScope(
          repo: repo,
          cueText: cue,
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: SettingsScreen(ownRecordingPreference: _Pref(false)),
          ),
        ),
      );
      await waitForLocalizedFixture(
        tester,
        languageTag: 'en',
        anchor: find.byType(SettingsScreen),
        reason: 'settings screen',
      );
      await tester.pump();
    }

    testWidgets('default SettingsScreen shows the own-recording switch', (
      tester,
    ) async {
      await pumpSettings(tester);
      expect(
        find.byKey(const Key('settings-own-recording-switch')),
        findsOneWidget,
      );
    });

    testWidgets('setting on: footer is the 1.0.2 text; paused, hidden and '
        'detached delete the take, inactive keeps it', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('b7_guard');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final audio = AudioInputController(
        channel: FakeAudioCaptureChannel(),
        requestMicrophonePermission: () async => PermissionStatus.granted,
      );
      final rec = OwnRecorder(temporaryRoot: () async => tmp)..enabled = true;
      final setting = _Pref(true);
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
      await pumpUntilEvent(tester, setting.asked.future, 'the sweep');
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      // Seeded after the screen's lesson-open sweep, which deletes leftovers.
      expect(rec.enabled, isTrue);
      Future<File> seed() async {
        rec.add(_chunk(4800));
        return (await tester.runAsync(rec.seal))!;
      }

      Future<void> lifecycle(AppLifecycleState s) async {
        tester.binding.handleAppLifecycleStateChanged(s);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }

      var take = await seed();
      expect(find.text(OwnRecordingCopy.practiceFooterOn.$1), findsOneWidget);
      // Leaving the foreground deletes the take (and drops the reference).
      for (final s in [
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.detached,
      ]) {
        take = await seed();
        expect(take.existsSync(), isTrue, reason: '$s: seeded');
        await lifecycle(s);
        await _goesAway(tester, take, 'guard on $s');
        // The next take must not meet the end of this delete.
        await pumpUntilEvent(tester, rec.settled, 'the end of the delete');
        expect(rec.take, isNull, reason: '$s');
        await lifecycle(AppLifecycleState.resumed);
      }
      // A permission dialog / notification shade (`inactive`) keeps it.
      take = await seed();
      await lifecycle(AppLifecycleState.inactive);
      await _staysThere(tester, rec, take, 'inactive keeps the take');
      expect(rec.take, isNotNull);
      await lifecycle(AppLifecycleState.resumed);
      await _staysThere(tester, rec, take, 'resumed keeps the take');
      expect(rec.take, isNotNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
