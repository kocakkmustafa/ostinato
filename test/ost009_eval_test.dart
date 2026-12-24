// OST-009 ölçüm düzeneği testi. CI'da koşar; ağ ve ses dosyası istemez (ses
// bellekte, sentetik; geçici dosyalar sistem geçici dizinindedir, depo DIŞI).
//
// İki katman:
//  • motordan BAĞIMSIZ: SHA-256, Wilson, yüzdelik, bootstrap, onset eşleşme,
//    manifest, eksik dosya / SHA farkı / "0 işlendi" → ELLE hesaplanmış sayılar;
//  • motorlu: bilinen f0 (0, ±3, ±6, ±12 c) ve bilinen onset'li sentetik sesin
//    ürün yolundan geçişi. `defineOst009Tests(engine)` motoru parametre alır:
//    körlük denetimi için aynı iddialar sabit yanıtlı bir sahte motorla koşulur
//    ve KIRMIZI olmalıdır (sahte repoya girmez; çıktı scratch'e kaydedilir).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart'
    show TunerPitch, guideTuner;
import 'package:ostinato_audio/ostinato_audio.dart';

import '../tool/audio_fixture_io.dart';
import '../tool/ost009/aggregate.dart';
import '../tool/ost009/engine.dart';
import '../tool/ost009/evaluate.dart';
import '../tool/ost009/manifest.dart';
import '../tool/ost009/metrics.dart';
import '../tool/ost009/reference_tones.dart';
import '../tool/ost009/report.dart';
import '../tool/ost009/run.dart';
import '../tool/ost009/sha256.dart';

const int _sr = 44100;

void main() => defineOst009Tests(productEngine);

// --------------------------------------------------------------- yardımcılar

/// Sentetik tel sesleri karıştırır; arka plana çok kısık beyaz gürültü koyar
/// (oda tabanı −∞ olmasın).
Audio _mix(
  List<({double atMs, double f0Hz, double seconds, int seed})> plucks, {
  required double totalSeconds,
}) {
  final n = (totalSeconds * _sr).round();
  final x = Float64List(n);
  final noise = PhoneChannel.generateNoise(ChannelNoise.white, n, _sr, 7);
  for (var i = 0; i < n; i++) {
    x[i] = noise[i] * 2e-4;
  }
  for (final p in plucks) {
    final s = SyntheticString.pluck(
      f0Hz: p.f0Hz,
      sampleRate: _sr,
      seconds: p.seconds,
      glideCents: 0,
      polarizationLevel: 0,
      seed: p.seed,
    );
    final at = (p.atMs * _sr / 1000).round();
    for (var i = 0; i < s.length && at + i < n; i++) {
      x[at + i] += s[i];
    }
  }
  return Audio(x, _sr);
}

double _hz(int midi, [double cents = 0]) =>
    440 * math.pow(2, (midi - 69) / 12 + cents / 1200).toDouble();

ManifestRecording _rec(
  String id,
  List<ManifestEvent> events, {
  String instrument = 'GTR',
  String environment = 'O1',
  double? silenceEndMs,
  List<(double, double)> regions = const [],
  String? path,
}) => ManifestRecording(
  id: id,
  path: path ?? '$id.wav',
  sha256: '0' * 64,
  source: const ManifestSource(
    name: 'sentetik',
    license: 'CC0-1.0',
    url: 'https://example.invalid/sentetik',
  ),
  cell: CellKey('sentetik', instrument, environment),
  events: events,
  silenceStartMs: silenceEndMs == null ? null : 0,
  silenceEndMs: silenceEndMs,
  onsetRegions: regions,
);

final GuitarObservationConfig _obs = GuitarObservationConfig.fromJson(
  jsonDecode(
        File('assets/config/guitar-observation.v2.json').readAsStringSync(),
      )
      as Map<String, dynamic>,
);

