//! OST-066 R4 (O2-137): nota etiketlerinin Dart ↔ Rust eşitliği. Ortak dosya
//! `fixtures/note_labels.v1.json` (cevaplar Dart'tan); Dart yarısı
//! `test/note_labels_vectors_test.dart`.
//!
//! Karar, neden, nota, pencere sayıları ve saldırı indeksi TAM eşit (`note.verdict`,
//! `note.attack_index`); perde ≤ `tuner.f0_cents`. "before/after" adlı çiftler bir sınırın iki
//! yanıdır (en çok 1e-6 ya da bir tam sayı uzakta).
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
use dsp::attack_locator::AttackLocator;
use dsp::note_evaluator::{
    NoteContext, NoteError, NoteObservationResult, SingleNoteConfig, SingleNoteEvaluator,
};
use dsp::note_observer::{ObservationGuardConfig, PitchObserver};
use dsp::note_verifier::{NoteVerdictReason, NoteVerifier, NoteVerifierConfig, VerifyRequest};
use serde_json::{json, Value};

/// Varsayılanın üstüne vakanın verdiği alanlar.
struct Fields<'a>(&'a Value, &'a Value);

impl Fields<'_> {
    fn get(&self, key: &str) -> &Value {
        self.1.get(key).unwrap_or(&self.0[key])
    }
    fn f(&self, key: &str) -> f64 {
        self.get(key).as_f64().unwrap()
    }
    fn i(&self, key: &str) -> i64 {
        self.get(key).as_i64().unwrap()
    }
}

fn config(v: &Fields) -> SingleNoteConfig {
    SingleNoteConfig {
        window_size: v.i("windowSize"),
        hop_size: v.i("hopSize"),
        min_reliable_windows: v.i("minReliableWindows"),
        min_hz: v.f("minHz"),
        max_hz: v.f("maxHz"),
        yin_threshold: v.f("yinThreshold"),
        min_periodicity: v.f("minPeriodicity"),
        min_level_above_floor_db: v.f("minLevelAboveFloorDb"),
        attack_window_us: v.i("attackWindowUs"),
        max_spread_cents: v.f("maxSpreadCents"),
        max_center_error_cents: v.f("maxCenterErrorCents"),
    }
}

fn guard(v: &Fields) -> ObservationGuardConfig {
    ObservationGuardConfig {
        max_residual_power_ratio: v.f("maxResidualPowerRatio"),
        min_fundamental_power_ratio: v.f("minFundamentalPowerRatio"),
        clipping_peak: v.f("clippingPeak"),
        max_clipped_fraction: v.f("maxClippedFraction"),
        harmonic_tolerance_cents: v.f("harmonicToleranceCents"),
        min_analysis_hz: v.f("minAnalysisHz"),
        max_analysis_hz: v.f("maxAnalysisHz"),
        min_fft_samples: v.i("minFftSamples"),
        low_string_max_midi: v.get("lowStringMaxMidi").as_i64(),
        low_string_min_odd_harmonic_power_ratio: v
            .get("lowStringMinOddHarmonicPowerRatio")
            .as_f64(),
    }
}

fn verifier_fields(c: &NoteVerifierConfig) -> Value {
    json!({
        "skipAfterOnsetMs": c.skip_after_onset_ms,
        "analysisMs": c.analysis_ms,
        "minAnalysisMs": c.min_analysis_ms,
        "yinWindowMs": c.yin_window_ms,
        "yinThreshold": c.yin_threshold,
        "minPeriodicity": c.min_periodicity,
        "minFrames": c.min_frames,
        "minInlierShare": c.min_inlier_share,
        "minHz": c.min_hz,
        "maxHz": c.max_hz,
        "matchToleranceCents": c.match_tolerance_cents,
        "octaveOddPowerRatio": c.octave_odd_power_ratio,
        "minExplainedShare": c.min_explained_share,
        "maxExpectedToObservedShare": c.max_expected_to_observed_share,
        "partialToleranceCents": c.partial_tolerance_cents,
        "maxPartials": c.max_partials,
        "maxAnalysisHz": c.max_analysis_hz,
        "minLevelAboveFloorDb": c.min_level_above_floor_db,
        "fifthRival": c.fifth_rival,
        "fifthUniqueRatio": c.fifth_unique_ratio,
    })
}

fn verifier_config(overrides: &Value) -> NoteVerifierConfig {
    let defaults = verifier_fields(&NoteVerifierConfig::default());
    let v = Fields(&defaults, overrides);
    NoteVerifierConfig {
        match_tolerance_cents: v.f("matchToleranceCents"),
        partial_tolerance_cents: v.f("partialToleranceCents"),
        max_partials: v.i("maxPartials"),
        max_analysis_hz: v.f("maxAnalysisHz"),
        min_level_above_floor_db: v.f("minLevelAboveFloorDb"),
        skip_after_onset_ms: v.i("skipAfterOnsetMs"),
        analysis_ms: v.i("analysisMs"),
        min_analysis_ms: v.i("minAnalysisMs"),
        yin_window_ms: v.i("yinWindowMs"),
        yin_threshold: v.f("yinThreshold"),
        min_periodicity: v.f("minPeriodicity"),
        min_frames: v.i("minFrames"),
        min_inlier_share: v.f("minInlierShare"),
        min_hz: v.f("minHz"),
        max_hz: v.f("maxHz"),
        octave_odd_power_ratio: v.f("octaveOddPowerRatio"),
        min_explained_share: v.f("minExplainedShare"),
        max_expected_to_observed_share: v.f("maxExpectedToObservedShare"),
        fifth_rival: v.get("fifthRival").as_bool().unwrap(),
        fifth_unique_ratio: v.f("fifthUniqueRatio"),
    }
}

