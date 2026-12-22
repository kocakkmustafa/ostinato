//! B6 eşitleme: saf birleştirme/çakışma mantığı (OST-012 dilim 1, K-122).
//!
//! Ağ, depolama ve arayüz burada YOK. Dart'a `api` açar; oradan gelen kaydı
//! önce `rust/src/progress.rs` denetler (O2-086).

mod merge;

pub use merge::{Attempt, Check, Entry, Ledger, MergeError, Part, Pass, Payload};
