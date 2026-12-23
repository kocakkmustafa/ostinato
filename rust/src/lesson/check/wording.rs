//! Dil ve kaynak: iki dil aynı sayıyı, tempoyu ve notayı söyler; kaynak kaydı gerçek bir metni
//! ya da dersi gösterir.

use std::collections::BTreeSet;

use super::{claps, level_of, module_of, numbers, texts, Course, Faults, Rule};
use crate::lesson::v1::{parse_id, Text, V1Lesson};

pub(super) fn check(lesson: &V1Lesson, course: &Course, faults: &mut Faults) {
    for (field, text) in texts(lesson) {
        languages(field, text, faults);
    }
    sources(lesson, course, faults);
}

// Dil.

fn languages(field: &str, text: &Text, faults: &mut Faults) {
    let Text { en, tr } = text;
    if en.contains(['ğ', 'Ğ', 'ı', 'İ', 'ş', 'Ş'])
        || any_of(en, &["ve", "bir", "ile", "için", "bu"]) && !any_of(en, &ENGLISH_WORDS)
    {
        faults.add(Rule::WrongLanguage, format!("{field}: `{en}`"));
    }
    // Eser adı iki dilde aynı kalabilir; başlık bu yüzden dışarıda.
    let turkish = tr.contains(['ç', 'ğ', 'ı', 'ö', 'ş', 'ü', 'Ç', 'Ğ', 'İ', 'Ö', 'Ş', 'Ü']);
    if field != "title" && !turkish && any_of(tr, &ENGLISH_WORDS) {
        faults.add(Rule::WrongLanguage, format!("{field}: `{tr}`"));
    }
    for word in words(en).iter().chain(&words(tr)) {
        if word.starts_with("wrong") || word.starts_with("yanlış") {
            faults.add(Rule::BannedWord, format!("{field}: {word}"));
        }
    }
    let (in_en, in_tr) = (numbers(en), numbers(tr));
    for (from, to, other, names) in [
        (&in_en, &in_tr, tr, &TURKISH),
        (&in_tr, &in_en, en, &ENGLISH),
    ] {
        if let Some(n) = from
            .iter()
            .find(|n| !to.contains(n) && !says(other, **n, names))
        {
            faults.add(
                Rule::NumbersDiffer,
                format!("{field}: {n} not in `{other}`"),
            );
        }
    }
    ordered_numbers(field, text, faults);
    let (notes_en, notes_tr) = (notes(en), notes(tr));
    // Türkçede büyük ikili ve üçlü `B2`, `B3` diye yazılır; İngilizcesi `M2`, `M3`tür.
    let interval = |n: &String| {
        n.strip_prefix('B')
            .is_some_and(|o| en.contains(&format!("M{o}")))
    };
    if let Some(note) = notes_en
        .symmetric_difference(&notes_tr)
        .find(|n| notes_en.contains(*n) || !interval(n))
    {
        faults.add(Rule::NotesDiffer, format!("{field}: {note}"));
    }
}

const ENGLISH_WORDS: [&str; 9] = ["the", "and", "of", "with", "for", "your", "is", "are", "to"];

fn any_of(text: &str, list: &[&str]) -> bool {
    words(text).iter().any(|w| list.contains(&w.as_str()))
}

