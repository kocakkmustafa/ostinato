//! OST-068 R6 (O2-142): seviye motorunun Dart ↔ Rust eşitliği. Ortak dosya `fixtures/level.v1.json`
//! (cevaplar Dart'tan), dersler `fixtures/level_content.v1.json` (yayımlanan 1.0.2 ve bugün); Dart
//! yarısı `test/level_vectors_test.dart`.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/lesson/mod.rs"]
mod lesson;
#[allow(dead_code)]
#[path = "../../src/level/mod.rs"]
mod level;
#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use std::collections::{HashMap, HashSet};
use std::path::Path;

use lesson::v1::{Drill, V1Lesson};
use level::catalog::{classify, Catalog, CourseLesson, CourseUnit};
use level::state::{
    CourseState, Evidence, GateClear, LessonCheck, LessonStatus, PracticeRecord, ReaderUnlock,
    UnitOpen,
};
use level::test_parts::{merge_part, next_part, test_pass, PartResult, Parts};
use serde_json::{json, Value};

fn fixture(name: &str) -> Value {
    let path = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("fixtures")
        .join(name);
    serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap()
}

fn lessons(doc: &Value, name: &str) -> Vec<V1Lesson> {
    let list = doc["content"][name].as_array().unwrap();
    list.iter().map(|own| lesson_of(doc, own)).collect()
}

fn lesson_of(doc: &Value, own: &Value) -> V1Lesson {
    let mut whole = doc["base"].clone();
    let own = own.as_object().unwrap().clone();
    whole.as_object_mut().unwrap().extend(own);
    V1Lesson::decode(&serde_json::to_vec(&whole).unwrap()).unwrap()
}

/// Dart'ın üretebildiği alıştırmalar; `[dersin kendisi, söylemenin yerine geçen]`.
fn supported<'a>(lessons: &'a [V1Lesson], rows: &Value) -> Vec<&'a Drill> {
    let mut all = Vec::new();
    for l in lessons {
        let practice = &l.practice;
        let alternative = practice.alternative.as_ref().map(|a| &a.drill);
        for (i, drill) in [practice.drill.as_ref(), alternative]
            .into_iter()
            .enumerate()
        {
            if rows[&l.id][i] == json!(true) {
                all.extend(drill);
            }
        }
    }
    all
}

/// Dart enum sırası: `a` ilk değer.
fn letters<T: PartialEq>(order: &[T], values: impl Iterator<Item = T>) -> String {
    let letter = |v: T| (b'a' + order.iter().position(|o| *o == v).unwrap() as u8) as char;
    values.map(letter).collect()
}

/// Dart'ın adı: ilk harfi küçük Rust adı.
fn name(value: impl std::fmt::Debug) -> String {
    let text = format!("{value:?}");
    text[..1].to_lowercase() + &text[1..]
}

fn catalog_json(catalog: &Catalog) -> Value {
    let lesson = |l: &CourseLesson| {
        json!([
            l.id,
            name(l.availability),
            name(l.reason),
            l.has_test_flow,
            l.drill_ready
        ])
    };
    let unit = |u: &CourseUnit| {
        json!({
            "id": u.id, "level": u.level, "module": u.module, "track": u.track,
            "needs": u.required_gates, "gate": u.gate().unwrap().id,
            "lessons": u.lessons.iter().map(lesson).collect::<Vec<_>>(),
        })
    };
    catalog.units.iter().map(unit).collect()
}

fn check(v: &Value) -> LessonCheck {
    LessonCheck {
        evidence: match v[0].as_str().unwrap() {
            "self_report" => Evidence::SelfReport,
            "tuner_check" => Evidence::TunerCheck,
            "drill_pass" => Evidence::DrillPass,
            "test_pass" => Evidence::TestPass,
            other => panic!("{other}"),
        },
        at_ms: v[1].as_i64().unwrap(),
        criteria: v[2].as_i64(),
    }
}

fn record(v: &Value) -> PracticeRecord {
    PracticeRecord {
        runs: v[0].as_i64().unwrap(),
        passed: v[1].as_bool().unwrap(),
        completed: v[2].as_bool().unwrap(),
    }
}

fn by_lesson<T>(rows: &Value, read: impl Fn(&Value) -> T) -> HashMap<String, T> {
    let rows = rows.as_object().unwrap().iter();
    rows.map(|(id, row)| (id.clone(), read(row))).collect()
}

