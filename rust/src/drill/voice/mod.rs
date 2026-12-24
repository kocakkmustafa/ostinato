//! Ses kursunun alıştırmaları (O2-154): `content/v1/voc` içindeki 19 `drill`
//! bloğunun hepsi soru üretir. Dart'a yalnız `api` ile, `voice_door` üzerinden
//! açılır (O2-158).
//!
//! Girdi dersin kendi `Drill` bloğudur; tanınmayan küme, soru ya da değer
//! hata döner, sessizce atlanmaz. Duyulan sorular nota listesi verir
//! ([`Tone`]): dışarıdan kayıt yoktur, sesi uygulama üretir.
//!
//! - [`situations`]: durum → cevap (8 küme) ve daha az dikkatli cevaplar.
//! - `screen`: dereceler, heceler, ezgi haritası, blues, portede do.
//! - `heard`: yön, aynı/farklı, aralık adı, majör/minör, ilgili ton.

mod heard;
mod screen;
pub mod situations;

use super::ear::note_to_midi;
use super::rng::SplitMix64;
use super::DrillError;
use crate::lesson::json::Json;
use crate::lesson::v1::Drill;
pub use screen::AU_CLAIR;
use situations::SETS;

/// Bir soruda gösterilen seçenek sayısının üst sınırı. Görev yazısında sayılan en
/// uzun liste beştir (`voc-s4-m19-01`); altı ve yedi seçenekli iki kümeden doğru
/// cevapla birlikte beşi gösterilir.
const MAX_OPTIONS: usize = 5;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Timbre {
    /// Sade ton.
    Plain,
    /// Sese benzeyen ton.
    VoiceLike,
}

/// Çalınacak tek nota.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Tone {
    pub at_ms: u32,
    pub length_ms: u32,
    /// MIDI × 100: `6000` = C4, `6050` = yarım ses arası.
    pub cents: i32,
    /// Yüzde olarak ses şiddeti.
    pub gain: u32,
    pub timbre: Timbre,
}

/// Doğru cevap: `options` içindeki sıra numaraları.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Reply {
    One(usize),
    /// Hepsine dokunulur ("tap every do").
    Every(Vec<usize>),
    /// Seçenekler bu sıraya dizilir.
    InOrder(Vec<usize>),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VoiceQuestion {
    pub kind: &'static str,
    /// Ekranda gösterilenler; yalnız duyulan soruda boş.
    pub shown: Vec<String>,
    pub options: Vec<String>,
    pub reply: Reply,
    /// Sorunun sesi; ekran sorusunda boş.
    pub sound: Vec<Tone>,
    /// Her seçeneğin sesi ("listen to both"); yoksa boş.
    pub option_sounds: Vec<Vec<Tone>>,
    /// `options` içinde doğru cevaptan daha az dikkatli olanların sıra numaraları.
    pub dangerous: Vec<usize>,
}

impl VoiceQuestion {
    fn on_screen(
        kind: &'static str,
        shown: Vec<String>,
        options: Vec<String>,
        reply: Reply,
    ) -> Self {
        Self {
            kind,
            shown,
            options,
            reply,
            sound: Vec::new(),
            option_sounds: Vec::new(),
            dangerous: Vec::new(),
        }
    }

    /// Verilen cevap doğru mu? `Every` için sıra önemsizdir.
    fn is_right(&self, given: &Reply) -> bool {
        match (&self.reply, given) {
            (Reply::Every(a), Reply::Every(b)) => {
                let (mut a, mut b) = (a.clone(), b.clone());
                a.sort_unstable();
                b.sort_unstable();
                a == b
            }
            (a, b) => a == b,
        }
    }

    fn is_dangerous(&self, given: &Reply) -> bool {
        matches!(given, Reply::One(i) if self.dangerous.contains(i))
    }

    /// Seçenekler benzersiz, cevap içlerinde ve soru cevaplanabilir mi?
    #[must_use]
    pub fn is_valid(&self) -> bool {
        let n = self.options.len();
        let unique = |v: &[usize]| {
            let mut s = v.to_vec();
            s.sort_unstable();
            s.dedup();
            s.len() == v.len() && s.iter().all(|i| *i < n)
        };
        let mut options = self.options.clone();
        options.sort();
        options.dedup();
        let reply = match &self.reply {
            Reply::One(i) => *i < n,
            Reply::Every(v) => unique(v) && !v.is_empty() && v.len() < n,
            Reply::InOrder(v) => unique(v) && v.len() == n,
        };
        n >= 2
            && options.len() == n
            && reply
            && !(self.shown.is_empty() && self.sound.is_empty())
            && (self.option_sounds.is_empty() || self.option_sounds.len() == n)
            && unique(&self.dangerous)
            && !matches!(&self.reply, Reply::One(i) if self.dangerous.contains(i))
    }
}

