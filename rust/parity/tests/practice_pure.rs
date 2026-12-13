//! OST-068 R6 dilim 2: Dart `lib/app/practice/loop/*` saf küme ↔ Rust `practice`
//! eşitliğinin Rust yarısı. Paylaşılan vektör dosyası
//! `fixtures/practice_pure.v1.json` (beklenen çıktı Dart uygulamasından üretilmiştir);
//! Dart yarısı `test/practice_pure_vectors_test.dart`. Kayan nokta TAM eşit
//! (aynı IEEE-754 işlemleri); tolerans kullanılmaz.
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
    bar_range, guitar_tab_position, median_of, midi_name, EventKind, GateCheckKind, HearingReason,
    NoteOutcome, OnsetTimingReference, PracticeMark, PracticeScore, PracticeTempo, RhythmTiming,
    RunGate, TempoLadder, TempoLadderOutcome, STANDARD_TUNING_MIDI,
};
use serde_json::{json, Map, Value};

const FILE: &str = concat!(
    env!("CARGO_MANIFEST_DIR"),
    "/fixtures/practice_pure.v1.json"
);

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
fn f(v: &Value) -> f64 {
    v.as_f64().unwrap()
}
fn opt_i(v: &Value) -> Option<i64> {
    v.as_i64()
}
fn opt_f(v: &Value) -> Option<f64> {
    v.as_f64()
}
/// `f64` her zaman kayan nokta olarak yazılır (Dart `double`).
fn fl(x: f64) -> Value {
    json!(x)
}
fn opt_fl(x: Option<f64>) -> Value {
    x.map_or(Value::Null, fl)
}
fn floats(v: &Value) -> Vec<f64> {
    v.as_array().unwrap().iter().map(f).collect()
}

fn kind_name(k: EventKind) -> &'static str {
    match k {
        EventKind::Pitch => "pitch",
        EventKind::Onset => "onset",
        EventKind::Degree => "degree",
    }
}

fn score_parse(input: &Value) -> Value {
    let p = input["power_chord_labels"].as_bool().unwrap_or(false);
    match PracticeScore::parse(s(&input["sequence"]), p) {
        Err(_) => json!({"ok": false}),
        Ok(sc) => {
            let events: Vec<Value> = sc
                .events
                .iter()
                .map(|e| {
                    json!({
                        "index": e.index,
                        "kind": kind_name(e.kind),
                        "start_beat": fl(e.start_beat),
                        "duration_beats": fl(e.duration_beats),
                        "bar": e.bar,
                        "midi": e.midi,
                        "pitch_name": e.pitch_name,
                        "degree": e.degree,
                        "degree_shift": e.degree_shift,
                        "degree_octave": e.degree_octave,
                    })
                })
                .collect();
            json!({
                "ok": true,
                "beats_per_bar": sc.beats_per_bar,
                "total_beats": fl(sc.total_beats),
                "bar_count": sc.bar_count(),
                "has_pitches": sc.has_pitches(),
                "is_rhythm_only": sc.is_rhythm_only(),
                "events": events,
            })
        }
    }
}

fn tempo(input: &Value) -> Value {
    let (open, target) = (i(&input["open"]), i(&input["target"]));
    match PracticeTempo::new(open, target, opt_i(&input["bpm"])) {
        Err(_) => json!({"ok": false}),
        Ok(t) => json!({
            "ok": true,
            "bpm": t.bpm,
            "min_bpm": PracticeTempo::min_bpm(target),
            "max_bpm": PracticeTempo::max_bpm(target),
            "percent": t.percent(),
            "at_target": t.at_target(),
            "at_opening": t.at_opening(),
            "stepped_bpm": opt_i(&input["delta"]).map(|d| t.stepped(d).bpm),
        }),
    }
}

fn kind_of(name: &str) -> GateCheckKind {
    match name {
        "accuracy" => GateCheckKind::Accuracy,
        "onTime" => GateCheckKind::OnTime,
        "heard" => GateCheckKind::Heard,
        "tempo" => GateCheckKind::Tempo,
        "minCorrect" => GateCheckKind::MinCorrect,
        other => panic!("bilinmeyen kapı denetimi {other}"),
    }
}

