//! Yazım denetimi (O2-141): okunan derslerin ritim, hedef, dil ve kaynak ilişkisi.
//!
//! [`super::v1`] dosyanın BİÇİMİNİ okur; burası biçimi doğru ama içi tutarsız dersi, nedenini
//! söyleyerek reddeder. Dart ikizi yok: kural seti yalnız Rust'tadır. `tool/curriculum_lint.py`'deki
//! `check_clap_blocks`'un alkış bloğu kuralları burada da vardır.
//!
//! * [`rhythm`]: satır okunur mu, ölçü dolar mı, üretilen ritim modülde öğretilmiş mi;
//! * [`target`]: geçme sayısı, tempo hedefi, çalınabilir perde, alıştırma alanları;
//! * [`wording`]: İngilizce ve Türkçe aynı şeyi mi söylüyor, kaynak kaydı gerçek mi.

mod rhythm;
mod target;
mod wording;

use std::collections::BTreeMap;

use super::v1::{ClapLines, Drill, Text, V1Lesson};

/// Bozulan kural.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum Rule {
    /// Nota ya da ritim satırında okunamayan parça var.
    LineUnreadable,
    /// Ölçüsü yazılı satırda bir ölçü eksik ya da fazla.
    BarNotFull,
    /// Ritim değerleriyle ölçü ya da bağ kurulamaz, ya da değerlerden biri hiç çıkmaz.
    ValuesCannotFill,
    /// Üretilen satırın değeri kaynak modülde yok.
    ValueNotTaught,
    /// Üretilen satır modülün en düşük yazılı temposunda açılmıyor.
    TempoNotLowest,
    /// Geçme sayısı eksik, soru sayısını aşıyor ya da seviye varsayılanının altında.
    PassCount,
    /// Geçme metnindeki sayı kuraldaki sayı değil.
    PassText,
    /// Bölümün başlığındaki ya da kaydındaki soru sayısı bölümdeki değil.
    SectionCount,
    /// Görev metnindeki ya da bölüm başlığındaki tempo hedefle uyuşmuyor.
    TempoTarget,
    /// Perde çalgıda yok.
    PitchOutOfRange,
    /// Alıştırma türünün tanımadığı alan.
    DrillField,
    /// Alıştırma alanının değeri bozuk.
    DrillValue,
    /// İki dilde sayılar farklı.
    NumbersDiffer,
    /// İki dilde nota adları farklı.
    NotesDiffer,
    /// Sözleşmenin yasakladığı söz.
    BannedWord,
    /// İngilizce alanda Türkçe metin ya da tersi.
    WrongLanguage,
    /// Kaynak kaydı sözleşmedeki biçimde değil.
    SourceForm,
    /// Görev metninden alındığı söylenen söz görev metninde yok.
    QuoteNotInTask,
    /// Adı geçen ders yok ya da ön koşul dersten sonra geliyor.
    LessonNotFound,
    /// Alıntılanan satır adı geçen derste yazılı değil.
    LineNotInLesson,
    /// Üretilen satır başka modülden ya da seviyeden türetilmiş.
    SourceElsewhere,
    /// Aynı kimlik iki derste.
    DuplicateId,
}

impl Rule {
    /// Bütün kurallar.
    pub const ALL: [Self; 22] = [
        Self::LineUnreadable,
        Self::BarNotFull,
        Self::ValuesCannotFill,
        Self::ValueNotTaught,
        Self::TempoNotLowest,
        Self::PassCount,
        Self::PassText,
        Self::SectionCount,
        Self::TempoTarget,
        Self::PitchOutOfRange,
        Self::DrillField,
        Self::DrillValue,
        Self::NumbersDiffer,
        Self::NotesDiffer,
        Self::BannedWord,
        Self::WrongLanguage,
        Self::SourceForm,
        Self::QuoteNotInTask,
        Self::LessonNotFound,
        Self::LineNotInLesson,
        Self::SourceElsewhere,
        Self::DuplicateId,
    ];
}

/// Reddedilen dersin kaydı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Fault {
    pub lesson: String,
    pub rule: Rule,
    /// Dersin neresi ve ne bulundu.
    pub detail: String,
}

/// Bir dersin bulguları; kurallar buraya yazar.
struct Faults<'a> {
    lesson: &'a str,
    found: &'a mut Vec<Fault>,
}

impl Faults<'_> {
    fn add(&mut self, rule: Rule, detail: impl Into<String>) {
        self.found.push(Fault {
            lesson: self.lesson.to_owned(),
            rule,
            detail: detail.into(),
        });
    }
}

