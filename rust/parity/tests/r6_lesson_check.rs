//! O2-141: ders yazım denetimi (`rust/src/lesson/check/`). Yalnız Rust; Dart ikizi yok.
//!
//! `content/v1/` altındaki her ders geçer; gerçek derslerin tek yeri bozulmuş örnekleri tam olarak
//! beklenen kuralla reddedilir. Her kuralın en az bir bozuk örneği vardır ([`Rule::ALL`]).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/lesson/mod.rs"]
mod lesson;
#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;

use lesson::check::{check, Fault, Rule};
use lesson::v1::V1Lesson;
use serde_json::{json, Value};

fn files() -> BTreeMap<String, Value> {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../content/v1");
    let mut out = BTreeMap::new();
    for dir in std::fs::read_dir(root).unwrap() {
        let dir = dir.unwrap().path();
        if !dir.is_dir() {
            continue;
        }
        for file in std::fs::read_dir(dir).unwrap() {
            let path = file.unwrap().path();
            if path.extension().is_some_and(|e| e == "json") {
                let body: Value = serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap();
                out.insert(body["id"].as_str().unwrap().to_owned(), body);
            }
        }
    }
    out
}

fn read(body: &Value) -> V1Lesson {
    V1Lesson::decode(&serde_json::to_vec(body).unwrap())
        .unwrap_or_else(|e| panic!("{}: {e:?}", body["id"]))
}

/// Bozulan dersin seviyesindeki bütün dersler, o ders bozulmuş hâliyle.
fn level_with(files: &BTreeMap<String, Value>, broken: &Value) -> Vec<V1Lesson> {
    let id = broken["id"].as_str().unwrap();
    let level = &id[.."gtr-s1".len()];
    let same = files.iter().filter(|(k, _)| k.starts_with(level));
    same.map(|(k, body)| read(if k == id { broken } else { body }))
        .collect()
}

fn rules(faults: &[Fault]) -> BTreeSet<Rule> {
    faults.iter().map(|f| f.rule).collect()
}

#[test]
fn every_written_lesson_passes() {
    let lessons: Vec<V1Lesson> = files().values().map(read).collect();
    assert!(lessons.len() >= 744, "{}", lessons.len());
    let faults = check(&lessons);
    assert!(faults.is_empty(), "{faults:#?}");
}

