// O2-164: the page a person sees at the piano: what is in use, what happens
// when it goes away, by what a result was judged and where the sound is from.
// The judge is the real one; keyboard, radio and microphone are stand-ins.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/piano_rig.dart';
import 'support/piano_tuning_rig.dart';

Finder _key(String name) => find.byKey(Key(name));
String _text(WidgetTester t, String key) => t.widget<Text>(_key(key)).data!;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 1));
  }
}

Future<void> _open(
  WidgetTester t,
  PianoRig rig, {
  String language = 'en',
}) async {
  t.view.physicalSize = const Size(420, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(language),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: rig.screen,
    ),
  );
  await _settle(t);
}

Future<void> _close(WidgetTester t, PianoRig rig) async {
  await t.pumpWidget(const SizedBox());
  await _settle(t);
  expect(rig.phone.port.isOpen, isFalse, reason: 'the keyboard is let go');
  rig.phone.keyboard.dispose();
}

bool _enabled(WidgetTester t, String key) =>
    t.widget<ButtonStyleButton>(_key(key)).onPressed != null;

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(_key(key));
  await _settle(t);
}

void _playAll(PianoRig rig, {String id = 'kbd'}) {
  for (final (i, key) in const [64, 65, 67, 65, 64, 62, 60].indexed) {
    rig.phone.port
      ..press(key, 1000000 * (i + 1), id: id)
      ..release(key, 1000000 * (i + 1) + 500000, id: id);
  }
}

/// The written line on the keyboard, one second a beat, every key held as long
/// as written; without the notes [leftOut]. [at] says when a beat is.
void _playWritten(
  PianoRig rig,
  int Function(num beat) at, {
  Set<int> leftOut = const {},
}) {
  final events = <(int, int, bool)>[];
  for (final (i, n) in rig.task.schedule(judgeKeyRun).notes.indexed) {
    if (leftOut.contains(i)) continue;
    events
      ..add((at(n.startBeat), n.midi, true))
      ..add((at(n.startBeat + n.holdBeats) - 50000, n.midi, false));
  }
  events.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (us, key, down) in events) {
    down ? rig.phone.port.press(key, us) : rig.phone.port.release(key, us);
  }
}

/// The microphone hears silence to the end of the line; the judge's answers
/// come from the rig.
Future<void> _listenThrough(WidgetTester t, PianoRig rig) async {
  rig.phone.channel.pushRouteChange('ios:BuiltInMic');
  rig.listenTo(100000);
  await _settle(t);
  rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
  await _settle(t);
  for (var us = 200000; us < rig.beatAt(11); us += 100000) {
    rig.listenTo(us);
    await t.pump(const Duration(milliseconds: 1));
    await t.pump(const Duration(milliseconds: 1));
  }
  await _settle(t);
}