/// Yeri anlam taşıyan sayılar: `8 of 10` ↔ `10 … en az 8`, `♩=60→80` ve yazıyla sayılar.
fn ordered_numbers(field: &str, text: &Text, faults: &mut Faults) {
    let Text { en, tr } = text;
    let least = |n: i64| {
        tr.match_indices("en az ")
            .any(|(at, m)| tr.get(at + m.len()..).and_then(leading) == Some(n))
    };
    for (need, of) in super::target::scored(en) {
        if need != of && least(of) && !least(need) {
            faults.add(
                Rule::NumbersDiffer,
                format!("{field}: at least {of} in `{tr}`"),
            );
        }
    }
    let steps = |t: &str| -> Vec<Vec<i64>> {
        let joined = t.replace(" → ", "→");
        let words = joined.split_whitespace().filter(|w| w.contains('→'));
        words.map(numbers).filter(|n| n.len() > 1).collect()
    };
    // Türkçe `60'tan 80'e` de yazabilir; ok iki dilde de varsa sıra aynıdır.
    let (in_en, in_tr) = (steps(en), steps(tr));
    if !in_en.is_empty() && !in_tr.is_empty() && in_en != in_tr {
        faults.add(Rule::NumbersDiffer, format!("{field}: steps in `{tr}`"));
    }
    let turkish = words(tr);
    for (at, word) in turkish.iter().enumerate() {
        // `on beş` on beştir.
        let tens = at.checked_sub(1).and_then(|i| turkish.get(i));
        if tens.is_some_and(|t| t == "on") {
            continue;
        }
        let exact = EXACT.iter().find(|(_, name)| word == name);
        if let Some((n, name)) = exact.filter(|(n, _)| !numbers(en).contains(n)) {
            if !says(en, *n, &ENGLISH) {
                faults.add(
                    Rule::NumbersDiffer,
                    format!("{field}: {name} not in `{en}`"),
                );
            }
        }
    }
}

/// Metnin başındaki sayı.
fn leading(text: &str) -> Option<i64> {
    let end = text
        .find(|c: char| !c.is_ascii_digit())
        .unwrap_or(text.len());
    text.get(..end)?.parse().ok()
}

/// Başka anlamı olmayan yalın Türkçe sayı adları. `iki` yoktur: İngilizcesi `either`, `pair`,
/// `every other` da olabilir.
const EXACT: [(i64, &str); 6] = [
    (3, "üç"),
    (4, "dört"),
    (5, "beş"),
    (7, "yedi"),
    (8, "sekiz"),
    (9, "dokuz"),
];

/// Küçük harfli sözcükler. `İ` ve `I` Türkçe küçülür; İngilizce sayı adlarında `I` yoktur.
fn words(text: &str) -> Vec<String> {
    let lower: String = text
        .chars()
        .flat_map(|c| match c {
            'İ' => 'i'.to_lowercase(),
            'I' => 'ı'.to_lowercase(),
            _ => c.to_lowercase(),
        })
        .collect();
    lower
        .split(|c: char| !c.is_alphabetic())
        .filter(|w| !w.is_empty())
        .map(str::to_owned)
        .collect()
}

type NumberNames = [(i64, &'static [&'static str])];

/// Sayının yazıyla söylenişi (sözcük başı). Tempo (30 ve üstü) her dilde rakamla yazılır.
const ENGLISH: [(i64, &[&str]); 15] = [
    (1, &["one", "once", "first", "single"]),
    (2, &["two", "twice", "second", "double", "both", "half"]),
    (3, &["three", "third", "triple", "triad"]),
    (4, &["four", "quarter"]),
    (5, &["five", "fifth"]),
    (6, &["six"]),
    (7, &["seven"]),
    (8, &["eight", "octave"]),
    (9, &["nine", "ninth"]),
    (10, &["ten"]),
    (11, &["eleven"]),
    (12, &["twelve", "twelfth"]),
    (14, &["fourteen"]),
    (15, &["fifteen"]),
    (16, &["sixteen"]),
];
const TURKISH: [(i64, &[&str]); 15] = [
    (1, &["bir", "ilk", "tek"]),
    (2, &["iki", "çift", "yarı"]),
    (3, &["üç"]),
    (4, &["dört", "çeyrek"]),
    (5, &["beş"]),
    (6, &["altı"]),
    (7, &["yedi"]),
    (8, &["sekiz", "oktav"]),
    (9, &["dokuz"]),
    (10, &["on"]),
    (11, &["on bir"]),
    (12, &["on iki"]),
    (14, &["on dört"]),
    (15, &["on beş"]),
    (16, &["on altı"]),
];