/// Bir bloğun soruları.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Round {
    pub questions: Vec<VoiceQuestion>,
    /// Bütün durumların cevabı AYNI: tur hiçbir şey ölçmez ve geçilemez. Bugün
    /// hiçbir ders böyle değildir; yeni bir ders için emniyettir.
    pub one_answer: bool,
}

/// Bir turun sonucu.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Verdict {
    pub correct: usize,
    pub passed: bool,
    /// Daha az dikkatli cevap verilen soruların sıra numaraları: puan yetse de tur
    /// geçilmez; ekran doğru cevabı açıklar ve bunları yeniden sorar.
    pub ask_again: Vec<usize>,
}

impl Round {
    /// `given`: soru sırasıyla cevaplar. Eksik cevap yanlış sayılır, tur geçilmez.
    #[must_use]
    pub fn verdict(&self, given: &[Reply], min_correct: usize) -> Verdict {
        let pairs = || self.questions.iter().zip(given);
        let correct = pairs().filter(|(q, g)| q.is_right(g)).count();
        let ask_again: Vec<usize> = pairs()
            .enumerate()
            .filter(|(_, (q, g))| q.is_dangerous(g))
            .map(|(i, _)| i)
            .collect();
        let passed = !self.questions.is_empty()
            && given.len() == self.questions.len()
            && !self.one_answer
            && correct >= min_correct
            && ask_again.is_empty();
        Verdict {
            correct,
            passed,
            ask_again,
        }
    }
}

/// `drill` bloğunun soruları. Aynı tohum aynı soruları verir.
pub fn round(drill: &Drill, seed: u64) -> Result<Round, DrillError> {
    let rng = &mut SplitMix64::new(seed);
    let p = &drill.params;
    let count = usize::try_from(drill.count).unwrap_or(0);
    // Ders okuyucusunun sınırı da 40'tır.
    if count == 0 || count > 40 {
        return Err(DrillError::EmptyParam("count"));
    }
    let questions = match drill.kind.as_str() {
        "symbol_match" => match p.get("set") {
            Some(Json::List(_)) => screen::interval_numbers(rng, count, p)?,
            Some(Json::Str(name)) => match name.as_str() {
                "melody_map" => screen::melody_map(rng, count, p)?,
                "degree_syllables" => screen::degree_syllables(rng, count, p)?,
                _ => {
                    let set = SETS
                        .iter()
                        .find(|s| s.name == name)
                        .ok_or_else(|| fail(name))?;
                    return situations::questions(rng, set, count, p);
                }
            },
            _ => return Err(DrillError::EmptyParam("set")),
        },
        "ordering" => screen::blues(rng, count, p)?,
        "note_name" => screen::tap_degree(rng, count, p)?,
        "scale_degree" => heard::relative_home(rng, count, p)?,
        "pitch_direction" => heard::pitch_direction(rng, count, p)?,
        "same_different" => heard::same_different(rng, count, p)?,
        "interval_name" => heard::interval_name(rng, count, p)?,
        "triad_quality" => heard::major_or_minor(rng, count, p)?,
        other => return Err(fail(other)),
    };
    Ok(Round {
        questions,
        one_answer: false,
    })
}

fn fail(value: &str) -> DrillError {
    DrillError::UnknownValue(value.to_owned())
}

// ---- parametreler --------------------------------------------------------

fn strings(p: &Json, key: &'static str) -> Result<Vec<String>, DrillError> {
    let list = p
        .get(key)
        .and_then(Json::as_list)
        .filter(|l| !l.is_empty())
        .ok_or(DrillError::EmptyParam(key))?;
    let mut out: Vec<String> = Vec::new();
    for v in list {
        let s = v.as_str().ok_or(DrillError::EmptyParam(key))?;
        if out.iter().any(|o| o == s) {
            return Err(DrillError::Duplicate(s.to_owned()));
        }
        out.push(s.to_owned());
    }
    Ok(out)
}

fn ints(p: &Json, key: &'static str) -> Result<Vec<i64>, DrillError> {
    p.get(key)
        .and_then(Json::as_list)
        .and_then(|l| l.iter().map(Json::as_int).collect())
        .filter(|l: &Vec<i64>| !l.is_empty())
        .ok_or(DrillError::EmptyParam(key))
}

fn int(p: &Json, key: &'static str) -> Result<i32, DrillError> {
    p.get(key)
        .and_then(Json::as_int)
        .and_then(|v| i32::try_from(v).ok())
        .ok_or(DrillError::EmptyParam(key))
}

