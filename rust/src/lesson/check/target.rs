//! Hedef sözleşmesi: geçme sayısı, tempo hedefi, perdeler ve alıştırma alanları.

use std::collections::BTreeSet;

use super::wording::notes;
use super::{claps, drills, lines, numbers, tempo_marks, Faults, Rule};
use crate::lesson::json::Json;
use crate::lesson::v1::{Drill, V1Lesson};
use crate::practice::{guitar_tab_position, PracticeScore, STANDARD_TUNING_MIDI};

pub(super) fn check(lesson: &V1Lesson, faults: &mut Faults) {
    pass(lesson, faults);
    tempo(lesson, faults);
    for line in lines(lesson) {
        pitches(lesson, line, faults);
    }
    for drill in drills(lesson) {
        params(drill, faults);
    }
}

/// `At least 5 of 6 …` → (5, 6).
pub(super) fn scored(text: &str) -> Vec<(i64, i64)> {
    let words: Vec<&str> = text.split_whitespace().collect();
    let number = |i: usize| -> Option<i64> {
        let word = words.get(i)?.trim_matches(|c: char| !c.is_alphanumeric());
        word.parse().ok()
    };
    let mut out = Vec::new();
    for (at, _) in words.iter().enumerate().filter(|(_, w)| **w == "of") {
        let after = match words.get(at + 1) {
            Some(&("the" | "these")) => at + 2,
            _ => at + 1,
        };
        if let Some(pair) = at.checked_sub(1).and_then(number).zip(number(after)) {
            out.push(pair);
        }
    }
    out
}

/// Bu kadar ya da daha az soruda tek hata da yüzdeyi tutmak zorundadır.
const SHORT_SET: i64 = 5;

fn pass(lesson: &V1Lesson, faults: &mut Faults) {
    let practice = &lesson.practice;
    // Adıyla aranan tuşlar da soru sayılır: ölçü başına iki tuş.
    let in_sections: i64 = practice
        .sections
        .iter()
        .map(|s| match (&s.drill, &s.line) {
            (Some(drill), _) => drill.count,
            (None, Some(line)) if line.form == "namedKeys" => line.bars * 2,
            _ => 0,
        })
        .sum();
    let asked = practice.drill.as_ref().map_or(in_sections, |d| d.count);
    let text = practice.pass.text.as_ref().map_or("", |t| t.en.as_str());
    let pairs = scored(text);
    if let Some((need, of)) = pairs.iter().find(|(need, of)| need > of) {
        faults.add(Rule::PassText, format!("{need} of {of}"));
    }
    match practice.pass.min_correct {
        Some(min) => {
            if min > asked {
                faults.add(Rule::PassCount, format!("minCorrect {min} of {asked}"));
            }
            if !text.is_empty() && !numbers(text).contains(&min) {
                faults.add(Rule::PassText, format!("minCorrect {min}, text `{text}`"));
            }
            if pairs.first().is_some_and(|p| *p != (min, asked)) {
                faults.add(Rule::PassText, format!("{min} of {asked}, text `{text}`"));
            }
        }
        None => {
            if practice.drill.is_some() && !pairs.is_empty() {
                faults.add(Rule::PassCount, format!("no minCorrect, text `{text}`"));
            }
        }
    }
    // §6.2: seviye varsayılanıyla geçen soruların en az %80'i, 3 ve 4. seviyede %85'i. Beşten çok
    // soruda tek hata serbesttir (`gtr-s3-m14-08`: 6 soruda 5, %83); daha kısa sette değildir.
    let share = if lesson.level < 3 { 80 } else { 85 };
    if let (true, Some(min), Some(_)) = (
        practice.pass.level_default,
        practice.pass.min_correct,
        &practice.drill,
    ) {
        let one_miss = asked > SHORT_SET && min == asked - 1;
        if min.saturating_mul(100) < asked * share && !one_miss {
            faults.add(
                Rule::PassCount,
                format!("minCorrect {min} of {asked} is under {share} %"),
            );
        }
    }
    for section in &practice.sections {
        // `Chords: major or minor (3)`: başlık öğrenciye soru sayısını söyler.
        let title = section.title.en.strip_suffix(')');
        let said = title.and_then(|t| t.rsplit_once('(')?.1.parse::<i64>().ok());
        // Başlık söylemiyorsa kayıttaki alıntı sayıyla başlıyorsa bölümün soru sayısıdır: `"20 notes from …"`.
        let quoted = section.source.split_once(": \"").and_then(|(_, q)| {
            let (count, _) = q.split_once(' ')?;
            count.parse::<i64>().ok()
        });
        if let (Some(quoted), None, Some(drill)) = (quoted, said, &section.drill) {
            if quoted != drill.count {
                faults.add(
                    Rule::SectionCount,
                    format!("source says {quoted}, section asks {}", drill.count),
                );
            }
        }
        if let (Some(said), Some(drill)) = (said, &section.drill) {
            if said != drill.count {
                faults.add(
                    Rule::SectionCount,
                    format!("`{}` asks {}", section.title.en, drill.count),
                );
            }
        }
    }
}

