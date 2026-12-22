//! Yalnız test: köprünün örnek ve hata deneyi işlevleri (bkz. `Cargo.toml`).

pub mod api;

// Üretilen kod unsafe/panic içerir (bkz. `rust/src/lib.rs`).
#[allow(
    clippy::all,
    clippy::pedantic,
    clippy::panic,
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing
)]
mod frb_generated;
