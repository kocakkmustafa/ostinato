import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/practice/loop/metronome.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/voice/voice_backing.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_key.dart';
import 'package:ostinato/app/voice/voice_session.dart';
import 'package:ostinato/app/voice/voice_task.dart';
import 'package:ostinato/app/voice/voice_tone.dart';
import 'package:ostinato/app/voice/voice_tracker.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/voice_screen_rig.dart';

/// O2-158: the second sound (microphone off) and the click.
const _drones = [
  'voc-s2-m05-01',
  'voc-s2-m06-04',
  'voc-s3-m12-02',
  'voc-s4-m18-01',
];
final _with = [
  ..._drones,
  for (var i = 2; i <= 16; i++) 'voc-s4-m18-${'$i'.padLeft(2, '0')}',
];

final class _Port implements ReferencePlaybackPort {
  final lease = PracticeAudioLease(port: FakePracticeAudioPort());
  final staged = <Float32List>[];
  var _next = Completer<void>();

  /// The next clip is on its way to the speaker.
  Future<void> get opened => _next.future;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async {
    staged.add(samples);
    return 'ref-${staged.length}';
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) async {
    final t = (await lease.acquire(
      PracticeAudioSide.output,
      context: lease.captureContext(),
      assetId: assetId,
    )).ticket;
    _next.complete();
    _next = Completer<void>();
    return t;
  }

  @override
  Future<void> release(PracticeAudioTicket ticket) async =>
      lease.release(ticket);
}

/// The app's own microphone path on a fake channel.
final class _Mic {
  _Mic() {
    source = AudioInputController(
      channel: channel,
      requestMicrophonePermission: () async => PermissionStatus.granted,
    );
    tracker = VoiceTracker(source: source);
  }

  final channel = FakeAudioCaptureChannel();
  late final AudioInputController source;
  late final VoiceTracker tracker;
  int _us = 1000000;

  /// The time of the next chunk.
  int get us => _us;

  Future<void> hear(List<double> pcm) async {
    for (var i = 0; i + 4410 <= pcm.length; i += 4410) {
      channel.pushChunk(
        pcm.sublist(i, i + 4410),
        sampleRate: 44100,
        tNativeUs: _us,
      );
      _us += 100000;
      await pumpEventQueue();
    }
  }

  Future<void> start({VoiceTrackerClick? click}) async {
    await pumpEventQueue();
    await tracker.start(countIn: 2, length: 1, click: click);
    channel.pushRouteChange('android:TYPE_BUILTIN_MIC');
    await pumpEventQueue();
  }