/// Görev metni tempo söylüyorsa hedefi de söyler ve hedefi aşan tempo söylemez. Hedefin altı
/// serbesttir: şan dersleri dizinin açılışından yavaş bir deneme önerir.
fn tempo(lesson: &V1Lesson, faults: &mut Faults) {
    let practice = &lesson.practice;
    let task = &practice.task.en;
    let marks = tempo_marks(task);
    let named = numbers(task);
    if let Some(tempo) = practice.tempo {
        if let Some(over) = marks.iter().find(|m| **m > tempo.target) {
            faults.add(
                Rule::TempoTarget,
                format!("task {over}, target {}", tempo.target),
            );
        }
        if !marks.is_empty() && !named.contains(&tempo.target) {
            faults.add(
                Rule::TempoTarget,
                format!("task does not say {}", tempo.target),
            );
        }
    }
    for section in &practice.sections {
        let title = &section.title.en;
        let written = section.tempo.map(|t| (t.open, t.target));
        let made = section
            .clap
            .as_ref()
            .map(|c| (c.tempo.open, c.tempo.target));
        for (open, target) in written.into_iter().chain(made) {
            let named = numbers(title);
            if !tempo_marks(title).is_empty()
                && !(named.contains(&target) && (written.is_none() || named.contains(&open)))
            {
                faults.add(
                    Rule::TempoTarget,
                    format!("section {open} to {target}, title `{title}`"),
                );
            }
        }
    }
    for clap in claps(lesson) {
        if !marks.is_empty() && !named.contains(&clap.tempo.target) {
            faults.add(
                Rule::TempoTarget,
                format!("clap target {}", clap.tempo.target),
            );
        }
        let own = practice.clap.is_some();
        if own
            && practice
                .tempo
                .is_some_and(|t| t.target != clap.tempo.target)
        {
            faults.add(Rule::TempoTarget, "clap and lesson targets differ");
        }
    }
}

