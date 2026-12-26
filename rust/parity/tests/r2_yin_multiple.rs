//! O2-157: `deeper_multiple` seçeneği, kapalı ve açık, Dart ile BİT BİT aynı. Ortak dosya
//! `fixtures/yin_deeper_multiple.v1.json` (cevaplar Dart'tan); Dart yarısı
//! `test/yin_deeper_multiple_vectors_test.dart`. Kapalı cevaplar seçenek yokken yazıldı:
//! akort aleti ve pratik yargısı kapalı okur.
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

use common_signal::load;
use dsp::pitch_source::PitchSource;
use dsp::yin::{YinConfig, YinPitchSource};
use proptest::prelude::*;
use serde_json::{json, Value};

/// Yalnız toplama, çarpma, bölme: her makinede aynı bitler.
fn signal(input: &Value) -> Vec<f64> {
    let noise = input["noise"].as_f64().unwrap();
    let mut seed: i64 = 12_345;
    (0..input["n"].as_u64().unwrap())
        .map(|i| {
            let mut sum = 0.0_f64;
            for part in input["parts"].as_array().unwrap() {
                let (period, gain) = (part[0].as_f64().unwrap(), part[1].as_f64().unwrap());
                let turn = i as f64 / period;
                sum += gain * (4.0 * (turn - turn.floor() - 0.5).abs() - 1.0);
            }
            seed = (seed * 1_103_515_245 + 12_345) & 0x7fff_ffff;
            sum + noise * (seed as f64 / 1_073_741_824.0 - 1.0)
        })
        .collect()
}

fn read(input: &Value, on: bool) -> Value {
    let at = |key: &str| input[key].as_f64().unwrap();
    let source = YinPitchSource::new(YinConfig {
        min_hz: at("minHz"),
        max_hz: at("maxHz"),
        threshold: at("threshold"),
        expected_hz_prior: input["prior"].as_f64(),
        deeper_multiple: on,
        ..YinConfig::default()
    })
    .unwrap();
    let r = source
        .analyze(&signal(input), input["rate"].as_i64().unwrap(), 0)
        .unwrap();
    let bits = |v: f64| format!("{:016x}", v.to_bits());
    json!({ "f0": r.f0_hz.map(bits), "periodicity": bits(r.periodicity) })
}

#[test]
fn every_reading_equals_dart_bit_for_bit() {
    let doc = load("yin_deeper_multiple.v1.json");
    let cases = doc["cases"].as_array().unwrap();
    assert!(cases.len() >= 40, "{} vaka", cases.len());
    let mut moved = 0;
    for c in cases {
        assert_eq!(read(&c["input"], false), c["off"], "{} kapalı", c["id"]);
        assert_eq!(read(&c["input"], true), c["on"], "{} açık", c["id"]);
        moved += usize::from(c["off"] != c["on"]);
    }
    assert!(moved > 0 && moved < cases.len(), "{moved}");
}

#[test]
fn off_is_the_default() {
    assert!(!YinConfig::default().deeper_multiple);
}

proptest! {
    #![proptest_config(ProptestConfig { cases: 48, failure_persistence: None, ..ProptestConfig::default() })]

    /// Açıkken de hiçbir girdide panik yok; seçilen çukur en çok eşdeğer payı (1,5 kat) kadar sığ olabilir;
    /// perde yalnız kapalı okuma son gecikmedeyse (ya da seçilen aralık dışındaysa) düşer.
    #[test]
    fn on_never_panics_and_never_takes_a_dip_weaker_than_the_equal_share(
        wild in proptest::collection::vec(proptest::num::f64::ANY, 0..700),
        tame in proptest::collection::vec(-1.0_f64..1.0, 0..700),
        sr in 1_i64..200_000,
    ) {
        let make = |on| YinPitchSource::new(YinConfig {
            deeper_multiple: on, threshold: 0.6, ..YinConfig::default()
        }).unwrap();
        let _ = make(true).analyze(&wild, sr, 0);
        let (off, on) = (make(false).analyze(&tame, sr, 0).unwrap(), make(true).analyze(&tame, sr, 0).unwrap());
        if on.f0_hz.is_none() && on.periodicity == 0.0 {
            let last = (sr as f64 / YinConfig::default().min_hz).ceil().min((tame.len() / 2) as f64);
            prop_assert!(off.f0_hz.is_none_or(|hz| hz == sr as f64 / last));
        } else {
            prop_assert!(1.0 - on.periodicity <= 1.5 * (1.0 - off.periodicity) + 1e-12);
        }
    }
}
