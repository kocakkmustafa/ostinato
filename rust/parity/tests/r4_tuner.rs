//! R4 dilim 1 (OST-066): Dart `precise_tuner.dart` ↔ Rust `dsp::precise_tuner` BİREBİR port
//! eşitliği (KIRMIZI → YEŞİL geçmişi PR gövdesinde).
//!
//! Oracle (altın) yalnız Dart'tan üretilir (`tool/rust_parity_export.dart`, manifest `tuner`
//! bölümü; elle sayı yok). Girdiler (16 kHz i16 nicemli pluck sinyalleri + `gen` girdileri)
//! `sha256F64` ile doğrulanır; her satır tam profili taşır, Rust profili satırdan kurar.
//!
//! Eşitlik ölçütü (plan-r4, kapı GEVŞEMEZ; eşikler `tolerances.v1.json`dan okunur):
//! * `tuner.f0_cents`: ölçülen f0 ve her okumanın f0'ı, cent farkı ≤ eşik;
//! * `tuner.spread_cents`: yayılım (cent), |Δ| ≤ eşik;
//! * ret nedeni, midi, `fromLateReadings`, `attackIndex`, okuma sayısı, okuma başına
//!   `partials`/`fundamentalFound` **tam eşit** (bu dilimde `tuner.exact_fields` satırı hâlâ
//!   `pending-R4`; yine de burada tam eşitlik aranır);
//! * `inharmonicityB`: bağıl fark ≤ `tuner.bfit_rel` eşiği (satır `pending-R4`, eşik okunur).
//!
//! `golden_rows_discriminate_every_branch` altının seçiciliğini sabitler: tek yönlü sonuç veren
//! bir altın bayrak/eşik dallarını sınamaz.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic,
    clippy::too_many_arguments
)]

#[allow(dead_code)]
#[path = "../../src/dsp/mod.rs"]
mod dsp;

mod common_onset;

use std::f64::consts::LN_2;

use common_onset::{golden_dir, load_inputs, tolerance};
use dsp::precise_tuner::{
    MeasureOptions, PreciseTuner, PreciseTunerProfile, TunerError, TunerRefusal, TunerResult,
    TuningMeasurement,
};
use serde_json::Value;

fn tuner_section() -> Value {
    let text = std::fs::read_to_string(golden_dir().join("manifest.json")).unwrap();
    let mut m: Value = serde_json::from_str(&text).unwrap();
    m["tuner"].take()
}

fn opt_f64(v: &Value) -> Option<f64> {
    v.as_f64()
}

fn profile_of(p: &Value) -> PreciseTunerProfile {
    let f = |k: &str| p[k].as_f64().unwrap_or_else(|| panic!("profil.{k}"));
    let i = |k: &str| p[k].as_i64().unwrap_or_else(|| panic!("profil.{k}"));
    PreciseTunerProfile {
        min_hz: f("minHz"),
        max_hz: f("maxHz"),
        reading_window_ms: i("readingWindowMs"),
        default_b: f("defaultB"),
        max_b: f("maxB"),
        skip_after_attack_ms: i("skipAfterAttackMs"),
        max_segment_ms: i("maxSegmentMs"),
        reading_hop_ms: i("readingHopMs"),
        min_readings: i("minReadings"),
        max_partials: i("maxPartials"),
        max_analysis_hz: f("maxAnalysisHz"),
        partial_search_cents: f("partialSearchCents"),
        min_partial_snr_db: f("minPartialSnrDb"),
        min_partials: i("minPartials"),
        min_partials_for_b: i("minPartialsForB"),
        max_spread_cents: f("maxSpreadCents"),
        max_partial_residual_cents: f("maxPartialResidualCents"),
        min_level_above_floor_db: f("minLevelAboveFloorDb"),
        zero_pad_factor: i("zeroPadFactor"),
        yin_threshold: f("yinThreshold"),
        min_periodicity: f("minPeriodicity"),
        octave_odd_power_ratio: f("octaveOddPowerRatio"),
        adaptive_window_periods: opt_f64(&p["adaptiveWindowPeriods"]),
        min_reading_window_ms: i("minReadingWindowMs"),
        max_late_spread_cents: opt_f64(&p["maxLateSpreadCents"]),
        adaptive_window_min_midi: opt_f64(&p["adaptiveWindowMinMidi"]),
        late_fraction: f("lateFraction"),
        late_fraction_open: opt_f64(&p["lateFractionOpen"]),
        open_max_midi: i("openMaxMidi"),
    }
}

