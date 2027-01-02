import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/correction/correction_setup.dart';
import 'package:ostinato/app/correction/speech_output.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/debug/debug_fake_mic_channel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import '../support/journey.dart';

/// OS-38, with the switch on for this journey only and a made-up microphone:
/// the sound check, one take, what is said after it and the notes beside each
/// other. The voice is a stand-in: no journey proves that a phone speaks.
const _lesson = 'content/v1/gtr/gtr-s1-m02-02.json';

Finder _key(String key) => find.byKey(Key(key));

void correctionJourneys() {
  journey('correction: sound check, a take, what is said after it', (j) async {
    final tester = j.tester;
    // The installed app first: its catalogs, folders and teardown.
    await j.start(welcomed: true);
    final lesson = (await tester.runAsync(
      () async => V1Lesson.fromJson(
        jsonDecode(await rootBundle.loadString(_lesson))
            as Map<String, dynamic>,
      ),
    ))!;
    final voice = SilentSpeechOutput();
    final setup = MemorySetupProfileStore();
    late PracticeSessionController controller;
    await tester.pumpWidget(
      MaterialApp(
        theme: ostinatoTheme(),
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr'), Locale('en')],
        localizationsDelegates: const [
          AppTranslationsDelegate(),
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: PracticeLoopScreen(
          lesson: lesson,
          progress: V1PracticeProgressStore(),
          setupStore: setup,
          correction: CorrectionSetup(
            enabled: true,
            speech: voice,
            soundCheckAudio: () => debugFakeMicInput(mode: FakeMicMode.clean),
          ),
          controllerFactory: (score, tempo, criteria) =>
              controller = PracticeSessionController(
                score: score,
                tempo: tempo,
                criteria: criteria,
                setup: setup,
                audio: debugFakeMicInput(
                  mode: FakeMicMode.mixed,
                  performance: () => FakeMicPerformance(
                    score: score,
                    countInBeats: score.beatsPerBar,
                  ),
                ),
              ),
        ),
      ),
    );
    await j.until(_key('sound-check-open'), 'the sound check is offered');
    await j.tap(_key('sound-check-open'), 'open the sound check');
    await j.tap(_key('sound-check-start'), 'start it');
    await j.until(_key('sound-check-ready'), 'the microphone hears a note');
    await j.picture('correction-1-sound-check');
    await j.tap(_key('sound-check-back'), 'back');
    expect(_key('sound-check-open'), findsNothing);

    await j.tap(_key('practice-start'), 'start');
    // Nothing is said while the take runs.
    final result = find.byType(PracticeResultScreen);
    for (var i = 0; i < 900 && result.evaluate().isEmpty; i++) {
      if (controller.phase != PracticePhase.finished) {
        expect(voice.spoken, isEmpty);
      }
      await j.settle(1);
    }
    expect(
      result,
      findsOneWidget,
      reason: 'the take ends: ${controller.phase}',
    );
    await j.scrollTo(_key('correction-sentence'), result);
    await j.until(_key('correction-sentence'), 'what differed is written');
    expect(voice.spoken, hasLength(1));
    expect(
      voice.spoken.single.text,
      tester.widget<Text>(_key('correction-sentence')).data,
    );
    await j.picture('correction-2-sentence');
    await j.scrollTo(_key('correction-compare'), result);
    await j.picture('correction-3-notes');
    await j.scrollTo(_key('correction-report'), result);
    // What the app asks the system to copy is read here, not back from the
    // system clipboard: Android hands that to the focused window only, and a
    // dialog of the emulator's own can hold the focus.
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await j.tap(_key('correction-report'), 'it heard something else');
    expect(copied, contains('lesson: gtr-s1-m02-02'));
  });
}
