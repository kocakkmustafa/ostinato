// OST-009 (B) — sentetik tel + PhoneChannel + OpenSLR 28 (AIR telefon RIR)
// AKORT corpus'u. Ürün yolunda akort doğruluğunu bilinen f0'ya karşı ölçmek
// için (E45 türü, ama düzenekte): her olayın doğruluk değeri sentetik telin
// dinlenme anındaki f0'sudur (`SyntheticString`: glide ve ikinci polarizasyon
// BİLEREK açık — gerçek tel sapmaları; doğruluk değeri bunlardan bağımsız).
//
// Hücreler: 2 telefon yolu × 3 ortam (O1 sessiz oda, O2 olağan ev, O3 gürültülü)
// × 3 alış; alış başına 18 olay (6 açık tel × {0, +10, −10} c, karışık sıra).
// Ses ve manifest DEPO DIŞINA (`<out>`) yazılır; hiçbiri depoya girmez:
//
//   dart run tool/ost009/synth_corpus.dart <ir-dizini> <çıktı dizini (depo dışı)>
//
// IR'lar OpenSLR 28 (Apache-2.0) `air_type1_air_phone_*_hhp.wav` (16 kHz,
// iki kanal → mono ortalama, 44,1 kHz'e doğrusal aradeğerleme, ≤ 1,5 sn).
// Üretim deterministiktir (sabit tohumlar).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio_fixture_io.dart';
import 'reference_tones.dart' show wav16Bytes;
import 'sha256.dart';

const int _sr = 44100;
const List<int> _strings = [40, 45, 50, 55, 59, 64];

/// Sarılı teller daha az, düz teller daha çok sert (inharmonicity B).
const List<double> _stringB = [5e-5, 5e-5, 5e-5, 5e-5, 2.5e-4, 2.5e-4];
const List<double> _offsets = [0, 10, -10];
const double _leadS = 5;
const double _slotS = 4;
const int _ringMs = 3000;
const int _reps = 3;

final class _Env {
  const _Env(this.name, this.rirs, this.noise, this.snrDb, this.d2rDb);
  final String name;
  final List<String> rirs;
  final ChannelNoise noise;
  final double snrDb, d2rDb;
}

const List<_Env> _envs = [
  _Env('O1', ['office', 'meeting'], ChannelNoise.white, 40, 8),
  _Env('O2', ['kitchen', 'lecture'], ChannelNoise.hum, 25, 4),
  _Env('O3', ['corridor', 'bathroom'], ChannelNoise.pink, 6, 0),
];

final class _Dev {
  const _Dev(this.name, this.lowCutHz, this.agc);
  final String name;
  final double? lowCutHz;
  final bool agc;
}

/// PC-A: ham yol (AGC yok, hafif alçak kesim); PC-B: AGC + 100 Hz alçak kesim.
const List<_Dev> _devs = [_Dev('PC-A', 30, false), _Dev('PC-B', 100, true)];

List<double> _resample(List<double> x, int from, int to) {
  final n = (x.length * to / from).floor();
  final y = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final pos = i * from / to;
    final j = pos.floor();
    final f = pos - j;
    final a = x[math.min(j, x.length - 1)];
    final b = x[math.min(j + 1, x.length - 1)];
    y[i] = a + (b - a) * f;
  }
  return y;
}

List<double> _loadIr(String dir, String room) {
  final wav = PcmWav.readFile('$dir/air_type1_air_phone_${room}_hhp.wav');
  var ir = _resample(wav.toMono(), wav.sampleRate, _sr);
  final keep = (1.5 * _sr).round();
  if (ir.length > keep) ir = ir.sublist(0, keep);
  return ir;
}

