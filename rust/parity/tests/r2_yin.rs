//! R2 PR-2 (OST-064): Dart `yin.dart` + `pitch_source.dart` ↔ Rust `dsp::yin` /
//! `dsp::pitch_source` BİREBİR port eşitliği. KIRMIZI önce: modüller henüz yok.
//!
//! Dart oracle verisi iki yerden gelir (exporter/oracle DEĞİŞMEZ):
//! 1. `fixtures/audio/AF-00{1..6}.json` `measured.windows` (Dart `YinPitchSource`
//!    çıktısı; f0 tam duyarlık, periodicity 4 hane, rmsDb 2 hane yuvarlı) ×
//!    altın kümedeki sentetik kesitler (`synth8.*.excerpt`, ilk 16384 örnek → 7 pencere).
//! 2. Dal vakaları: Dart `YinPitchSource`'tan alınan sayılar (betik
//!    `scratch/…/ost-064/yin_oracle_dallar.dart`; macOS arm64, Dart 3.13.4), girdiler
//!    iki dilde aynı formülle üretilir.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/dsp/mod.rs"]
mod dsp;

use std::path::Path;

use dsp::pitch_source::{PitchReading, PitchSource};
use dsp::yin::{YinConfig, YinPitchSource};
use ostinato_parity::golden::Golden;
use ostinato_parity::tolerance::{cents, load_rows};
use proptest::prelude::*;

const SR: i64 = 44100;

fn manifest_dir() -> &'static Path {
    Path::new(env!("CARGO_MANIFEST_DIR"))
}

fn threshold(id: &str) -> f64 {
    let text = std::fs::read_to_string(manifest_dir().join("tolerances.v1.json")).unwrap();
    load_rows(&text)
        .unwrap()
        .into_iter()
        .find(|r| r.id == id)
        .unwrap()
        .threshold
}

fn yin(prior: Option<f64>) -> YinPitchSource {
    YinPitchSource::new(YinConfig {
        expected_hz_prior: prior,
        ..YinConfig::default()
    })
    .unwrap()
}

fn sine(f: f64, sr: i64, n: usize, amp: f64) -> Vec<f64> {
    (0..n)
        .map(|i| amp * (2.0 * std::f64::consts::PI * f * i as f64 / sr as f64).sin())
        .collect()
}

fn lcg(n: usize) -> Vec<f64> {
    let mut s: i64 = 12345;
    (0..n)
        .map(|_| {
            s = (s * 1_103_515_245 + 12345) & 0x7fff_ffff;
            s as f64 / 1_073_741_824.0 - 1.0
        })
        .collect()
}

/// f0: null ↔ null, aksi hâlde cent farkı ≤ `yin.f0_cents`; periodicity ≤ `yin.periodicity`;
/// rmsDb ≤ `yin.rms_db` (NaN ↔ NaN eşit sayılır).
fn assert_reading(name: &str, r: &PitchReading, t_end: i64, f0: Option<f64>, per: f64, rms: f64) {
    assert_eq!(r.t_end_us, t_end, "{name}: tEndUs");
    match (r.f0_hz, f0) {
        (None, None) => {}
        (Some(a), Some(b)) => {
            let c = cents(a, b).abs();
            assert!(
                c <= threshold("yin.f0_cents"),
                "{name}: f0 {a} vs {b} ({c} cent)"
            );
        }
        (a, b) => panic!("{name}: f0 {a:?} vs {b:?}"),
    }
    assert!(
        (r.periodicity - per).abs() <= threshold("yin.periodicity"),
        "{name}: periodicity {} vs {per}",
        r.periodicity
    );
    if rms.is_nan() {
        assert!(r.rms_db.is_nan(), "{name}: rmsDb {}", r.rms_db);
    } else {
        assert!(
            (r.rms_db - rms).abs() <= threshold("yin.rms_db"),
            "{name}: rmsDb {} vs {rms}",
            r.rms_db
        );
    }
}

// ───────────── (1) Dart fixture `measured.windows` ↔ Rust, altın kesitlerde ─────────────