fn cents(a: f64, b: f64) -> f64 {
    (1200.0 * (a / b).ln() / LN_2).abs()
}

fn label(row: &Value) -> String {
    format!(
        "{}/{}",
        row["input"].as_str().unwrap(),
        row["variant"].as_str().unwrap()
    )
}

#[derive(Default)]
struct Worst {
    f0_cents: f64,
    spread: f64,
    b_rel: f64,
    from_nearest: f64,
}

fn run_row(
    t: &Value,
    row: &Value,
    inputs: &std::collections::HashMap<String, (i64, Vec<f64>)>,
) -> Result<TunerResult, TunerError> {
    let (sr, x) = inputs.get(row["input"].as_str().unwrap()).unwrap();
    assert_eq!(*sr, row["sampleRate"].as_i64().unwrap(), "{}", label(row));
    let tuner = PreciseTuner::new(
        profile_of(&t["profiles"][row["profile"].as_str().unwrap()]),
        row["referenceA4Hz"].as_f64().unwrap(),
    );
    tuner.measure(
        x,
        *sr,
        MeasureOptions {
            attack_index: row["attackIndex"].as_i64(),
            room_floor_db: row["roomFloorDb"].as_f64(),
            target_hz: row["targetHz"].as_f64(),
            absolute_start_sample: None,
        },
        None,
    )
}

fn compare_measured(
    what: &str,
    got: &TuningMeasurement,
    want: &Value,
    worst: &mut Worst,
    f0_tol: f64,
    spread_tol: f64,
    b_tol: f64,
) {
    let d = cents(got.f0_hz, want["f0Hz"].as_f64().unwrap());
    worst.f0_cents = worst.f0_cents.max(d);
    assert!(d <= f0_tol, "{what}: f0 {d} cent > {f0_tol}");
    let ds = (got.spread_cents - want["spreadCents"].as_f64().unwrap()).abs();
    worst.spread = worst.spread.max(ds);
    assert!(ds <= spread_tol, "{what}: spread Δ {ds} > {spread_tol}");
    let dn = (got.cents_from_nearest - want["centsFromNearest"].as_f64().unwrap()).abs();
    worst.from_nearest = worst.from_nearest.max(dn);
    assert!(dn <= f0_tol, "{what}: centsFromNearest Δ {dn}");
    match (got.cents_from_target, want["centsFromTarget"].as_f64()) {
        (None, None) => {}
        (Some(g), Some(w)) => assert!((g - w).abs() <= f0_tol, "{what}: centsFromTarget"),
        (g, w) => panic!("{what}: centsFromTarget {g:?} ≠ {w:?}"),
    }
    let want_b = want["inharmonicityB"].as_f64().unwrap();
    let rel = (got.inharmonicity_b - want_b).abs() / want_b.abs().max(f64::MIN_POSITIVE);
    worst.b_rel = worst.b_rel.max(rel);
    assert!(rel <= b_tol, "{what}: B bağıl {rel} > {b_tol}");
    assert_eq!(got.midi, want["midi"].as_i64().unwrap(), "{what}: midi");
    assert_eq!(
        got.from_late_readings,
        want["fromLateReadings"].as_bool().unwrap(),
        "{what}: fromLateReadings"
    );
    assert_eq!(
        got.attack_index,
        want["attackIndex"].as_i64(),
        "{what}: attackIndex"
    );
    let rs = want["readings"].as_array().unwrap();
    assert_eq!(got.readings.len(), rs.len(), "{what}: okuma sayısı");
    for (i, (g, w)) in got.readings.iter().zip(rs).enumerate() {
        let d = cents(g.f0_hz, w["f0Hz"].as_f64().unwrap());
        worst.f0_cents = worst.f0_cents.max(d);
        assert!(d <= f0_tol, "{what}: okuma {i} f0 {d} cent");
        let wb = w["inharmonicityB"].as_f64().unwrap();
        let rel = (g.inharmonicity_b - wb).abs() / wb.abs().max(f64::MIN_POSITIVE);
        worst.b_rel = worst.b_rel.max(rel);
        assert!(rel <= b_tol, "{what}: okuma {i} B bağıl {rel}");
        assert_eq!(
            g.partials as i64,
            w["partials"].as_i64().unwrap(),
            "{what}: okuma {i} partials"
        );
        assert_eq!(
            g.fundamental_found,
            w["fundamentalFound"].as_bool().unwrap(),
            "{what}: okuma {i} fundamentalFound"
        );
    }
}

