// OST-063 R1 (b), (ii-b): GERÇEK Rust paniği. Köprü ana makine kütüphanesiyle
// başlatılır (R0 duman testi kalıbı); `native` içinde `panicProbe` çağrılır,
// `PanicException` sınırda yakalanır, sonuç Dart yedeğiyle eşit çıkar ve
// köprü panikten sonra yaşamaya devam eder.
import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary, PanicException;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/setup/latency_calibration.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato/src/dsp/rust_audio_analyzer.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'dsp_test_support.dart';

/// `flutter test`in native assets ile yerleştirdiği ana makine kütüphanesi
/// (R0 duman testiyle aynı yol kalıbı).
String _hostLibraryPath() {
  final (os, ext) = Platform.isMacOS
      ? ('macos', 'dylib')
      : Platform.isLinux
      ? ('linux', 'so')
      : throw UnsupportedError('yalnız macOS/Linux ana makine');
  final file = File(
    '${Directory.current.path}/build/native_assets/$os/libostinato_native.$ext',
  );
  if (!file.existsSync()) {
    fail('Rust kütüphanesi yok: ${file.path} (hook derlemesi çalışmadı mı?)');
  }
  return file.path;
}

/// Her yöntemi GERÇEK bir Rust paniğine bağlar (R2'de bu gövde frb çağrısı olur).
class PanickingNative implements AudioAnalyzer {
  int panics = 0;

  Future<Never> _panic() async {
    try {
      await panicProbe(message: 'r1-panic-probe');
    } on PanicException {
      panics++;
      rethrow;
    }
    throw StateError('panicProbe panik etmedi');
  }

  @override
  Future<TunerAnalysis> analyzeTuner(
    List<double> s,
    int r,
    double f,
    PreciseTunerProfile p,
  ) => _panic();
  @override
  Future<GuitarNoteObservationResult> observeNote(
    List<double> s,
    int r,
    int t,
    double f, {
    required GuitarSingleNoteConfig pitch,
    required GuitarObservationGuardConfig guard,
  }) => _panic();
  @override
  Future<TuningMeasurement?> measureTuning(
    List<double> s,
    int r,
    int t,
    double f,
  ) => _panic();
  @override
  Future<NoteJudgement> judgeNote(NoteJudgeRequest request) => _panic();
  @override
  Future<LatencyCalibrationResult> estimateLatency(
    CalibrationRecording recording,
  ) => _panic();
}

void main() {
  setUpAll(() async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(_hostLibraryPath()),
    );
  });

  tearDownAll(RustLib.dispose);

  test(
    'gerçek panik: PanicException sınırda yakalanır, sonuç Dart yedeğiyle eşit',
    () async {
      final native = PanickingNative();
      final a = RustAudioAnalyzer(
        fallback: const DartAudioAnalyzer(),
        native: native,
        loader: () async {},
      );
      const dart = DartAudioAnalyzer();

      final x = pluck(110);
      expectSameTuner(
        await a.analyzeTuner(x, kRate, -90, PreciseTunerProfile.guitar),
        await dart.analyzeTuner(x, kRate, -90, PreciseTunerProfile.guitar),
      );
      final tone110 = tone(110);
      expectSameObservation(
        await a.observeNote(
          tone110,
          kRate,
          200000,
          -60,
          pitch: kPitchConfig,
          guard: kGuardConfig,
        ),
        await dart.observeNote(
          tone110,
          kRate,
          200000,
          -60,
          pitch: kPitchConfig,
          guard: kGuardConfig,
        ),
      );
      expectSameTuning(
        await a.measureTuning(const <double>[], kRate, 0, -90),
        await dart.measureTuning(const <double>[], kRate, 0, -90),
      );
      final r = request(take(midi: 40));
      expectSameJudgement(await a.judgeNote(r), await dart.judgeNote(r));
      final rec = recording(loopback(kRate, 70), kRate);
      expectSameLatency(
        await a.estimateLatency(rec),
        await dart.estimateLatency(rec),
      );

      expect(native.panics, 5, reason: 'her yöntemde gerçek panik yaşandı');
      expect(a.fallbackCount, 5);
    },
  );

  test('varsayılan yükleyici: köprü ZATEN başlatılmışsa ikinci init denenmez, '
      'yükleme başarılı sayılır (yedeğe düşüş yok)', () async {
    final fallback = SentinelAnalyzer();
    final native = SentinelAnalyzer();
    // Birden çok örnek aynı süreçte: hiçbiri "iki kez init" hatasıyla Dart'a
    // kalıcı düşmemeli.
    final a = RustAudioAnalyzer(fallback: fallback, native: native);
    final b = RustAudioAnalyzer(fallback: fallback, native: native);
    await expectLater(
      a.judgeNote(request(take())),
      completion(same(SentinelAnalyzer.judgement)),
    );
    await expectLater(
      b.judgeNote(request(take())),
      completion(same(SentinelAnalyzer.judgement)),
    );
    expect(native.calls, 2);
    expect(fallback.calls, 0);
    expect(a.fallbackCount + b.fallbackCount, 0);
  });

  test('panikten sonra köprü sağlam: add ve ikinci panik çalışır', () async {
    final native = PanickingNative();
    final a = RustAudioAnalyzer(
      fallback: SentinelAnalyzer(),
      native: native,
      loader: () async {},
    );
    await a.judgeNote(request(take()));
    expect(add(a: 40, b: 2), 42);
    await a.judgeNote(request(take()));
    expect(native.panics, 2);
    expect(add(a: 1, b: 2), 3);
  });
}
