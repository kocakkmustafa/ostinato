// OST-065 R3-0 · onset altın kümesi (Dart oracle → Rust R3) — kapı testleri.
//
// KIRMIZI önce: `BurstRng`/`burstSignal` ve manifestteki `onset` bölümü yokken bu dosya
// derlenmez. Bu testler (Plan `ost-065/plan-r3.md` §4, Yönetim kararı 4):
//   • girdi ya SEED'Lİ ÜRETEÇTEN (burst-v1: yalnız çarpma/toplama, libm yok → platformlar
//     arası bit eşit) ya da i16 nicemli dosyadandır; depoya girdi sha256'sı + beklenen çıktı;
//   • üreteç bağımsız (Python) bilinen-cevap vektörleriyle sabitlenir;
//   • Dart oracle'ın onset/ataklar/önbellek çıktısı Dart testlerinin anlamıyla uyumludur.
@Timeout(Duration(minutes: 5))
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/rust_parity_export.dart';

List<Map<String, dynamic>> _list(Map<String, dynamic> m, String key) =>
    (m[key] as List).cast<Map<String, dynamic>>();

Map<String, dynamic> _byInput(
  List<Map<String, dynamic>> l,
  String input, [
  String variant = 'default',
]) => l.singleWhere(
  (e) => e['input'] == input && e['variant'] == variant,
  orElse: () => throw StateError('vaka yok: $input/$variant'),
);

List<double> _i16ToF64(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  return [
    for (var i = 0; i < bytes.length; i += 2)
      bd.getInt16(i, Endian.little) / 32768,
  ];
}

Uint8List _f64Bytes(List<double> v) =>
    Float64List.fromList(v).buffer.asUint8List();