fn state_json(catalog: &Catalog, input: &Value) -> Value {
    let records = by_lesson(&input["records"], record);
    let checks = by_lesson(&input["checks"], check);
    let started = input["started"].as_array().unwrap().iter();
    let started: HashSet<String> = started.map(|id| id.as_str().unwrap().into()).collect();
    let s = CourseState::new(catalog, &records, &checks, &started);
    let units = [
        UnitOpen::Locked,
        UnitOpen::Open,
        UnitOpen::OpenNotMeasured,
        UnitOpen::OpenEarlierProgress,
    ];
    let clear = [
        GateClear::None,
        GateClear::Measured,
        GateClear::SelfReported,
    ];
    let unlock = [
        ReaderUnlock::OpenedMeasured,
        ReaderUnlock::OpenedNotMeasured,
        ReaderUnlock::NeedsPass,
        ReaderUnlock::OpensNothing,
    ];
    let status = [
        LessonStatus::Locked,
        LessonStatus::Open,
        LessonStatus::Played,
        LessonStatus::Passed,
        LessonStatus::Completed,
        LessonStatus::Tuned,
        LessonStatus::SelfReported,
        LessonStatus::DrillPassed,
        LessonStatus::TestPassed,
        LessonStatus::RepeatWithMeasurement,
        LessonStatus::Held,
        LessonStatus::HeldSelfReported,
    ];
    let done = catalog.units.iter().map(|u| s.unit_progress(u).0);
    json!({
        "units": letters(&units, catalog.units.iter().map(|u| s.unit_open(&u.id))),
        "clear": letters(&clear, catalog.lessons().map(|l| s.gate_clear(l))),
        "unlock": letters(&unlock, catalog.lessons().map(|l| s.reader_unlock(l))),
        "status": letters(&status, catalog.lessons().map(|l| s.status(l))),
        "done": done.collect::<Vec<_>>(),
        "heldSelf": catalog.units.iter().map(|u| s.has_held_self_report(u)).collect::<Vec<_>>(),
        "next": s.next().map(|l| &l.id),
        "startNext": s.start_next().map(|l| &l.id),
    })
}

fn parts_json(input: &Value) -> Value {
    let mut parts = Parts::new();
    for p in input["results"].as_array().unwrap() {
        let index = p[0].as_u64().unwrap() as usize;
        let next = PartResult {
            passed: p[1].as_bool().unwrap(),
            at_ms: p[2].as_i64().unwrap(),
            criteria: p[3].as_i64(),
        };
        parts.insert(index, merge_part(parts.get(&index).copied(), next));
    }
    let required: Vec<usize> = serde_json::from_value(input["required"].clone()).unwrap();
    let passed = parts.iter().filter(|(_, p)| p.passed);
    let passed: Vec<usize> = passed.map(|(i, _)| *i).collect();
    // Yalnız eksik bölüm istenir.
    let missing = required.iter().find(|i| !passed.contains(i)).copied();
    assert_eq!(next_part(&parts, &required), missing);
    let pass = test_pass(&parts, &required);
    json!({"passed": passed, "pass": pass.map(|p| json!([p.at_ms, p.criteria]))})
}

#[test]
fn every_shared_case_matches_dart() {
    let content = fixture("level_content.v1.json");
    let doc = fixture("level.v1.json");
    let mut catalogs: HashMap<(String, String), Catalog> = HashMap::new();
    let mut counts: HashMap<&str, usize> = HashMap::new();
    for case in doc["cases"].as_array().unwrap() {
        let kind = case["kind"].as_str().unwrap();
        let input = &case["input"];
        let text = |key: &str| input[key].as_str().unwrap().to_owned();
        let got = match kind {
            "catalog" => {
                let key = (text("content"), text("course"));
                let list = lessons(&content, &key.0);
                let drills = supported(&list, &input["drills"]);
                let supports = |d: &Drill| drills.contains(&d);
                let catalog = Catalog::new(&list, &key.1, supports).unwrap();
                let got = catalog_json(&catalog);
                catalogs.insert(key, catalog);
                got
            }
            "state" => state_json(&catalogs[&(text("content"), text("course"))], input),
            "classify" => {
                let (availability, reason) = classify(&lesson_of(&content, &input["lesson"]));
                json!([name(availability), name(reason)])
            }
            "check" => {
                let next = check(&input["next"]);
                let old = Some(&input["old"]).filter(|v| !v.is_null()).map(check);
                let kept = LessonCheck::merge(old, next);
                json!(if kept == next { "next" } else { "old" })
            }
            "parts" => parts_json(input),
            other => panic!("{other}"),
        };
        assert_eq!(got, case["expect"], "{}", case["id"]);
        *counts.entry(kind).or_default() += 1;
    }
    assert_eq!((counts["catalog"], counts["check"]), (4, 20));
    assert!(
        counts["state"] > 100 && counts["parts"] >= 8 && counts["classify"] >= 8,
        "{counts:?}"
    );
}

#[test]
fn a_lesson_id_without_a_unit_is_refused() {
    let mut list = lessons(&fixture("level_content.v1.json"), "1.0.2");
    list.truncate(1);
    list[0].id = "ear-x".into();
    assert_eq!(Catalog::new(&list, "ear", |_| true), Err("ear-x".into()));
}

/// O2-146: tek bir alıştırma seviye testini geçiremez; üretici hepsini tanısa bile.
#[test]
fn no_single_drill_passes_a_level_test() {
    let content = fixture("level_content.v1.json");
    for name in content["content"].as_object().unwrap().keys() {
        let list = lessons(&content, name);
        let own_drill = |id: &str| {
            let test = list.iter().find(|l| l.id == id).unwrap();
            test.practice.drill.is_some()
        };
        assert!(own_drill("gtr-s1-test"), "{name}");
        let catalog = Catalog::new(&list, "gtr", |_| true).unwrap();
        assert!(catalog.lessons().any(|l| l.drill_ready));
        for unit in catalog.units.iter().filter(|u| u.module.is_none()) {
            assert!(!unit.gate().unwrap().drill_ready, "{}", unit.id);
        }
    }
}