#[test]
fn rust_yin_matches_dart_fixture_windows_on_golden_excerpts() {
    let g = Golden::open(&manifest_dir().join("golden")).unwrap();
    // (fixture kimliği, beklenen f0 önsel; exporter `_synth8` ile aynı)
    let cases: [(&str, Option<f64>); 6] = [
        ("AF-001-clean-sustained-a4", Some(440.0)),
        ("AF-002-room-noise-only", None),
        ("AF-003-scale-with-metronome", Some(523.251)),
        ("AF-004-quiet-playing", Some(440.0)),
        ("AF-005-cello-c2-phone-mic", Some(65.406)),
        ("AF-006-noisy-10db", Some(146.832)),
    ];
    let (f0_gate, per_gate, rms_gate) = (
        threshold("yin.f0_cents"),
        threshold("yin.periodicity"),
        threshold("yin.rms_db"),
    );
    let mut windows_checked = 0;
    let mut nulls = 0;
    for (id, prior) in cases {
        let x = g.read(&format!("synth8.{id}.excerpt")).unwrap();
        assert_eq!(x.len(), 16384, "{id}");
        let fixture: serde_json::Value = serde_json::from_str(
            &std::fs::read_to_string(
                manifest_dir()
                    .join("../../fixtures/audio")
                    .join(format!("{id}.json")),
            )
            .unwrap(),
        )
        .unwrap();
        let wins = fixture["measured"]["windows"].as_array().unwrap();
        let src = yin(prior);
        let mut i = 0;
        let mut w = 0;
        while i + 4096 <= x.len() {
            let t_us = (i as f64 * 1_000_000.0 / SR as f64).round() as i64;
            let r = src.analyze(&x[i..i + 4096], SR, t_us).unwrap();
            let fx = &wins[w];
            assert_eq!(
                fx["tStartUs"].as_i64().unwrap(),
                r.t_start_us,
                "{id}[{w}] tStartUs"
            );
            assert_eq!(
                fx["tEndUs"].as_i64().unwrap(),
                r.t_end_us,
                "{id}[{w}] tEndUs"
            );
            match (fx["f0Hz"].as_f64(), r.f0_hz) {
                (None, None) => nulls += 1,
                (Some(a), Some(b)) => {
                    let c = cents(a, b).abs();
                    assert!(c <= f0_gate, "{id}[{w}] f0 {a} vs {b}: {c} cent");
                }
                (a, b) => panic!("{id}[{w}] f0 {a:?} vs {b:?}"),
            }
            let per4: f64 = format!("{:.4}", r.periodicity).parse().unwrap();
            assert!(
                (per4 - fx["periodicity"].as_f64().unwrap()).abs() <= per_gate,
                "{id}[{w}] periodicity {per4}"
            );
            let rms2: f64 = format!("{:.2}", r.rms_db).parse().unwrap();
            assert!(
                (rms2 - fx["rmsDb"].as_f64().unwrap()).abs() <= rms_gate,
                "{id}[{w}] rmsDb {rms2}"
            );
            windows_checked += 1;
            w += 1;
            i += 2048;
        }
    }
    assert_eq!(windows_checked, 42, "6 sinyal × 7 pencere");
    assert!(nulls > 0, "f0 'null' dalı en az bir pencerede sınanmalı");
}

// ───────────── (2) Dart'tan alınan dal vakaları ─────────────

