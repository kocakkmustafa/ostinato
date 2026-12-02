// OST-063 R1 (b), (i): bayrak KAPALIYKEN Rust'a SIFIR dokunuş. Seçici bayrağı
// OKUMAZ (katman kararı K): değeri çağıran verir; varsayılan sabit `false`.
// Bu test bileşim kökünü taklit eder: bayrağı `lib/app`ten KENDİSİ okur ve
// seçiciye parametre olarak verir (testin `lib/app` okuması serbesttir).
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart'
    show ostinatoRustDspEnabled;
import 'package:ostinato/src/dsp/audio_analyzer.dart';
import 'package:ostinato/src/dsp/rust_audio_analyzer.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'dsp_test_support.dart';

/// `RustLib` bu test dosyasında HİÇ başlatılmaz; başlatılmışsa bir şey sızmıştır.
// ignore: invalid_use_of_internal_member
bool get _rustStarted => RustLib.instance.initialized;

void main() {
  test(
    'argümansız seçici Dart verir; fabrika sayacı 0, Rust başlamaz',
    () async {
      var factoryCalls = 0;
      final a = selectAudioAnalyzer();
      expect(a, isA<DartAudioAnalyzer>());
      // Fabrika verilse bile kapalıyken çağrılmaz.
      final b = selectAudioAnalyzer(
        rustFactory: (dart) {
          factoryCalls++;
          return RustAudioAnalyzer(fallback: dart);
        },
      );
      expect(b, isA<DartAudioAnalyzer>());
      await exerciseAll(a);
      await exerciseAll(b);
      expect(factoryCalls, 0);
      expect(_rustStarted, isFalse);
    },
  );

  test(
    'rustEnabled: false açıkça verilince de Dart; fabrika 0 çağrı',
    () async {
      var factoryCalls = 0;
      final a = selectAudioAnalyzer(
        rustEnabled: false,
        rustFactory: (dart) {
          factoryCalls++;
          return dart;
        },
      );
      expect(a, isA<DartAudioAnalyzer>());
      await exerciseAll(a);
      expect(factoryCalls, 0);
      expect(_rustStarted, isFalse);
    },
  );

  test(
    'bileşim kökü taklidi: bayrak kapalı → Dart, fabrika/yükleyici 0',
    () async {
      // Varsayılan derlemede bayrak kapalıdır (S1 sabotajı bunu `true` yapar).
      expect(
        ostinatoRustDspEnabled,
        isFalse,
        reason: 'OSTINATO_DEVDAY_RUST_DSP yalnız cihaz-günü profilinde açılır',
      );
      var factoryCalls = 0;
      final a = selectAudioAnalyzer(
        rustEnabled: ostinatoRustDspEnabled,
        rustFactory: (dart) {
          factoryCalls++;
          return RustAudioAnalyzer(fallback: dart);
        },
      );
      expect(a, isA<DartAudioAnalyzer>());
      await exerciseAll(a);
      expect(factoryCalls, 0);
      expect(_rustStarted, isFalse);
    },
  );

  test('rustEnabled: true → fabrika tam 1 kez, Dart yedeğiyle çağrılır', () {
    var factoryCalls = 0;
    AudioAnalyzer? seenFallback;
    final built = SentinelAnalyzer();
    final a = selectAudioAnalyzer(
      rustEnabled: true,
      rustFactory: (dart) {
        factoryCalls++;
        seenFallback = dart;
        return built;
      },
    );
    expect(factoryCalls, 1);
    expect(a, same(built));
    expect(seenFallback, isA<DartAudioAnalyzer>());
    expect(_rustStarted, isFalse);
  });

  test('rustEnabled: true, fabrikasız → RustAudioAnalyzer; yükleme tembel', () {
    final a = selectAudioAnalyzer(rustEnabled: true);
    expect(a, isA<RustAudioAnalyzer>());
    expect((a as RustAudioAnalyzer).fallbackCount, 0);
    // Oluşturmak köprüyü yüklemez: ilk çağrıya kadar hiçbir şey başlamaz.
    expect(_rustStarted, isFalse);
  });
}
