// OST-009 düzeneği — H1 kayıtları için deterministik referans sesleri.
//
//  • R bölümü: BİLİNEN frekanslı, tel benzeri tonlar (`SyntheticString`:
//    eşuyumsuz kısmiler, doğruluk değeri = dinlenme anındaki f0). Her enstrüman
//    profili için ayrı dizi: açık teller nominal + iki ton ±7 c kaydırılmış.
//    Hoparlörden çalınır; kayıttaki ölçüm ile bilinen frekans karşılaştırılır.
//  • O3 ortamı: pembe gürültü (`PhoneChannel.generateNoise`, sabit tohum).
//
// Üretim tamamen deterministiktir (sabit tohum, rastgelelik yok): iki üretim
// BİREBİR aynı SHA-256'yı verir (test/ost009_eval_test.dart). WAV'lar depoya
// girmez: bu dosya çalıştırıldığında dizin argümanına (depo DIŞI) yazılır:
//
//   dart run tool/ost009/reference_tones.dart <çıktı dizini, depo dışı>
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart';

import 'sha256.dart';

const int kReferenceSampleRate = 44100;
const double kToneSeconds = 3.0;
const double kGapSeconds = 2.0;
const double kLeadSeconds = 2.0;
const int kReferenceSeed = 20261202;

/// Bir referans ton: hedef MIDI (en yakın nota), kaydırma (cent), f0 (Hz).
final class RefTone {
  const RefTone(this.label, this.targetMidi, this.offsetCents);
  final String label;
  final int targetMidi;
  final double offsetCents;

  /// A4 = 440 Hz; f0 = f(targetMidi)·2^(offset/1200).
  double get f0Hz =>
      440 * math.pow(2, (targetMidi - 69) / 12 + offsetCents / 1200).toDouble();
}

const Map<String, List<RefTone>> kReferenceSets = {
  // Gitar standart akort: E2 A2 D3 G3 B3 E4 + A2 +7 c, E4 −7 c (8 ton).
  'GTR': [
    RefTone('E2', 40, 0),
    RefTone('A2', 45, 0),
    RefTone('D3', 50, 0),
    RefTone('G3', 55, 0),
    RefTone('B3', 59, 0),
    RefTone('E4', 64, 0),
    RefTone('A2+7c', 45, 7),
    RefTone('E4-7c', 64, -7),
  ],
  // Ukulele standart (re-entrant): G4 C4 E4 A4 + C4 +7 c, A4 −7 c (6 ton).
  'UKU': [
    RefTone('G4', 67, 0),
    RefTone('C4', 60, 0),
    RefTone('E4', 64, 0),
    RefTone('A4', 69, 0),
    RefTone('C4+7c', 60, 7),
    RefTone('A4-7c', 69, -7),
  ],
  // Bas 4 tel: E1 A1 D2 G2 + A1 +7 c, G2 −7 c (6 ton).
  'BAS': [
    RefTone('E1', 28, 0),
    RefTone('A1', 33, 0),
    RefTone('D2', 38, 0),
    RefTone('G2', 43, 0),
    RefTone('A1+7c', 33, 7),
    RefTone('G2-7c', 43, -7),
  ],
};

/// Bir dizideki her tonun başlangıcı (ms, dosya başından).
List<double> referenceOnsetsMs(List<RefTone> tones) => [
  for (var k = 0; k < tones.length; k++)
    (kLeadSeconds + k * (kToneSeconds + kGapSeconds)) * 1000,
];

/// Dizi için tek kanallı sinyal: [lead sessizlik] + (ton + boşluk) × n.
Float64List renderReferenceTones(
  List<RefTone> tones, {
  int sampleRate = kReferenceSampleRate,
}) {
  final total =
      ((kLeadSeconds + tones.length * (kToneSeconds + kGapSeconds)) *
              sampleRate)
          .round();
  final out = Float64List(total);
  for (var k = 0; k < tones.length; k++) {
    final tone = SyntheticString.pluck(
      f0Hz: tones[k].f0Hz,
      sampleRate: sampleRate,
      seconds: kToneSeconds,
      glideCents: 0,
      polarizationLevel: 0,
      seed: kReferenceSeed + k,
    );
    final at = ((kLeadSeconds + k * (kToneSeconds + kGapSeconds)) * sampleRate)
        .round();
    out.setRange(at, at + tone.length, tone);
  }
  return out;
}

