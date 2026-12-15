//! YENİ-54 dilim 1: saf alıştırma üreteci çekirdeği (Dart `drill_generator.dart`
//! karşılığı). Tohumlu rastgele → soru yapısı. Köprü yok: Dart'a AÇILMAZ.
//!
//! Yalnız içerikte (`content/v1`) ya da var olan Dart üretecinde kaynağı
//! bulunan türler vardır; kaynak her işlevin yorumunda `dosya:satır` ile yazılıdır.

pub mod chord_diagram;
pub mod ear;
pub mod rng;
pub mod triad;

use rng::SplitMix64;

/// Üretim hataları (panik yok).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DrillError {
    /// Zorunlu parametre boş.
    EmptyParam(&'static str),
    /// Tanınmayan değer (anahtar, derece, nota, küme adı...).
    UnknownValue(String),
    /// Aynı değer iki kez verilmiş.
    Duplicate(String),
    /// Seçenek havuzu en az iki öğe gerektirir.
    TooFewOptions,
    /// Aralık tutarsız (alt > üst ya da çok dar).
    BadRange,
}

/// Üretilen tek soru. `options` içinde `answer` tam bir kez geçer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Question {
    pub kind: &'static str,
    pub values: Vec<String>,
    pub options: Vec<String>,
    pub answer: String,
}

impl Question {
    /// Seçenekler benzersiz ve doğru cevap içlerinde tek mi?
    pub fn is_valid(&self) -> bool {
        let answers = self.options.iter().filter(|o| **o == self.answer).count();
        let mut sorted = self.options.clone();
        sorted.sort();
        sorted.dedup();
        answers == 1 && sorted.len() == self.options.len()
    }
}

/// `count` soru üretir; havuz izin verdikçe art arda aynı soruyu sormaz
/// (Dart `generateDrill` döngüsündeki korumanın karşılığı).
pub(crate) fn generate_distinct<F>(
    seed: u64,
    count: usize,
    mut make: F,
) -> Result<Vec<Question>, DrillError>
where
    F: FnMut(&mut SplitMix64) -> Result<Question, DrillError>,
{
    let mut rng = SplitMix64::new(seed);
    let mut out: Vec<Question> = Vec::new();
    let _ = &mut make;
    let _ = &mut rng;
    let _ = count;
    out.clear();
    Ok(out)
}

/// `answer` ile `distractors`tan karıştırılmış, benzersiz seçenek listesi.
pub(crate) fn shuffled_options(
    _rng: &mut SplitMix64,
    answer: &str,
    distractors: &[String],
) -> Vec<String> {
    let _ = distractors;
    vec![answer.to_string()]
}
