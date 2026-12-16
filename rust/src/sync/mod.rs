//! B6 eşitleme: saf birleştirme/çakışma mantığı (OST-012 dilim 1, K-122).
//!
//! Ağ, depolama ve arayüz burada YOK; Dart'a açılmaz (`api` dışında).

mod merge;

pub use merge::{Entry, Ledger, MergeError, Payload};