/// O3 için pembe gürültü, tepe değeri [peak].
Float64List pinkNoise({
  double seconds = 120,
  int sampleRate = kReferenceSampleRate,
  int seed = kReferenceSeed,
  double peak = 0.5,
}) {
  final x = PhoneChannel.generateNoise(
    ChannelNoise.pink,
    (seconds * sampleRate).round(),
    sampleRate,
    seed,
  );
  var maxAbs = 0.0;
  for (final v in x) {
    maxAbs = math.max(maxAbs, v.abs());
  }
  if (maxAbs > 0) {
    for (var i = 0; i < x.length; i++) {
      x[i] = x[i] * peak / maxAbs;
    }
  }
  return x;
}

/// 16-bit PCM mono WAV baytları (tool/audio_fixture_io.dart ile aynı düzen).
Uint8List wav16Bytes(Float64List samples, int sampleRate) {
  final dataLength = samples.length * 2;
  final bytes = Uint8List(44 + dataLength);
  final bd = ByteData.sublistView(bytes);
  void ascii4(int off, String s) {
    for (var i = 0; i < 4; i++) {
      bytes[off + i] = s.codeUnitAt(i);
    }
  }

  ascii4(0, 'RIFF');
  bd.setUint32(4, 36 + dataLength, Endian.little);
  ascii4(8, 'WAVE');
  ascii4(12, 'fmt ');
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little);
  bd.setUint16(22, 1, Endian.little);
  bd.setUint32(24, sampleRate, Endian.little);
  bd.setUint32(28, sampleRate * 2, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little);
  ascii4(36, 'data');
  bd.setUint32(40, dataLength, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final c = samples[i].clamp(-1.0, 1.0);
    bd.setInt16(44 + i * 2, (c * 32767.0).round(), Endian.little);
  }
  return bytes;
}

/// Üç referans dizisini ve pembe gürültüyü [outDir]a yazar; `SHA256SUMS` ve
/// `layout.json` (ton başlangıçları, Hz) da yazılır. [outDir] depo DIŞI olmalı.
void writeReferenceFiles(String outDir) {
  final dir = Directory(outDir)..createSync(recursive: true);
  final sums = StringBuffer();
  final layout = <String, Object?>{
    'ornekleme': kReferenceSampleRate,
    'ton_sn': kToneSeconds,
    'bosluk_sn': kGapSeconds,
    'bas_sessizlik_sn': kLeadSeconds,
    'tohum': kReferenceSeed,
    'diziler': <String, Object?>{},
  };
  void put(String name, Uint8List bytes) {
    File('${dir.path}/$name').writeAsBytesSync(bytes);
    sums.writeln('${sha256Hex(bytes)}  $name');
  }

  for (final e in kReferenceSets.entries) {
    final tones = e.value;
    put(
      'R-${e.key}.wav',
      wav16Bytes(renderReferenceTones(tones), kReferenceSampleRate),
    );
    final onsets = referenceOnsetsMs(tones);
    (layout['diziler'] as Map<String, Object?>)[e.key] = [
      for (var k = 0; k < tones.length; k++)
        {
          'etiket': tones[k].label,
          'hedef_midi': tones[k].targetMidi,
          'kayma_cent': tones[k].offsetCents,
          'f0_hz': double.parse(tones[k].f0Hz.toStringAsFixed(4)),
          'baslangic_ms': onsets[k],
        },
    ];
  }
  put('PINK-O3.wav', wav16Bytes(pinkNoise(), kReferenceSampleRate));
  File('${dir.path}/SHA256SUMS').writeAsStringSync(sums.toString());
  File(
    '${dir.path}/layout.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(layout));
}

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln(
      'kullanım: dart run tool/ost009/reference_tones.dart <çıktı dizini (depo dışı)>',
    );
    exitCode = 64;
    return;
  }
  final out = Directory(args.first).absolute.path;
  final repo = Directory.current.absolute.path;
  if (out == repo || out.startsWith('$repo/')) {
    stderr.writeln('çıktı dizini depo DIŞINDA olmalı: $out');
    exitCode = 64;
    return;
  }
  writeReferenceFiles(out);
  stdout.writeln('yazıldı: $out');
}
