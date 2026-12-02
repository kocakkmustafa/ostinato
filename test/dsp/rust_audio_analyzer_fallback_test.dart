// OST-063 R1 (b), (ii-a): `RustAudioAnalyzer` Rust sınırından çıkan HER hatada
// ve yükleme başarısızlığında Dart yedeğine düşer. Burada Rust gerçekten
// çağrılmaz: yükleyici ve `native` enjekte edilir (gerçek panik: (ii-b) testi).
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato/src/dsp/rust_audio_analyzer.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'dsp_test_support.dart';

/// Beş yöntemi AYNI ANDA değil sırayla çağırır; sonuçlar yedek (Sentinel) ile
/// özdeş olmalıdır.
Future<void> expectAllFromSentinel(AudioAnalyzer a) async {
  expect(
    await a.analyzeTuner(
      const <double>[],
      kRate,
      -90,
      PreciseTunerProfile.guitar,
    ),
    same(SentinelAnalyzer.tuner),
  );
  expect(
    await a.observeNote(
      const <double>[],
      kRate,
      0,
      -90,
      pitch: kPitchConfig,
      guard: kGuardConfig,
    ),
    same(SentinelAnalyzer.note),
  );
  expect(
    await a.measureTuning(const <double>[], kRate, 0, -90),
    same(SentinelAnalyzer.tuning),
  );
  expect(await a.judgeNote(request(take())), same(SentinelAnalyzer.judgement));
  expect(
    await a.estimateLatency(recording(noiseBuffer(7 * kRate), kRate)),
    same(SentinelAnalyzer.latency),
  );
}

/// Yöntemleri `async` OLMADAN, doğrudan eşzamanlı fırlatan `native`.
class SyncThrowingAnalyzer implements AudioAnalyzer {
  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> s,
    int r,
    double f,
    PreciseTunerProfile p,
  ) => throw StateError('sync');
  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> s,
    int r,
    int t,
    double f, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) => throw StateError('sync');
  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> s,
    int r,
    int t,
    double f,
  ) => throw StateError('sync');
  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) =>
      throw StateError('sync');
  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) => throw StateError('sync');
}

