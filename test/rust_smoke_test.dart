// O2-086: örnek işlevler ve bilinçli panik artık test kütüphanesinde
// (`rust/probe`); uygulamaya giden kütüphanede olmadıkları en altta sınanır.
// OST-062 (R0 spike): Rust köprüsü duman testi. Ürün koduna BAĞLI değildir;
// yalnız şunları kanıtlar: (1) native assets ile derlenen kütüphane
// `flutter test` altında yüklenir, (2) saf bir işlev doğru sonuç döner
// (skaler ve `Vec<f64>` ↔ Float64List), (3) Rust paniği Dart'ta ÇÖKME değil
// yakalanabilir bir HATA olarak görünür ve kütüphane sonrasında kullanılabilir
// kalır (Rust Planı §7.4 md.4: `panic="unwind"` + sınırda yakalama).
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary, PanicException;
import 'package:flutter_test/flutter_test.dart';

import 'support/rust_host_library.dart';
import 'support/rust_probe/api.dart';
import 'support/rust_probe/frb_generated.dart';

/// Names and messages of two functions that must not ship. An asynchronous
/// bridge function keeps its name in the optimised library. A synchronous one
/// (`add`) does not; the list of bridge functions covers it.
const _testOnly = [
  'panic_probe',
  'dft_magnitude',
  'samples is empty',
  'is out of range for',
];

Set<String> _lockedVersions(String path) => {
  for (final m in RegExp(
    r'name = "([^"]+)"\nversion = "([^"]+)"',
  ).allMatches(File(path).readAsStringSync()))
    '${m[1]} ${m[2]}',
};

void main() {
  setUpAll(() async {
    await RustProbeLib.init(
      externalLibrary: ExternalLibrary.open(
        rustHostLibraryPath('ostinato_probe'),
      ),
    );
  });

  tearDownAll(RustProbeLib.dispose);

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

  test('a panic in a synchronous call is an error too', () {
    expect(
      () => panicProbeSync(message: 'sync-probe'),
      throwsA(
        isA<PanicException>().having(
          (e) => e.message,
          'message',
          contains('sync-probe'),
        ),
      ),
    );
    expect(add(a: 40, b: 2), 42);
  });

  test('the shipped library has no test-only function', () {
    List<String> found(String library) {
      final bytes = File(rustHostLibraryPath(library)).readAsBytesSync();
      final text = latin1.decode(bytes);
      return [
        for (final name in _testOnly)
          if (text.contains(name)) name,
      ];
    }

    // The probe library shows that the search can find them.
    expect(found('ostinato_probe'), _testOnly);
    expect(found('ostinato_native'), isEmpty);
  });

  test('the shipped library has exactly these bridge functions', () {
    final source = File('rust/src/frb_generated.rs').readAsStringSync();
    expect(
      [
        for (final m in RegExp(r'debug_name: "([^"]+)"').allMatches(source))
          m[1],
      ],
      unorderedEquals([
        'srs_schedule',
        'merge_progress',
        'delete_progress',
        'restart_progress',
        'judge_practice_note',
        'voice_drill_round',
        'voice_drill_verdict',
        'judge_key_run',
        'lesson_drill',
      ]),
    );
    // The hash of these function names is also in the built file.
    final hash = RegExp(
      r'FLUTTER_RUST_BRIDGE_CODEGEN_CONTENT_HASH: i32 = (-?\d+);',
    ).firstMatch(source)![1]!;
    final built = DynamicLibrary.open(rustHostLibraryPath('ostinato_native'))
        .lookupFunction<Int32 Function(), int Function()>(
          'frb_get_rust_content_hash',
        );
    expect(built(), int.parse(hash));
  });

  test('both manifests keep panic = "unwind"', () {
    for (final manifest in ['rust/Cargo.toml', 'rust/probe/Cargo.toml']) {
      final panic = RegExp(
        r'^\[profile\.release\]$[\s\S]*?^panic = "(\w+)"$',
        multiLine: true,
      ).firstMatch(File(manifest).readAsStringSync());
      expect(panic?[1], 'unwind', reason: manifest);
    }
  });

  test('the probe uses the same crate versions as the shipped library', () {
    final shipped = _lockedVersions('rust/Cargo.lock');
    final probe = _lockedVersions('rust/probe/Cargo.lock');
    expect(probe.length, greaterThan(10));
    expect(probe.difference(shipped), {'ostinato_probe 0.0.0'});
  });
}