  Future<void> dispose() async {
    tracker.dispose();
    await source.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  group('the second sound', () {
    test('stands where a lesson speaks of one', () {
      expect(
        [
          for (final f in Directory(
            'content/v1/voc',
          ).listSync().whereType<File>())
            if (f.path.endsWith('.json'))
              if (f.uri.pathSegments.last.split('.').first case final id
                  when VoiceBacking.of(id) != null)
                id,
        ]..sort(),
        [..._with]..sort(),
      );
    });

    test('has the bars of the line, and notes a phone can play', () {
      for (final id in _with) {
        final score = VoiceTask.of(voiceLesson(id))!.items.single;
        final b = VoiceBacking.of(id)!;
        expect(b.drone, _drones.contains(id), reason: id);
        if (b.secondScore case final second?) {
          expect(second.beatsPerBar, score.beatsPerBar, reason: id);
          final bars = second.totalBeats / second.beatsPerBar;
          expect(bars, bars.roundToDouble(), reason: id);
          expect(second.totalBeats, score.totalBeats, reason: id);
        }
        for (final doMidi in [45, 52, 60, 67]) {
          final notes = [
            for (final e in score.events) doMidi + degreeSemitones(e),
          ];
          final parts = b.parts(
            score,
            doMidi: doMidi,
            notes: notes,
            bpm: 60,
            own: true,
          );
          final lead = b.lead(score, 60);
          for (final p in parts) {
            expect(p.midi, inInclusiveRange(33, 88), reason: '$id $doMidi');
            expect(p.seconds, greaterThan(0), reason: id);
            expect(
              p.at + p.seconds,
              lessThanOrEqualTo(lead + score.totalBeats + 1e-6),
              reason: id,
            );
          }
          // Something sounds from the start to the end of the line.
          expect(parts.map((p) => p.at).reduce(math.min), 0, reason: id);
        }
      }
    });

    test('the chords are those of the lesson, or fit both voices', () {
      List<int> of(String id) => VoiceBacking.of(
        id,
      )!.chordRoots(VoiceTask.of(voiceLesson(id))!.items.single);
      expect(of('voc-s4-m18-12'), [1, 6, 4, 5, 1, 4, 5, 1]);
      expect(of('voc-s4-m18-14'), [
        for (final root in [1, 4, 5, 1, 6, 4, 5, 1]) ...[root, root],
      ]);
      // Every note that is sung over them belongs to the chord.
      const triads = {
        1: {0, 4, 7},
        4: {5, 9, 0},
        5: {7, 11, 2},
        6: {9, 0, 4},
      };
      for (final id in ['voc-s4-m18-14', 'voc-s4-m18-15']) {
        final roots = of(id);
        for (final e in VoiceTask.of(voiceLesson(id))!.items.single.events) {
          expect(
            triads[roots[e.startBeat ~/ 4]],
            contains(degreeSemitones(e) % 12),
            reason: '$id ${e.startBeat}',
          );
        }
      }
      expect(of('voc-s4-m18-10'), everyElement(1));
      expect(of('voc-s4-m18-02'), isEmpty);
      for (final id in _with) {
        final roots = of(id);
        if (roots.isEmpty) continue;
        // Home at the start and at the end.
        expect([roots.first, roots.last], [1, 1], reason: id);
      }
    });

    test('the last notes of the octave lesson are an octave away', () {
      final b = VoiceBacking.of('voc-s4-m18-03')!;
      List<int> steps(int d) => [for (final n in b.secondNotes(d)) n.midi - d];
      expect(steps(55), [0, 4, 7, 17, 14, 12]);
      expect(steps(62), [0, 4, 7, -7, -10, -12]);
    });

    test(
      'sung with the microphone off; the task ends with the sound',
      () async {
        for (final id in ['voc-s4-m18-02', 'voc-s4-m18-04']) {
          final rig = VoiceScreenRig(id), port = _Port();
          final s = rig.session;
          await s.load();
          final opened = port.opened;
          final done = s.singWithSecond(port);
          await opened;
          await done;
          expect(s.singing, isTrue);
          expect(s.withSecond, isTrue);
          expect(s.tracker.isActive, isFalse);
          final lead = s.backing!.lead(s.score!, s.bpm);
          expect(s.secondNow, closeTo(-lead, 1e-6));
          rig.now = rig.now.add(const Duration(seconds: 10));
          expect(s.secondNow, closeTo(10 - lead, 1e-6));
          expect(
            port.staged.single.length / kReferenceSampleRate,
            closeTo(lead + s.length!, .5),
          );
          await s.listen.stop();
          await pumpEventQueue();
          expect(s.singing, isFalse);
          expect(s.asking, isTrue);
          expect(s.secondNow, isNull);
          expect(s.total, isNull);
          expect(rig.kept.runningCounted, isTrue);
          expect(rig.kept.blockSeconds, 10);
          s.dispose();
        }
      },
    );

    test('listening to both parts opens no task', () async {
      final rig = VoiceScreenRig('voc-s4-m18-08'), port = _Port();
      await rig.session.load();
      await rig.session.hearBoth(port);
      expect(rig.session.listen.state, ReferenceListenState.playing);
      expect(rig.session.singing, isFalse);
      expect(rig.session.secondNow, isNull);
      await rig.session.listen.stop();
      expect(rig.session.asking, isFalse);
      rig.session.dispose();
    });

    test('no speaker: the task stays open for the stop button', () async {
      final rig = VoiceScreenRig('voc-s4-m18-04');
      await rig.session.load();
      await rig.session.singWithSecond(null);
      expect(rig.session.listen.state, ReferenceListenState.unavailable);
      expect(rig.session.singing, isTrue);
      await rig.session.finish(whole: false);
      expect(rig.session.asking, isTrue);
      rig.session.dispose();
    });
  });

  group('the click', () {
    test('counts the beats the lesson counts', () {
      VoiceSession of(String id) => VoiceScreenRig(id).session;
      final round = of('voc-s4-m18-11');
      expect(round.tempo, 50);
      expect(round.bpm, 75);
      expect(round.click, (bpm: 50.0, perBar: 2));
      expect(of('voc-s4-m18-04').click, (bpm: 70.0, perBar: 4));
      // No tempo in the lesson, no click.
      expect(of('voc-s4-m18-12').click, isNull);
      expect((of('voc-s4-m18-04')..setClick(false)).click, isNull);
    });

    test('no sample gets longer than the phone can play', () async {
      for (final id in _with) {
        final s = VoiceScreenRig(id).session;
        await s.load();
        while (s.canSlower) {
          s.changeTempo(-5);
        }
        final longest = [
          s.length! + s.countIn,
          if (s.backing case final b?) s.length! + b.lead(s.score!, s.bpm),
        ].reduce(math.max);
        expect(longest + .25, lessThanOrEqualTo(kMaxStagedSeconds), reason: id);
        // The slower tempo that the lessons name is always there.
        expect(s.tempo, lessThanOrEqualTo(55), reason: id);
        s.dispose();
      }
    });

    test('in the sample: one at every beat, the first of a bar louder', () {
      const tone = (at: 0.0, midi: 57.0, seconds: 2.0);
      final parts = voiceParts([tone]);
      final plain = renderVoiceMix(parts, sampleRate: 44100);
      final mixed = renderVoiceMix(
        parts,
        sampleRate: 44100,
        clicks: (beat: .5, perBar: 2, until: 2),
      );
      double power(double at) {
        var sum = 0.0;
        for (var i = 0; i < 400; i++) {
          final n = (at * 44100).round() + i;
          sum += math.pow(mixed[n] - plain[n], 2);
        }
        return sum;
      }

      for (final at in [0.0, .5, 1.0, 1.5]) {
        expect(power(at), greaterThan(0), reason: '$at');
        expect(power(at + .2), 0, reason: '$at');
      }
      expect(power(0), greaterThan(power(.5) * 1.2));
      expect(mixed.every((v) => v.abs() <= 1), isTrue);
    });

    test('does not change what is read of a voice', () {
      final notes = [57, 60, 64];
      final tones = <VoiceTone>[
        for (final (i, n) in notes.indexed)
          (at: i * 1.0, midi: n.toDouble(), seconds: .95),
      ];
      final voice = renderVoiceTones(tones, sampleRate: 44100);
      final clicks = MetronomeClicks.forSampleRate(44100);

      Future<List<VoicePoint>> read(double loud) async {
        final mic = _Mic();
        final pcm = [
          ...List.filled(2 * 44100, 0.0),
          ...voice.map((v) => v * .5),
          ...List.filled(44100, 0.0),
        ];
        for (var beat = 0; loud > 0 && beat < 10; beat++) {
          final shape = beat % 4 == 0 ? clicks.accent : clicks.beat;
          for (var i = 0; i < shape.length; i++) {
            final n = beat * 22050 + i;
            if (n < pcm.length) pcm[n] += loud * shape[i];
          }
        }
        await pumpEventQueue();
        await mic.tracker.start(countIn: 2, length: 3);
        mic.channel.pushRouteChange('android:TYPE_BUILTIN_MIC');
        await pumpEventQueue();
        await mic.hear(pcm);
        final curve = mic.tracker.curve;
        await mic.dispose();
        return curve;
      }

      return () async {
        final alone = await read(0), beside = await read(.2);
        for (final (i, n) in notes.indexed) {
          double middle(List<VoicePoint> c) => voiceMedian([
            for (final p in c)
              if (p.at > i + .15 && p.at < i + .85) ?p.midi,
          ]);
          expect(middle(alone), closeTo(n, .1));
          // Three cents.
          expect(middle(beside), closeTo(middle(alone), .03));
        }
      }();
    });

    test('the line starts where the first click is heard', () async {
      final mic = _Mic();
      await mic.start(click: (bpm: 60, perBar: 4));
      expect(mic.channel.sessionMode, AudioSessionMode.playAndRecord);
      await mic.hear(List.filled(4410 * 3, 0.0));
      expect(mic.channel.metronome!.beatsPerBar, 4);
      expect(mic.channel.metronome!.framesPerBeat, 44100);
      expect(mic.tracker.phase, VoicePhase.starting);
      final first = mic.us + 50000;
      mic.channel.pushMetronomeAnchor(first - 9000, outputLatencyUs: 9000);
      await pumpEventQueue();
      await mic.hear(List.filled(4410, 0.0));
      expect(mic.tracker.phase, VoicePhase.countIn);
      expect(mic.tracker.now, closeTo(-1.95, 1e-3));
      await mic.hear([
        ...List.filled((1.95 * 44100).round(), 0.0),
        ...renderVoiceTones([(at: 0, midi: 57, seconds: 1)], sampleRate: 44100),
        ...List.filled(44100, 0.0),
      ]);
      expect(mic.tracker.phase, VoicePhase.finished);
      final sung = [
        for (final p in mic.tracker.curve)
          if (p.at > .2 && p.at < .8) p.midi!,
      ];
      expect(sung.length, greaterThan(20));
      expect(voiceMedian(sung), closeTo(57, .1));
      expect(mic.channel.metronome, isNull);
      await mic.dispose();
    });

    test('a click that cannot start leaves the line as it was', () async {
      final mic = _Mic()..channel.failNextMetronome = true;
      await mic.start(click: (bpm: 60, perBar: 4));
      await mic.hear(List.filled(4410 * 25, 0.0));
      expect(mic.channel.metronome, isNull);
      expect(mic.tracker.phase, VoicePhase.singing);
      await mic.dispose();
    });

    test('without a click the phone only records', () async {
      final mic = _Mic();
      await mic.start();
      expect(mic.channel.sessionMode, AudioSessionMode.recordOnly);
      await mic.dispose();
    });
  });
}