void main() {
  late Golden g;
  late Map<String, dynamic> onset;
  setUpAll(() {
    g = buildGolden();
    onset = g.manifest['onset'] as Map<String, dynamic>;
  });

  group('üreteç (burst-v1) bağımsız bilinen-cevap vektörleri', () {
    test('xorshift64* birim değerleri (seed 1) Python ile aynı', () {
      final r = BurstRng(1);
      expect(r.nextUnit(), 0.28083505005035947);
      expect(r.nextUnit(), 0.6711372530266764);
      expect(r.nextUnit(), 0.7258461452833668);
      expect(r.nextUnit(), 0.303529299965799);
    });

    test(
      'burstSignal örneği: ilk/400./800. örnek ve SHA-256 Python ile aynı',
      () {
        final x = burstSignal(
          sampleRate: 8000,
          samples: 2000,
          onsetsMs: const [50, 100],
          decay: 0.999,
          amp: 0.5,
          seed: 7,
        );
        expect(x[0], 0.0006404933330823976);
        expect(x[400], 0.034019182005633516);
        expect(x[800], 0.3132742049405817);
        expect(
          sha256Hex(_f64Bytes(x)),
          'ed753fb2294d3e015b80f6ef49c62be86be13d376f003358d8148138ed08ce1e',
        );
      },
    );
  });

  group('onset bölümü yapısı', () {
    test('şema ve zorunlu alt bölümler var', () {
      expect(onset['schema'], 'ostinato-parity-onset-1');
      for (final k in [
        'inputs',
        'bandEdges',
        'detect',
        'sliding',
        'cache',
        'attacks',
        'levelRise',
        'anchors',
      ]) {
        expect(onset[k], isA<List>(), reason: k);
        expect((onset[k] as List), isNotEmpty, reason: k);
      }
    });

    test(
      'dosya girdileri: i16, SHA-256 eşit, nicemleme tam, toplam ≤ 1,6 MB',
      () {
        var total = 0;
        var files = 0;
        for (final inp in _list(onset, 'inputs')) {
          if (inp['kind'] != 'file') continue;
          files++;
          final path = inp['file'] as String;
          final bytes = g.files[path]!;
          total += bytes.length;
          expect(path, endsWith('.i16'));
          expect(bytes.length, (inp['samples'] as int) * 2, reason: path);
          expect(sha256Hex(bytes), inp['sha256File'], reason: path);
          expect(
            sha256Hex(_f64Bytes(_i16ToF64(bytes))),
            inp['sha256F64'],
            reason: path,
          );
        }
        expect(files, greaterThanOrEqualTo(8));
        expect(total, lessThanOrEqualTo(1600 * 1024), reason: '$total bayt');
        expect(onset['inputFileBytes'], total);
      },
    );

    test('üretilen girdiler manifestteki parametrelerle yeniden üretilir', () {
      var burst = 0;
      for (final inp in _list(onset, 'inputs')) {
        if (inp['kind'] != 'gen' || inp['generator'] != 'burst-v1') continue;
        burst++;
        final x = burstSignal(
          sampleRate: inp['sampleRate'] as int,
          samples: inp['samples'] as int,
          onsetsMs: (inp['onsetsMs'] as List).cast<int>(),
          decay: (inp['decay'] as num).toDouble(),
          amp: (inp['amp'] as num).toDouble(),
          seed: inp['seed'] as int,
        );
        expect(
          sha256Hex(_f64Bytes(x)),
          inp['sha256F64'],
          reason: '${inp['id']}',
        );
      }
      expect(burst, greaterThanOrEqualTo(7), reason: '7 ses hızı (8k…96k)');
    });

    test(
      'Dart hiçbir vakada istisna atmaz (boş geçmez: NaN/Inf davranışı sabitlenir)',
      () {
        final throwing = <String>[];
        for (final k in ['detect', 'attacks', 'levelRise']) {
          for (final c in _list(onset, k)) {
            if (c.containsKey('dartThrows')) {
              throwing.add('$k:${c['input']}/${c['variant']}');
            }
          }
        }
        // R3-0 ölçümü: Dart'ta HİÇBİR vakada istisna yok. Bu değişirse (oracle değişti)
        // kırmızı olur ve Rust eşlemesi gözden geçirilmelidir.
        expect(
          throwing,
          isEmpty,
          reason: 'beklenmeyen Dart istisnası: $throwing',
        );
        // NaN/Inf'li girdi: Dart fırlatmaz, sonuç üretir (Rust birebir eşler: R3-1).
        final nf = _byInput(_list(onset, 'detect'), 'edge-nonfinite');
        expect(nf.containsKey('onsets'), isTrue);
        expect((nf['onsets'] as List).length, 1);
      },
    );

    test('generators.burst-v1 Rust için belirsizlik bırakmaz (R3-0b)', () {
      final spec =
          (onset['generators'] as Map<String, dynamic>)['burst-v1'] as String;
      for (final need in [
        'çarpımdan ÖNCEKİ',
        'little-endian',
        '0x7FF8000000000000',
        'aynı örneğe',
        'samples dışı',
        'mul_add',
        'negatif',
      ]) {
        expect(spec, contains(need), reason: 'burst-v1 tanımında eksik: $need');
      }
    });
  });

  group('band_edges (Dart ile TAM eşit olacak vektörler)', () {
    test('7 ses hızı için artan, 1..Nyquist içinde, .5 marjı raporlu', () {
      final rows = _list(onset, 'bandEdges');
      final rates = {for (final r in rows) r['sampleRate'] as int};
      expect(
        rates,
        containsAll(<int>[8000, 16000, 22050, 32000, 44100, 48000, 96000]),
      );
      for (final r in rows) {
        final e = (r['edges'] as List).cast<int>();
        final frame = r['frameSize'] as int;
        for (var i = 1; i < e.length; i++) {
          expect(e[i], greaterThan(e[i - 1]), reason: '${r['sampleRate']}');
        }
        expect(e.first, greaterThanOrEqualTo(1));
        expect(e.last, lessThanOrEqualTo(frame ~/ 2));
        expect(r['minHalfMargin'], isA<num>());
        expect(r['minHalfMargin'] as num, greaterThanOrEqualTo(0));
      }
    });
  });

  group('onset: Dart testlerinin anlamıyla uyum', () {
    // Yönetim: depo bütçesi için kayıt 3 f0 (alt/orta/üst yazmaç) ve 0,5 s'ye kısaltıldı.
    final f0s = ['65.4', '146.8', '880'];
    for (final f in f0s) {
      test('sürekli nota $f Hz: onset YOK (O-019)', () {
        final c = _byInput(_list(onset, 'detect'), 'sustain-$f');
        expect(c['onsets'], isEmpty);
      });
    }
    test('telefon yüksek geçiren sürekli 65,4 Hz: onset YOK', () {
      expect(
        _byInput(_list(onset, 'detect'), 'sustainhp-65.4')['onsets'],
        isEmpty,
      );
    });
    for (final f in ['65.4', '880']) {
      test('üç nota $f Hz: üçü de 15 ms içinde', () {
        final c = _byInput(_list(onset, 'detect'), 'notes-$f');
        final got = (c['onsets'] as List).cast<List>();
        expect(got.length, 3);
        const ms = [200, 450, 700];
        for (var i = 0; i < 3; i++) {
          expect(((got[i][0] as int) / 1000 - ms[i]).abs(), lessThan(15));
        }
      });
    }
    test('burst girdileri: onset zamanı artan, refrakter ≥ 50 ms', () {
      var withOnsets = 0;
      for (final c in _list(onset, 'detect')) {
        if (!(c['input'] as String).startsWith('burst-')) continue;
        final cfg = c['config'] as Map<String, dynamic>;
        final refractory = cfg['minIntervalUs'] as int;
        final t = [
          for (final o in (c['onsets'] as List).cast<List>()) o[0] as int,
        ];
        if (t.isNotEmpty) withOnsets++;
        for (var i = 1; i < t.length; i++) {
          expect(t[i] - t[i - 1], greaterThanOrEqualTo(refractory));
        }
      }
      expect(withOnsets, greaterThanOrEqualTo(7));
    });
  });

  group('önbellek (E43 S1 eşleniği)', () {
    test('kaydırmalı arabellek: önbellekli = önbelleksiz, hits > misses', () {
      final s = _list(onset, 'sliding').single;
      expect(s['input'], 'stream-48k');
      expect(s['cachedEqualsPlain'], isTrue);
      expect((s['windows'] as List).length, greaterThanOrEqualTo(5));
      expect(s['hits'] as int, greaterThan(s['misses'] as int));
    });
    test(
      'küçük maxFrames ve parametre değişimi vakaları önbellekli = önbelleksiz',
      () {
        final rows = _list(onset, 'cache');
        expect(rows.length, greaterThanOrEqualTo(3));
        for (final r in rows) {
          expect(r['cachedEqualsPlain'], isTrue, reason: '${r['variant']}');
        }
      },
    );
  });

  group('AttackLocator (attack_locator_test eşleniği)', () {
    test('seq-1/2: asıl atak ≈0,1 s, son kullanılabilir atak var', () {
      for (final id in ['seq-1', 'seq-2']) {
        final c = _byInput(_list(onset, 'attacks'), id);
        final a = (c['lastUsable'] as Map<String, dynamic>)['value'] as int?;
        expect(a, isNotNull, reason: id);
        expect((a! - 0.1 * 48000).abs(), lessThan(0.05 * 48000), reason: id);
      }
    });
    test('çalmakta olan nota 0; kısa tampon null', () {
      final c = _byInput(_list(onset, 'attacks'), 'ringing-48k');
      expect((c['lastUsable'] as Map)['value'], 0);
      final s = _byInput(_list(onset, 'attacks'), 'ringing-48k', 'short');
      expect((s['lastUsable'] as Map)['value'], isNull);
    });
    test(
      'abs-cache: TEK önbellek paylaşılır, isabet/ıskalama kaydedilir (R3-0b)',
      () {
        final c = _byInput(_list(onset, 'attacks'), 'seq-1', 'abs-cache');
        expect(c['useCache'], isTrue);
        expect(c['sharedCache'], isTrue);
        expect(c['hits'], isA<int>());
        expect(c['misses'], isA<int>());
        // attacks() önbelleği doldurur, lastUsableAttack() aynı kareleri yeniden kullanır.
        expect(c['hits'] as int, greaterThan(0));
        expect(c['misses'] as int, greaterThan(0));
        // Önbelleksiz karşılığıyla aynı sonuç (E43: önbellekli = önbelleksiz).
        final plain = _byInput(_list(onset, 'attacks'), 'seq-1');
        expect(c['attacks'], plain['attacks']);
        expect(c['lastUsable'], plain['lastUsable']);
      },
    );
    test('nota-off atak değil: levelRiseDb < -10 dB, atak < 50 ms', () {
      final r = _list(onset, 'levelRise').firstWhere(
        (e) => e['input'] == 'noteoff-48k' && e['variant'] == 'damping',
      );
      expect(r['db'] as num, lessThan(-10));
      final c = _byInput(_list(onset, 'attacks'), 'noteoff-48k');
      expect(
        ((c['lastUsable'] as Map)['value'] as int),
        lessThan(0.05 * 48000),
      );
    });
  });

  group('tutarlılık: mevcut fixture çapası', () {
    for (final id in [
      'AF-003-scale-with-metronome',
      'AF-005-cello-c2-phone-mic',
    ]) {
      test('$id tam uzunluk onsetsUs fixture JSON ile aynı', () {
        final a = _list(onset, 'anchors').singleWhere((e) => e['id'] == id);
        expect(a['matchesFixture'], isTrue);
        expect(a['dartOnsetsUs'], a['fixtureOnsetsUs']);
      });
    }
  });
}
