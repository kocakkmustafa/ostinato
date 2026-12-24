//! YENİ-54 dilim 1: saf alıştırma üreteci çekirdeği (Dart `drill_generator.dart`
//! karşılığı). Tohumlu rastgele → soru yapısı. Dart'a yalnız `lesson_sets`
//! açılır (`api::drill`, O2-143).
//!
//! Yalnız içerikte (`content/v1`) ya da var olan Dart üretecinde kaynağı
//! bulunan türler vardır; kaynak her işlevin yorumunda `dosya:satır` ile yazılıdır.

pub mod chord_diagram;
pub mod ear;
pub mod lesson_sets;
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

/// Sorulabilecek bir satır: gösterilen değerler ve cevabı.
pub(crate) type Row = (Vec<String>, String);

/// Sorulara bakmadan verilen düzenli cevaplar (hep aynı; iki ya da üç cevap
/// dönüşümlü) en iyi durumda kaç soruyu tutturur?
pub(crate) fn best_pattern(answers: &[&str]) -> usize {
    (1..=3)
        .map(|period| {
            (0..period)
                .map(|start| {
                    let slot = || answers.iter().skip(start).step_by(period);
                    slot()
                        .map(|a| slot().filter(|b| *b == a).count())
                        .max()
                        .unwrap_or(0)
                })
                .sum()
        })
        .max()
        .unwrap_or(0)
}

/// `rows`tan `count` satır. Satır sayısı `count`tan çoksa hiçbiri iki kez
/// sorulmaz (eşitse sorulabilir: son soru elenerek bulunmasın; birkaç satırlı
/// cevapta da sorulabilir: önce cevap seçilir); art arda aynısı gelmez. Dört soru ve üstünde düzenli cevaplar (`best_pattern`) en çok dörtte
/// üçünü tutturur, yani hiçbir dersi geçirmez (yol haritası, YENİ-54).
///
/// # Errors
/// Bu satırlarla böyle bir küme çıkmıyor (örneğin hepsinin cevabı aynı).
pub(crate) fn draw(
    rng: &mut SplitMix64,
    count: usize,
    rows: &[Row],
) -> Result<Vec<Row>, DrillError> {
    for _ in 0..64 {
        let set = draw_once(rng, count, rows);
        let answers: Vec<&str> = set.iter().map(|r| r.1.as_str()).collect();
        if count < 4 || best_pattern(&answers) * 4 <= count * 3 {
            return Ok(set);
        }
    }
    Err(DrillError::TooFewOptions)
}

fn draw_once(rng: &mut SplitMix64, count: usize, rows: &[Row]) -> Vec<Row> {
    let mut answers: Vec<&String> = rows.iter().map(|r| &r.1).collect();
    answers.sort();
    answers.dedup();
    let shared = answers.len() < rows.len();
    // Birkaç satırlı cevapta sınır `draw`ın dörtte üçüdür: daha darı cevapların
    // sayısını belli eder ve soruya bakmadan verilen kâğıdı daha sık geçirir.
    let most = if shared {
        (count * 3 / 4).max(1)
    } else {
        count / 2 + 1
    };
    let mut out: Vec<Row> = Vec::new();
    while out.len() < count {
        let not_last = |r: &&Row| out.last() != Some(*r);
        let free = |a: &String| out.iter().filter(|o| o.1 == *a).count() < most;
        // Bir cevabın birkaç satırı varsa önce cevap seçilir: satırdan seçmek
        // cevapların sayısını sabitler (üçlülerde hep 5 minör, 3 eksik) ve sona
        // doğru tahmin ettirir. Satırı kalmayan cevap eski satırıyla sorulur.
        let next = if shared {
            let open: Vec<&&String> = answers.iter().filter(|a| free(a)).collect();
            open.get(rng.below(open.len())).map(|a| (**a).clone())
        } else {
            None
        };
        let fits = |r: &&Row| next.as_ref().map_or_else(|| free(&r.1), |a| r.1 == *a);
        let unseen = |r: &&Row| (!shared && rows.len() <= count) || !out.contains(*r);
        let mut from: Vec<&Row> = rows
            .iter()
            .filter(|r| not_last(r) && fits(r) && unseen(r))
            .collect();
        if from.is_empty() {
            from = rows.iter().filter(|r| not_last(r) && fits(r)).collect();
        }
        if from.is_empty() {
            from = rows.iter().filter(not_last).collect();
        }
        let Some(row) = from.get(rng.below(from.len())) else {
            break;
        };
        out.push((*row).clone());
    }
    out
}

/// En az iki, birbirinden farklı öğe.
pub(crate) fn checked(name: &'static str, items: &[&str]) -> Result<Vec<String>, DrillError> {
    if items.is_empty() {
        return Err(DrillError::EmptyParam(name));
    }
    for (i, item) in items.iter().enumerate() {
        if items.iter().take(i).any(|p| p == item) {
            return Err(DrillError::Duplicate((*item).to_string()));
        }
    }
    if items.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    Ok(items.iter().map(|i| (*i).to_string()).collect())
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
