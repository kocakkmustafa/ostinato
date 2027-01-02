// One clapping run through the app's own path: PracticeSessionController, its
// capture buffer and click filter, judgeNote, the timing reference and the
// pass rule. Only the microphone and the metronome output are replaced.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/metronome.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_rhythm.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:permission_handler/permission_handler.dart';

import 'sounds.dart';

const _chunk = 4800, _anchorUs = 1000000, _countIn = 4;

/// One sound the microphone hears, [offsetMs] after beat [beat].
typedef Played = ({double beat, double offsetMs, Hit hit});

class _Probe extends AudioEnvironmentProbe {
  const _Probe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

final class Room {
  const Room({this.noiseDb = -50, this.clickDb = -20, this.hitDb = -12});

  /// RMS of the pink room noise, peak of the click and of each hit (dBFS).
  /// [clickDb] null: the click does not reach the microphone.
  final num noiseDb, hitDb;
  final num? clickDb;
}

Float64List _microphone(
  PracticeScore score,
  int bpm,
  List<Played> played,
  Room room,
) {
  final plan = MetronomePlan(bpm: bpm, sampleRate: rate);
  final anchor = _anchorUs * rate ~/ 1000000;
  int beatFrame(double beat) =>
      anchor + ((_countIn + beat) * plan.framesPerBeat).round();
  final length = beatFrame(score.totalBeats + 3);
  final out = roomNoise(length, room.noiseDb);
  final clickDb = room.clickDb;
  if (clickDb != null) {
    final clicks = ClickTrackRenderer(
      plan,
      MetronomeClicks.forSampleRate(rate),
    ).render(0, length - anchor);
    final peak = clicks.fold<double>(0, (m, v) => math.max(m, v.abs()));
    final scale = gain(clickDb) / peak;
    for (var i = 0; i < clicks.length; i++) {
      out[anchor + i] += clicks[i] * scale;
    }
  }
  final level = gain(room.hitDb);
  for (final p in played) {
    final at =
        beatFrame(p.beat) + (p.offsetMs * rate / 1000).round() - p.hit.attack;
    for (var i = 0; i < p.hit.samples.length; i++) {
      if (at + i >= 0 && at + i < length) {
        out[at + i] += p.hit.samples[i] * level;
      }
    }
  }
  for (var i = 0; i < length; i++) {
    out[i] = out[i].clamp(-1.0, 1.0);
  }
  return out;
}

final class Run {
  const Run(this.outcomes, this.summary);
  final List<NoteOutcome> outcomes;
  final PracticeRunSummary summary;
  bool heard(NoteOutcome o) => o.mark != PracticeMark.couldNotHear;
}

Future<Run> run(
  String sequence,
  List<Played> played, {
  int bpm = 60,
  int level = 1,
  Room room = const Room(),
}) async {
  // A test run is the only caller of this harness.
  // ignore: invalid_use_of_visible_for_testing_member
  resetAudioCaptureCoordinatorForTest();
  final channel = FakeAudioCaptureChannel();
  final audio = AudioInputController(
    channel: channel,
    requestMicrophonePermission: () async => PermissionStatus.granted,
    pcmDeliveryTimeout: const Duration(minutes: 5),
  );
  var localUs = 0;
  final score = PracticeScore.parse(sequence);
  final controller = PracticeSessionController(
    score: score,
    tempo: PracticeTempo(openBpm: bpm, targetBpm: bpm),
    audio: audio,
    analyzer: (r) async => judgeNote(r),
    localClockUs: () => localUs,
    criteria: PassCriteria(
      minAccuracy: RhythmTiming.onTimeRatio[level]!,
      onTimeMs: RhythmTiming.onTimeWindowMs[level],
    ),
    environment: const _Probe(),
  );
  final data = _microphone(score, bpm, played, room);
  await controller.start();
  channel.pushRouteChange('ios:BuiltInMic');
  await pumpEventQueue();
  for (var i = 0; (i + 1) * _chunk <= data.length; i++) {
    final t = i * _chunk * 1000000 ~/ rate;
    channel.pushChunk(
      data.sublist(i * _chunk, (i + 1) * _chunk),
      sampleRate: rate,
      tNativeUs: t,
    );
    localUs = t + 100000;
    await pumpEventQueue(times: 2);
    if (i == 0) {
      channel.pushMetronomeAnchor(_anchorUs, outputLatencyUs: 0);
      await pumpEventQueue();
    }
    controller.tick();
    await pumpEventQueue(times: 2);
    if (controller.phase == PracticePhase.finished) break;
  }
  if (controller.phase != PracticePhase.finished) {
    throw StateError('run did not finish: ${controller.phase}');
  }
  final result = Run(List.of(controller.outcomes), controller.summary!);
  controller.dispose();
  await audio.dispose();
  return result;
}
