//! Ritim sözleşmesi: yazılı satırlar ve çalışma anında üretilen ritimler.

use std::collections::BTreeSet;

use super::{claps, drills, lines, module_of, wording, Course, Faults, Rule};
use crate::lesson::json::Json;
use crate::lesson::v1::{ClapLines, V1Lesson};
use crate::practice::PracticeScore;

/// Üretilen satırların vuruş değerleri (Dart `rhythmBeats`).
const BEATS: [(&str, f64); 8] = [
    ("whole", 4.0),
    ("half", 2.0),
    ("dottedQuarter", 1.5),
    ("quarter", 1.0),
    ("eighthPair", 1.0),
    ("eighth", 0.5),
    ("quarterRest", 1.0),
    ("halfRest", 2.0),
];

/// Yazılı ritim simgesinin değer adı.
const WRITTEN: [(&str, &str); 9] = [
    ("w", "whole"),
    ("h", "half"),
    ("q", "quarter"),
    ("ee", "eighthPair"),
    ("e", "eighth"),
    ("qr", "quarterRest"),
    ("hr", "halfRest"),
    ("q.", "dottedQuarter"),
    ("h.", "dottedHalf"),
];

pub(super) fn check(lesson: &V1Lesson, course: &Course, faults: &mut Faults) {
    for line in lines(lesson) {
        written_line(lesson, line, faults);
    }
    for clap in claps(lesson) {
        clap_lines(lesson, clap, course, faults);
    }
    for drill in drills(lesson).filter(|d| d.kind == "rhythm_dictation") {
        let values = names(drill.params.get("values"));
        let bars = drill.params.get("bars").and_then(Json::as_int);
        let ties = drill.params.get("ties").and_then(Json::as_bool) == Some(true);
        if let Some(unknown) = values.iter().find(|v| beats(v).is_none()) {
            faults.add(
                Rule::DrillValue,
                format!("rhythm_dictation values {unknown}"),
            );
        } else if !can_fill(&values, bars.unwrap_or(1), ties) {
            faults.add(
                Rule::ValuesCannotFill,
                format!("rhythm_dictation {values:?}"),
            );
        }
    }
}

fn names(list: Option<&Json>) -> Vec<&str> {
    let items = list.and_then(Json::as_list).unwrap_or_default();
    items.iter().filter_map(Json::as_str).collect()
}

fn beats(value: &str) -> Option<f64> {
    BEATS.iter().find(|(v, _)| *v == value).map(|(_, b)| *b)
}

// Yazılı satır.

/// Satırı okur. Tek ses yargıcının taşımadığı yazım (kılavuz §3.3: teknik, çift ses, akor ve
/// biçim notu) kabul edilir; onun dışındaki her parça okunmak zorundadır. Piyanoda birlikte
/// çalınan sesler ölçüde tek ses sayılır; gitarın teknik yazımında süre yazılmadığından ölçü
/// sayılmaz.
fn written_line(lesson: &V1Lesson, line: &str, faults: &mut Faults) {
    let single = one_voice(line, &lesson.course);
    let (meter, body) = split_meter(&single);
    let mut notation = false;
    for token in body.split(|c: char| c.is_whitespace() || c == '|') {
        if token.is_empty() || known(token) {
            continue;
        }
        if !is_notation(token, &lesson.course) {
            faults.add(Rule::LineUnreadable, format!("`{token}` in `{line}`"));
            return;
        }
        notation = true;
    }
    if notation {
        return;
    }
    let chords = lesson.practice.engine_steps.iter().any(|s| s == "A4");
    let guitar = lesson.course == "gtr";
    let score = match PracticeScore::parse(&single, guitar) {
        Ok(score) => score,
        // Yalnız akor adı yazan satırı akor motoru (A4) okur.
        Err(e) if chords && e.0 == NO_EVENTS => return,
        Err(e) => return faults.add(Rule::LineUnreadable, format!("{} in `{line}`", e.0)),
    };
    let staff = guitar || lesson.course == "pno";
    // Derece 1–9 arasıdır (oktavın bir üstü dahil) ve gitar ile piyano satırları perde yazar.
    let odd = |d: i64| staff || !(1..=9).contains(&d);
    if let Some(degree) = score
        .events
        .iter()
        .filter_map(|e| e.degree)
        .find(|d| odd(*d))
    {
        faults.add(Rule::LineUnreadable, format!("degree {degree} in `{line}`"));
    }
    if let Some(meter) = meter {
        let length = |bar: &str| length(meter, bar, guitar);
        full_bars(body, score.beats_per_bar as f64, length, faults);
    }
}