fn ladder(input: &Value) -> Value {
    let (open, target) = (i(&input["open"]), i(&input["target"]));
    let g = &input["gate"];
    let gate = RunGate {
        eligible: g["eligible"].as_bool().unwrap(),
        checks: g["checks"]
            .as_array()
            .unwrap()
            .iter()
            .map(|c| (kind_of(s(&c["kind"])), c["ok"].as_bool().unwrap()))
            .collect(),
        bpm: i(&input["run"]["bpm"]),
        target_bpm: i(&input["run"]["target"]),
    };
    let lad = if input["direct"].as_bool() == Some(true) {
        TempoLadder::new(
            input["available"].as_bool().unwrap(),
            input["enabled"].as_bool(),
            input["step"].as_i64().unwrap_or(5),
        )
    } else {
        TempoLadder::for_lesson(
            input["free_tempo"].as_bool().unwrap(),
            &PracticeTempo::new(open, target, None).unwrap(),
        )
    };
    let outcome = lad.after_run(&gate);
    let current = PracticeTempo::new(open, target, Some(gate.bpm)).unwrap();
    let out = match outcome {
        None => Value::Null,
        Some(TempoLadderOutcome::Stepped { from_bpm, next_bpm }) => {
            json!({"type": "stepped", "from_bpm": from_bpm, "next_bpm": next_bpm})
        }
        Some(TempoLadderOutcome::Held { bpm }) => json!({"type": "held", "bpm": bpm}),
        Some(TempoLadderOutcome::AtTarget { target_bpm }) => {
            json!({"type": "at_target", "target_bpm": target_bpm})
        }
    };
    let applied = TempoLadder::apply(outcome.as_ref(), &current).bpm;
    json!({
        "available": lad.available,
        "enabled": lad.enabled,
        "step": lad.step,
        "cleared": TempoLadder::cleared(&gate),
        "outcome": out,
        "applied_bpm": applied,
    })
}

fn rhythm_tables() -> Value {
    let mut w = Map::new();
    let mut r = Map::new();
    for level in 1..=4 {
        w.insert(
            level.to_string(),
            json!(RhythmTiming::on_time_window_ms(level).unwrap()),
        );
        r.insert(
            level.to_string(),
            fl(RhythmTiming::on_time_ratio(level).unwrap()),
        );
    }
    assert_eq!(RhythmTiming::on_time_window_ms(0), None);
    assert_eq!(RhythmTiming::on_time_ratio(5), None);
    json!({"on_time_window_ms": w, "on_time_ratio": r})
}

fn judged(m: PracticeMark, t: f64) -> (&'static str, Value) {
    (m.name(), fl(t))
}

fn rhythm_session(input: &Value) -> Value {
    let mut r = OnsetTimingReference::new(
        input["calibrated"].as_bool().unwrap(),
        i(&input["window_ms"]),
    );
    let mut steps = Vec::new();
    for o in floats(&input["offsets"]) {
        let j = r.add(o);
        let (m, t) = judged(j.mark, j.timing_ms);
        steps.push(json!({"mark": m, "timing_ms": t, "reference_ms": fl(r.reference_ms())}));
    }
    let mut probes = Vec::new();
    for p in floats(&input["probes"]) {
        let j = r.judge(p);
        let (m, t) = judged(j.mark, j.timing_ms);
        probes.push(json!({"mark": m, "timing_ms": t}));
    }
    json!({"steps": steps, "probes": probes, "final_reference_ms": fl(r.reference_ms())})
}

fn rhythm_remark(input: &Value) -> Value {
    let mut r = OnsetTimingReference::new(
        input["calibrated"].as_bool().unwrap(),
        i(&input["window_ms"]),
    );
    for o in floats(&input["offsets_pre"]) {
        r.add(o);
    }
    let outcomes: Vec<NoteOutcome> = input["outcomes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|o| NoteOutcome {
            event_index: i(&o["event_index"]),
            bar: i(&o["bar"]),
            pass: i(&o["pass"]),
            mark: PracticeMark::from_name(s(&o["mark"])).unwrap(),
            reason: o["reason"]
                .as_str()
                .map(|n| HearingReason::from_name(n).unwrap()),
            timing_ms: opt_f(&o["timing_ms"]),
            offset_ms: opt_f(&o["offset_ms"]),
        })
        .collect();
    Value::Array(
        r.remark(&outcomes)
            .iter()
            .map(|o| {
                json!({
                    "event_index": o.event_index,
                    "bar": o.bar,
                    "pass": o.pass,
                    "mark": o.mark.name(),
                    "reason": o.reason.map(HearingReason::name),
                    "timing_ms": opt_fl(o.timing_ms),
                    "offset_ms": opt_fl(o.offset_ms),
                })
            })
            .collect(),
    )
}

