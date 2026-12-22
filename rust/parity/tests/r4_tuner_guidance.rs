//! OST-066 R4 (O2-137): akort önerisi, tel ilerlemesi, oturum akordu ve arkalarındaki ölçümün
//! Dart ↔ Rust eşitliği. Ortak dosya `fixtures/tuner_guidance.v1.json` (cevaplar Dart'tan); Dart
//! yarısı `test/tuner_guidance_vectors_test.dart`.
//!
//! Etiketler, yön, tel, okuma sayısı ve saldırı indeksi TAM eşit (`tuner.exact_fields`); perde ve
//! cent alanları `tuner.f0_cents` / `tuner.spread_cents` içinde. Ölçüm satırları telefonların
//! 44,1 ve 48 kHz hızlarındadır (altın `tuner` satırları 16 kHz).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/dsp/mod.rs"]
mod dsp;

mod common_signal;

use common_signal::{build_signal, first_difference, load, tolerance};
use dsp::precise_tuner::{
    MeasureOptions, PreciseTuner, PreciseTunerProfile, TunerRefusal, TunerResult, TuningMeasurement,
};
use dsp::tuner_guidance::{
    analyze_tuner_buffer, guide_tuner, hz_to_midi, measure_session_tuning, midi_note_name,
    midi_to_hz, next_note_tuning, tuner_buffer_ms, NoteTuning, TunerAnalysis, TunerMode,
    TunerPitch, TunerReadout, TunerSession, DEFAULT_TOLERANCE_CENTS, PRESETS,
};
use serde_json::{json, Value};

const REFUSALS: [TunerRefusal; 6] = [
    TunerRefusal::InvalidSamples,
    TunerRefusal::InsufficientSamples,
    TunerRefusal::TooQuiet,
    TunerRefusal::NoPitch,
    TunerRefusal::TooFewPartials,
    TunerRefusal::Unstable,
];

fn profile(name: &str) -> PreciseTunerProfile {
    match name {
        "guitar" => PreciseTunerProfile::GUITAR,
        "bass" => PreciseTunerProfile::BASS,
        "ukulele" => PreciseTunerProfile::UKULELE,
        other => panic!("profil: {other}"),
    }
}

fn midis(id: &Value) -> &'static [i64] {
    PRESETS.iter().find(|p| id == p.id).unwrap().midis
}

fn guide(i: &Value, midis: &[i64]) -> Option<TunerReadout> {
    let mode = match i["mode"].as_str().unwrap() {
        "auto" => TunerMode::Auto,
        "manual" => TunerMode::Manual(i["selected"].as_i64()),
        _ => TunerMode::Chromatic,
    };
    let analysis = match (i["hz"].as_f64(), i["refusal"].as_str()) {
        (Some(f0_hz), _) => Some(TunerAnalysis::Reading(TunerPitch {
            f0_hz,
            confident: i["confident"].as_bool().unwrap_or(true),
        })),
        (None, Some(name)) => Some(TunerAnalysis::Refused(
            *REFUSALS.iter().find(|r| r.name() == name).unwrap(),
        )),
        (None, None) => None,
    };
    let a4 = i["a4"].as_f64().unwrap_or(440.0);
    let band = i["tolerance"].as_f64().unwrap_or(DEFAULT_TOLERANCE_CENTS);
    guide_tuner(mode, midis, analysis, a4, band).ok()
}

fn session(i: &Value) -> Value {
    let midis = midis(&i["preset"]);
    let confirmations = i["confirmations"].as_i64().unwrap_or(2);
    let mut session = TunerSession::new(midis.len(), confirmations);
    let steps: Vec<Value> = i["steps"]
        .as_array()
        .unwrap()
        .iter()
        .map(|step| {
            let confirmed = if let Some(index) = step["select"].as_i64() {
                session.select(index);
                false
            } else {
                session.apply(&guide(step, midis).unwrap())
            };
            let states: Vec<&str> = session.states().iter().map(|s| s.name()).collect();
            json!({
                "new": confirmed,
                "states": states.join(" "),
                "focus": session.focus(),
                "done": session.in_tune_count(),
                "all": session.all_in_tune(),
            })
        })
        .collect();
    json!({ "steps": steps })
}

fn measurement(m: &TuningMeasurement) -> Value {
    json!({
        "hz": m.f0_hz,
        "midi": m.midi,
        "cents": m.cents_from_nearest,
        "spread": m.spread_cents,
        "readings": m.readings.len(),
        "late": m.from_late_readings,
        "attack": m.attack_index,
        "b": m.inharmonicity_b,
        "partials": m.readings.iter().map(|r| r.partials).collect::<Vec<_>>(),
    })
}

