// A failed playback must leave "Listen" usable: the message says "Tap Listen
// to try again", so the button stays enabled and a second tap starts clean.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/practice/own_recording/own_recording.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/practice/own_recording/own_take_player.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/localized_widget_ready.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'playback failure keeps Listen enabled and retry does not crash',
    (tester) async {
      final tmp = Directory.systemTemp.createTempSync('own_take_retry');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      final recorder = OwnRecorder(temporaryRoot: () async => tmp)
        ..enabled = true;
      addTearDown(recorder.dispose);
      recorder.add(
        AudioChunk(
          samples: List<double>.filled(4800, .5),
          sampleRate: 48000,
          tStartUs: 0,
          clockDomain: AudioClockDomain.monotonic,
        ),
      );
      final take = await tester.runAsync(recorder.seal);
      expect(take, isNotNull);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(body: OwnTakeSection(recorder: recorder)),
        ),
      );
      await waitForLocalizedFixture(
        tester,
        languageTag: 'en',
        anchor: find.byKey(const Key('own-take')),
        reason: 'own take player',
      );

      final toggle = find.byKey(const Key('own-take-toggle'));
      final failed = find.text(OwnRecordingCopy.playFailed.$1);
      OutlinedButton button() => tester.widget<OutlinedButton>(toggle);

      for (var attempt = 0; attempt < 2; attempt++) {
        await tester.tap(toggle);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(failed, findsOneWidget, reason: 'attempt $attempt: message');
        expect(button().onPressed, isNotNull, reason: 'attempt $attempt');
      }
      expect(tester.takeException(), isNull);
    },
  );
}