fn marks() -> Value {
    json!({
        "practice_mark": PracticeMark::ALL.iter().map(|m| m.name()).collect::<Vec<_>>(),
        "hearing_reason": HearingReason::ALL.iter().map(|m| m.name()).collect::<Vec<_>>(),
    })
}

fn evaluate(kind: &str, input: &Value) -> Value {
    match kind {
        "score_parse" => score_parse(input),
        "score_starting_in" => {
            let sc = PracticeScore::parse(s(&input["sequence"]), false).unwrap();
            let idx: Vec<usize> = sc
                .starting_in(f(&input["from"]), f(&input["to"]))
                .map(|e| e.index)
                .collect();
            json!(idx)
        }
        "guitar_tab_position" => {
            let tuning: Vec<i64> = input["tuning"].as_array().map_or_else(
                || STANDARD_TUNING_MIDI.to_vec(),
                |a| a.iter().map(i).collect(),
            );
            let max_fret = opt_i(&input["max_fret"]).unwrap_or(19);
            guitar_tab_position(i(&input["midi"]), &tuning, max_fret)
                .map_or(Value::Null, |p| json!({"string": p.string, "fret": p.fret}))
        }
        "midi_name" => json!(midi_name(i(&input["midi"]))),
        "bar_range" => {
            let sc = PracticeScore::parse(s(&input["sequence"]), false).unwrap();
            let r = bar_range(&sc, i(&input["first_bar"]), i(&input["last_bar"]));
            json!({"start": fl(r.0), "end": fl(r.1)})
        }
        "tempo" => tempo(input),
        "ladder" => ladder(input),
        "rhythm_tables" => rhythm_tables(),
        "rhythm_session" => rhythm_session(input),
        "rhythm_remark" => rhythm_remark(input),
        "median_of" => fl(median_of(&floats(&input["values"])).unwrap()),
        "marks" => marks(),
        other => panic!("bilinmeyen vaka türü {other}"),
    }
}

#[test]
fn practice_vektor_dosyasi_tam_vaka_sayisi_ve_tekil_kimlik() {
    let cs = cases();
    assert_eq!(cs.len(), 210, "toplam vaka");
    let mut per_kind = std::collections::BTreeMap::new();
    for c in &cs {
        *per_kind.entry(s(&c["kind"]).to_string()).or_insert(0usize) += 1;
    }
    let want: std::collections::BTreeMap<String, usize> = [
        ("bar_range", 6),
        ("guitar_tab_position", 13),
        ("ladder", 21),
        ("marks", 1),
        ("median_of", 5),
        ("midi_name", 7),
        ("rhythm_remark", 4),
        ("rhythm_session", 6),
        ("rhythm_tables", 1),
        ("score_parse", 125),
        ("score_starting_in", 5),
        ("tempo", 16),
    ]
    .into_iter()
    .map(|(k, n)| (k.to_string(), n))
    .collect();
    assert_eq!(per_kind, want, "tür başına vaka");
    let mut ids: Vec<&str> = cs.iter().map(|c| s(&c["id"])).collect();
    ids.sort_unstable();
    ids.dedup();
    assert_eq!(ids.len(), cs.len());
}

#[test]
fn practice_tum_vakalar_dart_ile_ayni_cikti() {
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
fn practice_gecerli_ve_bozuk_girdi_ikisi_de_vektorde() {
    let parse: Vec<Value> = cases()
        .into_iter()
        .filter(|c| s(&c["kind"]) == "score_parse")
        .collect();
    let ok = parse.iter().filter(|c| c["expect"]["ok"] == true).count();
    assert_eq!(ok, 62, "geçerli ayrıştırma vakası");
    assert_eq!(parse.len() - ok, 63, "bozuk ayrıştırma vakası");
}
