# rust/ — Ostinato Rust çekirdeği

Uygulamanın saf hesap çekirdeği. Bugün uygulamada çalışan tek çağrı kulak tekrar
zamanlayıcısıdır (`srs_schedule`). İlerleme birleştirmesi (`merge_progress`,
`delete_progress`, `restart_progress`) Dart'a açıktır, ama uygulama onu henüz çağırmaz
(O2-088). Pratik nota yargısı (`judge_practice_note`) da açıktır; onu yalnız ölçüm kipi
çağırır, uygulamada karar Dart yargısınındır (O2-145, `tool/judge_compare/README.md`). Plan: vault'ta `🦀 Rust Planı — Ostinato` (§3 köprü, §4 derleme/CI, §7 sıra).

## Yapı
| Yol | Ne |
|---|---|
| `Cargo.toml`, `Cargo.lock` | tek crate `ostinato_native` (`staticlib` + `cdylib`); `panic = "unwind"` |
| `rust-toolchain.toml` | Rust sürümü **somut** sabit (`stable` yasak) + hedefler |
| `src/api/` | Dart'a açılan yüzey (saf işlevler) — `flutter_rust_bridge` girdisi |
| `src/progress.rs` | Dart'tan gelen ilerleme kaydının denetimi: yanlış ya da daha yeni biçimli kayıt `ProgressError` olur |
| `src/frb_generated.rs` | **üretilmiş**; elle düzenlenmez |
| `probe/` | yalnız test: örnek işlevler ve bilinçli panik (`ostinato_probe`). Kendi kilidi vardır; `hook/build.dart` onu yalnız ana makinede derler, uygulama paketine girmez (O2-086) |
| `flutter_rust_bridge.yaml` | codegen yapılandırması |
| `deny.toml`, `about.toml` | lisans / açık / yasak-crate / kaynak kapısı; lisans listesi üretimi |
| `third_party_licenses.json` | `cargo about` çıktısı (uygulamadaki lisans sayfasının girdisi, OST-076); `about.json.hbs` şablonuyla üretilir, yerel yol içermez (OST-181) |

Dart tarafı: `hook/build.dart` (native assets; Cargokit YOK) ve üretilmiş
`lib/src/rust/` (elle düzenlenmez).

## Komutlar (depo kökünden; sürümler `rust-toolchain.toml` ile sabit)
```sh
# Kod üretimi (flutter_rust_bridge_codegen 2.13.0, cargo-expand gerekir)
flutter_rust_bridge_codegen generate --config-file rust/flutter_rust_bridge.yaml \
  --no-web --no-build-runner --no-auto-upgrade-dependency
# Test köprüsü (çıktı: test/support/rust_probe/)
flutter_rust_bridge_codegen generate --config-file rust/probe/flutter_rust_bridge.yaml \
  --no-web --no-build-runner --no-auto-upgrade-dependency

# Rust kapıları
(cd rust && cargo fmt --check && cargo clippy --locked --all-targets -- -D warnings && cargo test --locked)
(cd rust/probe && cargo fmt --check && cargo clippy --locked --all-targets -- -D warnings && cargo test --locked)
(cd rust && cargo deny check)
(cd rust && cargo about generate --locked about.json.hbs -o third_party_licenses.json)  # yol YAZMAZ (OST-181)

# Dart ↔ Rust duman testi
flutter test test/rust_smoke_test.dart

# Ölçüm ve kapı betikleri
tool/rust_size_report.sh cargo-android     # 3 ABI .so boyutu
tool/check_16kb_pages.sh <so|dizin|apk|aab>
tool/check_undefined_symbols.sh <so|Mach-O>
```

## R1 — eşitlik altyapısı (OST-063): `rust/parity/`
> **Geliştirici notu (PATH):** `flutter test` her koşuda Rust kancasını çalıştırır ve `rustup`'ı
> PATH'ten çağırır; yoksa açık hatayla kırılır. Önce: `export PATH="$HOME/.cargo/bin:$PATH"`.

`rust/parity` yalnız **test hedefidir** (uygulama ikilisine bağlanmaz). Dart oracle'ı altın vektöre
dışa aktarır, Rust aynı girdiyi işler ve fark `tolerances.v1.json`'daki eşikle ölçülür.

