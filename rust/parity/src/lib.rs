//! OST-063 (R1): Dart ↔ Rust davranış eşitliği altyapısı (Rust Planı §5).
//!
//! * [`tolerance`] — tek kaynaklı tolerans kütüphanesi (`tolerances.v1.json`);
//! * [`golden`] — Dart altın vektör kümesi okuyucusu (SHA-256 doğrulamalı);
//! * [`harness`] — altın vakaları bir Rust konusu üzerinde koşan karşılaştırıcı.
//!
//! Bu crate YALNIZ test hedefidir: uygulama ikilisine bağlanmaz.
#![forbid(unsafe_code)]

pub mod golden;
pub mod harness;
pub mod tolerance;