fn observation(r: &NoteObservationResult) -> Value {
    json!({
        "reason": r.reason.name(),
        "total": r.total_windows,
        "reliable": r.reliable_windows,
        "hz": r.observation.map(|o| o.hz),
        "midi": r.observation.map(|o| o.midi),
        "cents": r.observation.map(|o| o.cents_from_center),
    })
}

fn verify(i: &Value, samples: &[f64], rate: i64) -> Result<Value, NoteError> {
    let a4 = i["a4"].as_f64().unwrap_or(440.0);
    let verifier = NoteVerifier::new(verifier_config(&i["config"]), a4);
    let req = VerifyRequest {
        sample_rate: rate,
        expected_midi: i["expected"].as_i64().unwrap(),
        onset_index: i["onset"].as_i64(),
        room_floor_db: i["floor"].as_f64(),
        tuning_offset_cents: i["offset"].as_f64().unwrap_or(0.0),
        absolute_start_sample: None,
    };
    let r = verifier.verify(samples, &req, None)?;
    let mut out = json!({
        "verdict": r.verdict.name(),
        "reason": r.reason.name(),
        "hz": r.observed_hz,
        "midi": r.observed_midi,
        "cents": r.cents_from_expected,
    });
    if req.onset_index.is_none() && r.reason != NoteVerdictReason::InvalidSamples {
        let required = verifier.required_samples(rate)?;
        let attack =
            AttackLocator::default().last_usable_attack(samples, rate, required, None, None)?;
        out["attack"] = json!(attack);
    }
    Ok(out)
}

fn evaluate(kind: &str, i: &Value, defaults: &Value) -> Result<Value, NoteError> {
    if kind == "defaults" {
        return Ok(verifier_fields(&NoteVerifierConfig::default()));
    }
    let samples = build_signal(&i["signal"]);
    let rate = i["rate"].as_i64().or(i["signal"]["rate"].as_i64()).unwrap();
    if kind == "verify" {
        return verify(i, &samples, rate);
    }
    let config = config(&Fields(&defaults["pitchGate"], &i["config"]));
    let ctx = NoteContext {
        sample_rate: rate,
        t_start_us: i["start"].as_i64().unwrap_or(200_000),
        room_floor_db: i["floor"].as_f64().unwrap_or(-60.0),
        last_onset_t_us: i["lastOnset"].as_i64(),
        coach_speaking: i["coach"].as_bool().unwrap_or(false),
    };
    if kind == "observe" {
        let guard = guard(&Fields(&defaults["guard"], &i["guard"]));
        let r = PitchObserver::new(config, guard)?.observe(&samples, &ctx)?;
        return Ok(observation(&r));
    }
    let evaluator = SingleNoteEvaluator::new(config)?;
    let Some(expected) = i["expected"].as_i64() else {
        return Ok(observation(&evaluator.observe(&samples, &ctx)?));
    };
    let r = evaluator.evaluate(&samples, &ctx, expected)?;
    Ok(json!({
        "verdict": r.verdict.name(),
        "reason": r.reason.name(),
        "total": r.total_windows,
        "reliable": r.reliable_windows,
        "hz": r.observed_hz,
        "midi": r.observed_midi,
        "cents": r.signed_cents_from_target,
    }))
}

/// Bir türün bütün vakaları; farklar birlikte listelenir.
fn check(kind: &str, at_least: usize) {
    let doc = load("note_labels.v1.json");
    let cents = tolerance("tuner.f0_cents");
    assert_eq!(tolerance("note.verdict"), 0.0);
    assert_eq!(tolerance("note.attack_index"), 0.0);
    let cases = doc["cases"].as_array().unwrap();
    let mine: Vec<&Value> = cases.iter().filter(|c| c["kind"] == kind).collect();
    assert!(mine.len() >= at_least, "{kind}: {} vaka", mine.len());
    let wrong: Vec<String> = mine
        .iter()
        .filter_map(|c| {
            let got = evaluate(kind, &c["input"], &doc["defaults"])
                .unwrap_or_else(|_| json!({"error": true}));
            first_difference(&c["expect"], &got, cents).map(|d| format!("{}: {d}", c["id"]))
        })
        .collect();
    assert!(wrong.is_empty(), "{kind}:\n{}", wrong.join("\n"));
}

#[test]
fn single_note_labels_equal_dart() {
    check("single", 80);
}

#[test]
fn observation_labels_equal_dart() {
    check("observe", 60);
}

#[test]
fn verification_labels_equal_dart() {
    check("verify", 90);
}

#[test]
fn verifier_defaults_equal_dart() {
    check("defaults", 1);
}

#[test]
fn limits_that_are_not_finite_are_refused() {
    let x = build_signal(&json!({"rate": 44_100, "n": 8192, "tones": [{"hz": 220.0, "amp": 0.3}]}));
    for bad in [f64::NAN, f64::INFINITY] {
        let set: [fn(&mut NoteVerifierConfig, f64); 3] = [
            |c, v| c.max_analysis_hz = v,
            |c, v| c.partial_tolerance_cents = v,
            |c, v| c.match_tolerance_cents = v,
        ];
        for set in set {
            let mut config = NoteVerifierConfig::default();
            set(&mut config, bad);
            let request = VerifyRequest {
                sample_rate: 44_100,
                expected_midi: 69,
                onset_index: Some(0),
                room_floor_db: None,
                tuning_offset_cents: 0.0,
                absolute_start_sample: None,
            };
            let got = NoteVerifier::new(config, 440.0).verify(&x, &request, None);
            assert!(matches!(got, Err(NoteError::BadConfig)));
        }
    }
}