fn presets() -> Value {
    let rows: Vec<Value> = PRESETS
        .iter()
        .map(|p| {
            let instrument = p.id.split('.').next().unwrap();
            let names: Vec<String> = p
                .midis
                .iter()
                .map(|&m| midi_note_name(m, p.prefer_flats))
                .collect();
            json!({
                "id": p.id,
                "midis": p.midis,
                "names": names.join(" "),
                "bufferMs": tuner_buffer_ms(&profile(instrument)),
            })
        })
        .collect();
    json!({ "presets": rows })
}

fn evaluate(kind: &str, i: &Value) -> Option<Value> {
    match kind {
        "guide" => {
            let r = guide(i, midis(&i["preset"]))?;
            return Some(json!({
                "kind": r.kind.name(),
                "string": r.string_index,
                "target": r.target_midi,
                "cents": r.cents,
                "nearest": r.nearest_midi,
                "direction": r.direction.name(),
                "reason": r.reason.map(|w| w.name()),
            }));
        }
        "session" => return Some(session(i)),
        "state" => {
            let current = match i["current"].as_str().unwrap() {
                "unknown" => NoteTuning::Unknown,
                "inTune" => NoteTuning::InTune,
                "check" => NoteTuning::Check,
                _ => NoteTuning::TuneFirst,
            };
            let next = next_note_tuning(current, i["cents"].as_f64().unwrap());
            return Some(json!({ "next": next.name() }));
        }
        "presets" => return Some(presets()),
        "names" => {
            let names: Vec<String> = (0..128)
                .map(|m| format!("{} {}", midi_note_name(m, false), midi_note_name(m, true)))
                .collect();
            return Some(json!({ "names": names.join(" ") }));
        }
        "note_hz" => {
            let a4 = i["a4"].as_f64().unwrap();
            let hz = midi_to_hz(i["midi"].as_f64().unwrap(), a4);
            return Some(json!({ "hz": hz, "cents": 100.0 * hz_to_midi(hz, a4) }));
        }
        _ => {}
    }
    let samples = build_signal(&i["signal"]);
    let rate = i["rate"].as_i64().or(i["signal"]["rate"].as_i64())?;
    let floor = i["floor"].as_f64();
    if kind == "session_tuning" {
        let m = measure_session_tuning(&samples, rate, floor.unwrap_or(-70.0)).ok()?;
        return Some(m.as_ref().map_or(json!({}), measurement));
    }
    let profile = profile(i["profile"].as_str().unwrap_or("guitar"));
    let a4 = i["a4"].as_f64().unwrap_or(440.0);
    if kind == "measure" {
        let opts = MeasureOptions {
            room_floor_db: floor,
            target_hz: i["target"].as_f64(),
            ..MeasureOptions::default()
        };
        let tuner = PreciseTuner::new(profile, a4);
        return Some(match tuner.measure(&samples, rate, opts, None).ok()? {
            TunerResult::Measured(m) => measurement(&m),
            TunerResult::Refused(why) => json!({ "refusal": why.name() }),
        });
    }
    assert_eq!(kind, "analyze");
    Some(
        match analyze_tuner_buffer(&samples, rate, profile, floor, a4).ok()? {
            TunerAnalysis::Reading(r) => {
                json!({"hz": r.f0_hz, "confident": r.confident, "refusal": null})
            }
            TunerAnalysis::Refused(why) => {
                json!({"hz": null, "confident": null, "refusal": why.name()})
            }
        },
    )
}

/// Bir türün bütün vakaları; farklar birlikte listelenir.
fn check(kind: &str, at_least: usize) {
    let doc = load("tuner_guidance.v1.json");
    let cents = tolerance("tuner.f0_cents").min(tolerance("tuner.spread_cents"));
    assert_eq!(tolerance("tuner.exact_fields"), 0.0);
    let cases = doc["cases"].as_array().unwrap();
    let mine: Vec<&Value> = cases.iter().filter(|c| c["kind"] == kind).collect();
    assert!(mine.len() >= at_least, "{kind}: {} vaka", mine.len());
    let wrong: Vec<String> = mine
        .iter()
        .filter_map(|c| {
            let got = evaluate(kind, &c["input"]).unwrap_or_else(|| json!({"error": true}));
            first_difference(&c["expect"], &got, cents).map(|d| format!("{}: {d}", c["id"]))
        })
        .collect();
    assert!(wrong.is_empty(), "{kind}:\n{}", wrong.join("\n"));
}

#[test]
fn advice_equals_dart() {
    check("guide", 250);
}

#[test]
fn string_progress_equals_dart() {
    check("session", 5);
}

#[test]
fn session_state_equals_dart() {
    check("state", 80);
}

#[test]
fn tables_equal_dart() {
    check("presets", 1);
    check("names", 1);
    check("note_hz", 12);
}

#[test]
fn session_tuning_equals_dart() {
    check("session_tuning", 20);
}

#[test]
fn measurement_equals_dart_at_phone_rates() {
    check("measure", 18);
}

#[test]
fn buffer_analysis_equals_dart() {
    check("analyze", 20);
}