| Parça | Ne |
|---|---|
| `tool/rust_parity_export.dart` | Dart oracle → `rust/parity/golden/` (f64 LE ikili + `manifest.json`, SHA-256'lı; ≤ 4 MB) |
| `rust/parity/src/tolerance.rs` | Ölçütler (bağıl L2, mutlak, cent, ULP, tam eşit); NaN/Inf/boş/uzunluk farkı SESSİZ GEÇMEZ |
| `rust/parity/tolerances.v1.json` | Rust Planı §5.2'nin her satırı: ölçüt, eşik, plan kapısı (tek kaynak) |
| `rust/parity/src/{golden,harness}.rs` | Altın küme okuyucu (SHA doğrulamalı) + vaka koşucusu |
| `test/rust_parity/` | Sayım (44 gerçek + 8 sentetik + index), Dart ↔ Dart belirlenimcilik, köprü üzerinden DFT eşitliği |

```sh
export PATH="$HOME/.cargo/bin:$PATH"
# Altın kümeyi yeniden üret (Dart oracle davranışı bilerek değiştiyse; ağır iş sarmalayıcısıyla)
dart run tool/rust_parity_export.dart --out rust/parity/golden
# Dart ↔ Dart: commit'li küme ile BAYT eşit mi (aynı platformda)
dart run tool/rust_parity_export.dart --check rust/parity/golden
# Platformlar arası SAYISAL fark raporu (CI günlüğü, M2); çıkış 0
dart run tool/rust_parity_export.dart --check rust/parity/golden --report
# Rust harness'i + ölçüm raporu (M3 libm ULP, M4 DFT bağıl L2, M6 RMS dB)
(cd rust && cargo test --locked --workspace)
(cd rust && cargo test --locked -p ostinato_parity --test measure -- --nocapture)
# Rust satır kapsaması (parity crate ≥ %90; üretim crate'i ≥ %95, api + srs ≥ %98): cargo install cargo-llvm-cov --locked; rustup component add llvm-tools-preview
(cd rust && cargo llvm-cov clean --locked --workspace && cargo llvm-cov --locked --workspace --no-report)
(cd rust && cargo llvm-cov report -p ostinato_parity --summary-only --fail-under-lines 90)
(cd rust && cargo llvm-cov report --no-default-ignore-filename-regex --lcov --output-path target/native.lcov)
(cd rust && python3 ../tools/check_rust_native_coverage.py target/native.lcov)
```
Kurallar: eşik plan kapısından **gevşetilemez** (`guard.rs`; sıkılaştırma serbest, gevşetme Yönetim +
Orchestration kararı); altın küme Dart oracle **davranışına** bağlıdır — davranış değişince `--check`
kırmızı olur, küme yeniden üretilir ve değişiklik gözden geçirilir.

## R1 — Dart tarafı dikiş noktası (OST-063): `lib/src/dsp/`
`AudioAnalyzer` (5 yöntem) + `DartAudioAnalyzer` (bugünkü davranış) + `RustAudioAnalyzer` (yalnız yükleme, panik/hata
sınırı, Dart yedeğine düşüş; R1'de Rust'ta DSP YOK). `selectAudioAnalyzer` bayrağı OKUMAZ: değeri bileşim kökü verir,
varsayılan kapalı. Ürün çağıranı bağlı DEĞİL (R2). Katman kuralı `test/dsp/dsp_layer_guard_test.dart`ta sabit:
`lib/src/dsp` yalnız 3 saf `lib/app` tür dosyasını içe aktarır (liste yalnız küçülür); ağ, hesap, kanal, policy ve
controller kapanışta yok. Testler: `flutter test test/dsp`.

## Kurallar
- `flutter_rust_bridge` Rust, Dart ve codegen sürümleri **birebir eşit** (2.13.0).
- Sıcak yolda `unwrap`/`expect`/dizin erişimi/`panic!` yasak (`[lints.clippy]`); yalnız bilinçli sonda (`probe/` içindeki `panic_probe`) izinli.
- Dart tam sayıları köprüden `i64` geçer ve Rust'ta denetlenir: köprü dar türe sığmayan sayıyı sessizce keser.
- `probe/Cargo.lock` sürümleri `Cargo.lock` ile aynı kalır; `test/rust_smoke_test.dart` denetler.
  Dependabot ortak doğrudan bağımlılığı ikisinde tek PR'da yükseltir; geride kalan dolaylı crate için: `(cd rust/probe && cargo update -p <crate> --precise <sürüm>)`.
- Rust saf hesapta kalır: dosya, ağ, saat, rastgelelik yok (gizlilik manifestosu ve "ham ses cihazdan çıkmaz" garantisi). Ağ crate'leri `deny.toml` ile yasak.
- Araç zinciri sürümünü yükseltmek ayrı PR'dır; yayın makbuzu `rustc -vV` ve bu dosyaların SHA-256'sını taşır.
