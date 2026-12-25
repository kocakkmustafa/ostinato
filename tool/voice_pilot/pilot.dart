// O2-157: the recordings through the pitch line of the app; not part of the
// app and no part of the test suite. Started by `tool/desk/desk.py voice`.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_tracker.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

const _countIn = 1.0;

const _conditions = {
  'clean': PhoneChannelConfig(),
  'phone': PhoneChannelConfig(
    name: 'phone',
    lowCutHz: 120,
    agc: true,
    noise: ChannelNoise.pink,
    snrDb: 25,
  ),
};

/// The curve the app would draw of [voice], after one second of room.
Future<List<VoicePoint>> _curve(List<double> voice, int rate) async {
  final source = FakeAudioSource();
  final tracker = VoiceTracker(source: source);
  await tracker.start(countIn: _countIn);
  await Future<void>.delayed(Duration.zero);
  final step = rate ~/ 10;
  for (var i = 0; i < voice.length; i += step) {
    source.pushChunk(
      voice.sublist(i, math.min(i + step, voice.length)),
      sampleRate: rate,
    );
    await Future<void>.delayed(Duration.zero);
    expect(tracker.isActive, isTrue, reason: '$i ${tracker.phase}');
  }
  final curve = tracker.curve;
  await tracker.stop();
  tracker.dispose();
  return curve;
}

double? _median(List<double> v) =>
    v.isEmpty ? null : (v..sort())[v.length ~/ 2];

double _midi(double hz) => 69 + 12 * math.log(hz / 440) / math.ln2;

void main() {
  final data = Platform.environment['O2157_DATA']!;
  final out = File(Platform.environment['O2157_OUT']!);
  final only = int.tryParse(Platform.environment['O2157_TRACKS'] ?? '');

  test('pilot', () async {
    out.writeAsStringSync('');
    void row(Map<String, Object?> r) =>
        out.writeAsStringSync('${jsonEncode(r)}\n', mode: FileMode.append);
    final tracks =
        (jsonDecode(File('$data/tracks.json').readAsStringSync()) as List)
            .cast<Map<String, dynamic>>();
    for (final t in only == null ? tracks : tracks.take(only)) {
      final rate = t['rate'] as int;
      final bytes = File('$data/${t['id']}.f32').readAsBytesSync();
      final dry = [
        ...List.filled((_countIn * rate).round(), 0.0),
        ...Float32List.sublistView(bytes),
      ];
      final f0 = [
        for (final p in t['f0'] as List)
          (at: (p[0] as num).toDouble(), hz: (p[1] as num).toDouble()),
      ];
      for (final MapEntry(key: name, value: config) in _conditions.entries) {
        final heardVoice = PhoneChannel.apply(dry, rate, config, seed: 157);
        final curve = await _curve(heardVoice, rate);
        for (final (i, n) in (t['notes'] as List).indexed) {
          final at = (n[0] as num).toDouble();
          final seconds = (n[2] as num).toDouble();
          // The window of judgeVoice: _judge in voice_judge.dart.
          final length = math.min(seconds, kVoiceLongestNote);
          final from = at + math.min(length * .25, .2);
          final to = at + length * .9;
          final ref = [
            for (final p in f0)
              if (p.at >= from && p.at < to) p.hz,
          ];
          final voiced = [
            for (final hz in ref)
              if (hz > 0) _midi(hz),
          ];
          final ours = [
            for (final p in curve)
              if (p.at >= from && p.at < to) p.midi,
          ];
          final clear = ours.nonNulls.toList();
          row({
            'kind': 'note',
            'condition': name,
            'track': t['id'],
            'singer': t['singer'],
            'note': i,
            'seconds': seconds,
            'refVoiced': ref.isEmpty ? 0 : voiced.length / ref.length,
            'ref': _median(voiced),
            'all': ours.length,
            'heard': clear.length,
            'ours': _median(clear),
          });
        }
      }
    }
    // No voice at all: 20 seconds each, read as notes of half a second.
    for (final noise in ChannelNoise.values) {
      for (final level in [-50, -35, -20]) {
        final x = noise == ChannelNoise.none
            ? Float64List(44100 * 20)
            : PhoneChannel.generateNoise(noise, 44100 * 20, 44100, 157);
        var power = 0.0;
        for (final v in x) {
          power += v * v;
        }
        final rms = math.sqrt(power / x.length);
        final gain = rms == 0 ? 0 : math.pow(10, level / 20) / rms;
        final curve = await _curve([
          for (final v in x) (v * gain).clamp(-1.0, 1.0),
        ], 44100);
        var judged = 0;
        for (var at = 0.0; at < 18.5; at += .5) {
          final ours = [
            for (final p in curve)
              if (p.at >= at + .125 && p.at < at + .45) p.midi,
          ];
          final clear = ours.nonNulls.length;
          if (clear >= 2 && clear >= ours.length / 3) judged++;
        }
        row({
          'kind': 'noise',
          'noise': noise.name,
          'level': level,
          'judged': judged,
          'notes': 37,
        });
      }
    }
  }, timeout: Timeout.none);
}