/// Yazılı perdeler çalgıda vardır: 24 perdeli gitar, 88 tuşlu piyano. Gitar standart akortludur;
/// yalnız akort adımı (A1) olan ve görevinde D2'yi söyleyen derste 6. tel D2'ye iner (Drop D).
fn pitches(lesson: &V1Lesson, line: &str, faults: &mut Faults) {
    // Yargıcın okumadığı satırda (çift ses, akor bası, teknik) sesler tek tek bakılır.
    let events = match PracticeScore::parse(line, lesson.course == "gtr") {
        Ok(score) => score.events,
        Err(_) => line
            .split(|c: char| c.is_whitespace() || "/+–[]()|".contains(c))
            .filter_map(|piece| PracticeScore::parse(piece, false).ok())
            .flat_map(|score| score.events)
            // Bu yazımda gitarın `A5`, `A6`sı akor adıdır.
            .filter(|e| {
                lesson.course != "gtr" || !e.pitch_name.as_deref().is_some_and(is_chord_name)
            })
            .collect(),
    };
    let retuned = lesson.practice.engine_steps.iter().any(|s| s == "A1")
        && notes(&lesson.practice.task.en).contains("D2");
    let mut tuning = STANDARD_TUNING_MIDI;
    if let (true, Some(sixth)) = (retuned, tuning.last_mut()) {
        *sixth = 38;
    }
    for event in &events {
        let Some(midi) = event.midi else { continue };
        let playable = match lesson.course.as_str() {
            "gtr" => guitar_tab_position(midi, &tuning, 24).is_some(),
            "pno" => (21..=108).contains(&midi),
            // Yeni kurslar: çalgının duyulan aralığı.
            "uke" => (55..=93).contains(&midi),
            "bas" => (28..=67).contains(&midi),
            "vln" => (55..=105).contains(&midi),
            "flt" => (60..=98).contains(&midi),
            "rhy" | "rth" => (21..=108).contains(&midi),
            // Şan ve kulak satırları derece yazar: herkes kendi oktavında söyler.
            _ => false,
        };
        if !playable {
            let name = event.pitch_name.as_deref().unwrap_or("");
            return faults.add(Rule::PitchOutOfRange, format!("{name} in `{line}`"));
        }
    }
}

fn is_chord_name(pitch: &str) -> bool {
    pitch.ends_with(['5', '6'])
}

// Alıştırma alanları.

/// Türün tanıdığı alanlar: kılavuz §3'ün örnekleri ve yazılmış derslerin kullandıkları.
fn fields(kind: &str) -> &'static [&'static str] {
    match kind {
        "tempo_compare" => &["baseBpm", "deltaPercent", "allowSame"],
        "pitch_direction" => &["range", "minSemitones", "notes", "varyVolume", "allowSame"],
        "same_different" => &["range", "minCents", "maxCents", "varyVolume", "varyTimbre"],
        "symbol_match" => &[
            "set",
            "choices",
            "situations",
            "symbols",
            "keys",
            "degrees",
            "chartBuilder",
            "items",
            "playBothVersions",
            "directions",
            "show",
            "melody",
            "bars",
            "questions",
            "syllables",
        ],
        "note_name" => &[
            "clef",
            "range",
            "ledgerLinesMax",
            "ledgerOnly",
            "secondsPerNote",
            "diagram",
            "strings",
            "frets",
            "landmarks",
            "ledgerLines",
            "key",
            "answerAs",
            "targets",
        ],
        "diagram_match" => &[
            "set",
            "diagram",
            "keys",
            "playNotes",
            "parts",
            "strings",
            "fingers",
            "frets",
            "bothDirections",
            "chords",
            "shape",
            "key",
            "qualities",
            "roots",
            "notes",
            "hands",
            "names",
            "range",
            "accidentals",
            "reference",
            "aided",
        ],
        "melodic_dictation" => &[
            "notes",
            "degrees",
            "key",
            "range",
            "firstNoteGiven",
            "cadenceEachQuestion",
            "clef",
        ],
        "half_step_place" => &["key", "notes"],
        "degree_over_drone" => &["key", "degrees"],
        "scale_degree" => &[
            "key",
            "degrees",
            "question",
            "cadenceEachQuestion",
            "directions",
        ],
        "interval_name" => &[
            "intervals",
            "direction",
            "cadence",
            "range",
            "context",
            "keys",
            "display",
            "clef",
        ],
        "rhythm_dictation" => &["values", "bars", "bpm", "meter", "ties"],
        "triad_quality" => &[
            "qualities",
            "inversions",
            "arpeggiate",
            "range",
            "voicing",
            "roots",
            "playBack",
            "display",
            "degrees",
            "keys",
            "material",
        ],
        "key_signature" => &["keys", "clefs"],
        "staff_match" => &["key", "notes", "degrees", "range"],
        "ordering" => &["items", "form", "askChordInBar"],
        _ => &[],
    }
}

/// Seslerin adı: `C4` → 60.
fn note(name: &str) -> Option<i64> {
    let score = PracticeScore::parse(name, false).ok()?;
    match score.events.as_slice() {
        [only] => only.midi,
        _ => None,
    }
}