/// Birlikte denetlenen dersler; kaynak kuralları adı geçen dersi burada arar.
struct Course<'a>(BTreeMap<&'a str, &'a V1Lesson>);

impl<'a> Course<'a> {
    fn get(&self, id: &str) -> Option<&'a V1Lesson> {
        self.0.get(id).copied()
    }

    fn in_module(&self, module: &'a str) -> impl Iterator<Item = &'a V1Lesson> + '_ {
        self.0
            .values()
            .copied()
            .filter(move |l| module_of(&l.id) == Some(module))
    }
}

/// Dersleri birlikte denetler; boş liste hepsinin tutarlı olduğunu söyler. Bir ders tek başına
/// verilirse adını andığı dersler bulunamaz ([`Rule::LessonNotFound`]).
#[must_use]
pub fn check(lessons: &[V1Lesson]) -> Vec<Fault> {
    let mut found = Vec::new();
    let mut by_id = BTreeMap::new();
    for lesson in lessons {
        if by_id.insert(lesson.id.as_str(), lesson).is_some() {
            found.push(Fault {
                lesson: lesson.id.clone(),
                rule: Rule::DuplicateId,
                detail: "id".to_owned(),
            });
        }
    }
    let course = Course(by_id);
    for lesson in lessons {
        let mut faults = Faults {
            lesson: &lesson.id,
            found: &mut found,
        };
        rhythm::check(lesson, &course, &mut faults);
        target::check(lesson, &mut faults);
        wording::check(lesson, &course, &mut faults);
    }
    found
}

/// `gtr-s1-m02-03` → `gtr-s1-m02`; sınavların modülü yoktur.
fn module_of(id: &str) -> Option<&str> {
    id.rsplit_once('-')
        .map(|(module, _)| module)
        .filter(|m| m.contains("-m"))
}

/// `gtr-s1-m02-03` → `gtr-s1`.
fn level_of(id: &str) -> &str {
    id.match_indices('-')
        .nth(1)
        .and_then(|(at, _)| id.get(..at))
        .unwrap_or(id)
}

/// Dersin bütün alıştırmaları: ana, ekran seçeneği ve sınav bölümleri.
fn drills(lesson: &V1Lesson) -> impl Iterator<Item = &Drill> {
    let practice = &lesson.practice;
    practice
        .drill
        .iter()
        .chain(practice.alternative.iter().map(|a| &a.drill))
        .chain(practice.sections.iter().filter_map(|s| s.drill.as_ref()))
}

/// Dersin bütün üretilen alkış blokları.
fn claps(lesson: &V1Lesson) -> impl Iterator<Item = &ClapLines> {
    let practice = &lesson.practice;
    practice
        .clap
        .iter()
        .chain(practice.sections.iter().filter_map(|s| s.clap.as_ref()))
}

/// Dersin bütün yazılı satırları.
fn lines(lesson: &V1Lesson) -> impl Iterator<Item = &str> {
    let practice = &lesson.practice;
    practice.sequence.as_deref().into_iter().chain(
        practice
            .sections
            .iter()
            .filter_map(|s| s.sequence.as_deref()),
    )
}

/// Öğrencinin gördüğü iki dilli metinler, alan adıyla.
fn texts(lesson: &V1Lesson) -> Vec<(&'static str, &Text)> {
    let practice = &lesson.practice;
    let mut out = vec![
        ("title", &lesson.title),
        ("goal", &lesson.goal),
        ("task", &practice.task),
        ("adaptation", &lesson.adaptation),
    ];
    out.extend(lesson.explanation.iter().map(|t| ("explanation", t)));
    out.extend(lesson.reference_audio.brief.iter().map(|t| ("brief", t)));
    out.extend(practice.pass.text.iter().map(|t| ("pass", t)));
    for section in &practice.sections {
        out.push(("section", &section.title));
        out.extend(section.items.iter().map(|t| ("section item", t)));
    }
    out.extend(lesson.self_check.iter().map(|t| ("selfCheck", t)));
    for error in &lesson.common_errors {
        out.push(("error", &error.error));
        out.push(("fix", &error.fix));
    }
    out
}

/// Metindeki rakamla yazılmış sayılar.
fn numbers(text: &str) -> Vec<i64> {
    text.split(|c: char| !c.is_ascii_digit())
        .filter_map(|run| run.parse().ok())
        .collect()
}

/// `♩=60` işaretlerinin sayıları.
fn tempo_marks(text: &str) -> Vec<i64> {
    text.split('♩')
        .skip(1)
        .filter_map(|after| after.trim_start().strip_prefix('='))
        .filter_map(|after| numbers(after.split_whitespace().next()?).first().copied())
        .collect()
}