double _hz(int midi, double cents) =>
    440 * math.pow(2, (midi - 69) / 12 + cents / 1200).toDouble();

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln(
      'kullanım: dart run tool/ost009/synth_corpus.dart <ir-dizini> <çıktı dizini (depo dışı)>',
    );
    exitCode = 64;
    return;
  }
  final irDir = args[0];
  final out = Directory(args[1]).absolute;
  final repo = Directory.current.absolute.path;
  if (out.path == repo || out.path.startsWith('$repo/')) {
    stderr.writeln('çıktı dizini depo DIŞINDA olmalı: ${out.path}');
    exitCode = 64;
    return;
  }
  out.createSync(recursive: true);
  final irCache = <String, List<double>>{};
  final recordings = <Map<String, Object?>>[];
  final receipt = <Map<String, Object?>>[];
  for (var di = 0; di < _devs.length; di++) {
    for (var ei = 0; ei < _envs.length; ei++) {
      for (var rep = 0; rep < _reps; rep++) {
        final dev = _devs[di], env = _envs[ei];
        final room = env.rirs[rep % 2];
        final ir = irCache.putIfAbsent(room, () => _loadIr(irDir, room));
        final base = 1000 * di + 100 * ei + 10 * rep;
        // 18 olay: karışık sıra, sabit tohum.
        final plan = <({int s, double off})>[
          for (var s = 0; s < _strings.length; s++)
            for (final off in _offsets) (s: s, off: off),
        ]..shuffle(math.Random(base + 7));
        final total = ((_leadS + plan.length * _slotS) * _sr).round();
        final dry = Float64List(total);
        final events = <Map<String, Object?>>[];
        for (var k = 0; k < plan.length; k++) {
          final p = plan[k];
          final pluck = SyntheticString.pluck(
            f0Hz: _hz(_strings[p.s], p.off),
            sampleRate: _sr,
            seconds: _slotS,
            inharmonicityB: _stringB[p.s],
            glideCents: 3,
            polarizationDetuneCents: 2,
            polarizationLevel: 0.25,
            seed: base + k,
          );
          final at = ((_leadS + k * _slotS) * _sr).round();
          dry.setRange(at, at + pluck.length, pluck);
          events.add({
            'id': 'a$k',
            'type': 'akort',
            'targetMidi': _strings[p.s],
            'string': p.s,
            'refCents': p.off,
            'refOnsetMs': (_leadS + k * _slotS) * 1000,
            'ringMs': _ringMs,
            'refMethod': 'bilinen f0 (sentetik tel, dinlenme anı)',
          });
        }
        final wet = PhoneChannel.apply(
          dry,
          _sr,
          PhoneChannelConfig(
            name: '${dev.name}-${env.name}',
            impulseResponse: ir,
            directToReverbDb: env.d2rDb,
            noise: env.noise,
            snrDb: env.snrDb,
            lowCutHz: dev.lowCutHz,
            agc: dev.agc,
          ),
          seed: base + 99,
        );
        final id = 'syn-${dev.name}-${env.name}-t$rep'.toLowerCase();
        final file = 'SYN-${dev.name}-GTR-${env.name}-T$rep.wav';
        final bytes = wav16Bytes(wet, _sr);
        File('${out.path}/$file').writeAsBytesSync(bytes);
        final sum = sha256Hex(bytes);
        receipt.add({
          'file': file,
          'sha256': sum,
          'bytes': bytes.length,
          'rir': room,
        });
        recordings.add({
          'id': id,
          'path': file,
          'sha256': sum,
          'source': {
            'name':
                'sentetik tel + PhoneChannel + OpenSLR 28 (AIR telefon RIR)',
            'license': 'Apache-2.0 (OpenSLR 28 IR); sentetik sinyal CC0',
            'url': 'https://www.openslr.org/28/',
            'attribution':
                'Ko, Peddinti, Povey, Seltzer, Khudanpur: A study on data augmentation of reverberant speech for robust speech recognition, ICASSP 2017 (Apache-2.0)',
          },
          'cell': {
            'device': dev.name,
            'instrument': 'GTR',
            'environment': env.name,
          },
          'player': 'SYN',
          'silence': {'startMs': 0, 'endMs': _leadS * 1000},
          'annotator': 'bilinen f0 (sentetik)',
          'events': events,
        });
      }
    }
  }
  File('${out.path}/manifest-sentetik-akort.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'schema': 'ost009-manifest/1',
      'root': out.path,
      'recordings': recordings,
    }),
  );
  File('${out.path}/receipt.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'sentetik': 'SyntheticString + PhoneChannel (ostinato_audio)',
      'ornekleme': _sr,
      'tohumlar': 'base = 1000·cihaz + 100·ortam + 10·alış',
      'files': receipt,
    }),
  );
  stdout.writeln('yazıldı: ${recordings.length} kayıt → ${out.path}');
}
