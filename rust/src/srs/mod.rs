//! Aralıklı tekrar: FSRS-6 zamanlayıcı çekirdeği (OST-080 dilim 1, K-122).
//!
//! Saf Rust, bağımlılıksız; saat ve rastgelelik YOK (geçen gün girdidir).
//! Dart'a açılmaz (`api` dışında).

mod fsrs;

pub use fsrs::{
    FsrsError, MemoryState, Params, Rating, DEFAULT_PARAMETERS, MAX_DIFFICULTY, MIN_DIFFICULTY,
    S_MIN,
};