void main() {
  test(
    'yükleyici hata atar: beş yöntem de yedekten; yükleyici TEK kez denenir',
    () async {
      var loads = 0;
      final fallback = SentinelAnalyzer();
      final native = SentinelAnalyzer();
      final a = RustAudioAnalyzer(
        fallback: fallback,
        native: native,
        loader: () async {
          loads++;
          throw StateError('dylib yok');
        },
      );
      await expectAllFromSentinel(a);
      expect(
        loads,
        1,
        reason: 'başarısız yükleme bellekte tutulur, fırtına yok',
      );
      expect(native.calls, 0, reason: 'yükleme olmadan native çağrılmaz');
      expect(fallback.calls, 5);
      expect(a.fallbackCount, 5);
    },
  );

  test('yükleyici hatası Dart yedeğiyle ALAN ALAN aynı sonucu verir', () async {
    final a = RustAudioAnalyzer(
      fallback: const DartAudioAnalyzer(),
      loader: () async => throw StateError('dylib yok'),
    );
    const dart = DartAudioAnalyzer();
    final x = pluck(110);
    expectSameTuner(
      await a.analyzeTuner(x, kRate, -90, PreciseTunerProfile.guitar),
      await dart.analyzeTuner(x, kRate, -90, PreciseTunerProfile.guitar),
    );
    final r = request(take(midi: 40));
    expectSameJudgement(await a.judgeNote(r), await dart.judgeNote(r));
    expect(a.fallbackCount, 2);
  });

  test('eşzamanlı ilk çağrılar yüklemeyi TEK kez yapar', () async {
    var loads = 0;
    final a = RustAudioAnalyzer(
      fallback: SentinelAnalyzer(),
      native: SentinelAnalyzer(),
      loader: () async {
        loads++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
    );
    await Future.wait(<Future<Object?>>[
      a.judgeNote(request(take())),
      a.measureTuning(const <double>[], kRate, 0, -90),
      a.estimateLatency(recording(noiseBuffer(7 * kRate), kRate)),
    ]);
    expect(loads, 1);
    expect(a.fallbackCount, 0);
  });

  test('eşzamanlı ilk çağrılar + hatalı yükleyici: yükleme TEK kez, '
      'hepsi yedekten', () async {
    var loads = 0;
    final a = RustAudioAnalyzer(
      fallback: SentinelAnalyzer(),
      native: SentinelAnalyzer(),
      loader: () async {
        loads++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        throw StateError('dylib yok');
      },
    );
    final results = await Future.wait(<Future<Object?>>[
      a.judgeNote(request(take())),
      a.measureTuning(const <double>[], kRate, 0, -90),
      a.estimateLatency(recording(noiseBuffer(7 * kRate), kRate)),
    ]);
    expect(results[0], same(SentinelAnalyzer.judgement));
    expect(results[1], same(SentinelAnalyzer.tuning));
    expect(results[2], same(SentinelAnalyzer.latency));
    expect(loads, 1);
    expect(a.fallbackCount, 3);
  });

  test(
    'yükleme başarılı, native başarılı: native sonucu, yedeğe düşüş YOK',
    () async {
      var loads = 0;
      final native = SentinelAnalyzer();
      final a = RustAudioAnalyzer(
        // Yedek çağrılırsa fırlatır: çağrılmadığının kanıtı.
        fallback: ThrowingAnalyzer(StateError('yedek çağrılmamalıydı')),
        native: native,
        loader: () async => loads++,
      );
      await expectAllFromSentinel(a);
      await expectAllFromSentinel(a);
      expect(loads, 1);
      expect(native.calls, 10);
      expect(a.fallbackCount, 0);
    },
  );

  for (final error in <Object>[
    StateError('rust sınırı'),
    'düz metin hata',
    const FormatException('biçim'),
    ArgumentError('arg'),
    UnimplementedError('R1: henüz port edilmedi'),
  ]) {
    test(
      'native her yöntemde ${error.runtimeType} atar: yedek, sonuç doğru',
      () async {
        final fallback = SentinelAnalyzer();
        final native = ThrowingAnalyzer(error);
        final a = RustAudioAnalyzer(
          fallback: fallback,
          native: native,
          loader: () async {},
        );
        await expectAllFromSentinel(a);
        expect(native.calls, 5);
        expect(fallback.calls, 5);
        expect(a.fallbackCount, 5);
      },
    );
  }

  test('native eşzamanlı (async olmadan) fırlatsa da yedeğe düşer', () async {
    final fallback = SentinelAnalyzer();
    final a = RustAudioAnalyzer(
      fallback: fallback,
      native: SyncThrowingAnalyzer(),
      loader: () async {},
    );
    await expectAllFromSentinel(a);
    expect(a.fallbackCount, 5);
  });

  test(
    'R1 varsayılan native: her çağrı yedeğe düşer, yedek sonucu döner',
    () async {
      final fallback = SentinelAnalyzer();
      final a = RustAudioAnalyzer(fallback: fallback, loader: () async {});
      await expectAllFromSentinel(a);
      expect(fallback.calls, 5);
      expect(a.fallbackCount, 5);
    },
  );

  test('varsayılan yükleyici + native: ana makinede yükleme başarısız olsa da '
      'olmasa da sonuç yedekten gelir', () async {
    final fallback = SentinelAnalyzer();
    final a = RustAudioAnalyzer(fallback: fallback);
    await expectAllFromSentinel(a);
    expect(fallback.calls, 5);
    expect(a.fallbackCount, 5);
  });

  test('yedeğin KENDİ hatası maskelenmez: dışarı çıkar', () async {
    final boom = StateError('yedek de patladı');
    final a = RustAudioAnalyzer(
      fallback: ThrowingAnalyzer(boom),
      native: ThrowingAnalyzer(StateError('native')),
      loader: () async {},
    );
    await expectLater(a.judgeNote(request(take())), throwsA(same(boom)));
    await expectLater(
      a.estimateLatency(recording(noiseBuffer(7 * kRate), kRate)),
      throwsA(same(boom)),
    );
    // Yükleme başarısızken de yedeğin hatası dışarı çıkar.
    final b = RustAudioAnalyzer(
      fallback: ThrowingAnalyzer(boom),
      loader: () async => throw StateError('dylib yok'),
    );
    await expectLater(
      b.measureTuning(const <double>[], kRate, 0, -90),
      throwsA(same(boom)),
    );
  });
}