const NO_EVENTS: &str = "No events";

/// Piyanoda birlikte çalınan sesler (`C3/E3/G3:w`) yerine sonuncusu: süre onda yazılıdır.
fn one_voice(line: &str, course: &str) -> String {
    if course != "pno" {
        return line.to_owned();
    }
    let (meter, body) = split_meter(line);
    let voice = |token: &str| match token.rsplit_once('/') {
        Some((_, last)) if is_notation(token, course) => last.to_owned(),
        _ => token.to_owned(),
    };
    let body: Vec<String> = body.split_whitespace().map(voice).collect();
    let meter = meter.map_or_else(String::new, |m| format!("{m}: "));
    format!("{meter}{}", body.join(" "))
}

/// Baştaki `3/4:` ve kalan satır.
fn split_meter(line: &str) -> (Option<&str>, &str) {
    let is_meter = |m: &str| {
        m.trim().split_once('/').is_some_and(|(top, bottom)| {
            [top, bottom]
                .iter()
                .all(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_digit()))
        })
    };
    match line.split_once(':') {
        Some((meter, body)) if is_meter(meter) => (Some(meter.trim()), body),
        _ => (None, line),
    }
}

/// Satır okuyucusunun tek başına tanıdığı parça; olay üretmeyenler (akor adı, sus, `×2`) dahil.
fn known(token: &str) -> bool {
    PracticeScore::parse(token, false).map_or_else(|e| e.0 == NO_EVENTS, |_| true)
}

/// Bilinen, ama satır okuyucusunun taşımadığı yazım.
fn is_notation(token: &str, course: &str) -> bool {
    const WORDS: [&str; 19] = [
        "h", "p", "b", "pb", "r", "vib", "/", "·", "↔", "rest", "s", "s)", "4/4", "swing:",
        "swing,", "chorus", "Capo", "shape", "shapes",
    ];
    let played = |t: &str| {
        // `C4:q`, `C4q` ya da `C4`.
        known(t) && t.chars().any(|c| c.is_ascii_digit())
            || t.char_indices().any(|(at, c)| {
                c.is_ascii_digit()
                    && t.get(..=at)
                        .zip(t.get(at + 1..))
                        .is_some_and(|(pitch, length)| known(&format!("{pitch}:{length}")))
            })
    };
    // Birlikte çalınan sesler: süre yalnız sonda yazılır.
    let stacked = |by: char| token.contains(by) && token.split(by).all(played);
    match course {
        "pno" => stacked('/'),
        "gtr" => {
            WORDS.contains(&token)
                || token == "sounding:"
                || token.strip_suffix(':').is_some_and(is_number)
                || token.strip_prefix('(').is_some_and(is_number)
                || ['/', '+', '–'].into_iter().any(stacked)
                || played(token)
                || token.strip_suffix("(pm)").is_some_and(known)
                || token
                    .strip_suffix(']')
                    .and_then(|t| t.split_once('['))
                    .is_some_and(|(chord, bass)| known(chord) && played(bass))
        }
        _ => false,
    }
}

fn is_number(text: &str) -> bool {
    !text.is_empty() && text.chars().all(|c| c.is_ascii_digit())
}

