// OST-062 (R0 spike): Rust'ı Dart/Flutter "native assets" (build hooks)
// yoluyla derler ve uygulamaya gömer. Cargokit KULLANILMAZ (depo arşivli;
// Rust Planı §3). Ürün davranışı değişmez: üretilen bağlantı hiçbir ekrana
// bağlı değildir, yalnız `test/rust_smoke_test.dart` yükler.
//
// `rust/rust-toolchain.toml` somut sürüm ister (`stable` yasak) ve hedef
// listesi doğrulanır; sürüm yükseltmesi ayrı PR'dır.
import 'package:flutter_rust_bridge_hooks/flutter_rust_bridge_hooks.dart';
import 'package:hooks/hooks.dart';

Future<void> main(List<String> args) async {
  await build(args, (input, output) async {
    await const FlutterRustBridgeNativeAssetsBuilder(
      // `flutter_rust_bridge_codegen generate` bu kütüphaneyi üretir
      // (flutter_rust_bridge.yaml: dart_output: ../lib/src/rust).
      assetName: 'src/rust/frb_generated.io.dart',
      cratePath: 'rust',
      // native_toolchain_rust `--locked` GEÇİRMEZ (kaynak okundu, 1.0.4+0):
      // Cargo.lock dışına çıkılırsa derleme sessizce başka sürüm çözmesin.
      extraCargoBuildArgs: <String>['--locked'],
    ).run(input: input, output: output);
  });
}