void defineOst009Tests(EngineFn engine) {
  group('motordan bağımsız: sayılar elle hesaplı', () {
    test('SHA-256 bilinen vektörler', () {
      expect(
        sha256Hex(const <int>[]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      // 56 bayt: dolgu ikinci bloğa taşar.
      expect(
        sha256Hex(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('Wilson %95', () {
      final a = wilson95(5, 10);
      expect(a.rate, 0.5);
      expect(a.lo, closeTo(0.2366, 5e-4));
      expect(a.hi, closeTo(0.7634, 5e-4));
      final z = wilson95(0, 10);
      expect(z.lo, 0);
      expect(z.hi, closeTo(0.2775, 5e-4));
      final f = wilson95(10, 10);
      expect(f.hi, closeTo(1, 1e-9));
      expect(f.lo, closeTo(0.7225, 5e-4));
      expect(wilson95(0, 0).n, 0);
      expect(wilson95(0, 0).rate.isNaN, isTrue);
      expect(() => wilson95(11, 10), throwsArgumentError);
    });

    test('yüzdelik (tip 7)', () {
      expect(quantile([1, 2, 3, 4], 0.5), 2.5);
      expect(
        quantile([for (var i = 1; i <= 10; i++) i.toDouble()], 0.9),
        closeTo(9.1, 1e-12),
      );
      expect(quantile([5], 0.95), 5);
      expect(quantile(const <double>[], 0.5).isNaN, isTrue);
    });

    test('onset eşleşme: ±50 ms, kaçan ve fazla', () {
      final m = matchOnsets(
        [100, 500, 900, 1300],
        [110, 480, 1000, 1290, 2000],
      );
      expect(m.matched, 3);
      expect(m.missed, 1);
      expect(m.extra, 2);
      expect(m.errorsMs, [10, -20, -10]);
      expect(m.f, closeTo(6 / 9, 1e-12));
      expect(m.precision, closeTo(3 / 5, 1e-12));
      expect(m.recall, closeTo(3 / 4, 1e-12));
      final edge = matchOnsets([100], [150]);
      expect(edge.matched, 1, reason: 'tam 50 ms içeride');
      expect(matchOnsets([100], [150.5]).matched, 0);
    });

    test('bootstrap sabit tohumla tekrarlanır; GA noktayı kapsar', () {
      final clusters = [
        [1.0, 1.2, 0.9],
        [2.0, 2.2],
        [0.5, 0.6, 0.7, 0.4],
        [3.0],
        [1.7, 1.9, 2.4],
        [0.3, 0.35],
        [2.8, 3.1, 2.6, 3.3],
        [1.1],
        [0.8, 0.95],
        [4.0, 3.7],
      ];
      final a = percentileCi(clusters, 0.9, iterations: 2000);
      final b = percentileCi(clusters, 0.9, iterations: 2000);
      expect(a.lo, b.lo);
      expect(a.hi, b.hi);
      expect(a.point, closeTo(quantile(clusters.expand((c) => c), 0.9), 1e-12));
      expect(a.lo, lessThanOrEqualTo(a.point));
      expect(a.hi, greaterThanOrEqualTo(a.point));
      expect(a.n, 24);
      expect(a.clusters, 10);
      final c = percentileCi(clusters, 0.9, iterations: 2000, seed: 99);
      expect(c.lo == a.lo && c.hi == a.hi, isFalse, reason: 'tohum etkili');
    });

    test('bootstrap altın değer: planın tohumu (20261202) ve 10.000 çekim', () {
      // Elle hesaplanabilen uç durumlar (rastgelelikten bağımsız):
      //  • tek küme → her yeniden örnekleme aynı kümeyi seçer: GA = nokta;
      //  • tüm değerler eşit → GA = o değer.
      final one = percentileCi([
        [1.0, 2.0, 3.0, 4.0],
      ], 0.5);
      expect(one.point, 2.5);
      expect(one.lo, 2.5);
      expect(one.hi, 2.5);
      final flat = percentileCi([
        [2.0, 2.0],
        [2.0],
        [2.0, 2.0, 2.0],
      ], 0.95);
      expect([flat.point, flat.lo, flat.hi], [2.0, 2.0, 2.0]);
      // Düzenek sabitleri plan §4 ile aynı.
      expect(kBootstrapSeed, 20261202);
      expect(kBootstrapIterations, 10000);
      // Altın değer: Dart `Random(20261202)` dizisiyle ilk koşudan SABİTLENDİ
      // (bağımsız elle hesap yoktur; Dart rastgele-sayı üretecinin ya da
      // bootstrap algoritmasının değişmesini yakalayan gerileme sabitidir).
      final g = percentileCi([
        [1.0, 1.2, 0.9],
        [2.0, 2.2],
        [0.5, 0.6, 0.7, 0.4],
        [3.0],
        [1.7, 1.9, 2.4],
        [0.3, 0.35],
        [2.8, 3.1, 2.6, 3.3],
        [1.1],
        [0.8, 0.95],
        [4.0, 3.7],
      ], 0.9);
      expect(g.point, closeTo(3.24, 1e-9)); // tip 7: 3,1 + 0,7·(3,3−3,1)
      expect(g.lo, closeTo(2.06, 1e-9));
      expect(g.hi, closeTo(4.0, 1e-9));
    });

    test('hücre toplama: ret ve yanlış akortlu oranı elle hesaplanır', () {
      final out = EvalOutput()
        ..recordings['r1'] = _rec('r1', const [])
        ..recordings['r2'] = _rec('r2', const []);
      TuningResult t(
        String rec,
        String id,
        double ref, {
        TunerReadoutKind? kind,
        double? cents,
        TuneDirection dir = TuneDirection.none,
      }) => TuningResult(
        recordingId: rec,
        eventId: id,
        type: EventType.tuning,
        refCents: ref,
        bandClass: bandClassOf(ref),
        safe: kind != null,
        ticks: 4,
        firstSafeMs: kind == null ? null : 500,
        readoutKind: kind,
        readoutCents: cents,
        direction: dir,
        stringRight: kind == null ? null : true,
      );
      out.tuning.addAll([
        // akortsuz sınıf: 3 güvenli (biri yanlış "akortlu"), 1 ret
        t(
          'r1',
          'a',
          12,
          kind: TunerReadoutKind.measured,
          cents: 11,
          dir: TuneDirection.loosen,
        ),
        t(
          'r1',
          'b',
          -12,
          kind: TunerReadoutKind.measured,
          cents: -13,
          dir: TuneDirection.tighten,
        ),
        t('r2', 'c', 12, kind: TunerReadoutKind.inTune, cents: 3),
        t('r2', 'd', 12),
        // akortlu sınıf: 2 güvenli, biri "akortlu" değil
        t('r1', 'e', 0, kind: TunerReadoutKind.inTune, cents: 1),
        t(
          'r2',
          'f',
          1,
          kind: TunerReadoutKind.measured,
          cents: 6,
          dir: TuneDirection.loosen,
        ),
        // orta sınıf
        t('r2', 'g', 5, kind: TunerReadoutKind.inTune, cents: 4),
      ]);
      final res = aggregate(out, label: 'TEST');
      final cell = (res['hucreler'] as List).single as Map<String, Object?>;
      final tun = cell['akort'] as Map<String, Object?>;
      expect(tun['olay'], 7);
      expect(tun['guvenli_okuma'], 6);
      final ret = tun['ret'] as Map<String, Object?>;
      expect(ret['basari'], 1);
      expect(ret['n'], 7);
      final band = tun['bant'] as Map<String, Object?>;
      final off = band['akortsuz_sinif_(|ref|>=8c)'] as Map<String, Object?>;
      expect(off['n'], 3);
      final wrongInTune = off['yanlis_akortlu'] as Map<String, Object?>;
      expect(wrongInTune['basari'], 1);
      expect(wrongInTune['n'], 3);
      final right =
          off['dogru_hukum_(akortlu_degil+yon_dogru)'] as Map<String, Object?>;
      expect(right['basari'], 2);
      final tuned = band['akortlu_sinif_(|ref|<=2c)'] as Map<String, Object?>;
      expect(tuned['n'], 2);
      expect((tuned['akortlu_denen'] as Map<String, Object?>)['basari'], 1);
      final mid = band['orta_sinif_(2<|ref|<8c)'] as Map<String, Object?>;
      expect(mid['n'], 1);
      // mutlak hata: |11-12|=1, |-13+12|=1, |3-12|=9, |1-0|=1, |6-1|=5, |4-5|=1
      final err = (tun['mutlak_hata_cent'] as Map)['medyan'] as Map;
      expect(err['n'], 6);
      expect(err['deger'], closeTo(1.0, 1e-9));
      // Markdown üretimi çökmez ve etiketi taşır.
      final md = renderMarkdown(res, title: 'T', attribution: const ['A']);
      expect(md, contains('TEST'));
      expect(md, contains('Wilson'));
    });

    test('izole/yakın nota bölmesi: sınır 600 ms, sayılar elle hesaplı', () {
      // Sınır: tam 600 ms izole; 599,9 değil; komşu yok = izole.
      expect(isIsolatedNote(null, null), isTrue);
      expect(isIsolatedNote(600, 600), isTrue);
      expect(isIsolatedNote(599.9, 2000), isFalse);
      expect(isIsolatedNote(2000, 300), isFalse);
      expect(isIsolatedNote(null, 1000), isTrue);

      final out = EvalOutput()..recordings['r'] = _rec('r', const []);
      NoteResult n(
        String id,
        PracticeMark mark, {
        double? prev,
        double? next,
      }) => NoteResult(
        recordingId: 'r',
        eventId: id,
        targetMidi: 64,
        mark: mark,
        wrong: const {},
        observedMidi: null,
        observationHit: false,
        observationReason: 'x',
        prevGapMs: prev,
        nextGapMs: next,
      );
      out.notes.addAll([
        n('a', PracticeMark.correct, next: 1000), // izole
        n('b', PracticeMark.correct, prev: 1000, next: 2000), // izole
        n('c', PracticeMark.couldNotHear, prev: 2000), // izole
        n('d', PracticeMark.couldNotHear, next: 300), // yakın
        n('e', PracticeMark.differentNote, prev: 300, next: 250), // yakın
      ]);
      final cell =
          (aggregate(out, label: 'TEST')['hucreler'] as List).single
              as Map<String, Object?>;
      final all = cell['nota_pratik'] as Map<String, Object?>;
      final iso = cell['nota_pratik_izole'] as Map<String, Object?>;
      final near = cell['nota_pratik_yakin'] as Map<String, Object?>;
      expect(all['olay'], 5);
      expect(iso['olay'], 3);
      expect(near['olay'], 2);
      expect((iso['dogru'] as Map)['basari'], 2);
      expect((iso['duyulamadi'] as Map)['basari'], 1);
      expect((near['dogru'] as Map)['basari'], 0);
      expect((near['farkli_nota'] as Map)['basari'], 1);
      expect((near['duyulamadi'] as Map)['basari'], 1);
    });

    test(
      'akort: R tonu ayrı blok, yanlış yön, ret nedeni, yanlış tel hatadan düşer',
      () {
        final out = EvalOutput()
          ..recordings['r1'] = _rec('r1', const [])
          ..recordings['r2'] = _rec('r2', const []);
        TuningResult t(
          String rec,
          String id,
          double ref, {
          EventType type = EventType.tuning,
          TunerReadoutKind? kind,
          double? cents,
          TuneDirection dir = TuneDirection.none,
          bool? stringRight,
          String? endKind,
        }) => TuningResult(
          recordingId: rec,
          eventId: id,
          type: type,
          refCents: ref,
          bandClass: bandClassOf(ref),
          safe: kind != null,
          ticks: 4,
          firstSafeMs: kind == null ? null : 1000,
          readoutKind: kind,
          readoutCents: cents,
          direction: dir,
          stringRight: kind == null ? null : (stringRight ?? true),
          endKind: kind == null ? endKind : null,
        );
        out.tuning.addAll([
          t(
            'r1',
            'a',
            12,
            kind: TunerReadoutKind.measured,
            cents: 11,
            dir: TuneDirection.loosen,
          ),
          t(
            'r1',
            'b',
            12,
            kind: TunerReadoutKind.measured,
            cents: 14,
            dir: TuneDirection.tighten,
          ),
          t('r2', 'c', 12, kind: TunerReadoutKind.inTune, cents: 2),
          t('r1', 'd', 12, endKind: 'couldNotMeasure'),
          t('r2', 'e', -12, endKind: 'tooHigh'),
          // başka tel seçildi: cent hedefin hatası değil
          t(
            'r2',
            'h',
            10,
            kind: TunerReadoutKind.measured,
            cents: 40,
            dir: TuneDirection.loosen,
            stringRight: false,
          ),
          // R tonu: AYRI blok
          t(
            'r1',
            'rt1',
            0,
            type: EventType.referenceTone,
            kind: TunerReadoutKind.inTune,
            cents: 0.5,
          ),
          t(
            'r2',
            'rt2',
            0,
            type: EventType.referenceTone,
            endKind: 'couldNotMeasure',
          ),
        ]);
        final cell =
            (aggregate(out, label: 'TEST')['hucreler'] as List).single
                as Map<String, Object?>;
        final a = cell['akort'] as Map<String, Object?>;
        final rt = cell['referans_ton'] as Map<String, Object?>;
        expect(a['olay'], 6);
        expect(a['kume'], 2);
        expect(rt['olay'], 2);
        expect(a['guvenli_okuma'], 4);
        expect(a['ret_nedeni_(son_okuma_turu)'], {
          'couldNotMeasure': 1,
          'tooHigh': 1,
        });
        expect(rt['ret_nedeni_(son_okuma_turu)'], {'couldNotMeasure': 1});
        // mutlak hata: a=|11-12|=1, b=|14-12|=2, c=|2-12|=10; h (yanlış tel) YOK.
        final err = (a['mutlak_hata_cent'] as Map)['medyan'] as Map;
        expect(err['n'], 3);
        expect(err['deger'], closeTo(2.0, 1e-9));
        // F1: yanlış tel (h) bant paydasından DÜŞER; payda = güvenli + doğru tel.
        expect(a['bant_paydasi_(guvenli+dogru_tel)'], 3); // a, b, c
        final off =
            (a['bant'] as Map)['akortsuz_sinif_(|ref|>=8c)']
                as Map<String, Object?>;
        expect(off['n'], 3); // a, b, c (h değil)
        expect(off['kume'], 2); // F8: a,b → r1; c → r2
        expect(
          (off['dogru_hukum_(akortlu_degil+yon_dogru)'] as Map)['basari'],
          1,
        ); // yalnız a (h artık "doğru hüküm" sayılmaz)
        expect((off['yanlis_akortlu'] as Map)['basari'], 1); // c
        expect((off['yanlis_yon'] as Map)['basari'], 1); // b
        final tel = a['tel_dogru'] as Map;
        expect(tel['basari'], 3);
        expect(tel['n'], 4);
        expect(a['tel_dogru_kume'], 2);
        // F3: yanlış hüküm = yanlış "akortlu" (c) ∪ yanlış yön (b) ∪ yanlış tel
        // (h); payda = tüm akort olayı (6; ret dahil). Çekimserlik sayılmaz.
        final wv = a['yanlis_hukum_(o3)'] as Map;
        expect(wv['basari'], 3);
        expect(wv['n'], 6);
        expect(a['yanlis_hukum_dokumu'], {
          'yanlis_akortlu': 1,
          'yanlis_yon': 1,
          'yanlis_tel': 1,
        });
      },
    );

    test('F1: yanlış telde bant kararı verilmez (akortlu/akortsuz sınıf)', () {
      TuningResult w(
        double ref,
        TunerReadoutKind kind, {
        bool stringRight = false,
        TuneDirection dir = TuneDirection.none,
      }) => TuningResult(
        recordingId: 'r',
        eventId: 'e',
        type: EventType.tuning,
        refCents: ref,
        bandClass: bandClassOf(ref),
        safe: true,
        ticks: 1,
        firstSafeMs: 250,
        readoutKind: kind,
        readoutCents: 0.5,
        direction: dir,
        stringRight: stringRight,
      );
      // Akortsuz hedef (12 c), ürün BAŞKA telde "akortlu" gösterdi: bu hedefin
      // yanlış "akortlu"sı değildir, yanlış teldir.
      final a = w(12, TunerReadoutKind.inTune);
      expect(a.wrongString, isTrue);
      expect(a.inBandDenominator, isFalse);
      expect(a.falseInTune, isFalse);
      expect(a.wrongDirection, isFalse);
      expect(a.bandRight, isNull);
      expect(a.absErrorCents, isNull);
      expect(a.wrongVerdict, isTrue);
      // Akortlu hedef (0 c), başka tel: "akortlu denen" sayılmaz, hata sayılmaz.
      final b = w(0, TunerReadoutKind.inTune);
      expect(b.bandRight, isNull);
      expect(b.wrongString, isTrue);
      // Aynı okuma doğru telde: bant kararları devreye girer.
      final c = w(12, TunerReadoutKind.inTune, stringRight: true);
      expect(c.falseInTune, isTrue);
      expect(c.wrongString, isFalse);
      expect(c.bandRight, isFalse);
      final d = w(
        12,
        TunerReadoutKind.measured,
        stringRight: true,
        dir: TuneDirection.tighten,
      );
      expect(d.wrongDirection, isTrue);
      expect(d.falseInTune, isFalse);
      expect(d.wrongVerdict, isTrue);
      final e = w(
        12,
        TunerReadoutKind.measured,
        stringRight: true,
        dir: TuneDirection.loosen,
      );
      expect(e.wrongVerdict, isFalse);
      expect(e.bandRight, isTrue);
      // Çekimserlik (güvenli okuma yok) yanlış hüküm değildir.
      const rej = TuningResult(
        recordingId: 'r',
        eventId: 'x',
        type: EventType.tuning,
        refCents: 12,
        bandClass: BandClass.off,
        safe: false,
        ticks: 4,
        endKind: 'couldNotMeasure',
      );
      expect(rej.wrongVerdict, isFalse);
      expect(rej.bandRight, isNull);
    });

    test('O2-068: aynı dosyanın aynı anı ikinci kez girilirse sayılır', () {
      const note = ManifestEvent(
        id: 'n',
        type: EventType.note,
        targetMidi: 64,
        refOnsetMs: 100,
      );
      const beat = ManifestEvent(
        id: 'v',
        type: EventType.rhythm,
        refOnsetMs: 900,
      );
      Map<String, int> repeated(List<ManifestRecording> recs) {
        final out = EvalOutput();
        for (final r in recs) {
          out.recordings[r.id] = r;
          out.failed.add((recording: r.id, event: '*onset*', error: 'x'));
        }
        final cells = aggregate(out, label: 'TEST')['hucreler']! as List;
        for (final c in cells.cast<Map<String, Object?>>()) {
          final onset = (c['kapsam']! as Map)['onset_kayit'] as Map;
          expect(onset['hatali'], onset['manifest']);
          expect(c['ses'], ['0' * 16]);
        }
        return {
          for (final c in cells.cast<Map<String, Object?>>())
            c['ortam']! as String: c['yinelenen']! as int,
        };
      }

      expect(
        repeated([
          _rec('a', const [note, beat]),
        ]),
        {'O1': 0},
      );
      expect(
        repeated([
          _rec('a', const [note]),
          _rec('b', const [note], environment: 'O2'),
        ]),
        {'O1': 1, 'O2': 1},
      );
      expect(
        repeated([
          _rec('a', const [beat]),
          _rec('b', const [beat]),
        ]),
        {'O1': 2},
      );
    });

    test('nota: birleşik yanlış kabul ve "duyulamadı" nedeni elle hesaplı', () {
      final out = EvalOutput()..recordings['r'] = _rec('r', const []);
      NoteResult n(
        String id,
        PracticeMark mark,
        Map<int, PracticeMark> wrong, {
        String? reason,
      }) => NoteResult(
        recordingId: 'r',
        eventId: id,
        targetMidi: 64,
        mark: mark,
        wrong: wrong,
        observedMidi: null,
        observationHit: false,
        observationReason: 'x',
        reasonName: reason,
      );
      const cNo = PracticeMark.couldNotHear;
      const ok = PracticeMark.correct;
      out.notes.addAll([
        // 4 yanlış hedeften yalnız −12'de kabul → birleşikte 1 kez sayılır
        n('a', ok, {-12: ok, -1: cNo, 1: cNo, 12: cNo}),
        // hiçbirinde kabul yok
        n('b', cNo, {-12: cNo, -1: cNo, 1: cNo, 12: cNo}, reason: 'noAttack'),
        // iki hedefte kabul → yine 1 nota
        n('c', ok, {-12: cNo, -1: ok, 1: ok, 12: cNo}),
        n('d', cNo, {-12: cNo, -1: cNo, 1: cNo, 12: cNo}, reason: 'noAttack'),
        n('e', cNo, {-12: cNo, -1: cNo, 1: cNo, 12: cNo}, reason: 'tooQuiet'),
        // yanlış hedef denenmedi: birleşik paydaya girmez
        n('f', PracticeMark.differentNote, const {}),
      ]);
      final cell =
          (aggregate(out, label: 'TEST')['hucreler'] as List).single
              as Map<String, Object?>;
      final j = cell['nota_pratik'] as Map<String, Object?>;
      expect(j['olay'], 6);
      expect(j['kume'], 1);
      final comb = j['yanlis_kabul_birlesik'] as Map;
      expect(comb['basari'], 2); // a, c
      expect(comb['n'], 5); // f hariç
      expect(j['duyulamadi_nedeni'], {'noAttack': 2, 'tooQuiet': 1});
      // F3: yanlış hüküm = yanlış ret ∪ birleşik yanlış kabul; payda = yanlış
      // hedef denenen nota (5). f yanlış ret ama denenmedi → paydada yok.
      final wv = j['yanlis_hukum_(o3)'] as Map;
      expect(wv['basari'], 2); // a, c (yanlış kabul)
      expect(wv['n'], 5);
    });

    test('nota: O3 yanlış hüküm, yanlış ret ∪ yanlış kabul; kesişim 1 kez', () {
      final out = EvalOutput()..recordings['r'] = _rec('r', const []);
      NoteResult n(
        String id,
        PracticeMark mark,
        Map<int, PracticeMark> wrong,
      ) => NoteResult(
        recordingId: 'r',
        eventId: id,
        targetMidi: 64,
        mark: mark,
        wrong: wrong,
        observedMidi: null,
        observationHit: false,
        observationReason: 'x',
      );
      const cNo = PracticeMark.couldNotHear;
      const ok = PracticeMark.correct;
      const diff = PracticeMark.differentNote;
      final none = {-12: cNo, -1: cNo, 1: cNo, 12: cNo};
      out.notes.addAll([
        n('a', ok, none), // hata yok
        n('b', diff, none), // yanlış ret
        n('c', ok, {...none, -1: ok}), // yanlış kabul
        n('d', diff, {...none, 1: ok}), // ikisi birden
        n('e', cNo, none), // çekimserlik: hata değil
        n('f', diff, const {}), // yanlış hedef denenmedi → paydada yok
      ]);
      final cell =
          (aggregate(out, label: 'TEST')['hucreler'] as List).single
              as Map<String, Object?>;
      final j = cell['nota_pratik'] as Map<String, Object?>;
      final wv = j['yanlis_hukum_(o3)'] as Map;
      expect(wv['basari'], 3); // b, c, d
      expect(wv['n'], 5); // a–e
      expect(j['yanlis_hukum_dokumu'], {
        'yanlis_ret': 2, // b, d
        'yanlis_kabul_birlesik': 2, // c, d
        'ikisi_birden': 1, // d
      });
    });
  });

  group('manifest ve hata yolları (çıkış ≠ 0)', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('ost009_test_'));
    tearDown(() => tmp.deleteSync(recursive: true));

    String manifestJson({String sha = '', String path = 'a.wav'}) => jsonEncode(
      {
        'schema': kManifestSchema,
        'root': tmp.path,
        'recordings': [
          {
            'id': 'a',
            'path': path,
            'sha256': sha.isEmpty ? '0' * 64 : sha,
            'source': {
              'name': 'sentetik',
              'license': 'CC0-1.0',
              'url': 'https://example.invalid',
            },
            'cell': {
              'device': 'sentetik',
              'instrument': 'GTR',
              'environment': 'O1',
            },
            'events': [
              {'id': 'e1', 'type': 'nota', 'targetMidi': 64, 'refOnsetMs': 500},
            ],
          },
        ],
      },
    );

    test('K3a: eksik dosya → MissingRecordingException', () {
      final m = Manifest.parse(manifestJson());
      expect(m.verifyFiles, throwsA(isA<MissingRecordingException>()));
    });

    test('K3b: SHA uyuşmazlığı → Sha256MismatchException', () {
      final f = File('${tmp.path}/a.wav')..writeAsBytesSync([1, 2, 3, 4]);
      final m = Manifest.parse(manifestJson());
      expect(m.verifyFiles, throwsA(isA<Sha256MismatchException>()));
      // doğru özet geçer
      final ok = Manifest.parse(manifestJson(sha: sha256OfFile(f.path)));
      expect(ok.verifyFiles, returnsNormally);
    });

    test('K3c: 0 işlendi → NothingProcessedException', () {
      // Hiç olayı olmayan manifest: işlenen olay 0, onset ölçümü 0.
      final j = jsonDecode(manifestJson()) as Map<String, dynamic>;
      ((j['recordings'] as List).first as Map)['events'] = <Object>[];
      final m = Manifest.parse(jsonEncode(j));
      expect(
        () => runEvaluation(
          m,
          loadAudio: (_) => Audio(Float64List(_sr), _sr),
          observationConfig: _obs,
          engine: engine,
        ),
        throwsA(isA<NothingProcessedException>()),
      );
    });

    test('biçim hataları adıyla bildirilir', () {
      expect(() => Manifest.parse('{'), throwsA(isA<ManifestException>()));
      expect(
        () => Manifest.parse('{"schema":"x","recordings":[]}'),
        throwsA(isA<ManifestException>()),
      );
      final bad = jsonDecode(manifestJson()) as Map<String, dynamic>;
      ((bad['recordings'] as List).first as Map)['events'] = [
        {'id': 'e1', 'type': 'nota', 'refOnsetMs': 5},
      ];
      expect(
        () => Manifest.parse(jsonEncode(bad)),
        throwsA(
          isA<ManifestException>().having(
            (e) => e.message,
            'ileti',
            contains('targetMidi'),
          ),
        ),
      );
    });

    test('şema örneği ayrıştırılır (ses yok, sahte değer)', () {
      final m = Manifest.readFile('fixtures/audio-real/ost009/_ornek.json');
      expect(m.recordings, isNotEmpty);
      expect(
        m.recordings.expand((r) => r.events).map((e) => e.type).toSet(),
        containsAll(EventType.values),
      );
    });
  });

  group('deterministik referans sesleri (K9)', () {
    test('iki üretim aynı SHA-256', () {
      for (final e in kReferenceSets.entries) {
        final a = sha256Hex(wav16Bytes(renderReferenceTones(e.value), _sr));
        final b = sha256Hex(wav16Bytes(renderReferenceTones(e.value), _sr));
        expect(a, b, reason: 'R-${e.key}');
      }
      expect(
        sha256Hex(wav16Bytes(pinkNoise(seconds: 5), _sr)),
        sha256Hex(wav16Bytes(pinkNoise(seconds: 5), _sr)),
      );
    });

    test('WAV geri okunur ve dizi uzunluğu beklenen', () {
      final tones = kReferenceSets['GTR']!;
      final wav = PcmWav.decode(wav16Bytes(renderReferenceTones(tones), _sr));
      expect(wav.sampleRate, _sr);
      expect(wav.channels, 1);
      expect(
        wav.samples.length,
        ((kLeadSeconds + tones.length * (kToneSeconds + kGapSeconds)) * _sr)
            .round(),
      );
      expect(kReferenceSets['GTR']!.length, 8);
      expect(
        kReferenceSets['GTR']!
            .where((t) => t.offsetCents != 0)
            .map((t) => t.offsetCents),
        [7, -7],
      );
    });
  });

  group('ürün yolu: bilinen f0 ve bilinen onset (motorlu)', () {
    const offsets = <double>[0, 3, -3, 6, -6, 12, -12];
    const strings = <int>[45, 50, 64]; // A2 D3 E4 (gitar)

    test('akort: ürün yolu bilinen f0\'yı okur, bant kararı doğru', () {
      final events = <ManifestEvent>[];
      final recs = <ManifestRecording>[];
      final audio = <String, Audio>{};
      var k = 0;
      for (final midi in strings) {
        for (final off in offsets) {
          final id = 'm$midi${off >= 0 ? 'p' : 'n'}${off.abs().round()}';
          final ev = ManifestEvent(
            id: 'e',
            type: EventType.referenceTone,
            targetMidi: midi,
            refF0Hz: _hz(midi, off),
            refOnsetMs: 2000,
            ringMs: 3000,
          );
          events.add(ev);
          recs.add(_rec(id, [ev], silenceEndMs: 1500));
          audio[id] = _mix([
            (atMs: 2000, f0Hz: _hz(midi, off), seconds: 3.5, seed: 100 + k++),
          ], totalSeconds: 6);
        }
      }
      final out = runEvaluation(
        Manifest(root: null, recordings: recs),
        loadAudio: (r) => audio[r.id]!,
        observationConfig: _obs,
        engine: engine,
      );
      expect(out.failed, isEmpty);
      expect(out.tuning, hasLength(strings.length * offsets.length));
      for (final r in out.tuning) {
        expect(r.safe, isTrue, reason: '${r.recordingId}: güvenli okuma yok');
        expect(r.stringRight, isTrue, reason: '${r.recordingId}: tel kilidi');
        expect(
          r.absErrorCents!,
          lessThan(1.5),
          reason:
              '${r.recordingId}: okunan ${r.readoutCents} ref ${r.refCents}',
        );
        switch (r.bandClass) {
          case BandClass.tuned:
            expect(
              r.readoutKind,
              TunerReadoutKind.inTune,
              reason: r.recordingId,
            );
          case BandClass.off:
            expect(r.bandRight, isTrue, reason: '${r.recordingId}: yön');
            expect(r.falseInTune, isFalse, reason: r.recordingId);
          case BandClass.mid:
            break; // ayrı sütun
        }
      }
    });

    test('nota + onset: bilinen notalar doğru, yanlış hedef kabul edilmez', () {
      const midis = [52, 55, 59, 62, 64, 67];
      final plucks = [
        for (var i = 0; i < midis.length; i++)
          (
            atMs: 1000.0 + i * 1500,
            f0Hz: _hz(midis[i]),
            seconds: 1.4,
            seed: 300 + i,
          ),
      ];
      final audio = _mix(plucks, totalSeconds: 12);
      final events = [
        for (var i = 0; i < midis.length; i++)
          ManifestEvent(
            id: 'n$i',
            type: EventType.note,
            targetMidi: midis[i],
            refOnsetMs: 1000.0 + i * 1500,
          ),
      ];
      final rec = _rec('notes', events, silenceEndMs: 800);
      final out = runEvaluation(
        Manifest(root: null, recordings: [rec]),
        loadAudio: (_) => audio,
        observationConfig: _obs,
        engine: engine,
      );
      expect(out.failed, isEmpty);
      expect(out.notes, hasLength(midis.length));
      for (final n in out.notes) {
        expect(n.mark, PracticeMark.correct, reason: n.eventId);
        for (final e in n.wrong.entries) {
          expect(
            n.wrong[e.key],
            isNot(PracticeMark.correct),
            reason:
                '${n.eventId}: hedef ${e.key} yarım ton yanlış kabul edildi',
          );
        }
        expect(n.observationHit, isTrue, reason: '${n.eventId}: gözlem');
      }
      final onset = out.onsets['notes']!;
      expect(onset.matched, midis.length);
      expect(onset.missed, 0);
      expect(onset.extra, 0);
      expect(onset.f, 1);
    });
  });

  group('değerlendirici mantığı: betikli motorla elle hesap', () {
    EngineFn scripted({required double readoutCents}) {
      final preset = TuningPresets.guitarStandard;
      return (q) => switch (q) {
        TunerQuery() => TunerAnswer(
          guideTuner(
            mode: q.mode,
            preset: preset,
            reading: TunerPitch(f0Hz: _hz(45, readoutCents), confident: true),
          ),
        ),
        AttackQuery() => AttackAnswer([
          (1000 * _sr / 1000).round(),
          (2020 * _sr / 1000).round(), // referanstan +20 ms
          (3500 * _sr / 1000).round(), // fazla
        ]),
        _ => throw UnimplementedError('$q'),
      };
    }

    test('akort olayı: ilk güvenli okuma ve hata', () {
      final audio = Audio(Float64List(8 * _sr), _sr);
      const ev = ManifestEvent(
        id: 'e',
        type: EventType.tuning,
        targetMidi: 45,
        stringIndex: 1,
        refCents: 10,
        refOnsetMs: 1000,
      );
      final r = evaluateTuningEvent(
        audio,
        (db: -80, method: 'test'),
        _rec('x', const [ev]),
        ev,
        scripted(readoutCents: 9),
      );
      expect(r.safe, isTrue);
      expect(r.readoutCents, closeTo(9, 1e-6));
      expect(r.absErrorCents, closeTo(1, 1e-6));
      // 9 c > 5 c bandı: "akortlu değil", + yön → gevşet
      expect(r.readoutKind, TunerReadoutKind.measured);
      expect(r.bandRight, isTrue);
      // F11: betikli motor ilk tick'te (olaydan 250 ms sonra) güvenli okuma
      // verir → ilk güvenli okuma süresi TAM 250 ms, tick sayısı 1.
      expect(r.firstSafeMs, 250.0);
      expect(r.ticks, 1);
      expect(r.stringRight, isTrue);
    });

    test('onset: betikli atak listesinden eşleşme sayıları', () {
      final audio = Audio(Float64List(5 * _sr), _sr);
      final rec = _rec('o', [
        const ManifestEvent(id: 'a', type: EventType.rhythm, refOnsetMs: 1000),
        const ManifestEvent(id: 'b', type: EventType.rhythm, refOnsetMs: 2000),
        const ManifestEvent(id: 'c', type: EventType.rhythm, refOnsetMs: 3000),
      ]);
      final c = evaluateRecordingOnsets(
        audio,
        Float64List(5 * _sr),
        rec,
        scripted(readoutCents: 0),
      );
      expect(c.matched, 2);
      expect(c.missed, 1);
      expect(c.extra, 1);
      expect(c.errorsMs.first, closeTo(0, 0.05));
      expect(c.errorsMs.last, closeTo(20, 0.05));
    });

    test('onset bölgesi: bölge dışı atak "fazla" sayılmaz', () {
      final audio = Audio(Float64List(5 * _sr), _sr);
      final rec = _rec(
        'o',
        [
          const ManifestEvent(
            id: 'a',
            type: EventType.rhythm,
            refOnsetMs: 1000,
          ),
          const ManifestEvent(
            id: 'b',
            type: EventType.rhythm,
            refOnsetMs: 2000,
          ),
        ],
        regions: const [(500, 2500)],
      );
      final c = evaluateRecordingOnsets(
        audio,
        Float64List(5 * _sr),
        rec,
        scripted(readoutCents: 0),
      );
      expect(c.matched, 2);
      expect(c.extra, 0, reason: '3500 ms bölge dışı');
    });

    test('pencere dosya sonunu aşarsa olay ATLANIR ve adıyla sayılır', () {
      final audio = Audio(Float64List(2 * _sr), _sr);
      final rec = _rec('s', [
        const ManifestEvent(
          id: 'late',
          type: EventType.note,
          targetMidi: 64,
          refOnsetMs: 1900,
        ),
      ]);
      expect(
        () => evaluateNoteEvent(
          audio,
          Float64List(2 * _sr),
          (db: -80, method: 'test'),
          rec,
          rec.events.single,
          scripted(readoutCents: 0),
          observationConfig: _obs,
        ),
        throwsA(isA<SkipEvent>()),
      );
    });

    test('akort: pencere dosya sonunu aşarsa olay ATLANIR, "ret" sayılmaz', () {
      // 3 sn ses; 'ok' olayı 500 ms'de (10 tick), 'late' olayı 2900 ms'de:
      // ilk tick (+250 ms) kayıt sonunu aşar → hiç tick yok.
      final audio = Audio(Float64List(3 * _sr), _sr);
      const late = ManifestEvent(
        id: 'late',
        type: EventType.tuning,
        targetMidi: 45,
        stringIndex: 1,
        refCents: 0,
        refOnsetMs: 2900,
      );
      expect(
        () => evaluateTuningEvent(
          audio,
          (db: -80, method: 'test'),
          _rec('t', const [late]),
          late,
          scripted(readoutCents: 0),
        ),
        throwsA(
          isA<SkipEvent>().having((e) => e.reason, 'neden', contains('tick')),
        ),
      );

      const ok = ManifestEvent(
        id: 'ok',
        type: EventType.tuning,
        targetMidi: 45,
        stringIndex: 1,
        refCents: 0,
        refOnsetMs: 500,
      );
      final out = runEvaluation(
        Manifest(
          root: null,
          recordings: [
            _rec('t', const [ok, late]),
          ],
        ),
        loadAudio: (_) => audio,
        observationConfig: _obs,
        engine: scripted(readoutCents: 0),
      );
      expect(out.tuning, hasLength(1));
      expect(out.tuning.single.eventId, 'ok');
      expect(out.skipped, hasLength(1));
      expect(out.skipped.single.event, 'late');
      expect(out.failed, isEmpty);
      final sayim = aggregate(out, label: 'TEST')['sayim'] as Map;
      expect(sayim['atlanan'], hasLength(1));
      // "ret" olarak sayılmadı: tek işlenen olay güvenli okumalı.
      final hucre =
          (aggregate(out, label: 'TEST')['hucreler'] as List).single as Map;
      final akort = hucre['akort'] as Map;
      expect(akort['olay'], 1);
      expect((akort['ret'] as Map)['basari'], 0);
    });

    test('aynı WAV\'ı gösteren kayıt blokları dosyayı bir kez yükler', () {
      final loads = <String>[];
      Audio loader(ManifestRecording r) {
        loads.add(r.path);
        return Audio(Float64List(3 * _sr), _sr);
      }

      const ev = ManifestEvent(
        id: 'e',
        type: EventType.tuning,
        targetMidi: 45,
        stringIndex: 1,
        refCents: 0,
        refOnsetMs: 500,
      );
      final out = runEvaluation(
        Manifest(
          root: null,
          recordings: [
            // Aynı WAV'ın iki alışı: biri S bölümlü (oda tabanı S medyanı),
            // diğeri S'siz (yedek p10); sonra başka bir dosya.
            _rec('b1', const [ev], path: 'blok.wav', silenceEndMs: 1000),
            _rec('b2', const [ev], path: 'blok.wav'),
            _rec('c', const [ev], path: 'diger.wav'),
          ],
        ),
        loadAudio: loader,
        observationConfig: _obs,
        engine: scripted(readoutCents: 0),
      );
      expect(loads, ['blok.wav', 'diger.wav']);
      expect(out.tuning, hasLength(3));
      expect(out.floorMethods, {
        'S bölümü medyanı': 1,
        'tüm kayıt p10 (yedek)': 2,
      });
      // sonuca ve rapora geçer
      final res = aggregate(out, label: 'TEST');
      expect((res['sayim'] as Map)['oda_tabani_yontemi'], {
        'S bölümü medyanı': 1,
        'tüm kayıt p10 (yedek)': 2,
      });
      expect(renderMarkdown(res, title: 'T'), contains('oda tabanı yöntemi'));
    });
  });
}
