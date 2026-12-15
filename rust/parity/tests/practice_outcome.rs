//! OST-068 R6 dilim 3a: Dart `practice_outcome.dart` ↔ Rust `practice::outcome`
//! eşitliğinin Rust yarısı. Paylaşılan vektör dosyası
//! `fixtures/practice_outcome.v1.json` (beklenen çıktı Dart uygulamasından
//! üretilmiştir); Dart yarısı `test/practice_outcome_vectors_test.dart`.
//! Kayan nokta TAM eşit; tolerans kullanılmaz. `forLesson`'ın ders nesnesi
//! ayrıştırması Dart'ta kalır: vektörde düz alanlarla verilir.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use practice::{
    GateCheckKind, GateIneligible, GuitarTextLike, NextStep, NoteOutcome, PassCriteria,
    PracticeMark, PracticeRunSummary, PracticeScore, RunParams, TempoGate,
};
use serde_json::{json, Map, Value};

const FILE: &str = concat!(
    env!("CARGO_MANIFEST_DIR"),
    "/fixtures/practice_outcome.v1.json"
);
const CASE_COUNT: usize = 79;

fn cases() -> Vec<Value> {
    let text = std::fs::read_to_string(FILE).expect("vektör dosyası okunamadı");
    let doc: Value = serde_json::from_str(&text).unwrap();
    assert_eq!(doc["version"], 1);
    doc["cases"].as_array().unwrap().clone()
}

fn s(v: &Value) -> &str {
    v.as_str().unwrap()
}
fn i(v: &Value) -> i64 {
    v.as_i64().unwrap()
}
fn fl(x: f64) -> Value {
    json!(x)
}
fn opt_fl(x: Option<f64>) -> Value {
    x.map_or(Value::Null, fl)
}

fn tempo_gate_name(t: TempoGate) -> &'static str {
    match t {
        TempoGate::OpeningOpensNext => "openingOpensNext",
        TempoGate::TargetOnly => "targetOnly",
    }
}

fn criteria_json(c: &PassCriteria) -> Value {
    json!({
        "min_accuracy": fl(c.min_accuracy),
        "min_heard": fl(c.min_heard),
        "tempo_gate": tempo_gate_name(c.tempo_gate),
        "min_correct": c.min_correct,
        "custom_text": c.custom_text.as_ref().map(|t| json!({"en": t.en, "tr": t.tr})),
        "expert_pending": c.expert_pending,
        "on_time_ms": c.on_time_ms,
        "rhythm": c.rhythm(),
    })
}

fn criteria_for_lesson(input: &Value) -> Value {
    let score = input["sequence"]
        .as_str()
        .map(|q| PracticeScore::parse(q, false).unwrap());
    let custom = if input["level_default"].as_bool().unwrap() {
        None
    } else {
        Some(GuitarTextLike {
            en: s(&input["text"]["en"]).to_string(),
            tr: s(&input["text"]["tr"]).to_string(),
        })
    };
    let m_bang = input["measurement"]
        .as_array()
        .unwrap()
        .iter()
        .any(|m| s(m) == "M!");
    let c = PassCriteria::for_lesson(
        i(&input["level"]),
        m_bang,
        input["min_correct"].as_i64(),
        custom,
        input["expert_pending"].as_bool().unwrap(),
        score.as_ref(),
    );
    criteria_json(&c)
}

fn criteria_in(c: &Value) -> PassCriteria {
    if c.is_null() {
        return PassCriteria::new(0.8);
    }
    PassCriteria {
        min_heard: c["min_heard"].as_f64().unwrap_or(0.8),
        tempo_gate: if c["target_only"] == true {
            TempoGate::TargetOnly
        } else {
            TempoGate::OpeningOpensNext
        },
        min_correct: c["min_correct"].as_i64(),
        on_time_ms: c["on_time_ms"].as_i64(),
        ..PassCriteria::new(c["min_accuracy"].as_f64().unwrap())
    }
}

fn kind_name(k: GateCheckKind) -> &'static str {
    match k {
        GateCheckKind::Accuracy => "accuracy",
        GateCheckKind::OnTime => "onTime",
        GateCheckKind::Heard => "heard",
        GateCheckKind::Tempo => "tempo",
        GateCheckKind::MinCorrect => "minCorrect",
    }
}

fn ineligible_name(x: GateIneligible) -> &'static str {
    match x {
        GateIneligible::StoppedEarly => "stoppedEarly",
        GateIneligible::LoopUsed => "loopUsed",
        GateIneligible::WaitUsed => "waitUsed",
    }
}

fn step_name(x: NextStep) -> &'static str {
    match x {
        NextStep::NextLesson => "nextLesson",
        NextStep::CheckSetup => "checkSetup",
        NextStep::LoopSlower => "loopSlower",
        NextStep::RaiseTempo => "raiseTempo",
        NextStep::PerformanceRun => "performanceRun",
        NextStep::TryAgain => "tryAgain",
    }
}

