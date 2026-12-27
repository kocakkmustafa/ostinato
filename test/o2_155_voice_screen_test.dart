import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_session.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_tone.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/voice_screen_rig.dart';

/// O2-155 — the voice screen and its place on the lesson page.
void main() {
  setUp(() => MicPermissionGate.knownGranted = true);
  tearDown(() => MicPermissionGate.knownGranted = false);

  /// Opens the screen from a page below it, to see what it returns.
  Future<List<VoiceOutcome?>> open(WidgetTester t, VoiceScreenRig rig) async {
    t.view.physicalSize = const Size(800, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final out = <VoiceOutcome?>[];
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => out.add(
              await Navigator.of(context).push<VoiceOutcome>(
                MaterialPageRoute(builder: (_) => rig.screen),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    return out;
  }

  Finder k(String key) => find.byKey(Key(key));
  Future<void> tap(WidgetTester t, String key) async {
    await t.tap(k(key));
    await t.pumpAndSettle();
  }

  testWidgets('first visit: age, text, day; then the task opens', (t) async {
    final rig = VoiceScreenRig(kVoiceFirstHum, state: const VoiceState());
    await open(t, rig);
    expect(find.text('Are you 18 or older?'), findsOneWidget);
    expect(k('voice-start'), findsNothing);
    await tap(t, 'voice-yes');
    expect(k('voice-intro'), findsOneWidget);
    expect(find.textContaining('Ask a doctor before you start'), findsOne);
    await tap(t, 'voice-intro-read');
    expect(find.textContaining('Is your voice easy today'), findsOne);
    await tap(t, 'voice-yes');
    expect(k('voice-start'), findsOneWidget);
    expect(rig.kept.adult, isTrue);
  });

  testWidgets('younger: closed, and the lesson goes on without singing', (
    t,
  ) async {
    final rig = VoiceScreenRig(kVoiceFirstHum, state: const VoiceState());
    final out = await open(t, rig);
    await tap(t, 'voice-no');
    expect(k('voice-under-age'), findsOneWidget);
    expect(k('voice-start'), findsNothing);
    await tap(t, 'voice-without');
    expect(out, [VoiceOutcome.withoutSinging]);
  });

  testWidgets('not well today: closed with a time', (t) async {
    final rig = VoiceScreenRig(
      'voc-s1-m02-03',
      state: const VoiceState(adult: true, introVersion: kVoiceIntroVersion),
    );
    await open(t, rig);
    await tap(t, 'voice-no');
    expect(k('voice-closed'), findsOneWidget);
    expect(find.textContaining('Do not whisper'), findsOneWidget);
    expect(find.textContaining('get emergency help now'), findsOneWidget);
  });

  testWidgets('the stop signals come before the first hum', (t) async {
    await open(t, VoiceScreenRig(kVoiceFirstHum, signals: false));
    expect(k('voice-first'), findsOneWidget);
    expect(k('voice-start'), findsNothing);
  });

  testWidgets('no own pitch, no given note', (t) async {
    final rig = VoiceScreenRig(
      'voc-s1-m02-03',
      state: VoiceState(
        adult: true,
        introVersion: kVoiceIntroVersion,
        easyOn: voiceDay(voiceNoon),
      ),
    );
    await open(t, rig);
    expect(k('voice-first'), findsOneWidget);
    expect(k('voice-start'), findsNothing);
  });

  testWidgets('one line with the microphone', (t) async {
    final rig = VoiceScreenRig('voc-s1-m02-03');
    await open(t, rig);
    expect(k('voice-line'), findsOneWidget);
    await t.tap(k('voice-start'));
    await t.pump();
    await t.pump();
    expect(rig.session.singing, isTrue);
    expect(k('voice-stop'), findsOneWidget);
    final note = rig.session.plan!.notes.single.toDouble();
    final pcm = [
      ...List.filled((rig.session.countIn * 44100).round(), 0.0),
      ...renderVoiceTones([
        (at: 0, midi: note, seconds: 1.6),
      ], sampleRate: 44100),
      ...List.filled(5 * 44100, 0.0),
    ];
    for (var i = 0; i + 4410 <= pcm.length; i += 4410) {
      rig.source.pushChunk(pcm.sublist(i, i + 4410));
      await t.pump();
    }
    expect(rig.session.item, 1);
    expect(find.text('2 of 6'), findsOneWidget);
    await tap(t, 'voice-stop');
    expect(k('voice-feeling'), findsOneWidget);
    expect(k('voice-result'), findsNothing);
  });

  testWidgets('the notes of today stand before and while singing', (t) async {
    final rig = VoiceScreenRig('voc-s4-test');
    rig.source.route = AudioRoute.bluetooth;
    await open(t, rig);
    expect(k('voice-window'), findsOneWidget);
    await tap(t, 'voice-start');
    await tap(t, 'voice-no-mic-start');
    expect(k('voice-stop'), findsOneWidget);
    expect(k('voice-window'), findsOneWidget);
  });

  testWidgets('without the microphone: sample, sing, answer, done', (t) async {
    final rig = VoiceScreenRig('voc-s1-m02-03');
    rig.source.route = AudioRoute.bluetooth;
    final out = await open(t, rig);
    await tap(t, 'voice-start');
    expect(k('voice-no-mic'), findsOneWidget);
    expect(find.textContaining('without headphones'), findsOneWidget);
    await tap(t, 'voice-sample');
    await tap(t, 'voice-no-mic-start');
    await tap(t, 'voice-next');
    expect(find.text('2 of 6'), findsOneWidget);
    await tap(t, 'voice-stop');
    await tap(t, 'voice-felt-oneNote');
    final notes = rig.session.sungPitches;
    expect(notes, isNotEmpty);
    await tap(t, 'voice-choose-back');
    await tap(t, 'voice-felt-oneNote');
    await tap(t, 'voice-note-${notes.first}');
    expect(rig.kept.leftOut, {notes.first});
    expect(k('voice-result'), findsNothing);
    await tap(t, 'voice-done');
    expect(out, [VoiceOutcome.sung]);
  });

  testWidgets('a tight throat closes; the wrong tap can be taken back', (
    t,
  ) async {
    final rig = VoiceScreenRig('voc-s1-m02-03');
    await open(t, rig);
    await tap(t, 'voice-no-mic-start');
    await tap(t, 'voice-stop');
    await tap(t, 'voice-felt-tight');
    expect(k('voice-closed'), findsOneWidget);
    expect(k('voice-done'), findsNothing);
    expect(find.textContaining('After the rest, try once'), findsOneWidget);
    await tap(t, 'voice-undo');
    expect(k('voice-feeling'), findsOneWidget);
    await tap(t, 'voice-felt-easy');
    expect(k('voice-done'), findsOneWidget);
  });

  testWidgets('an unanswered question of last time comes first', (t) async {
    final before = voiceNoon.subtract(const Duration(hours: 3));
    final rig = VoiceScreenRig(
      'voc-s1-m02-03',
      state: voiceReady.copyWith(runningSince: () => before),
    );
    await open(t, rig);
    expect(k('voice-feeling'), findsOneWidget);
    await tap(t, 'voice-felt-easy');
    // It was not this lesson that was sung.
    expect(k('voice-done'), findsNothing);
    expect(k('voice-start'), findsOneWidget);
  });

  testWidgets('the speaking pitch by ear', (t) async {
    final rig = VoiceScreenRig(kVoiceSpeakingPitch);
    final out = await open(t, rig);
    await tap(t, 'voice-no-mic-start');
    await tap(t, 'voice-lower');
    await tap(t, 'voice-hear');
    await tap(t, 'voice-lower');
    await tap(t, 'voice-higher');
    await tap(t, 'voice-use');
    expect(rig.kept.speakingPitch, 51);
    await tap(t, 'voice-done');
    expect(out, [VoiceOutcome.withoutSinging]);
  });

  testWidgets('the range: note by note, one direction a day', (t) async {
    final rig = VoiceScreenRig(
      kVoiceMeasureFirst,
      state: VoiceState(
        adult: true,
        introVersion: kVoiceIntroVersion,
        easyOn: voiceDay(voiceNoon),
        speakingPitch: 55,
      ),
    );
    await open(t, rig);
    await tap(t, 'voice-start');
    for (var i = 0; i < 3; i++) {
      await tap(t, 'voice-note-easy');
    }
    await tap(t, 'voice-note-not-easy');
    expect(rig.kept.low, 53);
    await tap(t, 'voice-felt-easy');
    expect(k('voice-saved'), findsOneWidget);
    expect(find.textContaining('One direction a day'), findsOneWidget);
  });

  testWidgets('safety texts of the lesson stand over the start', (t) async {
    await open(t, VoiceScreenRig('voc-s2-m08-01'));
    final codes = voiceLesson('voc-s2-m08-01').safety;
    for (final code in codes.where(const {'V2', 'V3', 'V4', 'V5'}.contains)) {
      expect(k('voice-safety-$code'), findsOneWidget);
    }
    expect(find.textContaining('across a quiet room'), findsOneWidget);
  });

  testWidgets('a refused permission is said, and singing stays possible', (
    t,
  ) async {
    MicPermissionGate.knownGranted = false;
    MicPermissionGate.status = () async => PermissionStatus.permanentlyDenied;
    addTearDown(() {
      MicPermissionGate.status = () => Permission.microphone.status;
    });
    final rig = VoiceScreenRig('voc-s1-m02-03');
    rig.source
      ..permissionGranted = false
      ..permissionPermanentlyDenied = true;
    await open(t, rig);
    await tap(t, 'voice-start');
    expect(k('voice-no-mic'), findsOneWidget);
    expect(find.text('Open phone settings'), findsOneWidget);
    expect(k('voice-no-mic-start'), findsOneWidget);
  });

  testWidgets('a permission that can be asked again names the button of this '
      'page', (t) async {
    final rig = VoiceScreenRig('voc-s1-m02-03')
      ..source.permissionGranted = false;
    await open(t, rig);
    final start = find.descendant(
      of: k('voice-start'),
      matching: find.byType(Text),
    );
    await tap(t, 'voice-start');
    expect(find.text(VoiceCopy.micDenied.$1), findsOneWidget);
    // Read after the refusal: this is the button the sentence sends to.
    final label = t.widget<Text>(start).data!;
    expect(VoiceCopy.micDenied.$1, contains('“$label”'));
  });

  group('the lesson page', () {
    Future<_Checks> page(
      WidgetTester t,
      String id,
      VoiceOutcome? outcome, {
      V1CheckEvidence? earlier,
    }) async {
      t.view.physicalSize = const Size(800, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final checks = _Checks();
      final lesson = V1CourseCatalog([
        voiceLesson(id),
      ], course: 'voc').lessons.single;
      await t.pumpWidget(
        MaterialApp(
          home: V1LessonReaderScreen(
            lesson: lesson,
            checks: checks,
            existing: earlier == null
                ? null
                : V1LessonCheck(lessonId: id, evidence: earlier, at: voiceNoon),
            voiceScreen: (_, task) async {
              expect(task.lesson.id, id);
              return outcome;
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      return checks;
    }

    bool canMark(WidgetTester t) =>
        t.widget<FilledButton>(k('v1-reader-mark-done')).onPressed != null;

    testWidgets('a sung lesson is done after it was sung', (t) async {
      final checks = await page(t, 'voc-s1-m04-01', VoiceOutcome.sung);
      expect(find.textContaining('on the voice screen'), findsOneWidget);
      expect(k('v1-reader-reason'), findsNothing);
      for (final box in t.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      )) {
        await t.tap(find.byWidget(box));
      }
      await t.pump();
      expect(canMark(t), isFalse);
      expect(k('v1-reader-voice-first'), findsOneWidget);
      await tap(t, 'v1-reader-voice');
      expect(canMark(t), isTrue);
      await tap(t, 'v1-reader-mark-done');
      expect(checks.saved, V1CheckEvidence.selfReport);
    });

    testWidgets('without singing it counts as done at once', (t) async {
      final checks = await page(
        t,
        'voc-s1-m04-01',
        VoiceOutcome.withoutSinging,
      );
      await tap(t, 'v1-reader-voice');
      expect(checks.saved, V1CheckEvidence.selfReport);
      expect(k('v1-reader-status'), findsOneWidget);
    });

    // The boxes of the own check, as they stand: what the learner ticked.
    List<bool?> boxes(WidgetTester t) => [
      for (final box in t.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      ))
        box.value,
    ];

    for (final id in ['voc-s3-test', 'voc-s1-m02-02']) {
      testWidgets('$id: without singing no box is ticked by itself', (t) async {
        final checks = await page(t, id, VoiceOutcome.withoutSinging);
        expect(boxes(t), isNotEmpty);
        await tap(t, 'v1-reader-voice');
        expect(checks.saved, V1CheckEvidence.selfReport);
        expect(boxes(t), isEmpty);
        expect(k('v1-reader-status'), findsOneWidget);
      });

      testWidgets('$id: a box ticked before stays the only ticked one', (
        t,
      ) async {
        final checks = await page(t, id, VoiceOutcome.withoutSinging);
        final count = boxes(t).length;
        await tap(t, 'v1-reader-check-0');
        await tap(t, 'v1-reader-voice');
        expect(checks.saved, V1CheckEvidence.selfReport);
        expect(boxes(t), [true, for (var i = 1; i < count; i++) false]);
      });

      testWidgets('$id: done earlier says so, and writes nothing', (t) async {
        final checks = await page(
          t,
          id,
          VoiceOutcome.withoutSinging,
          earlier: V1CheckEvidence.selfReport,
        );
        expect(boxes(t), isEmpty);
        expect(k('v1-reader-status'), findsOneWidget);
        expect(k('v1-reader-voice'), findsOneWidget);
        await tap(t, 'v1-reader-voice');
        expect(checks.records, 0);
      });
    }

    testWidgets('sung and ticked: the ticks stay', (t) async {
      await page(t, 'voc-s1-m04-01', VoiceOutcome.sung);
      await tap(t, 'v1-reader-voice');
      final count = boxes(t).length;
      for (var i = 0; i < count; i++) {
        await tap(t, 'v1-reader-check-$i');
      }
      await tap(t, 'v1-reader-mark-done');
      expect(boxes(t), List.filled(count, true));
      expect(k('v1-reader-status'), findsOneWidget);
    });

    testWidgets('left with the back arrow: nothing is recorded', (t) async {
      final checks = await page(t, 'voc-s1-m04-01', null);
      await tap(t, 'v1-reader-voice');
      expect(checks.saved, isNull);
    });

    testWidgets('a lesson that only reads has no voice screen', (t) async {
      await page(t, kVoiceBeforeFirstHum, null);
      expect(k('v1-reader-voice'), findsNothing);
    });
  });
}

final class _Checks implements V1LessonChecks {
  V1CheckEvidence? saved;
  int records = 0;

  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    records++;
    saved = evidence;
    return V1LessonCheck(lessonId: lessonId, evidence: evidence, at: voiceNoon);
  }
}