#[test]
fn rust_yin_matches_dart_branch_cases() {
    let s440 = sine(440.0, SR, 4096, 0.5);
    let end = 92_880;
    let (per, rms) = (0.9999002567651912, -9.023085221358645);

    let r = yin(None).analyze(&s440, SR, 0).unwrap();
    assert_reading("C1 noprior", &r, end, Some(440.01821562940586), per, rms);
    let r = yin(Some(220.0)).analyze(&s440, SR, 0).unwrap();
    assert_reading(
        "C2 octave down",
        &r,
        end,
        Some(220.00910781470293),
        per,
        rms,
    );
    let r = yin(Some(880.0)).analyze(&s440, SR, 0).unwrap();
    assert_reading("C3 octave up", &r, end, Some(880.0364312588117), per, rms);
    let r = yin(Some(65.406)).analyze(&s440, SR, 0).unwrap();
    assert_reading("C4 not an octave", &r, end, None, per, rms);
    let r = yin(Some(261.63)).analyze(&s440, SR, 0).unwrap();
    assert_reading("C5 prior mismatch", &r, end, None, per, rms);
    let r = yin(Some(392.0)).analyze(&s440, SR, 0).unwrap();
    assert_reading(
        "C5b near prior",
        &r,
        end,
        Some(440.01821562940586),
        per,
        rms,
    );

    let r = yin(None).analyze(&vec![0.0; 4096], SR, 5).unwrap();
    assert_reading("C6 silence", &r, 92_885, None, 0.0, -160.0);
    let r = yin(None)
        .analyze(&sine(440.0, SR, 100, 0.5), SR, 7)
        .unwrap();
    assert_reading("C7 short window", &r, 2_275, None, 0.0, -9.02106377045084);
    let r = yin(None)
        .analyze(&sine(1500.0, SR, 4096, 0.5), SR, 0)
        .unwrap();
    assert_reading(
        "C8 harmonic lock",
        &r,
        end,
        Some(750.0834199883321),
        0.9990905754979261,
        -9.029892619279508,
    );
    let r = yin(None)
        .analyze(&sine(40.0, SR, 4096, 0.5), SR, 0)
        .unwrap();
    assert_reading("C8b below range", &r, end, None, 0.0, -9.071502566532104);

    let custom = YinPitchSource::new(YinConfig {
        min_hz: 100.0,
        max_hz: 500.0,
        threshold: 0.1,
        ..YinConfig::default()
    })
    .unwrap();
    let r = custom
        .analyze(&sine(220.0, 16000, 2048, 0.5), 16000, 1000)
        .unwrap();
    assert_reading(
        "C9 custom config",
        &r,
        129_000,
        Some(220.01479586181586),
        0.9997252496053509,
        -9.043506961214424,
    );

    let r = yin(None).analyze(&s440, -SR, 0).unwrap();
    assert_reading(
        "C10 negative sample rate",
        &r,
        -92_880,
        None,
        0.0,
        -9.023085221358645,
    );
    let r = yin(None).analyze(&lcg(4096), SR, 0).unwrap();
    assert_reading("C11 noise", &r, end, None, 0.0, -4.812862349306119);
    let r = yin(None).analyze(&[], SR, 3).unwrap();
    assert_reading("C12 empty", &r, 3, None, 0.0, -160.0);
    let r = yin(Some(110.0))
        .analyze(&sine(110.0, SR, 4096, 0.01), SR, 0)
        .unwrap();
    assert_reading(
        "C13 quiet low note",
        &r,
        end,
        Some(110.00029525232387),
        0.9999990317194309,
        -43.02505316731105,
    );
    let nan: Vec<f64> = (0..4096)
        .map(|i| {
            if i == 100 {
                f64::NAN
            } else {
                0.1 * (f64::from(i) * 0.1).sin()
            }
        })
        .collect();
    let r = yin(None).analyze(&nan, SR, 0).unwrap();
    assert_reading("C15 NaN sample", &r, end, None, 0.0, f64::NAN);
}

#[test]
fn rust_yin_rejects_where_dart_throws() {
    let s440 = sine(440.0, SR, 4096, 0.5);
    // Dart: `(Infinity/NaN).round()` UnsupportedError.
    assert!(yin(None).analyze(&s440, 0, 0).is_err(), "sampleRate 0");
    assert!(yin(Some(0.0)).analyze(&s440, SR, 0).is_err(), "prior 0");
    assert!(
        yin(Some(-5.0)).analyze(&s440, SR, 0).is_err(),
        "prior negatif"
    );
    assert!(
        yin(Some(f64::NAN)).analyze(&s440, SR, 0).is_err(),
        "prior NaN"
    );
    assert!(
        yin(Some(f64::INFINITY)).analyze(&s440, SR, 0).is_err(),
        "prior Inf"
    );
    // Önsel yalnız bir f0 bulunduğunda kullanılır: sessizlikte hata YOK (Dart da atmaz).
    assert!(yin(Some(0.0)).analyze(&vec![0.0; 4096], SR, 0).is_ok());
    // Dart: `(sr / hz).floor()/ceil()` sonsuzda UnsupportedError (denormal min/max Hz;
    // boş pencerede de). Sonlu ama çok büyük değer hata VERMEZ (Dart OK, f0 440.018…).
    let denormal = |min_hz: f64, max_hz: f64| {
        YinPitchSource::new(YinConfig {
            min_hz,
            max_hz,
            ..YinConfig::default()
        })
        .unwrap()
    };
    assert!(denormal(1e-310, 1200.0).analyze(&s440, SR, 0).is_err());
    assert!(denormal(1e-320, 1e-310).analyze(&s440, SR, 0).is_err());
    assert!(denormal(1e-310, 1200.0).analyze(&[], SR, 0).is_err());
    assert!(denormal(1e-300, 1200.0).analyze(&s440, SR, 0).is_ok());
}