/// Yazılmamış anahtar `false`'tur.
fn flag(p: &Json, key: &'static str) -> Result<bool, DrillError> {
    match p.get(key) {
        None => Ok(false),
        Some(v) => v.as_bool().ok_or(DrillError::EmptyParam(key)),
    }
}

/// Anahtarın değeri `only` olmalıdır: blok başka bir şey isterse uydurulmaz.
fn expect_text(p: &Json, key: &'static str, only: &str) -> Result<(), DrillError> {
    match p.get(key).and_then(Json::as_str) {
        Some(v) if v == only => Ok(()),
        Some(v) => Err(fail(v)),
        None => Err(DrillError::EmptyParam(key)),
    }
}

/// `["C3","C5"]` ya da `"C3-C5"` → MIDI sınırları.
fn range(p: &Json) -> Result<(i32, i32), DrillError> {
    let (low, high) = match p.get("range") {
        Some(Json::Str(s)) => s
            .split_once('-')
            .map(|(a, b)| (a.to_owned(), b.to_owned()))
            .ok_or(DrillError::BadRange)?,
        Some(Json::List(l)) => match l.as_slice() {
            [Json::Str(a), Json::Str(b)] => (a.clone(), b.clone()),
            _ => return Err(DrillError::BadRange),
        },
        _ => return Err(DrillError::EmptyParam("range")),
    };
    let (lo, hi) = (note_to_midi(&low)?, note_to_midi(&high)?);
    if lo < hi {
        Ok((lo, hi))
    } else {
        Err(DrillError::BadRange)
    }
}

// ---- rastgelelik ---------------------------------------------------------

fn pick<T: Clone>(rng: &mut SplitMix64, items: &[T]) -> Option<T> {
    items.get(rng.below(items.len())).cloned()
}

/// `low..=high` içinden bir sayı.
fn between(rng: &mut SplitMix64, low: i32, high: i32) -> Result<i32, DrillError> {
    let span = usize::try_from(high - low).map_err(|_| DrillError::BadRange)?;
    let step = i32::try_from(rng.below(span + 1)).map_err(|_| DrillError::BadRange)?;
    Ok(low + step)
}

/// Desteyi baştan sona dağıtır, bitince yeniden karar: hiçbir öğe, ötekiler
/// sorulmadan ikinci kez gelmez; art arda aynı öğe çıkmaz (tek öğeli deste hariç).
fn deal<T: Clone + PartialEq>(rng: &mut SplitMix64, items: &[T], count: usize) -> Vec<T> {
    let mut out: Vec<T> = Vec::new();
    while out.len() < count && !items.is_empty() {
        let mut deck = items.to_vec();
        rng.shuffle(&mut deck);
        if deck.len() > 1 && out.last() == deck.first() {
            deck.rotate_left(1);
        }
        out.extend(deck);
    }
    out.truncate(count);
    out
}

/// Her değer eşit sayıda, sıra rastgele: cevap ne hep aynıdır ne sırayla döner.
fn balanced<T: Clone>(rng: &mut SplitMix64, items: &[T], count: usize) -> Vec<T> {
    let mut start = items.to_vec();
    rng.shuffle(&mut start);
    let mut out: Vec<T> = start.iter().cycle().take(count).cloned().collect();
    rng.shuffle(&mut out);
    out
}

/// Cevap + en çok dört yanlış seçenek, karışık; cevabın yeri ile.
fn some_options(rng: &mut SplitMix64, answer: &str, pool: &[String]) -> (Vec<String>, usize) {
    let mut wrong: Vec<String> = pool.iter().filter(|o| *o != answer).cloned().collect();
    rng.shuffle(&mut wrong);
    wrong.truncate(MAX_OPTIONS - 1);
    wrong.push(answer.to_owned());
    rng.shuffle(&mut wrong);
    let at = place(&wrong, answer);
    (wrong, at)
}

/// Seçeneğin yeri; yoksa liste dışı bir sayı (`is_valid` yakalar).
fn place(options: &[String], answer: &str) -> usize {
    options
        .iter()
        .position(|o| o == answer)
        .unwrap_or(options.len())
}

// ---- sesler --------------------------------------------------------------

/// Art arda çalınan sade notalar; her biri `length_ms` sürer.
fn melody(midis: &[i32], length_ms: u32) -> Vec<Tone> {
    let mut at_ms = 0;
    midis
        .iter()
        .map(|midi| {
            let tone = Tone {
                at_ms,
                length_ms,
                cents: midi * 100,
                gain: 100,
                timbre: Timbre::Plain,
            };
            at_ms += length_ms;
            tone
        })
        .collect()
}
