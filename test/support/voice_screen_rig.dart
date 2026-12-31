import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_session.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_task.dart';
import 'package:ostinato/app/voice/voice_task_screen.dart';
import 'package:ostinato/app/voice/voice_tracker.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

final voiceNoon = DateTime(2026, 12, 23, 12);

/// Every question of the gate has its answer; range D3 to G4.
final voiceReady = VoiceState(
  introVersion: kVoiceIntroVersion,
  adult: true,
  easyOn: voiceDay(voiceNoon),
  speakingPitch: 55,
  low: 50,
  high: 67,
  lowOn: '2026-12-10',
  highOn: '2026-12-11',
);

/// The same answers with a voice wholly under E3: every note of it is of a class
/// the reader is proven for, so tests of the comparison start from it.
final voiceDeep = voiceReady.copyWith(speakingPitch: 41, low: 36, high: 51);

V1Lesson voiceLesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/voc/$id.json').readAsStringSync()),
);

/// The voice screen of one lesson, kept in memory, on a fake microphone.
final class VoiceScreenRig {
  VoiceScreenRig(
    String id, {
    VoiceState? state,
    bool signals = true,
    VoiceTask? task,
  }) : kept = state ?? voiceReady {
    task ??= VoiceTask.of(voiceLesson(id), random: math.Random(1))!;
    session = VoiceSession(
      task: task,
      update: (change) async => kept = change(kept),
      accountAdult: () async => null,
      stopSignalsPassed: signals,
      tracker: VoiceTracker(source: source),
      clock: () => now,
    );
    screen = VoiceTaskScreen(
      task: task,
      stopSignalsPassed: signals,
      session: session,
      port: (_) => null,
    );
  }

  final source = FakeAudioSource();
  VoiceState kept;
  DateTime now = voiceNoon;
  late final VoiceSession session;
  late final VoiceTaskScreen screen;
}