#[test]
fn config_validation_matches_dart_asserts() {
    let bad = |c: YinConfig| YinPitchSource::new(c).is_err();
    assert!(bad(YinConfig {
        min_hz: 0.0,
        ..YinConfig::default()
    }));
    assert!(bad(YinConfig {
        min_hz: -1.0,
        ..YinConfig::default()
    }));
    assert!(bad(YinConfig {
        min_hz: 500.0,
        max_hz: 500.0,
        ..YinConfig::default()
    }));
    assert!(bad(YinConfig {
        threshold: 0.0,
        ..YinConfig::default()
    }));
    assert!(bad(YinConfig {
        threshold: 1.0,
        ..YinConfig::default()
    }));
    assert!(bad(YinConfig {
        threshold: f64::NAN,
        ..YinConfig::default()
    }));
    let ok = YinPitchSource::new(YinConfig::default()).unwrap();
    assert_eq!(ok.range(), (55.0, 1200.0));
    assert_eq!(YinConfig::default().threshold, 0.15);
    assert_eq!(YinConfig::default().prior_tolerance_cents, 700.0);
    assert!(YinConfig::default().expected_hz_prior.is_none());
}

/// `cmnd[tau] == threshold` TAM eşitliğinde Dart `<` kullanır (eşit olan aday geçmez).
/// Tamsayı örnekler → aritmetik tam; beklenen değerler Dart `YinPitchSource`'tan
/// (minHz 10, maxHz 40, threshold 0.5, sr 100). `<=` ile `<` bu iki sinyalde ayrışır
/// (sabotaj S1'i yakalar).
#[test]
fn threshold_comparison_is_strict_on_exact_equality() {
    let src = YinPitchSource::new(YinConfig {
        min_hz: 10.0,
        max_hz: 40.0,
        threshold: 0.5,
        ..YinConfig::default()
    })
    .unwrap();
    let to_f64 = |v: &[i32]| v.iter().map(|&s| f64::from(s)).collect::<Vec<f64>>();
    // Dart: eşitlik adayı geçmez, sonraki çukur da eşiği geçmez → perde yok.
    let a = to_f64(&[
        0, 0, -2, 0, 0, 2, -1, -2, 1, -2, 1, 0, -2, 1, 1, 0, 1, 2, 1, -2,
    ]);
    let r = src.analyze(&a, 100, 0).unwrap();
    assert_reading(
        "E1 equality none",
        &r,
        200_000,
        None,
        0.0,
        2.4303804868629446,
    );
    // Dart: eşitlik adayı atlanır, tau=9 çukuru seçilir (`<=` tau=6 seçerdi).
    let b = to_f64(&[
        1, -1, -1, 2, -2, 2, 2, -1, -1, 2, -2, 0, -1, -1, 2, -1, -1, -1, 0, -1,
    ]);
    let r = src.analyze(&b, 100, 0).unwrap();
    assert_reading(
        "E2 equality skipped",
        &r,
        200_000,
        Some(11.423321987113434),
        0.5652951699463327,
        2.9003461136251794,
    );
}

/// Sabotaj turunda mevcut vakaların göremediği sınırlar; beklenenler Dart
/// `YinPitchSource`'tan (`yin_mutant_vakalari.dart`). Her vaka bir mutantı ayırır.
#[test]
fn boundary_cases_pinned_against_dart() {
    let s440 = sine(440.0, SR, 4096, 0.5);
    // Oktav yakalama toleransı 100 cent: sapma ≈124 cent → yakalanmaz (150 olsa yakalanırdı).
    let r = yin(Some(204.7)).analyze(&s440, SR, 0).unwrap();
    assert_reading(
        "C16 snap tolerance upper",
        &r,
        92_880,
        None,
        0.9999002567651912,
        -9.023085221358645,
    );
    // Sapma ≈60 cent → yakalanır (50 olsaydı yakalanmazdı).
    let r = yin(Some(212.6)).analyze(&s440, SR, 0).unwrap();
    assert_reading(
        "C17 snap tolerance lower",
        &r,
        92_880,
        Some(220.00910781470293),
        0.9999002567651912,
        -9.023085221358645,
    );
    // tau_max = ceil(sr/min_hz): 55 Hz'lik sinüs ≈ 801.8 gecikmede; floor(801) olsaydı bulunurdu.
    let r = yin(None)
        .analyze(&sine(55.0, SR, 4096, 0.5), SR, 0)
        .unwrap();
    assert_reading(
        "C19 tau_max ceil",
        &r,
        92_880,
        None,
        0.9999990698639349,
        -9.098019945624367,
    );
    // tau_min = max(2, ..): sr/max_hz < 2 iken tau_max (=2) <= tau_min (=2) → erken çıkış.
    let r = yin(None)
        .analyze(&[1.0, -1.0, 1.0, -1.0, 1.0], 2000, 0)
        .unwrap();
    assert_reading("C18b tau_min floor of two", &r, 2_500, None, 0.0, 0.0);
    // f0 == önsel TAM, tolerans 0 → cents 0; `>` ile geçer (`>=` olsaydı elenirdi).
    let exact = YinPitchSource::new(YinConfig {
        expected_hz_prior: Some(440.01821562940586),
        prior_tolerance_cents: 0.0,
        ..YinConfig::default()
    })
    .unwrap();
    let r = exact.analyze(&s440, SR, 0).unwrap();
    assert_reading(
        "C20b prior tolerance strict",
        &r,
        92_880,
        Some(440.01821562940586),
        0.9999002567651912,
        -9.023085221358645,
    );
}