/// Ölçüsü yazılı satırın her ölçüsü dolar. Tek istisna auftakt: satır susla başlıyorsa son
/// ölçü, başta çalınan vuruşlar kadar (ya da daha çok) kısa kalabilir.
fn full_bars(body: &str, bar: f64, length: impl Fn(&str) -> (f64, f64), faults: &mut Faults) {
    let bars: Vec<&str> = body
        .split('|')
        .map(str::trim)
        .filter(|b| b.split_whitespace().any(|t| !is_repeat(t)))
        .collect();
    let pickup = bars.first().map_or(0.0, |first| {
        let rests: Vec<&str> = first
            .split_whitespace()
            .take_while(|t| is_rest(t))
            .collect();
        if rests.is_empty() {
            0.0
        } else {
            length(first).0 - length(&rests.join(" ")).0
        }
    });
    for (at, text) in bars.iter().enumerate() {
        let (beats, bare_chords) = length(text);
        // Süresi yazılmamış akor adı bir vuruştur; yalnız akor adı yazan ölçü bütündür.
        let full = |b: f64| (b / bar - (b / bar).round()).abs() < 1e-6;
        let short_end = at + 1 == bars.len() && pickup > 0.0 && beats <= bar - pickup + 1e-6;
        if beats > 0.0 && !full(beats) && !full(beats + bare_chords) && !short_end {
            faults.add(
                Rule::BarNotFull,
                format!("bar {} `{text}` has {beats} of {bar} beats", at + 1),
            );
        }
    }
}

fn is_repeat(token: &str) -> bool {
    token.strip_prefix(['×', 'x']).is_some_and(is_number)
}

fn is_rest(token: &str) -> bool {
    token.ends_with('r') && known(token)
}

/// Bir ölçünün vuruşları ve süresi yazılmamış akor adlarının sayısı. Uzunluk, sona eklenen bir
/// notanın başladığı vuruştur; böylece süreleri tek okuyucu sayar.
fn length(meter: &str, bar: &str, guitar: bool) -> (f64, f64) {
    let tokens: Vec<&str> = bar.split_whitespace().filter(|t| !is_repeat(t)).collect();
    let probe = format!("{meter}: {} C4", tokens.join(" "));
    let beats = PracticeScore::parse(&probe, guitar)
        .ok()
        .and_then(|s| s.events.last().map(|e| e.start_beat))
        .unwrap_or(0.0);
    let is_chord = |t: &str| t.starts_with(|c: char| c.is_ascii_uppercase()) && silent(t);
    let is_rhythm = |t: &&str| t.starts_with(|c: char| c.is_ascii_lowercase());
    let bare = tokens
        .iter()
        .enumerate()
        .filter(|(i, t)| is_chord(t) && !tokens.get(i + 1).is_some_and(is_rhythm))
        .count();
    (beats, bare as f64)
}

fn silent(token: &str) -> bool {
    PracticeScore::parse(token, false).is_err_and(|e| e.0 == NO_EVENTS)
}

// Üretilen satır.

fn clap_lines(lesson: &V1Lesson, clap: &ClapLines, course: &Course, faults: &mut Faults) {
    let values: Vec<&str> = clap.values.iter().map(String::as_str).collect();
    if !can_fill(&values, clap.bars, clap.ties) {
        faults.add(Rule::ValuesCannotFill, format!("clap {values:?}"));
    }
    if lesson.practice.clap.is_some() && module_of(&lesson.id).is_none() {
        faults.add(Rule::SourceForm, "clap needs a module lesson");
    }
    // Sınav bölümünün modülü yok: değerler kaydında adı geçen ders ya da modüllerden gelir.
    let named = wording::lesson_ids(&clap.derived_from);
    let modules: BTreeSet<&str> = match module_of(&lesson.id) {
        Some(module) => BTreeSet::from([module]),
        None => named.iter().map(|id| module_of(id).unwrap_or(id)).collect(),
    };
    let taught: Vec<&V1Lesson> = modules.iter().flat_map(|m| course.in_module(m)).collect();
    let known: BTreeSet<&str> = taught.iter().flat_map(|l| taught_values(l)).collect();
    for value in values.iter().filter(|v| !known.contains(*v)) {
        faults.add(Rule::ValueNotTaught, format!("clap {value} in {modules:?}"));
    }
    if let Some(lowest) = taught.iter().filter_map(|l| lowest_tempo(l)).min() {
        if clap.tempo.open != lowest {
            faults.add(
                Rule::TempoNotLowest,
                format!("clap opens at {}, module at {lowest}", clap.tempo.open),
            );
        }
    }
}