enum Edit {
    /// Metnin bir parçasını değiştirir.
    Swap(&'static str, &'static str, &'static str),
    Set(&'static str, Value),
}
use Edit::{Set, Swap};

fn apply(body: &mut Value, edit: &Edit) {
    match edit {
        Swap(at, old, new) => {
            let text = body.pointer_mut(at).unwrap_or_else(|| panic!("{at}"));
            let before = text.as_str().unwrap();
            assert!(before.contains(old), "{at}: {old}");
            *text = json!(before.replacen(old, new, 1));
        }
        Set(at, value) => {
            let (parent, key) = at.rsplit_once('/').unwrap();
            match body.pointer_mut(parent).unwrap() {
                Value::Object(fields) => drop(fields.insert(key.to_owned(), value.clone())),
                Value::Array(items) => items[key.parse::<usize>().unwrap()] = value.clone(),
                other => panic!("{at}: {other}"),
            }
        }
    }
}

const SEQ: &str = "/practice/sequence";
const PARAMS: &str = "/practice/drill/params";

/// Gerçek ders, bozulan yer, beklenen kural.
#[allow(clippy::too_many_lines)]
fn broken_samples() -> Vec<(&'static str, Edit, Rule)> {
    use Rule::*;
    let derived = "/practice/clap/derivedFrom";
    vec![
        // Ritim: yazılı satır.
        ("ear-s1-m03-01", Swap(SEQ, "h q", "x q"), LineUnreadable),
        ("ear-s1-m03-01", Swap(SEQ, "4/4", "5/8"), LineUnreadable),
        ("gtr-s1-m02-02", Swap(SEQ, "G2", "H2"), LineUnreadable),
        ("gtr-s1-m02-02", Set(SEQ, json!("Em Am")), LineUnreadable),
        ("gtr-s4-m19b-05", Swap(SEQ, " b ", " bend "), LineUnreadable),
        (
            "gtr-s4-m19a-12",
            Swap(SEQ, "A2/C4", "A2/H4"),
            LineUnreadable,
        ),
        ("voc-s1-m01-09", Swap(SEQ, "3", "3/5"), LineUnreadable),
        ("ear-s1-m03-01", Swap(SEQ, "q h q", "q h"), BarNotFull),
        ("ear-s1-m03-01", Swap(SEQ, "q h q", "q h q e"), BarNotFull),
        ("ear-s1-m03-01", Swap(SEQ, "4/4", "3/4"), BarNotFull),
        ("pno-s2-m07-07", Swap(SEQ, "C5 qr", "C5"), BarNotFull),
        ("gtr-s2-m06-08", Swap(SEQ, "C3 C C C", "C3 C C"), BarNotFull),
        // Auftakt yalnız son ölçüyü kısaltır, o da başta çalınan kadar.
        (
            "pno-s2-m08-11",
            Swap(SEQ, "E4:q G3:q B4:q", "E4:q G3:q"),
            BarNotFull,
        ),
        (
            "ear-s1-m03-01",
            Set(SEQ, json!("4/4: hr q q | q h q | q h e")),
            BarNotFull,
        ),
        // Çift ses ölçüde tek ses sayılır; bilinmeyen derece ve perdesiz sayı okunmaz.
        (
            "pno-s2-m07-03",
            Swap(SEQ, "C4/E4/G4:q C4/E4/G4:q", "C4/E4/G4:q"),
            BarNotFull,
        ),
        ("pno-s2-m07-08", Swap(SEQ, "G3:w", "G3:h"), BarNotFull),
        ("gtr-s1-m02-02", Swap(SEQ, "G2", "2"), LineUnreadable),
        ("voc-s1-m01-09", Swap(SEQ, "3", "33"), LineUnreadable),
        ("voc-s1-m01-09", Swap(SEQ, "3", "0"), LineUnreadable),
        // Ritim: üretilen satır.
        (
            "ear-s2-m07-03",
            Set("/practice/clap/values", json!(["half", "eighth"])),
            ValuesCannotFill,
        ),
        (
            "ear-s2-m07-03",
            Set("/practice/clap/values", json!(["quarterRest"])),
            ValuesCannotFill,
        ),
        (
            "ear-s2-m07-03",
            Set(
                "/practice/drill/params/values",
                json!(["dottedQuarter", "half"]),
            ),
            ValuesCannotFill,
        ),
        (
            "ear-s2-m07-01",
            Set(
                PARAMS,
                json!({"values": ["whole"], "bars": 1, "bpm": 70, "ties": true}),
            ),
            ValuesCannotFill,
        ),
        (
            "ear-s1-m03-06",
            Set(
                "/practice/clap/values",
                json!(["quarter", "eighth", "dottedQuarter"]),
            ),
            ValueNotTaught,
        ),
        (
            "ear-s1-test",
            Set("/practice/sections/1/clap/values", json!(["whole"])),
            ValueNotTaught,
        ),
        (
            "ear-s1-m03-06",
            Set("/practice/clap/tempo/open", json!(65)),
            TempoNotLowest,
        ),
        // Hedef.
        (
            "ear-s1-m02-01",
            Set(
                "/practice/pass",
                json!({"levelDefault": true, "minCorrect": 9}),
            ),
            PassCount,
        ),
        (
            "ear-s1-test",
            Set("/practice/sections/0/tempo/target", json!(140)),
            TempoTarget,
        ),
        (
            "ear-s1-test",
            Set("/practice/sections/0/tempo/open", json!(50)),
            TempoTarget,
        ),
        (
            "ear-s1-test",
            Set("/practice/sections/2/drill/count", json!(40)),
            SectionCount,
        ),
        (
            "pno-s2-m07-08",
            Swap(SEQ, "C3/E3", "C0/E3"),
            PitchOutOfRange,
        ),
        ("pno-s1-m02-08", Swap(SEQ, "C4", "D8"), PitchOutOfRange),
        (
            "gtr-s4-m19a-12",
            Swap(SEQ, "A2/C4", "C2/C4"),
            PitchOutOfRange,
        ),
        (
            "gtr-s4-m19a-12",
            Swap(SEQ, "A2/C4", "A2/C9"),
            PitchOutOfRange,
        ),
        (
            "ear-s1-m02-01",
            Set("/practice/drill/params/minSemitones", json!(13)),
            DrillValue,
        ),
        (
            "gtr-s1-m01-11",
            Set("/practice/drill/params/frets", json!([12, 20])),
            DrillValue,
        ),
        (
            "gtr-s1-m01-11",
            Set("/practice/drill/params/strings", json!([7, 8])),
            DrillValue,
        ),
        (
            "gtr-s1-m01-13",
            Set("/practice/drill/params/reference", json!(7)),
            DrillValue,
        ),
        (
            "gtr-s1-m01-13",
            Set("/practice/drill/params/aided", json!("5")),
            DrillValue,
        ),
        (
            "gtr-s1-m01-13",
            Set(
                "/practice/drill/params",
                json!({"set": "open_string_by_ear", "aided": 5}),
            ),
            DrillField,
        ),
        (
            "voc-s1-m01-01",
            Set("/practice/drill/params/set", json!("voice_stop_signal")),
            DrillValue,
        ),
        (
            "ear-s2-m07-01",
            Set("/practice/drill/params", json!({"values": ["quarter"]})),
            DrillField,
        ),
        (
            "ear-s2-m06-05",
            Set("/practice/drill/params", json!({"range": "C3-C5"})),
            DrillField,
        ),
        (
            "ear-s1-m02-01",
            Set(
                "/practice/pass",
                json!({"levelDefault": true, "minCorrect": 13}),
            ),
            PassCount,
        ),
        (
            "ear-s1-m01-07",
            Set(
                "/practice/pass",
                json!({"levelDefault": false, "text": {
                "en": "At least 8 of 10 answers correct.", "tr": "10 cevabın en az 8'i doğru."}}),
            ),
            PassCount,
        ),
        (
            "ear-s1-m01-07",
            Set("/practice/pass/minCorrect", json!(9)),
            PassText,
        ),
        (
            "ear-s1-m01-07",
            Set("/practice/drill/count", json!(12)),
            PassText,
        ),
        (
            "gtr-s2-m09-07",
            Set(
                "/practice/pass/text",
                json!({"en": "At least 9 of 8 notes.", "tr": "8 notanın 9'u."}),
            ),
            PassText,
        ),
        (
            "ear-s2-m08-06",
            Set("/practice/sections/0/drill/count", json!(4)),
            SectionCount,
        ),
        (
            "gtr-s1-m02-02",
            Set("/practice/tempo/target", json!(55)),
            TempoTarget,
        ),
        (
            "gtr-s1-m02-02",
            Set("/practice/tempo/target", json!(80)),
            TempoTarget,
        ),
        (
            "ear-s2-m07-03",
            Set("/practice/clap/tempo/target", json!(65)),
            TempoTarget,
        ),
        (
            "ear-s2-m07-03",
            Set("/practice/clap/tempo/target", json!(60)),
            TempoTarget,
        ),
        ("gtr-s1-m02-02", Swap(SEQ, "E2", "D2"), PitchOutOfRange),
        ("gtr-s4-m19a-14", Swap(SEQ, "D2:e", "C2:e"), PitchOutOfRange),
        ("pno-s1-m02-08", Swap(SEQ, "C4", "C0"), PitchOutOfRange),
        (
            "voc-s1-m01-09",
            Set(SEQ, json!("C4 D4 E4 F4")),
            PitchOutOfRange,
        ),
        (
            "ear-s1-m02-01",
            Set("/practice/drill/params/semitones", json!(2)),
            DrillField,
        ),
        (
            "ear-s1-m02-01",
            Set(PARAMS, json!({"notes": 2})),
            DrillField,
        ),
        (
            "voc-s1-m01-01",
            Set(
                PARAMS,
                json!({"set": "voice_stop_signals", "choices": ["a", "b"]}),
            ),
            DrillField,
        ),
        (
            "ear-s1-m02-01",
            Set("/practice/drill/params/range", json!(["C5", "C3"])),
            DrillValue,
        ),
        (
            "ear-s1-m02-01",
            Set("/practice/drill/params/range", json!("C3")),
            DrillValue,
        ),
        (
            "ear-s1-m02-01",
            Set("/practice/drill/params/minSemitones", json!(0)),
            DrillValue,
        ),
        (
            "ear-s2-m06-05",
            Set("/practice/drill/params/intervals", json!(["M2", "M2"])),
            DrillValue,
        ),
        (
            "ear-s2-m06-05",
            Set("/practice/drill/params/intervals", json!(["M5"])),
            DrillValue,
        ),
        (
            "ear-s2-m06-05",
            Set("/practice/drill/params/direction", json!("up")),
            DrillValue,
        ),
        (
            "ear-s2-m07-01",
            Set("/practice/drill/params/values", json!(["triplet"])),
            DrillValue,
        ),
        (
            "ear-s2-m07-01",
            Set("/practice/drill/params/meter", json!("3/4")),
            DrillValue,
        ),
        (
            "ear-s2-m07-01",
            Set("/practice/drill/params/bars", json!(5)),
            DrillValue,
        ),
        (
            "voc-s1-m01-01",
            Set("/practice/drill/params/choices", json!(["sing_on"])),
            DrillValue,
        ),
        (
            "ear-s1-m02-04",
            Set("/practice/alternative/drill/params/minCents", json!(300)),
            DrillValue,
        ),
        (
            "ear-s2-m08-06",
            Set("/practice/sections/1/drill/params/clefs", json!(["alto"])),
            DrillValue,
        ),
        // Dil.
        (
            "gtr-s1-m02-02",
            Swap("/explanation/0/tr", "6. tel", "5. tel"),
            NumbersDiffer,
        ),
        (
            "ear-s1-m01-07",
            Swap("/practice/pass/text/tr", "8'i", "beşi"),
            NumbersDiffer,
        ),
        (
            "ear-s1-m03-01",
            Swap("/practice/task/tr", "♩=60", "♩=altmış"),
            NumbersDiffer,
        ),
        (
            "gtr-s1-m02-02",
            Swap("/explanation/1/tr", "Fa2", "Sol2"),
            NotesDiffer,
        ),
        (
            "gtr-s1-m02-02",
            Swap("/explanation/1/en", "F2", "F♯2"),
            NotesDiffer,
        ),
        ("ear-s2-m06-05", Swap("/goal/tr", "B2", "A2"), NotesDiffer),
        (
            "ear-s1-m02-01",
            Swap("/goal/en", " ", " wrong "),
            BannedWord,
        ),
        (
            "ear-s1-m02-01",
            Swap("/goal/tr", " ", " YANLIŞLIKLA "),
            BannedWord,
        ),
        (
            "ear-s1-m02-01",
            Set("/goal/en", json!("İki sesten yüksek olanı seçer.")),
            WrongLanguage,
        ),
        (
            "ear-s1-m02-01",
            Set("/goal/tr", json!("Choose the higher of the notes.")),
            WrongLanguage,
        ),
        (
            "ear-s1-m02-01",
            Set("/goal/en", json!("Sesleri dinle ve tekrar et.")),
            WrongLanguage,
        ),
        (
            "ear-s1-m02-01",
            Swap("/goal/en", " ", " wrongly "),
            BannedWord,
        ),
        (
            "ear-s1-m01-07",
            Set(
                "/practice/pass/text/tr",
                json!("8 cevabın en az 10'u doğru."),
            ),
            NumbersDiffer,
        ),
        (
            "ear-s1-m01-07",
            Set(
                "/practice/task",
                json!({"en": "Clap at ♩=60→80.", "tr": "♩=80→60 temposunda alkışla."}),
            ),
            NumbersDiffer,
        ),
        (
            "gtr-s1-m02-02",
            Swap("/practice/task/tr", "iki", "dört"),
            NumbersDiffer,
        ),
        // Kaynak.
        (
            "ear-s1-m02-04",
            Set("/practice/alternative/source", json!("Görev metni")),
            SourceForm,
        ),
        (
            "ear-s1-m02-04",
            Set(
                "/practice/alternative/source",
                json!("Görev metni: “invented words”"),
            ),
            SourceForm,
        ),
        (
            "ear-s1-m03-06",
            Set(
                "/practice/clap/derivedFrom",
                json!("Modülden türetildi, kaynak satırlar: modülün kendisi"),
            ),
            SourceForm,
        ),
        (
            "voc-s2-m09-07",
            Set("/repertoire", json!("Public domain, see gtr-s1-m02-77.")),
            LessonNotFound,
        ),
        (
            "gtr-s1-m03-08",
            Set("/prerequisites", json!(["gtr-s4-m19a-12"])),
            LessonNotFound,
        ),
        (
            "ear-s1-m02-04",
            Swap("/practice/alternative/source", "Görev metni", "Not"),
            SourceForm,
        ),
        (
            "ear-s1-m03-06",
            Swap(derived, "Modülden türetildi", "Elle seçildi"),
            SourceForm,
        ),
        ("gtr-s1-m01-01", Swap("/legacy", "R:", "X:"), SourceForm),
        ("gtr-s1-m01-01", Set("/legacy", json!("R: ")), SourceForm),
        (
            "voc-s2-m09-07",
            Set("/repertoire", json!("Au clair de la lune, 1846.")),
            SourceForm,
        ),
        (
            "voc-s2-m09-07",
            Set("/repertoire", json!("Au clair de la lune, public domain.")),
            SourceForm,
        ),
        (
            "ear-s1-m02-04",
            Swap("/practice/alternative/source", "rather", "rather, rather"),
            QuoteNotInTask,
        ),
        (
            "ear-s2-m08-06",
            Swap("/practice/sections/2/source", "write 2", "sing 2"),
            QuoteNotInTask,
        ),
        (
            "ear-s1-m02-04",
            Swap("/practice/alternative/source", "m02-02", "m02-92"),
            LessonNotFound,
        ),
        (
            "gtr-s1-m03-08",
            Set("/prerequisites", json!(["gtr-s1-m02-77"])),
            LessonNotFound,
        ),
        (
            "gtr-s1-m03-08",
            Set("/prerequisites", json!(["gtr-s1-m03-08"])),
            LessonNotFound,
        ),
        (
            "ear-s1-m03-06",
            Swap(derived, "q h q", "q q h"),
            LineNotInLesson,
        ),
        (
            "ear-s1-m03-06",
            Swap(derived, "(3/4 satırı", "ear-s1-m01-02 (3/4 satırı"),
            SourceElsewhere,
        ),
    ]
}

#[test]
fn each_broken_sample_is_refused_with_its_rule() {
    let files = files();
    let mut seen = BTreeSet::from([Rule::DuplicateId]);
    let mut missed = Vec::new();
    for (id, edit, rule) in broken_samples() {
        let mut body = files[id].clone();
        apply(&mut body, &edit);
        let faults = check(&level_with(&files, &body));
        // Bozulan satırı alıntılayan başka dersler de haklı olarak düşer.
        let (own, others): (Vec<Fault>, Vec<Fault>) =
            faults.into_iter().partition(|f| f.lesson == id);
        let quoted = others.iter().all(|f| f.rule == Rule::LineNotInLesson);
        if rules(&own) != BTreeSet::from([rule]) || !quoted {
            missed.push((id, rule, own, others));
        }
        seen.insert(rule);
    }
    assert!(missed.is_empty(), "{missed:#?}");
    assert_eq!(seen, BTreeSet::from(Rule::ALL));
}

#[test]
fn an_id_belongs_to_one_lesson() {
    let files = files();
    let lesson = read(&files["gtr-s1-m02-02"]);
    let faults = check(&[lesson.clone(), lesson]);
    assert_eq!(rules(&faults), BTreeSet::from([Rule::DuplicateId]));
}

#[test]
fn a_line_with_a_written_meter_cannot_lose_a_beat() {
    // Ölçüsü yazılı ve auftaktsız her satırın son sesi silinir.
    let files = files();
    let mut tried = 0;
    for body in files.values() {
        let Some(line) = body["practice"]["sequence"].as_str() else {
            continue;
        };
        let metered = line.split_once(':').is_some_and(|(m, _)| {
            m.split_once('/')
                .is_some_and(|(a, b)| a.parse::<u8>().is_ok() && b.parse::<u8>().is_ok())
        });
        let last = line.split_whitespace().next_back().unwrap();
        let rest = &line[..line.rfind(last).unwrap()];
        let pickup = line
            .split_whitespace()
            .nth(1)
            .is_some_and(|t| t.ends_with('r'));
        let single = rest.trim_end().ends_with(['|', ':']) || last.contains(['-', '×', '|']);
        // `E5 q`, `C w`: ritim silinince akor adı bir vuruş sayılır ya da ölçü bütün kalır.
        let label = rest
            .split_whitespace()
            .next_back()
            .is_some_and(|t| t.ends_with('5') || practice::PracticeScore::parse(t, false).is_err());
        if !metered || pickup || single || label {
            continue;
        }
        let mut broken = body.clone();
        broken["practice"]["sequence"] = json!(rest);
        let lesson = read(&broken);
        let faults = rules(&check(&[lesson]));
        // Tek yargıcın okumadığı yazımda (çift ses, akor) ölçü sayılmaz.
        if practice::PracticeScore::parse(line, false).is_ok() {
            assert!(faults.contains(&Rule::BarNotFull), "{}: {line}", body["id"]);
            tried += 1;
        }
    }
    assert!(tried >= 75, "{tried}");
}

#[test]
fn a_number_cannot_change_in_one_language() {
    // Rakam taşıyan her Türkçe görev metninde ilk sayı değişir.
    let mut tried = 0;
    for body in files().values() {
        let task = body["practice"]["task"]["tr"].as_str().unwrap();
        let Some(at) = task.find(|c: char| c.is_ascii_digit()) else {
            continue;
        };
        let mut broken = body.clone();
        broken["practice"]["task"]["tr"] = json!(format!("{}9{}", &task[..at], &task[at..]));
        let faults = rules(&check(&[read(&broken)]));
        assert!(
            faults.contains(&Rule::NumbersDiffer),
            "{}: {task}",
            body["id"]
        );
        tried += 1;
    }
    assert!(tried > 400, "{tried}");
}

#[test]
fn eighths_alone_and_a_module_name_are_sound() {
    let files = files();
    let mut alone = files["ear-s2-m07-03"].clone();
    alone["practice"]["clap"]["values"] = json!(["eighth"]);
    let faults = check(&level_with(&files, &alone));
    assert!(faults.iter().all(|f| f.rule != Rule::ValuesCannotFill));

    let mut module = files["ear-s1-test"].clone();
    module["practice"]["sections"][1]["clap"]["derivedFrom"] =
        json!("Modülden türetildi, kaynak satırlar: ear-s1-m03");
    let faults = check(&level_with(&files, &module));
    assert!(faults.is_empty(), "{faults:#?}");
}

#[test]
fn a_test_lesson_has_no_clap_block_of_its_own() {
    let files = files();
    let mut body = files["ear-s2-m07-03"].clone();
    body["id"] = json!("ear-s2-test");
    let faults = check(&level_with(&files, &body));
    let form = |f: &Fault| f.lesson == "ear-s2-test" && f.rule == Rule::SourceForm;
    assert!(faults.iter().any(form), "{faults:#?}");
}

#[test]
fn a_test_takes_its_rhythms_from_its_own_level() {
    let files = files();
    let mut body = files["ear-s1-test"].clone();
    body["practice"]["sections"][1]["clap"]["derivedFrom"] =
        json!("Modülden türetildi, kaynak satırlar: ear-s1-m03-01, ear-s2-m06-05");
    let lessons = [read(&body), read(&files["ear-s2-m06-05"])];
    let far: Vec<Fault> = check(&lessons)
        .into_iter()
        .filter(|f| f.rule == Rule::SourceElsewhere)
        .collect();
    assert_eq!(far.len(), 1, "{far:#?}");
    assert_eq!(far[0].detail, "ear-s2-m06-05");
}

#[test]
fn a_short_set_has_no_free_miss() {
    // (ders, soru, gereken doğru) → geçer mi; 1. seviye %80, 3. seviye %85.
    let (first, third) = ("ear-s1-m02-01", "gtr-s3-m14-08");
    let files = files();
    for (id, count, min, sound) in [
        (first, 1, 0, false),
        (first, 1, 1, true),
        (first, 2, 1, false),
        (first, 3, 2, false),
        (first, 4, 3, false),
        (first, 5, 4, true),
        (first, 6, 4, false),
        (first, 6, 5, true),
        (first, 12, 9, false),
        (first, 12, 10, true),
        // Okuyucunun aldığı en büyük sayı da taşmadan reddedilir.
        (first, 12, i64::MAX, false),
        (third, 5, 4, false),
        (third, 5, 5, true),
        (third, 6, 5, true),
        (third, 12, 10, false),
        (third, 12, 11, true),
    ] {
        let mut body = files[id].clone();
        body["practice"]["drill"]["count"] = json!(count);
        body["practice"]["pass"] = json!({"levelDefault": true, "minCorrect": min});
        // Sıfır doğruyu okuyucu zaten kabul etmez.
        let Ok(lesson) = V1Lesson::decode(&serde_json::to_vec(&body).unwrap()) else {
            assert!(!sound, "{id} {count} {min}");
            continue;
        };
        let faults: Vec<Fault> = check(&[lesson])
            .into_iter()
            .filter(|f| f.rule == Rule::PassCount)
            .collect();
        assert_eq!(faults.is_empty(), sound, "{id} {count} {min}: {faults:?}");
    }
}

#[test]
fn an_arrow_in_one_language_only_is_sound() {
    let mut body = files()["ear-s1-m01-07"].clone();
    body["practice"]["task"] =
        json!({"en": "Clap at ♩=60→80.", "tr": "80'den önce 60 temposunda alkışla."});
    let faults = rules(&check(&[read(&body)]));
    assert!(!faults.contains(&Rule::NumbersDiffer), "{faults:?}");
}

#[test]
fn a_curly_quote_is_refused_as_the_quote_but_not_in_a_later_note() {
    let files = files();
    let sound = files["ear-s1-m02-04"].clone();
    let source = sound["practice"]["alternative"]["source"].as_str().unwrap();
    assert!(source.contains('"'), "{source}");
    for (text, refused) in [
        (
            "Görev metni: “invented words” ear-s1-m02-02".to_owned(),
            true,
        ),
        (
            "Görev metni:“invented words” ear-s1-m02-02".to_owned(),
            true,
        ),
        (format!("{source} — not: “x”"), false),
    ] {
        let mut body = sound.clone();
        body["practice"]["alternative"]["source"] = json!(text);
        let faults = rules(&check(&[read(&body)]));
        assert_eq!(faults.contains(&Rule::SourceForm), refused, "{text}");
    }
}