#[test]
fn pitch_reading_helpers() {
    let r = yin(None)
        .analyze(&sine(440.0, SR, 4096, 0.5), SR, 10)
        .unwrap();
    assert!(r.has_pitch());
    assert_eq!(r.window_length_us(), r.t_end_us - r.t_start_us);
    let none = yin(None).analyze(&[], SR, 0).unwrap();
    assert!(!none.has_pitch());
    assert_eq!(none.window_length_us(), 0);
}

// ───────────── (3) Özellik tabanlı (proptest) ─────────────

fn cfg() -> ProptestConfig {
    ProptestConfig {
        cases: 32,
        failure_persistence: None,
        ..ProptestConfig::default()
    }
}

proptest! {
    #![proptest_config(cfg())]

    /// Hiçbir girdide panik yok (NaN/Inf, boş, kısa, her örnekleme hızı, her önsel).
    #[test]
    fn no_panic_on_any_input(
        xs in proptest::collection::vec(proptest::num::f64::ANY, 0..700),
        sr in proptest::num::i64::ANY,
        t0 in proptest::num::i64::ANY,
        prior in proptest::option::of(proptest::num::f64::ANY),
    ) {
        let _ = yin(prior).analyze(&xs, sr, t0 / 4);
    }

    /// Genlik 2^j ile ölçeklenince f0 ve periodicity BİREBİR aynı (d, cmnd oranı tam ölçeklenir).
    #[test]
    fn power_of_two_amplitude_scaling_keeps_f0_and_periodicity(
        f in 60.0_f64..1100.0, j in 0_i32..=6, with_prior in any::<bool>(),
    ) {
        let a = sine(f, SR, 2048, 0.25);
        let s = f64::from(2_i32).powi(j);
        let b: Vec<f64> = a.iter().map(|v| v * s).collect();
        let prior = with_prior.then_some(f);
        let (ra, rb) = (yin(prior).analyze(&a, SR, 0).unwrap(), yin(prior).analyze(&b, SR, 0).unwrap());
        prop_assert_eq!(ra.f0_hz.map(f64::to_bits), rb.f0_hz.map(f64::to_bits));
        prop_assert_eq!(ra.periodicity.to_bits(), rb.periodicity.to_bits());
    }

    /// Saf sinüs 80–1000 Hz: f0 bulunur ve ≤ 5 cent hata.
    #[test]
    fn pure_sine_is_found_within_five_cents(f in 80.0_f64..1000.0) {
        let r = yin(None).analyze(&sine(f, SR, 4096, 0.5), SR, 0).unwrap();
        let got = r.f0_hz.expect("saf sinüs için f0 olmalı");
        prop_assert!(cents(f, got).abs() <= 5.0, "{} Hz → {} Hz", f, got);
    }

    /// Durumsuzluk + pencere bitişi: aynı çağrı aynı sonuç; tEnd = tStart + round(n·1e6/sr).
    #[test]
    fn stateless_and_window_end_formula(n in 0_usize..300, sr in 1_i64..200_000, t0 in -1_000_000_i64..1_000_000) {
        let x = lcg(n);
        let src = yin(None);
        let (a, b) = (src.analyze(&x, sr, t0).unwrap(), src.analyze(&x, sr, t0).unwrap());
        prop_assert_eq!(a.f0_hz.map(f64::to_bits), b.f0_hz.map(f64::to_bits));
        prop_assert_eq!(a.periodicity.to_bits(), b.periodicity.to_bits());
        let expect = t0 + ((n as i64 * 1_000_000) as f64 / sr as f64).round() as i64;
        prop_assert_eq!(a.t_end_us, expect);
    }
}