/// Dersin yazılı satırında ya da ritim diktesinde geçen değerler.
fn taught_values(lesson: &V1Lesson) -> Vec<&str> {
    let written = lesson.practice.sequence.as_deref().unwrap_or("");
    let mut out: Vec<&str> = Vec::new();
    for bar in split_meter(written).1.split('|') {
        // Piyano satırı değeri notanın arkasına yazar: `C4:e D4:e` da bir sekizlik çiftidir.
        let notes: Vec<(bool, &str)> = bar
            .split_whitespace()
            .map(|t| t.split_once(':').map_or((false, t), |(_, v)| (true, v)))
            .collect();
        out.extend(notes.iter().filter_map(|(_, t)| {
            let token = t.trim_end_matches('~');
            WRITTEN.iter().find(|(w, _)| *w == token).map(|(_, v)| *v)
        }));
        // Çift bir vuruşun başında başlar; `q. e e` içindeki iki sekizlik çift değildir.
        if has_pair(&notes) {
            out.push("eighthPair");
        }
    }
    if let Some(drill) = dictation(lesson) {
        out.extend(names(drill.get("values")));
    }
    out
}

fn has_pair(notes: &[(bool, &str)]) -> bool {
    let mut at = Some(0);
    for (i, note) in notes.iter().enumerate() {
        let rest = notes.get(i..).unwrap_or_default();
        let pair = rest.starts_with(&[(true, "e"), (true, "e")]);
        if pair && at.is_some_and(|e| e % 2 == 0) {
            return true;
        }
        at = at.zip(eighths(note.1)).map(|(at, length)| at + length);
    }
    false
}

/// Kaç sekizlik sürer; değersiz piyano notası dörtlüktür, üçleme ile onaltılık bilinmez (`None`).
fn eighths(token: &str) -> Option<i64> {
    match token.trim_end_matches('~').trim_end_matches('r') {
        "w" => Some(8),
        "h." => Some(6),
        "h" => Some(4),
        "q." => Some(3),
        "e" => Some(1),
        t if t.starts_with(['s', 't']) => None,
        _ => Some(2),
    }
}

fn lowest_tempo(lesson: &V1Lesson) -> Option<i64> {
    let dictated = dictation(lesson).and_then(|p| p.get("bpm")?.as_int());
    let written = lesson.practice.tempo.map(|t| t.open);
    dictated.into_iter().chain(written).min()
}

fn dictation(lesson: &V1Lesson) -> Option<&Json> {
    let drill = lesson.practice.drill.as_ref()?;
    (drill.kind == "rhythm_dictation").then_some(&drill.params)
}

/// Üretici (Dart `generateRhythm`) 4/4 ölçüyü bu değerlerin hepsiyle kurabilir mi: noktalı dörtlük
/// yarım vuruşunu kapatan sekizliği ister; sekizlik, başka değer varken yalnız orada çıkar; ölçüde
/// en az bir ses olur; bağ, 3. vuruşta ya da ölçü çizgisinde buluşan iki ses ister.
fn can_fill(values: &[&str], bars: i64, ties: bool) -> bool {
    if values == ["eighth"] {
        return true;
    }
    let has = |v: &str| values.contains(&v);
    let on_beat = |v: &&&str| !["dottedQuarter", "eighth"].contains(*v);
    let sounds = |v: &&str| !v.ends_with("Rest");
    let dotted = has("dottedQuarter") && has("eighth");
    let alone = has("dottedQuarter") != has("eighth");
    let sounding = dotted || values.iter().filter(on_beat).any(sounds);
    let within_bar = dotted
        || values
            .iter()
            .filter(on_beat)
            .any(|v| sounds(v) && beats(v).is_some_and(|b| b < 4.0));
    !alone && sounding && (!ties || bars > 1 || within_bar)
}

#[cfg(test)]
mod tests {
    use super::has_pair;

    #[test]
    fn an_eighth_pair_starts_on_a_beat() {
        let (e, q) = ((true, "e"), (false, "C4"));
        assert!(has_pair(&[e, e, q]));
        assert!(has_pair(&[(true, "h"), q, e, e]));
        assert!(has_pair(&[(true, "q."), e, e, e]));
        assert!(!has_pair(&[(true, "q."), e, q, q]));
        assert!(!has_pair(&[e, q, e, q]));
        assert!(!has_pair(&[(true, "q."), e, e, (true, "q.")]));
        assert!(!has_pair(&[(true, "s"), e, e]), "unknown place");
    }
}
