// B7 (OST-024, flag part): the RecordingRetention flag, policy, copy, encrypted
// take store and key store are gone; the background guard lives in its own
// file and is wired to no screen. What the user sees stays as in 1.0.2: the
// own-recording card for everyone, the setting alone decides, the footer is
// OwnRecordingCopy.practiceFooterOn, no lifecycle observer on the screen.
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

const _guardFile = 'lib/app/practice/own_recording/recorder_background_guard.dart';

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
  @override
  Future<bool> read() async => value;
  @override
  Future<void> write(bool enabled) async {}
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

  group('removal (i)-(iii)', () {
    test('(i) the release policy no longer declares the flag', () {
      final src = File('lib/app/ostinato_release_policy.dart').readAsStringSync();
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

  group('guard (v): kept in its own file, wired to no screen', () {
    test('(v) the guard file exists and the class appears only there', () {
      expect(File(_guardFile).existsSync(), isTrue);
      final users = <String>[
        for (final f in _libDartFiles())
          if (f.readAsStringSync().contains('RecorderBackgroundGuard')) f.path,
      ];
      expect(users, [_guardFile]);
    });
  });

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

    testWidgets('setting on: footer is the 1.0.2 text and the take survives '
        'paused and hidden', (tester) async {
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
      await tester.pumpWidget(
        practiceHost(
          PracticeLoopScreen(
            lesson: V1Lesson.fromJson(
              jsonDecode(
                File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync(),
              ),
            ),
            progress: _Memory(),
            ownRecordingPreference: _Pref(true),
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
      // Seeded after the screen's lesson-open sweep, which deletes leftovers.
      expect(rec.enabled, isTrue);
      rec.add(_chunk(4800));
      final take = (await tester.runAsync(rec.seal))!;
      expect(
        find.text(OwnRecordingCopy.practiceFooterOn.$1),
        findsOneWidget,
      );
      for (final s in [AppLifecycleState.paused, AppLifecycleState.hidden]) {
        tester.binding.handleAppLifecycleStateChanged(s);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.runAsync(() => _staysThere(take, 'no guard on the screen'));
      expect(rec.take, isNotNull);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
