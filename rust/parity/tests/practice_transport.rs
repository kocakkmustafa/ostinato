//! OST-068 R6 dilim 3b: Dart `PracticeTransport` ↔ Rust `practice::transport`
//! eşitliğinin Rust yarısı. Paylaşılan vektör dosyası
//! `fixtures/practice_transport.v1.json` (beklenen çıktı Dart uygulamasından
//! üretilmiştir); Dart yarısı `test/practice_transport_vectors_test.dart`.
//! Kayan nokta TAM eşit (aynı IEEE-754 işlemleri, aynı sıra); tolerans yok.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use practice::{PracticeScore, PracticeTransport};
use serde_json::{json, Value};

const FILE: &str = concat!(
    env!("CARGO_MANIFEST_DIR"),
    "/fixtures/practice_transport.v1.json"
);
const CASE_COUNT: usize = 45;

fn cases() -> Vec<Value> {
    let text = std::fs::read_to_string(FILE).expect("vektör dosyası okunamadı");
    let doc: Value = serde_json::from_str(&text).unwrap();
    assert_eq!(doc["version"], 1);
    doc["cases"].as_array().unwrap().clone()
}

fn f(v: &Value) -> f64 {
    v.as_f64().unwrap()
}

fn state(t: &PracticeTransport) -> Value {
    json!({
        "pass": t.pass(),
        "finished": t.finished(),
        "held_event": t.held_event(),
        "held_since": t.held_since_metronome_beat(),
        "held_pass": t.held_pass(),
    })
}

fn evaluate(input: &Value) -> Value {
    let score = PracticeScore::parse(input["sequence"].as_str().unwrap(), false).unwrap();
    let loop_range = match &input["loop"] {
        Value::Null => None,
        l => Some((f(&l["start"]), f(&l["end"]))),
    };
    let built = PracticeTransport::new(
        score,
        input["count_in"].as_i64().unwrap(),
        loop_range,
        input["wait_mode"].as_bool().unwrap_or(false),
        input["resume_at"].as_f64(),
        input["start_pass"].as_i64().unwrap_or(0),
    );
    let Ok(mut t) = built else {
        return json!({"ok": false});
    };
    let mut out = Vec::new();
    for step in input["steps"].as_array().unwrap() {
        match step["op"].as_str().unwrap() {
            "advance" => {
                let r = t.advance(f(&step["m"]));
                let reached: Vec<Value> = r
                    .reached
                    .iter()
                    .map(|e| {
                        json!({
                            "index": e.event.index,
                            "pass": e.pass,
                            "metronome_beat": e.metronome_beat,
                        })
                    })
                    .collect();
                out.push(json!({
                    "op": "advance",
                    "display_beat": r.display_beat,
                    "finished": r.finished,
                    "reached": reached,
                    "state": state(&t),
                }));
            }
            "release" => {
                t.release_held(f(&step["m"]));
                out.push(json!({"op": "release", "state": state(&t)}));
            }
            "metronome_beat_for" => out.push(json!({
                "op": "metronome_beat_for",
                "value": t.metronome_beat_for(f(&step["beat"])),
            })),
            other => panic!("bilinmeyen işlem {other}"),
        }
    }
    json!({"ok": true, "steps": out})
}

#[test]
fn vaka_sayisi_sabit() {
    let cs = cases();
    assert_eq!(cs.len(), CASE_COUNT);
    let mut ids: Vec<&str> = cs.iter().map(|c| c["id"].as_str().unwrap()).collect();
    ids.sort_unstable();
    ids.dedup();
    assert_eq!(ids.len(), CASE_COUNT, "vaka kimlikleri tekil");
}

#[test]
fn tum_vakalar_dart_ile_birebir() {
    for c in cases() {
        let id = c["id"].as_str().unwrap();
        assert_eq!(evaluate(&c["input"]), c["expect"], "vaka {id}");
    }
}
