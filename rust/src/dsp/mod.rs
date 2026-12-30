//! Saf DSP çekirdeği (OST-064 R2). Dart oracle (`packages/ostinato_audio`) ile
//! BİREBİR port: aynı işlem sırası, aynı yuvarlama (Rust çarp-topla birleştirmez).
//!
//! Hepsi saf f64 hesaptır: dosya, ağ, saat ya da rastgelelik yok (Rust Planı §4.2).
//! Bu modül Dart'a AÇILMAZ ve ürün koduna bağlanmaz (R4'te, Ses koluyla).
#![forbid(unsafe_code)]

pub mod aligner;
pub mod attack_locator;
pub mod fft;
pub mod gate;
pub mod latency;
pub mod neural_onset;
pub mod note_evaluator;
pub mod note_observer;
pub mod note_verifier;
pub mod onset;
pub mod onset_cache;
pub mod pitch_source;
pub mod precise_tuner;
pub mod tuner_guidance;
pub mod yin;
