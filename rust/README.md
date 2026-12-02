# rust/ — Ostinato Rust çekirdeği (OST-062, R0 spike)

Bu dizin yalnız **maliyet ölçümü** içindir: ürün koduna (`lib/app/**`) bağlı
değildir, hiçbir ekran Rust'ı çağırmaz. Plan: vault'ta `🦀 Rust Planı — Ostinato`
(§3 köprü, §4 derleme/CI, §7 sıra).

## Yapı
| Yol | Ne |
|---|---|
| `Cargo.toml`, `Cargo.lock` | tek crate `ostinato_native` (`staticlib` + `cdylib`); `panic = "unwind"` |
| `rust-toolchain.toml` | Rust sürümü **somut** sabit (`stable` yasak) + hedefler |
| `src/api/` | Dart'a açılan yüzey (saf işlevler) — `flutter_rust_bridge` girdisi |
| `src/frb_generated.rs` | **üretilmiş**; elle düzenlenmez |
| `flutter_rust_bridge.yaml` | codegen yapılandırması |
| `deny.toml`, `about.toml` | lisans / açık / yasak-crate / kaynak kapısı; lisans listesi üretimi |
| `third_party_licenses.json` | `cargo about` çıktısı (uygulamadaki lisans sayfasının girdisi, OST-076) |

Dart tarafı: `hook/build.dart` (native assets; Cargokit YOK) ve üretilmiş
`lib/src/rust/` (elle düzenlenmez).

## Komutlar (depo kökünden; sürümler `rust-toolchain.toml` ile sabit)
```sh
# Kod üretimi (flutter_rust_bridge_codegen 2.13.0, cargo-expand gerekir)
flutter_rust_bridge_codegen generate --config-file rust/flutter_rust_bridge.yaml \
  --no-web --no-build-runner --no-auto-upgrade-dependency

# Rust kapıları
(cd rust && cargo fmt --check && cargo clippy --locked --all-targets -- -D warnings && cargo test --locked)
(cd rust && cargo deny check)
(cd rust && cargo about generate --format json -o third_party_licenses.json)

# Dart ↔ Rust duman testi
flutter test test/rust_smoke_test.dart

# Ölçüm ve kapı betikleri
tool/rust_size_report.sh cargo-android     # 3 ABI .so boyutu
tool/check_16kb_pages.sh <so|dizin|apk|aab>
tool/check_undefined_symbols.sh <so|Mach-O>
```

## Kurallar
- `flutter_rust_bridge` Rust, Dart ve codegen sürümleri **birebir eşit** (2.13.0).
- Sıcak yolda `unwrap`/`expect`/dizin erişimi/`panic!` yasak (`[lints.clippy]`); yalnız bilinçli sonda (`panic_probe`) izinli.
- Rust saf hesapta kalır: dosya, ağ, saat, rastgelelik yok (gizlilik manifestosu ve "ham ses cihazdan çıkmaz" garantisi). Ağ crate'leri `deny.toml` ile yasak.
- Araç zinciri sürümünü yükseltmek ayrı PR'dır; yayın makbuzu `rustc -vV` ve bu dosyaların SHA-256'sını taşır.
