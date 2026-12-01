//! Ostinato Rust çekirdeği (OST-062 R0 spike).
//!
//! Bu crate R0'da yalnız köprü ve derleme maliyetini ölçer: ürün koduna
//! bağlı DEĞİLDİR. Dart'a açılan yüzey `api` modülündedir;
//! `frb_generated` `flutter_rust_bridge_codegen generate` çıktısıdır
//! (elle düzenlenmez; bkz. `rust/README.md`).

pub mod api;

// Üretilen kod unsafe/panic içerir; yazılan koddaki katı kuralları (Cargo.toml
// `[lints.clippy]`) bu modüle uygulamıyoruz. `api/` unsafe-yasaklıdır.
#[allow(
    clippy::all,
    clippy::pedantic,
    clippy::panic,
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing
)]
mod frb_generated;