#[test]
fn golden_rows_match_dart_within_row_tolerances() {
    let t = tuner_section();
    let inputs = load_inputs(&t);
    let (f0_tol, spread_tol, b_tol) = (
        tolerance("tuner.f0_cents"),
        tolerance("tuner.spread_cents"),
        tolerance("tuner.bfit_rel"),
    );
    let mut worst = Worst::default();
    let rows = t["rows"].as_array().unwrap();
    assert!(rows.len() >= 50, "altın satır sayısı: {}", rows.len());
    for row in rows {
        let what = label(row);
        assert!(
            row["result"].get("dartThrows").is_none(),
            "{what}: Dart fırlattı: {}",
            row["result"]
        );
        let got = run_row(&t, row, &inputs).unwrap_or_else(|e| panic!("{what}: Rust hata {e:?}"));
        match (&got, &row["result"]) {
            (TunerResult::Refused(r), want) => {
                assert_eq!(
                    Some(r.name()),
                    want["refusal"].as_str(),
                    "{what}: ret nedeni"
                );
            }
            (TunerResult::Measured(m), want) => {
                let w = &want["measured"];
                assert!(w.is_object(), "{what}: Rust ölçtü, Dart reddetti: {want}");
                compare_measured(&what, m, w, &mut worst, f0_tol, spread_tol, b_tol);
            }
        }
    }
    println!(
        "EN KÖTÜ FARK: f0 {:.3e} cent · spread {:.3e} cent · centsFromNearest {:.3e} · B bağıl {:.3e}",
        worst.f0_cents, worst.spread, worst.from_nearest, worst.b_rel
    );
}

