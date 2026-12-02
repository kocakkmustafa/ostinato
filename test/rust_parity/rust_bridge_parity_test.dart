// OST-063 R1 · Dart tarafı harness girişi: altın vektör ↔ GERÇEK köprü (frb).
//
// Rust `cargo test` harness'i R0 işlevini `#[path]` ile dahil eder; bu test aynı
// karşılaştırmayı üretimde kullanılacak YOLDAN yapar (flutter_rust_bridge →
// native assets kitaplığı). Eşik `rust/parity/tolerances.v1.json`'dan okunur
// (TEK KAYNAK); Dart'ta ikinci bir eşik tablosu YOKTUR.
//
// Ağır olabileceğinden yalnız DFT vakaları koşar (libm/RMS Rust tarafı testindedir).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';
import 'package:ostinato_audio/ostinato_audio.dart' show DftPlan;

const _golden = 'rust/parity/golden';

String _hostLibraryPath() {
  final (os, ext) = Platform.isMacOS
      ? ('macos', 'dylib')
      : Platform.isLinux
      ? ('linux', 'so')
      : throw UnsupportedError('yalnız macOS/Linux ana makine');
  final file = File(
    '${Directory.current.path}/build/native_assets/$os/libostinato_native.$ext',
  );
  if (!file.existsSync()) fail('Rust kitaplığı yok: ${file.path}');
  return file.path;
}

Float64List _read(Map<String, Map<String, dynamic>> files, String id) {
  final bytes = File('$_golden/${files[id]!['path']}').readAsBytesSync();
  return Float64List.sublistView(Uint8List.fromList(bytes));
}

double _relL2(List<double> expected, List<double> actual) {
  var diff = 0.0, norm = 0.0;
  for (var i = 0; i < expected.length; i++) {
    final d = expected[i] - actual[i];
    diff += d * d;
    norm += expected[i] * expected[i];
  }
  return norm > 0 ? math.sqrt(diff / norm) : math.sqrt(diff);
}

void main() {
  late Map<String, dynamic> manifest;
  late Map<String, Map<String, dynamic>> files;
  late double threshold;

  setUpAll(() async {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(_hostLibraryPath()),
    );
    manifest =
        jsonDecode(File('$_golden/manifest.json').readAsStringSync())
            as Map<String, dynamic>;
    files = {
      for (final f in (manifest['files'] as List).cast<Map<String, dynamic>>())
        f['id'] as String: f,
    };
    final rows =
        (jsonDecode(File('rust/parity/tolerances.v1.json').readAsStringSync())
                as Map<String, dynamic>)['rows']
            as List;
    threshold =
        (rows.cast<Map<String, dynamic>>().firstWhere(
                  (r) => r['id'] == 'fft.rel_l2',
                )['threshold']
                as num)
            .toDouble();
  });

  tearDownAll(RustLib.dispose);

  test(
    'her DFT vakası: Rust (köprü) ↔ Dart DftPlan bağıl L2 ≤ tolerances.v1.json',
    () async {
      var checked = 0;
      for (final c
          in (manifest['cases'] as List).cast<Map<String, dynamic>>()) {
        if (c['kind'] != 'dft') continue;
        final input = _read(files, c['input'] as String);
        final expected = _read(files, c['expected'] as String);
        final actual = <double>[
          for (var k = 0; k <= input.length ~/ 2; k++)
            await dftMagnitude(samples: input, bin: k),
        ];
        expect(actual.length, expected.length, reason: c['id'] as String);
        final err = _relL2(expected, actual);
        expect(
          err,
          lessThanOrEqualTo(threshold),
          reason: '${c['id']}: rel L2 $err',
        );
        checked++;
      }
      expect(checked, greaterThanOrEqualTo(10));
    },
  );

  test(
    'sabotaj: eşik üstü sapma enjekte edilince karşılaştırıcı KIRMIZI verir',
    () async {
      final c = (manifest['cases'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((c) => c['id'] == 'fft.noise1000');
      final input = _read(files, c['input'] as String);
      final expected = _read(files, c['expected'] as String);
      final actual = <double>[
        for (var k = 0; k <= input.length ~/ 2; k++)
          (await dftMagnitude(samples: input, bin: k)) * (1 + 1e-6),
      ];
      expect(_relL2(expected, actual), greaterThan(threshold));
    },
  );

  test('boş girdi: Dart DftPlan(0) ve Rust ikisi de HATA verir', () async {
    expect(() => DftPlan(0), throwsA(isA<ArgumentError>()));
    await expectLater(
      dftMagnitude(samples: Float64List(0), bin: 0),
      throwsA(anything),
    );
  });
}
