// OST-062 (R0 spike): Rust köprüsü duman testi. Ürün koduna BAĞLI değildir;
// yalnız şunları kanıtlar: (1) native assets ile derlenen kütüphane
// `flutter test` altında yüklenir, (2) saf bir işlev doğru sonuç döner
// (skaler ve `Vec<f64>` ↔ Float64List), (3) Rust paniği Dart'ta ÇÖKME değil
// yakalanabilir bir HATA olarak görünür ve kütüphane sonrasında kullanılabilir
// kalır (Rust Planı §7.4 md.4: `panic="unwind"` + sınırda yakalama).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary, PanicException;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

/// `flutter test`in native assets ile derleyip yerleştirdiği ana makine
/// kütüphanesi: `build/native_assets/<işletim sistemi>/lib<stem>.<uzantı>`
/// (`native_assets.json` bu dosyayı `package:ostinato/src/rust/frb_generated.io.dart`
/// kimliğine eşler). R0 bulgusu: frb'nin varsayılan yükleyicisi
/// `rust/target/release/` altına bakar ve `DynamicLibrary.open('package:…')`
/// kimliği çözmez; bu yüzden test yolu açıkça verir. Mobilde varsayılan
/// yükleyici paketlenmiş `.so` / `ostinato_native.framework` adını bulur
/// (cihaz testi gerekir).
String _hostLibraryPath() {
  final (os, ext) = Platform.isMacOS
      ? ('macos', 'dylib')
      : Platform.isLinux
      ? ('linux', 'so')
      : throw UnsupportedError('R0 duman testi yalnız macOS/Linux ana makine');
  final file = File(
    '${Directory.current.path}/build/native_assets/$os/libostinato_native.$ext',
  );
  if (!file.existsSync()) {
    fail('Rust kütüphanesi yok: ${file.path} (hook derlemesi çalışmadı mı?)');
  }
  return file.path;
}

void main() {
  setUpAll(() async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(_hostLibraryPath()),
    );
  });

  tearDownAll(RustLib.dispose);

  test('add: saf işlev, taşmada sarar', () {
    expect(add(a: 2, b: 3), 5);
    expect(add(a: 2147483647, b: 1), -2147483648);
  });

  test(
    'dftMagnitude: Float64List ↔ Vec<f64>, saf ton doğru kutuda tepe yapar',
    () async {
      const n = 8;
      final samples = Float64List.fromList(<double>[
        for (var i = 0; i < n; i++) math.cos(2 * math.pi * i / n),
      ]);
      expect(await dftMagnitude(samples: samples, bin: 1), closeTo(4.0, 1e-9));
      expect(await dftMagnitude(samples: samples, bin: 0), closeTo(0.0, 1e-9));
    },
  );

  test(
    'dftMagnitude: boş girdi ve aralık dışı kutu HATA verir (panik değil)',
    () async {
      await expectLater(
        dftMagnitude(samples: Float64List(0), bin: 0),
        throwsA(
          allOf(
            isNot(isA<PanicException>()),
            predicate((Object e) => e.toString().contains('samples is empty')),
          ),
        ),
      );
      await expectLater(
        dftMagnitude(samples: Float64List.fromList(<double>[1, 2]), bin: 2),
        throwsA(
          allOf(
            isNot(isA<PanicException>()),
            predicate((Object e) => e.toString().contains('out of range')),
          ),
        ),
      );
    },
  );

  test(
    'panik sınırı: Rust paniği Dart HATASI olur, kütüphane yaşamaya devam eder',
    () async {
      await expectLater(
        panicProbe(message: 'r0-panic-probe'),
        throwsA(
          isA<PanicException>().having(
            (e) => e.message,
            'message',
            contains('r0-panic-probe'),
          ),
        ),
      );
      // Panikten sonra köprü sağlam: aynı kütüphane normal çağrıya yanıt verir.
      expect(add(a: 40, b: 2), 42);
      expect(
        await dftMagnitude(
          samples: Float64List.fromList(<double>[1, 0]),
          bin: 0,
        ),
        closeTo(1.0, 1e-12),
      );
    },
  );
}