#[test]
fn golden_rows_discriminate_every_branch() {
    let t = tuner_section();
    let rows = t["rows"].as_array().unwrap();
    let outcome = |r: &Value| -> String {
        match r["result"]["refusal"].as_str() {
            Some(n) => n.to_owned(),
            None => "measured".to_owned(),
        }
    };
    let measured = |r: &Value| r["result"]["measured"].clone();
    // Her ret nedeni en az bir satırda.
    for name in [
        "invalidSamples",
        "insufficientSamples",
        "tooQuiet",
        "noPitch",
        "tooFewPartials",
        "unstable",
    ] {
        assert!(
            rows.iter().any(|r| outcome(r) == name),
            "altın seçici değil: {name} satırı yok"
        );
    }
    let ok: Vec<Value> = rows
        .iter()
        .filter(|r| outcome(r) == "measured")
        .map(measured)
        .collect();
    assert!(ok.len() >= 25, "yeterince ölçülen satır yok: {}", ok.len());
    assert!(ok.iter().any(|m| m["fromLateReadings"] == true), "fromLate");
    assert!(ok.iter().any(|m| m["fromLateReadings"] == false));
    assert!(
        ok.iter().any(|m| !m["centsFromTarget"].is_null()),
        "hedefli"
    );
    assert!(ok.iter().any(|m| m["centsFromTarget"].is_null()));
    let n = |m: &Value| m["readings"].as_array().unwrap().len();
    assert!(
        ok.iter().any(|m| n(m) >= 5),
        "kırpılmış ortalama (≥5 okuma)"
    );
    assert!(ok.iter().any(|m| n(m) < 5), "medyan (<5 okuma)");
    let fund = |m: &Value, v: bool| {
        m["readings"]
            .as_array()
            .unwrap()
            .iter()
            .any(|r| r["fundamentalFound"] == v)
    };
    assert!(ok.iter().any(|m| fund(m, true)));
    assert!(ok.iter().any(|m| fund(m, false)), "temelsiz okuma yok");
    // Birden çok profil ve birden çok referans A4 ve iki farklı midi.
    let profiles: std::collections::HashSet<i64> = rows
        .iter()
        .map(|r| {
            t["profiles"][r["profile"].as_str().unwrap()]["minHz"]
                .as_f64()
                .unwrap() as i64
        })
        .collect();
    assert!(profiles.len() >= 3, "profil çeşitliliği");
    assert!(rows.iter().any(|r| r["referenceA4Hz"] != 440.0));
    let midis: std::collections::HashSet<i64> =
        ok.iter().map(|m| m["midi"].as_i64().unwrap()).collect();
    assert!(midis.len() >= 6, "midi çeşitliliği: {midis:?}");
    // Bir B değeri `maxB` sınırında ya da altında kalır; en az bir okuma B uyumu (≥4 partial) kullandı.
    assert!(
        ok.iter().any(|m| m["readings"]
            .as_array()
            .unwrap()
            .iter()
            .any(|r| r["partials"].as_i64().unwrap() >= 4)),
        "B uyumu dalı (≥4 partial)"
    );
}

#[test]
fn invalid_sample_rate_is_an_error_not_a_panic() {
    let tuner = PreciseTuner::new(PreciseTunerProfile::GUITAR, 440.0);
    for sr in [0, -1] {
        let r = tuner.measure(&[0.0; 10], sr, MeasureOptions::default(), None);
        assert!(matches!(r, Err(TunerError::BadSampleRate)), "sr={sr}");
    }
}

#[test]
fn refusal_names_match_dart_enum_names() {
    let all = [
        (TunerRefusal::InvalidSamples, "invalidSamples"),
        (TunerRefusal::InsufficientSamples, "insufficientSamples"),
        (TunerRefusal::TooQuiet, "tooQuiet"),
        (TunerRefusal::NoPitch, "noPitch"),
        (TunerRefusal::TooFewPartials, "tooFewPartials"),
        (TunerRefusal::Unstable, "unstable"),
    ];
    for (r, n) in all {
        assert_eq!(r.name(), n);
    }
}

#[test]
fn built_in_profiles_match_dart_constants() {
    // Dart `PreciseTunerProfile.guitar/ukulele/bass` (precise_tuner.dart:149-177).
    let (g, u, b) = (
        PreciseTunerProfile::GUITAR,
        PreciseTunerProfile::UKULELE,
        PreciseTunerProfile::BASS,
    );
    assert_eq!(
        (g.min_hz, g.max_hz, g.reading_window_ms),
        (60.0, 1400.0, 400)
    );
    assert_eq!((g.default_b, g.max_b), (1e-4, 1e-3));
    assert_eq!(
        (u.min_hz, u.max_hz, u.reading_window_ms),
        (150.0, 1400.0, 300)
    );
    assert_eq!((u.default_b, u.max_b), (3e-5, 5e-4));
    assert_eq!(
        (b.min_hz, b.max_hz, b.reading_window_ms),
        (28.0, 500.0, 600)
    );
    assert_eq!((b.default_b, b.max_b, b.max_segment_ms), (2e-4, 2e-3, 1800));
    // Ortak varsayılanlar (Dart kurucu varsayılanları).
    assert_eq!(g.skip_after_attack_ms, 200);
    assert_eq!(g.adaptive_window_periods, Some(40.0));
    assert_eq!(g.max_late_spread_cents, Some(10.0));
    assert_eq!(
        (g.late_fraction, g.late_fraction_open, g.open_max_midi),
        (0.5, None, 64)
    );
}
