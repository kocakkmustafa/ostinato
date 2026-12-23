//! YENİ-54 dilim 1: saf alıştırma üreteci çekirdeği (Dart `drill_generator.dart`
//! karşılığı). Tohumlu rastgele → soru yapısı. Köprü yok: Dart'a AÇILMAZ.
//!
//! Yalnız içerikte (`content/v1`) ya da var olan Dart üretecinde kaynağı
//! bulunan türler vardır; kaynak her işlevin yorumunda `dosya:satır` ile yazılıdır.

pub mod chord_diagram;
pub mod ear;
pub mod open_string;
pub mod rng;
pub mod triad;
pub mod voice;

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
    while out.len() < count {
        let mut q = make(&mut rng)?;
        // Havuz küçükse (hep aynı soru çıkabilir) birkaç denemeden sonra kabul edilir.
        for _ in 0..8 {
            let same = out
                .last()
                .is_some_and(|p| p.kind == q.kind && p.values == q.values);
            if !same {
                break;
            }
            q = make(&mut rng)?;
        }
        out.push(q);
    }
    Ok(out)
}

/// `answer` ile `distractors`tan karıştırılmış, benzersiz seçenek listesi.
pub(crate) fn shuffled_options(
    rng: &mut SplitMix64,
    answer: &str,
    distractors: &[String],
) -> Vec<String> {
    let mut options = vec![answer.to_string()];
    for d in distractors {
        if !options.contains(d) {
            options.push(d.clone());
        }
    }
    rng.shuffle(&mut options);
    options
}