/// `"C3-C5"`, `["C3", "C5"]` ya da anahtar başına bir aralık.
fn is_range(value: &Json) -> bool {
    let rising = |lo: &str, hi: &str| note(lo).zip(note(hi)).is_some_and(|(l, h)| l < h);
    match value {
        Json::Str(s) => s.split_once('-').is_some_and(|(lo, hi)| rising(lo, hi)),
        Json::List(items) => match items.as_slice() {
            [Json::Str(lo), Json::Str(hi)] => rising(lo, hi),
            _ => false,
        },
        Json::Object(clefs) => {
            !clefs.is_empty()
                && clefs
                    .iter()
                    .all(|(clef, r)| is_clef(clef) && !matches!(r, Json::Object(_)) && is_range(r))
        }
        _ => false,
    }
}

fn is_clef(name: &str) -> bool {
    ["treble", "bass", "grand"].contains(&name)
}

/// `C`, `F♯`, `Bb`, `Am`.
fn is_key(name: &str) -> bool {
    let tonic = name.strip_suffix('m').unwrap_or(name);
    let mut letters = tonic.chars();
    letters.next().is_some_and(|c| ('A'..='G').contains(&c))
        && letters.next().is_none_or(|c| "#b♯♭".contains(c))
        && letters.next().is_none()
}

/// Değer tek başına ya da listenin her öğesinde koşulu sağlar.
fn every(value: &Json, ok: impl Fn(&str) -> bool) -> bool {
    match value {
        Json::Str(s) => ok(s),
        Json::List(items) => items.iter().all(|v| v.as_str().is_some_and(&ok)),
        _ => false,
    }
}

/// Artan iki sayı.
fn rising(value: &Json, lowest: i64, highest: i64) -> bool {
    match value.as_list() {
        Some([Json::Int(lo), Json::Int(hi)]) => lowest <= *lo && lo < hi && *hi <= highest,
        _ => false,
    }
}

/// Kümelerin adları: yeni küme önce buraya, sonra derse yazılır.
const SETS: &str = "\
    fretboard_natural_notes major_scale_steps fretboard_root_names triad_tones \
    guitar_parts_strings fretting_finger_numbers open_chord_names open_string_by_ear \
    enharmonic_names pentatonic_roots white_key_names piano_finger_numbers black_key_names \
    keyboard_note_names scale_fingerings seventh_chord_spelling roman_numeral_chords \
    peg_turn_pitch tab_or_note_name tempo_words strum_arrows_to_names chord_symbol_suffix \
    sustain_pedal pedal_or_dry chord_symbols voice_stop_signals voice_rest_rules breath_places \
    melody_map voice_registers voice_load_plan degree_syllables range_work_principles \
    melisma_figures song_learning_plan";
/// Liste olarak yazılan kümenin öğeleri.
const SYMBOLS: &str = "\
    bar_line double_bar_line final_bar_line time_signature_4_4 beats_in_bar_4_4 \
    line_1 line_2 line_3 line_4 line_5 space_1 space_2 space_3 space_4 \
    repeat_start repeat_end first_ending second_ending \
    interval_number_2 interval_number_3 interval_number_4 interval_number_5 interval_number_8 \
    step skip";

