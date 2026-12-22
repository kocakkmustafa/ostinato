// OST-062 (R0 spike): Rust'ı Dart/Flutter "native assets" (build hooks)
// yoluyla derler ve uygulamaya gömer. Cargokit KULLANILMAZ (depo arşivli;
// Rust Planı §3).
//
// `rust/rust-toolchain.toml` somut sürüm ister (`stable` yasak) ve hedef
// listesi doğrulanır; sürüm yükseltmesi ayrı PR'dır.
import 'package:flutter_rust_bridge_hooks/flutter_rust_bridge_hooks.dart';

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
      // Android 16 KB sayfa (Google Play 2027-02-01): NDK r28+ bağlayıcı varsayılanı
      // 16 KB, r27 ve eskisi 4 KB. Flutter hook'a o makinenin NDK'sini verir
      // (build.gradle.kts `ndkVersion` DEĞİL): CI 2026-12-02'de runner NDK'siyle
      // arm64-v8a/x86_64 `libostinato_native.so` PT_LOAD hizası 4096 çıktı, yerelde
      // (NDK 30) 16384. Hizayı NDK'ye bırakmamak için bayrak AÇIKÇA verilir
      // (yalnız 64-bit hedefler; armeabi-v7a 32-bit, şart dışı).
      extraCargoEnvironmentVariables: <String, String>{
        'CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS':
            '-C link-arg=-Wl,-z,max-page-size=16384',
        'CARGO_TARGET_X86_64_LINUX_ANDROID_RUSTFLAGS':
            '-C link-arg=-Wl,-z,max-page-size=16384',
      },
    ).run(input: input, output: output);

    // YENİ-40: örnek ve hata deneyi işlevleri ayrı bir kitaplıktır ve yalnız
    // ana makine hedefinde (`flutter test`) derlenir. Uygulama yalnız iOS ve
    // Android içindir; paketine girmez.
    if (_isTestHost(input)) {
      await const FlutterRustBridgeNativeAssetsBuilder(
        assetName: 'test/support/rust_probe/frb_generated.io.dart',
        cratePath: 'rust/probe',
        extraCargoBuildArgs: <String>['--locked'],
      ).run(input: input, output: output);
    }
  });
}

/// Hedef işletim sistemi bilinmiyorsa `false`: sonda yalnız açıkça istenir.
bool _isTestHost(BuildInput input) {
  final extensions = input.config.json['extensions'];
  final code = extensions is Map ? extensions['code_assets'] : null;
  final os = code is Map ? code['target_os'] : null;
  return os == 'macos' || os == 'linux';
}