void main() {
  setUpAll(() async {
    await prepareRootTranslations();
    await loadHostKeyJudge();
  });
  tearDownAll(RustLib.dispose);
  setUp(() {
    MicPermissionGate.resetForTest();
    MicPermissionGate.status = () async => PermissionStatus.granted;
  });
  tearDown(MicPermissionGate.resetForTest);

  V1Lesson single() => pianoLesson('pno-s1-m02-02');
  V1Lesson chords() =>
      pianoLessonWith(right: 'C4/E4:h D4/F4:h', sequence: 'C4/E4:h D4/F4:h');

  testWidgets('a build without keyboards offers none', (t) async {
    final rig = PianoRig(single(), keyboard: false);
    await _open(t, rig);
    expect(_key('piano-input-microphone'), findsOneWidget);
    expect(_key('piano-input-cable'), findsNothing);
    expect(_key('piano-input-bluetooth'), findsNothing);
    expect(_key('piano-connect'), findsNothing);
    expect(find.textContaining('eyboard'), findsNothing);
    expect(_text(t, 'piano-in-use'), 'In use now: Microphone');
    expect(_enabled(t, 'piano-start'), isTrue);
    await _close(t, rig);
  });

  testWidgets('a build without Bluetooth offers the cable only', (t) async {
    final rig = PianoRig(single(), bluetooth: false);
    await _open(t, rig);
    expect(_key('piano-input-cable'), findsOneWidget);
    expect(_key('piano-input-bluetooth'), findsNothing);
    await _close(t, rig);
  });

  testWidgets('keys together and no keyboard: listening is what is left', (
    t,
  ) async {
    final rig = PianoRig(chords());
    await _open(t, rig);
    expect(
      t.widget<RadioListTile<Object?>>(_key('piano-input-microphone')).enabled,
      isFalse,
    );
    expect(find.text(PianoCopy.microphoneNot.$1), findsOneWidget);
    expect(_text(t, 'piano-in-use'), PianoCopy.noneInUse.$1);
    expect(_enabled(t, 'piano-start'), isFalse);
    expect(_enabled(t, 'piano-listen'), isTrue);
    expect(_text(t, 'piano-sound'), PianoCopy.soundSynth.$1);
    // Tapping the closed row changes nothing.
    await t.tap(_key('piano-input-microphone'), warnIfMissed: false);
    await _settle(t);
    expect(_text(t, 'piano-in-use'), PianoCopy.noneInUse.$1);
    expect(rig.phone.channel.sessionMode, isNull);
    await _close(t, rig);
  });

  testWidgets('a keyboard run: result, judge, sound; the microphone is shut', (
    t,
  ) async {
    final rig = PianoRig(single());
    await _open(t, rig);
    expect(_text(t, 'piano-in-use'), 'In use now: Microphone');
    rig.phone.port.plug();
    await _settle(t);
    expect(
      _text(t, 'piano-in-use'),
      'In use now: Keyboard with a cable · Test keys',
    );
    expect(_text(t, 'piano-goes-away'), PianoCopy.goesAwayKeyboard.$1);
    await _tap(t, 'piano-start');
    expect(_text(t, 'piano-status'), PianoCopy.freePlaying.$1);
    expect(_key('piano-listen'), findsNothing, reason: 'no sound meanwhile');
    rig.phone.port.press(64, 1000);
    await _settle(t);
    expect(_text(t, 'piano-note-0'), 'E4 ✓');
    rig.phone.port.release(64, 2000);
    await _settle(t);
    await _tap(t, 'piano-stop');
    expect(_key('piano-result'), findsNothing);
    expect(_text(t, 'piano-note-0'), 'E4');

    await _tap(t, 'piano-start');
    _playAll(rig);
    await _settle(t);
    expect(_key('piano-result'), findsOneWidget);
    expect(
      _text(t, 'piano-judged-by'),
      'Judged by: Keyboard with a cable · Test keys',
    );
    expect(find.text('Right keys: 7 of 7'), findsOneWidget);
    expect(find.text(PianoCopy.notJudgedKeyboard.$1), findsOneWidget);
    expect(find.text(PianoCopy.notSaved.$1), findsOneWidget);
    expect(
      find.descendant(
        of: _key('piano-result'),
        matching: find.text(PianoCopy.soundSynth.$1),
      ),
      findsOneWidget,
    );
    expect(rig.phone.channel.sessionMode, isNull);
    await _close(t, rig);
  });

  testWidgets('the keyboard goes: the run ends, no change to the microphone', (
    t,
  ) async {
    final rig = PianoRig(single());
    await _open(t, rig);
    rig.phone.port.appear('a');
    await _settle(t);
    await _tap(t, 'piano-start');
    rig.phone.port
      ..press(64, 1000)
      ..pullCable(2000, 'a');
    await _settle(t);
    expect(_text(t, 'piano-failure'), PianoCopy.keyboardLost.$1);
    expect(_key('piano-result'), findsNothing);
    expect(_text(t, 'piano-in-use'), PianoCopy.noneInUse.$1);
    expect(_enabled(t, 'piano-start'), isFalse);
    // The person changes over, or the keyboard returns.
    rig.phone.port.appear('a');
    await _settle(t);
    expect(_text(t, 'piano-in-use'), contains('Radio keys'));
    await _tap(t, 'piano-input-microphone');
    expect(_text(t, 'piano-in-use'), 'In use now: Microphone');
    expect(_text(t, 'piano-goes-away'), PianoCopy.goesAwayMicrophone.$1);
    await _close(t, rig);
  });

  testWidgets('the click without microphone access: said, and a way on', (
    t,
  ) async {
    final rig = PianoRig(single());
    rig.phone.microphone = PermissionStatus.denied;
    await _open(t, rig);
    rig.phone.port.plug();
    await _settle(t);
    expect(find.text(PianoCopy.noClick.$1), findsOneWidget);
    await _tap(t, 'piano-click');
    expect(find.text(PianoCopy.clickMicrophone.$1), findsOneWidget);
    await _tap(t, 'piano-start');
    expect(_text(t, 'piano-failure'), PianoCopy.noMicrophoneClick.$1);
    await _tap(t, 'piano-click');
    await _tap(t, 'piano-start');
    expect(_text(t, 'piano-status'), PianoCopy.freePlaying.$1);
    await _close(t, rig);
  });

  testWidgets('with the click: count-in, and what is not judged', (t) async {
    final rig = PianoRig(single());
    await _open(t, rig);
    rig.phone.port.plug();
    await _settle(t);
    await _tap(t, 'piano-click');
    await _tap(t, 'piano-start');
    rig.phone.channel.pushRouteChange('ios:BuiltInMic');
    rig.listenTo(100000);
    await _settle(t);
    rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
    await _settle(t);
    rig.listenTo(rig.beatAt(-2) + 1000);
    await _settle(t);
    expect(_text(t, 'piano-status'), 'Get ready: 2');
    rig.listenTo(rig.beatAt(0) + 1000);
    await _settle(t);
    expect(_text(t, 'piano-status'), PianoCopy.playing.$1);
    rig.phone.port
      ..press(64, rig.beatAt(0) + 2000)
      ..release(64, rig.beatAt(1));
    rig.listenTo(rig.beatAt(10));
    await _settle(t);
    expect(find.text('Right keys: 1 of 7'), findsOneWidget);
    expect(_key('piano-timing-not-judged'), findsOneWidget);
    expect(find.textContaining('In time with the click'), findsNothing);
    await _close(t, rig);
  });

  testWidgets('the microphone: its own result, with what it cannot tell', (
    t,
  ) async {
    final rig = PianoRig(single(), keyboard: false)
      ..answers.addAll(const [
        NoteJudgement(PracticeMark.correct),
        NoteJudgement(PracticeMark.differentNote, observedMidi: 66),
        NoteJudgement(
          PracticeMark.couldNotHear,
          reason: HearingReason.tooQuiet,
        ),
      ]);
    await _open(t, rig);
    await _tap(t, 'piano-start');
    await _listenThrough(t, rig);
    expect(rig.asked, 7);
    expect(_text(t, 'piano-judged-by'), 'Judged by: Microphone');
    expect(find.text('Right keys: 5 of 6'), findsOneWidget);
    expect(find.text('Another note heard: 1'), findsOneWidget);
    expect(
      find.text('Heard clearly: 6 of 7. Only these are judged.'),
      findsOneWidget,
    );
    expect(find.text(PianoCopy.heardTip.$1), findsOneWidget);
    expect(find.text(PianoCopy.marks.$1), findsOneWidget);
    expect(find.text(PianoCopy.firstCounts.$1), findsNothing);
    expect(find.text(PianoCopy.notJudgedMicrophone.$1), findsOneWidget);
    expect(_text(t, 'piano-note-1'), 'F4 ◆');
    expect(_text(t, 'piano-note-2'), 'G4 ◯');
    await _close(t, rig);
  });

  testWidgets('no microphone access: said once, listening stays', (t) async {
    final rig = PianoRig(single(), keyboard: false);
    rig.phone.microphone = PermissionStatus.denied;
    await _open(t, rig);
    await _tap(t, 'piano-start');
    expect(_text(t, 'piano-failure'), PianoCopy.noMicrophone.$1);
    await _tap(t, 'piano-settings');
    expect(rig.settingsOpened, 1);
    expect(_enabled(t, 'piano-listen'), isTrue);
    await _close(t, rig);
  });

  testWidgets('no tempo: the page names the key it waits for; skip', (t) async {
    final rig = PianoRig(pianoLesson('pno-s1-m01-07'), keyboard: false);
    await _open(t, rig);
    expect(_text(t, 'piano-mic-how'), PianoCopy.firstCounts.$1);
    await _tap(t, 'piano-start');
    rig.phone.channel.pushRouteChange('ios:BuiltInMic');
    rig.listenTo(100000);
    await _settle(t);
    rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
    await _settle(t);
    Future<void> until(int us) async {
      for (var at = rig.heardUs + 100000; at <= us; at += 100000) {
        rig.listenTo(at);
        await t.pump(const Duration(milliseconds: 1));
        await t.pump(const Duration(milliseconds: 1));
      }
      await _settle(t);
    }

    await until(rig.beatAt(1));
    expect(_text(t, 'piano-waiting'), 'Waiting for this key: C♯4');
    expect(_key('practice-wait-skip'), findsNothing);
    await until(rig.beatAt(9));
    await _tap(t, 'practice-wait-skip');
    await until(rig.beatAt(12));
    expect(_text(t, 'piano-waiting'), 'Waiting for this key: E♭4');
    await _tap(t, 'piano-stop');
    expect(_key('piano-waiting'), findsNothing);
    await _close(t, rig);
  });

  testWidgets('back from the background: the new tempo is the tempo', (
    t,
  ) async {
    final rig = PianoRig(
      pianoLessonWith(
        right: 'C4 D4 E4 F4',
        sequence: 'C4 D4 E4 F4',
        tempo: const {'open': 60, 'target': 120},
      ),
      keyboard: false,
    );
    await _open(t, rig);
    await _tap(t, 'piano-start');
    rig.phone.channel.pushRouteChange('ios:BuiltInMic');
    rig.listenTo(100000);
    await _settle(t);
    final slow = rig.phone.channel.metronome!.framesPerBeat;
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await _settle(t);
    expect(_text(t, 'piano-failure'), PianoCopy.interrupted.$1);
    expect(rig.phone.channel.isRunning, isFalse);
    await _tap(t, 'piano-tempo-120');
    await _tap(t, 'piano-start');
    rig.phone.channel.pushRouteChange('ios:BuiltInMic');
    rig
      ..heardUs = 0
      ..listenTo(100000);
    await _settle(t);
    expect(rig.phone.channel.metronome!.framesPerBeat * 2, slow);
    await _close(t, rig);
    // No click answered here: both waits for it run out (1.2 s).
    await t.pump(const Duration(seconds: 2));
  });

  for (final keys in [true, false]) {
    testWidgets('leaving in the run shuts the microphone (keyboard $keys)', (
      t,
    ) async {
      final rig = PianoRig(single(), keyboard: keys);
      await _open(t, rig);
      if (keys) {
        rig.phone.port.plug();
        await _settle(t);
        await _tap(t, 'piano-click');
      }
      await _tap(t, 'piano-start');
      expect(rig.phone.channel.isRunning, isTrue);
      await _close(t, rig);
      expect(rig.phone.channel.isRunning, isFalse);
    });
  }

  testWidgets('two keyboards with a cable: each has its row', (t) async {
    final rig = PianoRig(single());
    await _open(t, rig);
    rig.phone.port
      ..plug('box', 'Sound box')
      ..plug('kbd', 'Test keys');
    await _settle(t);
    expect(_text(t, 'piano-in-use'), contains('Sound box'));
    await _tap(t, 'piano-input-cable-2');
    expect(_text(t, 'piano-in-use'), contains('Test keys'));
    await _tap(t, 'piano-start');
    expect(_text(t, 'piano-in-use'), contains('Test keys'));
    _playAll(rig);
    await _settle(t);
    expect(_text(t, 'piano-judged-by'), contains('Test keys'));
    // It goes; the other one is there, but the app does not change over.
    rig.phone.port.pullCable(20000000);
    await _settle(t);
    expect(_text(t, 'piano-in-use'), PianoCopy.noneInUse.$1);
    expect(_enabled(t, 'piano-start'), isFalse);
    await _close(t, rig);
  });

  testWidgets('keys together stand together, with their length', (t) async {
    final rig = PianoRig(chords());
    await _open(t, rig);
    final bar = find.ancestor(
      of: _key('piano-note-0'),
      matching: find.byType(Wrap),
    );
    expect(
      [
        for (final e in t.widgetList<Text>(
          find.descendant(of: bar.first, matching: find.byType(Text)),
        ))
          e.data,
      ].join(),
      'C4 + E4 · 2',
    );
    expect(_text(t, 'piano-lengths-key'), PianoCopy.lengthsKey.$1);
    await _close(t, rig);
  });

  // The trial keyboard of the desk has no C3, so these lines are played here.
  group('keys that sound together, one of them not played', () {
    int free(num beat) => ((1 + beat) * 1000000).round();

    Future<PianoRig> ready(WidgetTester t, String id) async {
      final rig = PianoRig(pianoLesson(id));
      await _open(t, rig);
      rig.phone.port.plug();
      await _settle(t);
      return rig;
    }

    /// Every note of the line is right but [missed], and the page says which.
    void expectMarks(WidgetTester t, int notes, {int? missed}) {
      final right = missed == null ? notes : notes - 1;
      expect(find.text('Right keys: $right of $notes'), findsOneWidget);
      expect(find.textContaining('Extra keys'), findsNothing);
      for (var i = 0; i < notes; i++) {
        final note = t.widget<Text>(_key('piano-note-$i'));
        final name = note.data!.split(' ').first;
        expect(note.data, '$name ${i == missed ? '◯' : '✓'}', reason: '$i');
        expect(
          note.semanticsLabel,
          '$name: ${i == missed ? 'not played' : 'right'}',
          reason: '$i',
        );
      }
      expect(_text(t, 'piano-marks'), PianoCopy.marks.$1);
    }

    // C3 held through two bars under a melody; 15 notes, 3 of them bass.
    const held = 'pno-s2-m08-02';

    testWidgets('$held complete: every key is right, the run ends', (t) async {
      final rig = await ready(t, held);
      await _tap(t, 'piano-start');
      _playWritten(rig, free);
      await _settle(t);
      expect(_key('piano-done'), findsNothing, reason: 'ended by itself');
      expectMarks(t, 15);
      await _close(t, rig);
    });

    testWidgets('$held: whichever key is missing, that one is named', (
      t,
    ) async {
      for (var missed = 0; missed < 15; missed++) {
        final rig = await ready(t, held);
        if (missed == 0) expect(_text(t, 'piano-note-0'), 'C3');
        await _tap(t, 'piano-start');
        _playWritten(rig, free, leftOut: {missed});
        await _settle(t);
        // The line is not whole, so it does not end as if it were.
        expect(_key('piano-result'), findsNothing, reason: '$missed');
        await _tap(t, 'piano-done');
        expectMarks(t, 15, missed: missed);
        await _close(t, rig);
      }
    });

    for (final missed in [null, 0]) {
      testWidgets('$held with the click, missing: $missed', (t) async {
        final rig = await ready(t, held);
        await _tap(t, 'piano-click');
        await _tap(t, 'piano-start');
        rig.phone.channel.pushRouteChange('ios:BuiltInMic');
        rig.listenTo(100000);
        await _settle(t);
        rig.phone.channel.pushMetronomeAnchor(PianoRig.anchorUs);
        await _settle(t);
        _playWritten(rig, rig.beatAt, leftOut: {?missed});
        await _settle(t);
        rig.listenTo(rig.beatAt(18));
        await _settle(t);
        expectMarks(t, 15, missed: missed);
        // A key that was not played has no length to be right.
        final n = missed == null ? 15 : 14;
        expect(
          find.text(
            PianoCopy.lengths.$1
                .replaceAll('{v0}', '$n')
                .replaceAll('{v1}', '$n'),
          ),
          findsOneWidget,
        );
        await _close(t, rig);
      });
    }

    // The next lesson: keys pressed at the same moment, C3 + C4 + E4 first;
    // five such chords and three single keys.
    const struck = 'pno-s2-m08-03';
    String together(int n) => 'Pressed together: $n of $n';

    testWidgets('$struck complete: five chords pressed together', (t) async {
      final rig = await ready(t, struck);
      await _tap(t, 'piano-start');
      _playWritten(rig, free);
      await _settle(t);
      final notes = rig.task.schedule(judgeKeyRun).notes.length;
      expectMarks(t, notes);
      expect(find.text(together(5)), findsOneWidget);
      await _close(t, rig);
    });

    testWidgets('$struck: a chord without one key is no chord pressed', (
      t,
    ) async {
      final notes = PianoTask.of(
        pianoLesson(struck),
      )!.schedule(judgeKeyRun).notes;
      final first = [
        for (final (i, n) in notes.indexed)
          if (n.startBeat == 0) i,
      ];
      expect({for (final i in first) notes[i].midi}, {48, 60, 64});
      for (final missed in first) {
        final rig = await ready(t, struck);
        await _tap(t, 'piano-start');
        _playWritten(rig, free, leftOut: {missed});
        await _settle(t);
        expect(_key('piano-result'), findsNothing, reason: '$missed');
        await _tap(t, 'piano-done');
        expectMarks(t, notes.length, missed: missed);
        expect(find.text(together(4)), findsOneWidget, reason: '$missed');
        expect(find.text(together(5)), findsNothing);
        await _close(t, rig);
      }
    });
  });

  // The lessons speak of "bar 3" and "bar 8": the page counts the same bars.
  for (final (id, pickup, last) in [
    ('pno-s2-m08-11', true, 8),
    ('pno-s1-m04-10', false, 8),
    // It opens with a whole bar of rest.
    ('pno-s1-m04-01', false, 4),
  ]) {
    testWidgets('$id: the bars have the numbers of the text', (t) async {
      final rig = PianoRig(pianoLesson(id));
      await _open(t, rig);
      expect(
        find.text(PianoCopy.pickup.$1),
        pickup ? findsOneWidget : findsNothing,
      );
      String bar(int n) => PianoCopy.bar.$1.replaceAll('{v0}', '$n');
      expect(find.text(bar(1)), findsOneWidget);
      expect(find.text(bar(last)), findsOneWidget);
      expect(find.text(bar(last + 1)), findsNothing);
      await _close(t, rig);
    });
  }

  testWidgets('the judge does not load: that is said, nothing is offered', (
    t,
  ) async {
    final rig = PianoRig(single());
    await t.pumpWidget(
      MaterialApp(
        home: PianoTaskScreen(
          task: rig.task,
          loadJudge: () => throw StateError('no library'),
        ),
      ),
    );
    await _settle(t);
    expect(_text(t, 'piano-unavailable'), PianoCopy.unavailable.$1);
    expect(_key('piano-start'), findsNothing);
    rig.phone.keyboard.dispose();
  });

  group('the labels of a result in every language', () {
    for (final tag in supportedLanguageTags) {
      testWidgets(tag, (t) async {
        final messages =
            (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                    as Map<String, dynamic>)['messages']
                as Map<String, dynamic>;
        for (final copy in PianoCopy.all) {
          final text = messages[appMessageIds[copy]] as String?;
          expect(text, isNotNull, reason: copy.$1);
          for (final v in ['{v0}', '{v1}']) {
            expect(text!.contains(v), copy.$1.contains(v), reason: text);
          }
        }
        String of((String, String) copy) =>
            messages[appMessageIds[copy]] as String;
        // Synthesizer and recording are never the same sentence.
        expect(of(PianoCopy.soundSynth), isNot(of(PianoCopy.soundSample)));

        final rig = PianoRig(single());
        await _open(t, rig, language: tag);
        rig.phone.port.plug();
        await _settle(t);
        await _tap(t, 'piano-start');
        _playAll(rig);
        await _settle(t);
        expect(
          // Arabic wraps the name in marks for the reading direction.
          _text(t, 'piano-judged-by').replaceAll(RegExp('[\u2066-\u2069]'), ''),
          of(
            PianoCopy.judgedBy,
          ).replaceAll('{v0}', '${of(PianoCopy.cable)} · Test keys'),
        );
        expect(
          find.descendant(
            of: _key('piano-result'),
            matching: find.text(of(PianoCopy.soundSynth)),
          ),
          findsOneWidget,
        );
        await _close(t, rig);
      });
    }
  });

  test('the real microphone run judges by the value it is given', () {
    final task = PianoTask.of(single())!;
    final line = SingleKeyLine.of(task, task.schedule(judgeKeyRun))!;
    for (final (tuning, cents) in [
      (measuredTuning(-12), -12.0),
      (measuredTuning(40), 40.0),
      (null, 0.0),
    ]) {
      final audio = AudioInputController();
      final session = pianoMicSession(line, task, audio, tuning);
      expect(session.config.tuningOffsetCents, cents);
      session.dispose();
      unawaited(audio.dispose());
    }
  });

  testWidgets('a measured piano: each run gets its value and says so', (
    t,
  ) async {
    final rig = PianoRig(single(), keyboard: false);
    await rig.phone.store.update((p) => p.withPianoTuning(measuredTuning(-12)));
    await _open(t, rig);
    await _tap(t, 'piano-start');
    expect(rig.tunings, [-12]);
    await _listenThrough(t, rig);
    expect(
      _text(t, 'piano-judged-by-tuning'),
      'Judged by the measured pitch of your piano: '
      '−12 cents from standard pitch.',
    );
    // Deleted meanwhile: the next run is judged by standard pitch.
    await rig.phone.store.update((p) => p.withPianoTuning(null));
    rig.heardUs = 0; // a new capture, a new clock
    await _tap(t, 'piano-start');
    expect(rig.tunings, [-12, null]);
    await _listenThrough(t, rig);
    expect(_key('piano-result'), findsOneWidget);
    expect(_key('piano-judged-by-tuning'), findsNothing);
    await _close(t, rig);
  });

  testWidgets('away while the phone is read: the older result stays gone', (
    t,
  ) async {
    final store = HeldProfileStore();
    final rig = PianoRig(single(), keyboard: false)..store = store;
    await _open(t, rig);
    await _tap(t, 'piano-start');
    await _listenThrough(t, rig);
    expect(_key('piano-result'), findsOneWidget);
    store.hold = Completer<void>();
    await _tap(t, 'piano-start');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    store.hold!.complete();
    await _settle(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(t);
    expect(_key('piano-result'), findsNothing);
    expect(_enabled(t, 'piano-start'), isTrue);
    await _close(t, rig);
  });

  testWidgets('the lesson opens the page; ticking it off stays the person\'s', (
    t,
  ) async {
    t.view.physicalSize = const Size(420, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lesson = V1CourseCatalog([single()], course: 'pno').lessons.single;
    await t.pumpWidget(
      MidiKeyboardHost(
        available: false,
        child: MaterialApp(
          theme: ostinatoTheme(),
          home: V1LessonReaderScreen(lesson: lesson, checks: _NoChecks()),
        ),
      ),
    );
    await _settle(t);
    expect(find.text(PianoCopy.banner.$1), findsOneWidget);
    expect(find.text(V1CourseCopy.reasonPiano.$1), findsNothing);
    expect(_key('v1-reader-reference'), findsNothing);
    expect(_key('v1-reader-mark-done'), findsOneWidget);
    await t.tap(_key('v1-reader-piano'));
    await _settle(t);
    await t.pump(const Duration(seconds: 1));
    final page = t.widget<PianoTaskScreen>(find.byType(PianoTaskScreen));
    expect((page.keyboard, page.bluetooth), (null, null));
  });
}

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}