/// `other` metni `n` sayısını yazıyla söylüyor mu.
fn says(other: &str, n: i64, names: &NumberNames) -> bool {
    let words = words(other);
    let starts = |at: usize, stem: &str| words.get(at).is_some_and(|w| w.starts_with(stem));
    let named = names.iter().find(|(m, _)| *m == n);
    named.is_some_and(|(_, stems)| {
        (0..words.len()).any(|at| {
            stems.iter().any(|stem| match stem.split_once(' ') {
                Some((ten, unit)) => {
                    words.get(at).is_some_and(|w| w == ten) && starts(at + 1, unit)
                }
                None => starts(at, stem),
            })
        })
    })
}

/// Oktavlı nota adları, harfli yazılışıyla: `C♯4` ve `Do♯4` aynı notadır.
pub(super) fn notes(text: &str) -> BTreeSet<String> {
    const SYLLABLES: [(&str, char); 7] = [
        ("do", 'C'),
        ("re", 'D'),
        ("mi", 'E'),
        ("fa", 'F'),
        ("sol", 'G'),
        ("la", 'A'),
        ("si", 'B'),
    ];
    let mut out = BTreeSet::new();
    let part = |c: char| c.is_alphanumeric() || "#♯♭/".contains(c);
    for token in text.split(|c: char| !part(c)) {
        let Some(at) = token.find(|c: char| c.is_ascii_digit()) else {
            continue;
        };
        let (name, octave) = token.split_at(at);
        if octave.len() != 1 {
            continue;
        }
        let sign = name.chars().next_back().filter(|c| "#♯♭b".contains(*c));
        let bare = sign.map_or(name, |s| name.strip_suffix(s).unwrap_or(name));
        let letter = match bare {
            "A" | "B" | "C" | "D" | "E" | "F" | "G" => bare.chars().next(),
            _ => {
                let lower = bare.to_lowercase();
                SYLLABLES.iter().find(|(s, _)| *s == lower).map(|(_, l)| *l)
            }
        };
        let sign = match sign {
            Some('#' | '♯') => "♯",
            Some(_) => "♭",
            None => "",
        };
        if let Some(letter) = letter {
            out.insert(format!("{letter}{sign}{octave}"));
        }
    }
    out
}

// Kaynak.

const CLAP_RECORD: &str = "Modülden türetildi, kaynak satırlar:";
const TASK_RECORD: &str = "Görev metni";

fn sources(lesson: &V1Lesson, course: &Course, faults: &mut Faults) {
    let practice = &lesson.practice;
    let from_task = practice
        .alternative
        .iter()
        .map(|a| &a.source)
        .chain(practice.sections.iter().map(|s| &s.source));
    for source in from_task {
        match source.strip_prefix(TASK_RECORD) {
            None => faults.add(Rule::SourceForm, format!("source `{source}`")),
            Some(rest) => {
                // Kayıt ya görev metnini düz tırnakla alıntılar ya da dersin adını verir.
                let quoted = rest.split('"').count() > 2 || !lesson_ids(rest).is_empty();
                // Kıvrık tırnaklı alıntı karşılaştırılamaz; sonraki notta serbesttir.
                let curly = rest
                    .split_once(':')
                    .is_some_and(|(_, after)| after.trim_start().starts_with('“'));
                if !quoted || curly {
                    faults.add(Rule::SourceForm, format!("source `{source}`"));
                }
                if let Some(quote) = task_quote(rest).filter(|q| !quotes(&practice.task.en, q)) {
                    faults.add(Rule::QuoteNotInTask, format!("`{quote}`"));
                }
            }
        }
        named_lessons(source, course, faults);
    }
    for clap in claps(lesson) {
        clap_record(lesson, &clap.derived_from, course, faults);
    }
    for id in &lesson.prerequisites {
        // Kimlik sırası kurs içinde ders sırasıdır.
        let later = level_of(id).get(..3) == lesson.id.get(..3) && *id >= lesson.id;
        if later || course.get(id).is_none() {
            faults.add(Rule::LessonNotFound, format!("prerequisite {id}"));
        }
    }
    if let Some(legacy) = &lesson.legacy {
        let known = ["R:", "V:"].iter().any(|p| {
            legacy
                .strip_prefix(p)
                .is_some_and(|rest| !rest.trim().is_empty())
        });
        if !known {
            faults.add(Rule::SourceForm, format!("legacy `{legacy}`"));
        }
    }
    if let Some(piece) = &lesson.repertoire {
        // Kamu malı kaydı: hak notu ile basım yılı ya da kaydı taşıyan ders.
        let dated = numbers(piece).iter().any(|y| (1500..=1960).contains(y));
        let rights = piece.to_lowercase().contains("public domain")
            || piece.to_lowercase().contains("public-domain");
        if !rights || !(dated || !lesson_ids(piece).is_empty()) {
            faults.add(Rule::SourceForm, format!("repertoire `{piece}`"));
        }
        named_lessons(piece, course, faults);
    }
}