fn run_summary(input: &Value) -> Value {
    let score = PracticeScore::parse(s(&input["sequence"]), false).unwrap();
    let outcomes: Vec<NoteOutcome> = input["outcomes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|o| NoteOutcome {
            event_index: i(&o["event_index"]),
            bar: i(&o["bar"]),
            pass: i(&o["pass"]),
            mark: PracticeMark::from_name(s(&o["mark"])).unwrap(),
            reason: None,
            timing_ms: o["timing_ms"].as_f64(),
            offset_ms: None,
        })
        .collect();
    let r = PracticeRunSummary::of(RunParams {
        score: &score,
        outcomes: &outcomes,
        bpm: i(&input["bpm"]),
        open_bpm: i(&input["open"]),
        target_bpm: i(&input["target"]),
        completed: input["completed"].as_bool().unwrap(),
        loop_used: input["loop"].as_bool().unwrap(),
        wait_used: input["wait"].as_bool().unwrap(),
        criteria: criteria_in(&input["criteria"]),
        timing_calibrated: input["timing_calibrated"].as_bool().unwrap(),
    });
    let g = &r.gate;
    let mut last = Map::new();
    for (k, o) in &r.last_marks {
        last.insert(
            k.to_string(),
            json!({"bar": o.bar, "pass": o.pass, "mark": o.mark.name()}),
        );
    }
    json!({
        "correct": r.correct,
        "different": r.different,
        "unheard": r.unheard,
        "total": r.total(),
        "accuracy": opt_fl(r.accuracy()),
        "heard": fl(r.heard()),
        "bpm": r.bpm,
        "open_bpm": r.open_bpm,
        "target_bpm": r.target_bpm,
        "gate": {
            "eligible": g.eligible(),
            "passed": g.passed(),
            "completed": g.completed(),
            "heard_too_low": g.heard_too_low(),
            "ineligible": g.ineligible.iter().map(|x| ineligible_name(*x)).collect::<Vec<_>>(),
            "checks": g.checks.iter().map(|c| json!({
                "kind": kind_name(c.kind),
                "ok": c.ok,
                "value": fl(c.value),
                "threshold": fl(c.threshold),
            })).collect::<Vec<_>>(),
        },
        "error_bars": r.error_bars,
        "last_marks": last,
        "median_timing_ms": opt_fl(r.median_timing_ms),
        "timing_calibrated": r.timing_calibrated,
        "next_step": step_name(r.next_step),
        "shown_step": step_name(r.shown_step()),
        "loop_suggestion": r.loop_suggestion().map(|(a, b)| json!({"first": a, "last": b})),
    })
}

fn evaluate(kind: &str, input: &Value) -> Value {
    match kind {
        "criteria_for_lesson" => criteria_for_lesson(input),
        "run_summary" => run_summary(input),
        other => panic!("bilinmeyen vaka türü {other}"),
    }
}

#[test]
fn outcome_vektor_dosyasi_tam_vaka_ve_tekil_kimlik() {
    let cs = cases();
    assert_eq!(cs.len(), CASE_COUNT);
    let mut ids: Vec<&str> = cs.iter().map(|c| s(&c["id"])).collect();
    ids.sort_unstable();
    ids.dedup();
    assert_eq!(ids.len(), cs.len());
}

#[test]
fn outcome_tum_vakalar_dart_ile_ayni_cikti() {
    let mut failed = Vec::new();
    for c in cases() {
        let got = evaluate(s(&c["kind"]), &c["input"]);
        if got != c["expect"] {
            failed.push(format!(
                "{}: girdi {} beklenen {} bulunan {}",
                s(&c["id"]),
                c["input"],
                c["expect"],
                got
            ));
        }
    }
    assert!(
        failed.is_empty(),
        "{} vaka ayrıştı:\n{}",
        failed.len(),
        failed.join("\n")
    );
}

#[test]
fn outcome_ders_disi_duzeyde_varsayilan_oran() {
    // Dart'ta ders kimliği düzeyi 1–4 dışına çıkamaz (vektörlenemez); Rust
    // tarafı yine de Dart'ın `?? .8` / `?? .75` / `?? 90` dönüşünü korur.
    let c = PassCriteria::for_lesson(0, false, None, None, true, None);
    assert_eq!(c.min_accuracy, 0.8);
    assert_eq!(c.on_time_ms, None);
    let rhythm = PracticeScore::parse("4/4: q q q q", false).unwrap();
    let r = PassCriteria::for_lesson(9, false, None, None, true, Some(&rhythm));
    assert_eq!(r.min_accuracy, 0.75);
    assert_eq!(r.on_time_ms, Some(90));
}
