//! Alıştırma üreteci saf çekirdeği (YENİ-54 dilim 1, K-122).
//!
//! Tohumlu rastgele → soru yapısı. Saat, dosya, ağ YOK; panik YOK (hata
//! `Result`). Dart'a açılmaz (`api` dışında); köprü sonraki dilimdedir.

mod diagram;
mod rng;
mod symbol;
mod triad;

pub use diagram::generate_open_chord_names;
pub use symbol::{generate_symbol_match, SymbolSet};
pub use triad::{generate_triad_quality, TriadParams};

/// Soru türü.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum QuestionKind {
    SymbolMatch,
    DiagramMatch,
    TriadQuality,
}

/// Üretilen tek soru: `options[answer]` tek doğru cevaptır.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Question {
    pub kind: QuestionKind,
    /// Sorulan şey (durum anahtarı, akor adı, romen rakamı).
    pub subject: String,
    /// Ek bağlam (ör. tonalite); yoksa `None`.
    pub context: Option<String>,
    pub options: Vec<String>,
    pub answer: usize,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DrillError {
    /// Parametre kullanılamaz (boş liste, tekrar, bilinmeyen anahtar).
    InvalidParams(String),
    /// İşlev henüz yazılmadı.
    NotImplemented,
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::expect_used, clippy::indexing_slicing)]
pub(crate) mod testkit {
    use super::*;

    pub const SEEDS: u64 = 1500;

    /// Her soru için: cevap seçeneklerin içinde, seçenekler benzersiz.
    pub fn check_shape(q: &Question) {
        assert!(q.answer < q.options.len(), "cevap aralık dışı");
        let mut s = q.options.clone();
        s.sort();
        s.dedup();
        assert_eq!(s.len(), q.options.len(), "seçenekler benzersiz değil");
        assert!(q.options.len() >= 2);
    }

    /// Cevap konumu dağılımı rastgeleye yakın ve cevap uzunluk sırasından
    /// belli olmuyor: en uzun / en kısa seçenek olma oranı sınırlı.
    pub fn check_stats(qs: &[Question]) {
        let n = qs.len() as f64;
        let k = qs[0].options.len();
        let mut pos = vec![0usize; k];
        let (mut longest, mut shortest) = (0usize, 0usize);
        for q in qs {
            pos[q.answer] += 1;
            let len = q.options[q.answer].chars().count();
            let max = q.options.iter().map(|o| o.chars().count()).max().unwrap();
            let min = q.options.iter().map(|o| o.chars().count()).min().unwrap();
            let uniq_max = q
                .options
                .iter()
                .filter(|o| o.chars().count() == max)
                .count()
                == 1;
            let uniq_min = q
                .options
                .iter()
                .filter(|o| o.chars().count() == min)
                .count()
                == 1;
            if uniq_max && len == max {
                longest += 1;
            }
            if uniq_min && len == min {
                shortest += 1;
            }
        }
        let expect = n / k as f64;
        for c in &pos {
            let c = *c as f64;
            assert!(
                c > expect * 0.7 && c < expect * 1.3,
                "konum dağılımı bozuk: {pos:?}"
            );
        }
        assert!(
            (longest as f64) < n * 0.75,
            "cevap hep en uzun: {longest}/{n}"
        );
        assert!(
            (shortest as f64) < n * 0.75,
            "cevap hep en kısa: {shortest}/{n}"
        );
    }
}
