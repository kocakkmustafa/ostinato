import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show Key;
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/piano/piano_key_run.dart';
import 'package:ostinato/app/piano/piano_line_maker.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_task_screen.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'fake_midi_bluetooth.dart';
import 'rust_host_library.dart';

/// [passText] gives it a pass rule in words, as the level tests have one.
V1Lesson pianoLesson(String id, {String? passText}) {
  final json =
      jsonDecode(File('content/v1/pno/$id.json').readAsStringSync())
          as Map<String, dynamic>;
  if (passText != null) {
    final practice = json['practice'] as Map<String, dynamic>;
    practice['pass'] = {
      ...practice['pass'] as Map<String, dynamic>,
      'text': {'en': passText, 'tr': passText},
    };
  }
  return V1Lesson.fromJson(json);
}

/// A made lead sheet of `pno-s3-m13-11`.
PianoTask pianoSheet(int seed) {
  final lesson = pianoLesson('pno-s3-m13-11');
  final line = makePianoLine(lesson.practice.line!, math.Random(seed));
  return PianoTask.of(
    lesson.forMadeLine(hands: line.hands, sequence: line.sequence),
    notation: line.notation,
  )!;
}

/// A lesson that is not in the course, from one that is.
V1Lesson pianoLessonWith({
  String? right,
  String? left,
  String? sequence,
  List<String> steps = const ['A6'],
  Map<String, int>? tempo = const {'open': 60, 'target': 60},
}) {
  final json =
      jsonDecode(File('content/v1/pno/pno-s1-m02-02.json').readAsStringSync())
          as Map<String, dynamic>;
  final practice = json['practice'] as Map<String, dynamic>;
  practice['hands'] = {'right': ?right, 'left': ?left};
  practice['sequence'] = sequence;
  practice['engineSteps'] = steps;
  practice['tempo'] = tempo;
  return V1Lesson.fromJson(json);
}

/// The real judge: `rust/src/practice/key_judge.rs` through the bridge.
Future<void> loadHostKeyJudge() => RustLib.init(
  externalLibrary: ExternalLibrary.open(rustHostLibraryPath('ostinato_native')),
);

/// The piano page of one lesson: the real judge, a keyboard, a radio and a
/// microphone that are stand-ins.
final class PianoRig {
  PianoRig(
    V1Lesson lesson, {
    bool keyboard = true,
    bool bluetooth = true,
    List<String> outputs = const ['Speaker'],
    this.test,
    this.reading,
    this.key,
    PianoTask? task,
  }) : task = task ?? PianoTask.of(lesson)!,
       offered = keyboard,
       phone = MidiScreenRig(bluetooth: bluetooth, outputs: outputs);

  final PianoTask task;
  final bool offered;

  /// The page as one try at a part of a level test.
  final PianoTestTry? test;

  /// The page as one of several new lines.
  final PianoReading? reading;
  final Key? key;
  final MidiScreenRig phone;

  static const anchorUs = 500000;
  int heardUs = 0;

  /// What the microphone judge answers, note by note; then "right".
  final answers = <NoteJudgement>[];
  int asked = 0;
  int settingsOpened = 0;
  AudioInputController? audio;

  AudioInputController createAudio() => audio = phone.createAudio();

  /// Set before the first use of [screen].
  SetupProfileStore? store;

  late final PianoTaskScreen screen = PianoTaskScreen(
    key: key,
    task: task,
    reading: reading,
    keyboard: offered ? phone.keyboard : null,
    bluetooth: offered ? phone.bluetooth : null,
    store: store ?? phone.store,
    environment: phone.environment,
    createAudio: createAudio,
    loadJudge: () async {},
    port: (_) => null,
    test: test,
    openSettings: () async {
      settingsOpened++;
      return true;
    },
    micSession: (line, task, audio, tuning) {
      tunings.add(tuning?.cents);
      return _session(line, task, audio);
    },
  );

  /// The offset each microphone session was made with; null = standard pitch.
  final tunings = <double?>[];

  PracticeSessionController _session(
    SingleKeyLine line,
    PianoTask task,
    AudioInputController audio,
  ) => PracticeSessionController(
    score: line.score,
    tempo: PracticeTempo(
      openBpm: task.tempo?.open ?? 60,
      targetBpm: task.tempo?.target ?? 60,
    ),
    audio: audio,
    freeTempo: task.tempo == null,
    environment: phone.environment,
    localClockUs: () => heardUs,
    analyzer: (_) async {
      final i = asked++;
      return i < answers.length
          ? answers[i]
          : const NoteJudgement(PracticeMark.correct);
    },
  );

  late final PianoKeyRun run = PianoKeyRun(
    task: task,
    keyboard: phone.keyboard,
    audio: createAudio(),
    store: phone.store,
    judge: judgeKeyRun,
    environment: phone.environment,
    anchorTimeout: const Duration(minutes: 1),
  );

  /// Unbroken silence from the microphone up to [us].
  void listenTo(int us) {
    phone.channel.pushChunk(
      Float64List(((us - heardUs) * 48 / 1000).round()),
      sampleRate: 48000,
      tNativeUs: heardUs,
    );
    heardUs = us;
  }

  /// When a beat of the line sounds at 60 BPM: one bar of four before it.
  int beatAt(num beat) => anchorUs + ((4 + beat) * 1000000).round();
}
