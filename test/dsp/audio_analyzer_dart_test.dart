// OST-063 R1 (b), (iii): `DartAudioAnalyzer` bugünkü saf işlevlerle AYNI sonucu
// verir (alan alan; sonuç türlerinde `operator ==` yok). Oracle'lar doğrudan
// saf işlevlerdir: `analyzeTunerBuffer`, `GuitarPitchObserver`,
// `measureSessionTuning`, `judgeNote`, `estimateRouteLatency`. Oracle kayarsa
// bu test kırmızı olur; yani 3 satırlık `measureTuning` kopyası sabitlenmiştir.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart'
    show measureSessionTuning;
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'dsp_test_support.dart';

/// Aynı denetimler iki çalıştırıcıyla koşar: gerçek `Isolate.run` (ürün yolu)
/// ve satır içi (kapsama yalnız ana isolate'ı görür; gövdeler orada da koşmalı).
void main() {
  group('Isolate.run (varsayılan)', () => suite(const DartAudioAnalyzer()));
  group(
    'satır içi çalıştırıcı',
    () => suite(const DartAudioAnalyzer(offMain: inlineRun)),
  );
}

void suite(DartAudioAnalyzer analyzer) {
  group('analyzeTuner ↔ analyzeTunerBuffer', () {
    Future<void> same(
      List<double> samples, {
      double floor = -90,
      PreciseTunerProfile profile = PreciseTunerProfile.guitar,
    }) async {
      final expected = analyzeTunerBuffer(
        samples,
        sampleRate: kRate,
        profile: profile,
        roomFloorDb: floor,
      );
      final actual = await analyzer.analyzeTuner(
        samples,
        kRate,
        floor,
        profile,
      );
      expectSameTuner(actual, expected);
    }

    test('temiz çekim: güvenli okuma, oracle ile eşit', () async {
      final x = pluck(110);
      expect(
        analyzeTunerBuffer(
          x,
          sampleRate: kRate,
          profile: PreciseTunerProfile.guitar,
          roomFloorDb: -90,
        ).reading,
        isNotNull,
        reason: 'girdi boş-geçiş olmasın: oracle okuma vermeli',
      );
      await same(x);
    });

    test('sessizlik, kısa örnek, boş örnek: aynı ret sebebi', () async {
      await same(List<double>.filled(kRate * 2, 0));
      await same(List<double>.filled(100, 0.1));
      await same(const <double>[]);
    });

    test('bas profili ve düşük taban gürültüsü', () async {
      await same(
        pluck(55, seconds: 2.0),
        profile: PreciseTunerProfile.bass,
        floor: -60,
      );
    });
  });

  group('observeNote ↔ GuitarPitchObserver', () {
    Future<GuitarNoteObservationResult> same(
      List<double> samples, {
      double floor = -60,
    }) async {
      final expected =
          GuitarPitchObserver(
            config: kPitchConfig,
            guard: kGuardConfig,
          ).observe(
            samples,
            sampleRate: kRate,
            tStartUs: 200000,
            roomFloorDb: floor,
          );
      final actual = await analyzer.observeNote(
        samples,
        kRate,
        200000,
        floor,
        pitch: kPitchConfig,
        guard: kGuardConfig,
      );
      expectSameObservation(actual, expected);
      return expected;
    }

    test('bilinen ton gözlenir (A2 = MIDI 45); oracle ile eşit', () async {
      final r = await same(tone(110));
      expect(r.observation?.midi, 45, reason: 'girdi boş-geçiş olmasın');
    });

    test('zayıf, kırpılmış, sonlu-olmayan, boş: aynı ret sebebi', () async {
      await same(tone(110, amplitude: .00001));
      expect(
        (await same(List<double>.filled(8192, 1))).reason,
        GuitarSingleNoteReason.clippedSignal,
      );
      expect(
        (await same([...tone(110)..[5] = double.nan])).reason,
        GuitarSingleNoteReason.invalidSamples,
      );
      await same(const <double>[]);
    });
  });

  group('measureTuning ↔ measureSessionTuning', () {
    Future<TuningMeasurement?> same(
      List<double> samples, {
      double floor = -90,
    }) async {
      final expected = measureSessionTuning(samples, kRate, floor);
      final actual = await analyzer.measureTuning(samples, kRate, 0, floor);
      expectSameTuning(actual, expected);
      return expected;
    }

    test('akort ölçümü: oracle ile eşit ve boş-geçiş değil', () async {
      final m = await same(pluck(110, pre: .2, seconds: 1.6));
      expect(m, isNotNull);
      expect(m!.midi, 45);
    });

    test('boş örnek null; tek ölçüme yetmeyen kısa tampon null', () async {
      expect(await same(const <double>[]), isNull);
      expect(await same(List<double>.filled(8192, .1)), isNull);
    });
  });

  group('judgeNote ↔ judgeNote', () {
    Future<NoteJudgement> same(NoteJudgeRequest r) async {
      final expected = judgeNote(r);
      final actual = await analyzer.judgeNote(r);
      expectSameJudgement(actual, expected);
      return expected;
    }

    test('doğru nota çalındı', () async {
      final j = await same(request(take(midi: 40)));
      expect(j.mark, PracticeMark.correct, reason: 'girdi boş-geçiş olmasın');
    });

    test('yanlış nota, çalınmadı, uygulama sesi: aynı hüküm', () async {
      expect(
        (await same(request(take(midi: 40), midi: 43))).mark,
        PracticeMark.differentNote,
      );
      expect((await same(request(take()))).mark, PracticeMark.couldNotHear);
      final p = await same(request(take(midi: 40), playback: true));
      expect(p.reason, HearingReason.appPlayback);
    });
  });

  group('estimateLatency ↔ estimateRouteLatency', () {
    Future<LatencyCalibrationResult> same(CalibrationRecording r) async {
      final expected = estimateRouteLatency(r);
      final actual = await analyzer.estimateLatency(r);
      expectSameLatency(actual, expected);
      return expected;
    }

    test(
      'döngü kaydı ölçülür; tıklamasız kayıt duyulmaz; kararsız kayıt',
      () async {
        for (final rate in [44100, 48000]) {
          final r = await same(recording(loopback(rate, 70), rate));
          expect(r, isA<LatencyMeasured>(), reason: 'rate $rate');
        }
        expect(
          await same(recording(noiseBuffer(7 * kRate), kRate)),
          isA<LatencyNotHeard>(),
        );
        final jitter = [for (var k = 0; k < 8; k++) k.isEven ? 0 : 529];
        expect(
          await same(
            recording(loopback(kRate, 70, jitterSamples: jitter), kRate),
          ),
          isA<LatencyUnsteady>(),
        );
      },
    );

    test('boş kayıt: duyulmaz', () async {
      final r = await same(recording(Float64List(0), kRate));
      expect(r, isA<LatencyNotHeard>());
    });
  });
}