/// `Görev metni, bölüm 1: "…" — not` kaydındaki alıntı. Daha sonraki tırnaklar nottur.
fn task_quote(record: &str) -> Option<&str> {
    let (_, after) = record.split_once(':')?;
    let quote = after.trim_start().strip_prefix('"')?;
    Some(quote.split_once('"').map_or(quote, |(q, _)| q))
}

/// Alıntının `…` arası parçaları metinde aynı sırayla geçer.
fn quotes(task: &str, quote: &str) -> bool {
    let mut rest = task;
    let mut parts = quote
        .split('…')
        .map(str::trim)
        .filter(|p| !p.is_empty())
        .peekable();
    parts.peek().is_some()
        && parts.all(|part| match rest.split_once(part) {
            Some((_, after)) => {
                rest = after;
                true
            }
            None => false,
        })
}

/// Metinde adı geçen ders kimlikleri, sırayla; okunamayan kimlik de listede kalır.
pub(super) fn lesson_ids(text: &str) -> Vec<&str> {
    text.split(|c: char| !(c.is_ascii_alphanumeric() || c == '-'))
        .map(|t| t.trim_matches('-'))
        .filter(|t| {
            ["gtr-s", "voc-s", "pno-s", "ear-s"]
                .iter()
                .any(|p| t.strip_prefix(p).is_some_and(|r| r.contains('-')))
        })
        .collect()
}

fn named_lessons(text: &str, course: &Course, faults: &mut Faults) {
    for id in lesson_ids(text) {
        // `ear-s1-m03` gibi modül adı, içinde ders varsa gerçektir.
        let found = match parse_id(id) {
            Some(_) => course.get(id).is_some(),
            None => course.in_module(id).next().is_some(),
        };
        if !found {
            faults.add(Rule::LessonNotFound, id);
        }
    }
}

/// Üretilen satırın kaydı: adı geçen dersler aynı modülde (sınavda aynı seviyede) ve `…`
/// içindeki satır o derste aynen yazılı.
fn clap_record(lesson: &V1Lesson, record: &str, course: &Course, faults: &mut Faults) {
    if !record.starts_with(CLAP_RECORD) {
        faults.add(Rule::SourceForm, format!("derivedFrom `{record}`"));
    }
    named_lessons(record, course, faults);
    let mut current = None;
    for (at, part) in record.split('`').enumerate() {
        if at % 2 == 0 {
            for id in lesson_ids(part) {
                current = Some(id);
                let near = match module_of(&lesson.id) {
                    Some(module) => module_of(id).unwrap_or(id) == module,
                    None => level_of(id) == level_of(&lesson.id),
                };
                if !near {
                    faults.add(Rule::SourceElsewhere, id);
                }
            }
            continue;
        }
        let written = current
            .and_then(|id| course.get(id))
            .and_then(|l| l.practice.sequence.as_deref());
        if written != Some(part) {
            faults.add(
                Rule::LineNotInLesson,
                format!("`{part}` in {}", current.unwrap_or("no lesson")),
            );
        }
    }
    if current.is_none() {
        faults.add(Rule::SourceForm, "derivedFrom names no lesson");
    }
}