fn is_valid(kind: &str, name: &str, value: &Json) -> bool {
    const INTERVALS: [&str; 12] = [
        "m2", "M2", "m3", "M3", "P4", "TT", "P5", "m6", "M6", "m7", "M7", "P8",
    ];
    const QUALITIES: [&str; 6] = [
        "major",
        "minor",
        "dominant7",
        "major7",
        "minor7",
        "diminished",
    ];
    // Her liste dolu ve yinelenmesizdir; her sayı artıdır.
    let shaped = match value {
        Json::Str(s) => !s.is_empty(),
        Json::Int(i) => *i > 0,
        Json::List(items) => {
            let distinct: BTreeSet<String> = items.iter().map(|v| format!("{v:?}")).collect();
            !items.is_empty() && distinct.len() == items.len()
        }
        Json::Object(fields) => !fields.is_empty(),
        Json::Bool(_) => true,
        Json::Null => false,
    };
    shaped
        && match name {
            "set" => {
                let names = if value.as_str().is_some() {
                    SETS
                } else {
                    SYMBOLS
                };
                every(value, |s| names.split_whitespace().any(|n| n == s))
            }
            // Üretici adımı en çok bir oktavdan seçer.
            "minSemitones" => value.as_int().is_some_and(|n| n <= 12),
            "strings" => value.as_list().is_some_and(|items| {
                items.iter().all(|s| match s {
                    Json::Int(n) => (1..=6).contains(n),
                    other => other.as_str().is_some_and(|n| note(n).is_some()),
                })
            }),
            "range" => is_range(value),
            "clef" | "clefs" => every(value, is_clef),
            "key" | "keys" => every(value, is_key),
            "intervals" => every(value, |i| {
                INTERVALS.contains(&i) || i.parse().is_ok_and(|n: i64| (2..=8).contains(&n))
            }),
            "qualities" => every(value, |q| QUALITIES.contains(&q)),
            "direction" => every(value, |d| ["ascending", "descending", "both"].contains(&d)),
            "degrees" => value.as_list().is_some_and(|items| {
                items.iter().all(|d| {
                    d.as_int()
                        .map_or(d.as_str().is_some(), |n| (1..=8).contains(&n))
                })
            }),
            // Duyulan açık telden önceki tel ve onun kaç soruda duyulduğu.
            "reference" => value.as_int().is_some_and(|n| (1..=6).contains(&n)),
            "aided" => value.as_int().is_some(),
            "baseBpm" => rising(value, 30, 240),
            "deltaPercent" => rising(value, 1, 100),
            // Şema en çok 15 perde çizer (Dart `fretboard`).
            "frets" => rising(value, 0, 15),
            "bpm" => value.as_int().is_some_and(|b| (30..=240).contains(&b)),
            "bars" if kind == "rhythm_dictation" => {
                value.as_int().is_some_and(|b| (1..=4).contains(&b))
            }
            // Üretici 4/4 yazar.
            "meter" => value.as_str() == Some("4/4"),
            "choices" | "situations" => value.as_list().is_some_and(|items| items.len() > 1),
            _ => true,
        }
}

fn params(drill: &Drill, faults: &mut Faults) {
    let kind = drill.kind.as_str();
    let get = |name: &str| drill.params.get(name);
    for (name, value) in drill.params.as_object().unwrap_or_default() {
        if !fields(kind).contains(&name.as_str()) {
            faults.add(Rule::DrillField, format!("{kind}.{name}"));
        } else if !is_valid(kind, name, value) {
            faults.add(Rule::DrillValue, format!("{kind}.{name} = {value:?}"));
        }
    }
    // Birbirini isteyen alanlar.
    let needed: &[&str] = match kind {
        "symbol_match" | "diagram_match" => &["set"],
        "ordering" => &["items"],
        "interval_name" => &["intervals"],
        "key_signature" => &["keys"],
        "rhythm_dictation" => &["values", "bars"],
        "pitch_direction" | "same_different" => &["range"],
        _ => &[],
    };
    for name in needed.iter().filter(|n| get(n).is_none()) {
        faults.add(Rule::DrillField, format!("{kind} needs {name}"));
    }
    if get("choices").is_some() != get("situations").is_some() {
        faults.add(
            Rule::DrillField,
            format!("{kind}: choices and situations go together"),
        );
    }
    if get("aided").is_some() && get("reference").is_none() {
        faults.add(Rule::DrillField, format!("{kind}: aided needs reference"));
    }
    let cents = |name: &str| get(name).and_then(Json::as_int);
    if cents("minCents")
        .zip(cents("maxCents"))
        .is_some_and(|(lo, hi)| lo > hi)
    {
        faults.add(Rule::DrillValue, format!("{kind}: minCents over maxCents"));
    }
}
