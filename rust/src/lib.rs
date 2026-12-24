//! Ostinato Rust çekirdeği.
//!
//! Dart'a açılan yüzey yalnız `api` modülüdür;
//! `frb_generated` `flutter_rust_bridge_codegen generate` çıktısıdır
//! (elle düzenlenmez; bkz. `rust/README.md`).

pub mod api;

// R2 saf DSP çekirdeği (OST-064): Dart'a AÇILMAZ, ürün koduna bağlanmaz (R4'te).
pub mod dsp;

// B6 saf birleştirme/çakışma mantığı (OST-012): Dart'a yalnız `api` ile açılır.
pub mod sync;

// Dart kaydı ↔ `sync` kaydı: denetim ve çeviri (O2-086).
mod progress;

// Dart nota yargısı isteği ↔ `judge` türleri: çeviri (O2-145).
mod note_run;

// Piyano çalışı ↔ `practice` türleri: çeviri (O2-163).
mod key_run;

// OST-080 saf FSRS-6 zamanlayıcı çekirdeği: Dart'a AÇILMAZ.
pub mod srs;

// OST-068 R6 dilim 2 saf pratik döngüsü kümesi: Dart'a AÇILMAZ.
pub mod practice;

// OST-068 R6 dilim 1: saf haftalık hedef mantığı (Dart `weekly_goal.dart` portu): Dart'a AÇILMAZ.
pub mod retention;

// YENİ-54 dilim 1: saf alıştırma üreteci çekirdeği (köprüsüz): Dart'a AÇILMAZ.
pub mod drill;

// OST-068 R6 (O2-140): v1 ders dosyasını okuma: Dart'a AÇILMAZ.
pub mod lesson;

// OST-068 R6 (O2-142): katalog, açılma durumu, bölüm bölüm sınav: Dart'a AÇILMAZ.
pub mod level;

// OST-067 R5 (O2-138): örnek ses üretimi: Dart'a AÇILMAZ.
pub mod sound;

// OST-067 R5 (O2-139): pratik ekranının nota yargısı ve ipuçları: Dart'a yalnız `api` ile, yalnız nota yargısı açılır (O2-145).
pub mod judge;

// O2-158: ses alıştırmalarının Dart kapısı; yalnız `api` çağırır.
mod voice_door;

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
