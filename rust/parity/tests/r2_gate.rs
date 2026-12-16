//! R2 PR-3 (OST-064): Dart `audio_confidence_gate.dart` ↔ Rust `dsp::gate` BİREBİR port
//! eşitliği (kırmızı → yeşil geçmişi PR gövdesinde).
//!
//! Dart oracle verisi `scratch/…/ost-064/gate_aligner_oracle.dart` betiğinden (macOS arm64,
//! Dart 3.13.4); altın JSON/exporter DEĞİŞMEZ. Gate kararı TAM eşit olmalı (eşik 0): 768
//! kombinasyonluk ızgara (öncelik zinciri × tüm sınırlar) tek karakter/kombinasyon olarak
//! karşılaştırılır; ızgara dışında NaN, int taşması ve özel yapılandırma satırları var.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/dsp/mod.rs"]
mod dsp;

use dsp::gate::{
    abs_cents, cents, rms_db, AudioConfidenceGate, AudioGateConfig, AudioGateReason,
    AudioGateResult, AudioVerdict,
};
use dsp::pitch_source::PitchReading;
use proptest::prelude::*;

const START: i64 = 1_000_000;

fn reading(f0: Option<f64>, per: f64, rms: f64) -> PitchReading {
    PitchReading {
        t_start_us: START,
        t_end_us: START + 92_880,
        f0_hz: f0,
        periodicity: per,
        rms_db: rms,
    }
}

/// Sebep → tek karakter (Dart oracle ile aynı eşleme); verdict sebebe bağlı olmalı.
fn code(r: AudioGateResult) -> char {
    let (c, v) = match r.reason {
        AudioGateReason::Ok => ('o', AudioVerdict::Reliable),
        AudioGateReason::TooQuiet => ('q', AudioVerdict::Unreliable),
        AudioGateReason::NotPeriodic => ('p', AudioVerdict::Unreliable),
        AudioGateReason::OutOfExpectedRange => ('r', AudioVerdict::Unreliable),
        AudioGateReason::AttackWindow => ('a', AudioVerdict::Transition),
        AudioGateReason::CoachSpeaking => ('c', AudioVerdict::Unreliable),
    };
    assert_eq!(r.verdict, v, "verdict/sebep eşleşmesi: {r:?}");
    assert_eq!(r.may_judge(), v == AudioVerdict::Reliable);
    c
}

/// Dart `AudioConfidenceGate` ızgarası: dıştan içe coach × rms × onset × (f0, periodicity) ×
/// (expectedHz, tolerans); 2·4·4·4·6 = 768 karakter. rms −54.0 = zemin(−60)+6 TAM sınır.
#[rustfmt::skip]
const GRID: [&str; 8] = [
    "pppppporroorpppppporroorpppppporroorpppppporrooraaaaaaaaaaaaaaaaaaaaaaaapppppporroorpppppporroor",
    "pppppporroorpppppporroorpppppporroorpppppporrooraaaaaaaaaaaaaaaaaaaaaaaapppppporroorpppppporroor",
    "qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq",
    "qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq",
    "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
    "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
    "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
    "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
];

#[rustfmt::skip]
#[test]
fn gate_matches_dart_on_full_grid() {
    let gate = AudioConfidenceGate::default();
    let expected: Vec<char> = GRID.concat().chars().collect();
    assert_eq!(expected.len(), 768);
    let mut idx = 0usize;
    for coach in [false, true] {
        for rms in [-20.0, -54.0, -54.000_000_1, -60.0] {
            for onset in [None, Some(900_000), Some(900_001), Some(0)] {
                for (f0, per) in [
                    (None, 0.9),
                    (Some(440.0), 0.55),
                    (Some(440.0), 0.549_999_9),
                    (Some(440.0), 0.9),
                ] {
                    for (exp, tol) in [
                        (None, 700.0),
                        (Some(880.0), 700.0),
                        (Some(660.0), 700.0),
                        (Some(622.254), 700.0),
                        (Some(880.0), 1200.0),
                        (Some(0.0), 700.0),
                    ] {
                        let r = gate.evaluate(&reading(f0, per, rms), -60.0, onset, coach, exp, tol);
                        let got = code(r);
                        assert_eq!(
                            got, expected[idx],
                            "ızgara #{idx}: coach={coach} rms={rms} onset={onset:?} f0={f0:?} \
                             per={per} expected={exp:?} tol={tol}"
                        );
                        idx += 1;
                    }
                }
            }
        }
    }
    assert_eq!(idx, 768);
}

/// Izgara dışı satırlar (Dart oracle): NaN karşılaştırmaları (hepsi `false` → bir sonraki
/// adım), int taşması (`tStartUs - lastOnsetTUs` Dart VM'de sarar), özel yapılandırma sınırları.
#[rustfmt::skip]
#[test]
fn gate_edge_rows_match_dart() {
    let gate = AudioConfidenceGate::default();
    let custom = AudioConfidenceGate::new(AudioGateConfig {
        min_periodicity: 0.8,
        attack_window_us: 50_000,
        min_level_above_floor_db: 10.0,
    });
    let ok = |f0: Option<f64>, per: f64, rms: f64| reading(f0, per, rms);
    let ev = |g: &AudioConfidenceGate,
              r: PitchReading,
              floor: f64,
              onset: Option<i64>,
              exp: Option<f64>,
              tol: f64| code(g.evaluate(&r, floor, onset, false, exp, tol));
    let n = f64::NAN;
    let good = ok(Some(440.0), 0.9, -20.0);

    assert_eq!(ev(&gate, ok(Some(440.0), 0.9, n), -60.0, None, None, 700.0), 'o', "E1 rms NaN");
    assert_eq!(ev(&gate, ok(Some(440.0), n, -20.0), -60.0, None, None, 700.0), 'o', "E2 per NaN");
    assert_eq!(ev(&gate, good, -60.0, None, Some(n), 700.0), 'o', "E3 expected NaN");
    assert_eq!(ev(&gate, good, -60.0, None, Some(f64::INFINITY), 700.0), 'r', "E4 expected inf");
    assert_eq!(ev(&gate, good, -60.0, None, Some(-440.0), 700.0), 'o', "E5 expected negative");
    assert_eq!(ev(&gate, good, -60.0, Some(i64::MIN), None, 700.0), 'a', "E6 onset int min");
    assert_eq!(ev(&gate, good, -60.0, Some(i64::MAX), None, 700.0), 'a', "E7 onset int max");
    assert_eq!(ev(&gate, good, n, None, None, 700.0), 'o', "E8 floor NaN");
    assert_eq!(ev(&gate, good, -60.0, None, Some(880.0), n), 'o', "E9 tol NaN");
    // Özel yapılandırma: minPeriodicity 0.8, attackWindow 50000, seviye zemin+10.
    let c = |f0: Option<f64>, per: f64, rms: f64, onset: Option<i64>| {
        ev(&custom, ok(f0, per, rms), -60.0, onset, None, 700.0)
    };
    assert_eq!(c(Some(440.0), 0.8, -20.0, None), 'o', "E10 periodicity 0.8 tam sınır");
    assert_eq!(c(Some(440.0), 0.79, -20.0, None), 'p', "E11 periodicity 0.79");
    assert_eq!(c(Some(440.0), 0.9, -50.0, None), 'o', "E12 seviye zemin+10 tam sınır");
    assert_eq!(c(Some(440.0), 0.9, -50.000_000_1, None), 'q', "E13 seviye altı");
    assert_eq!(c(Some(440.0), 0.9, -20.0, Some(950_000)), 'o', "E14 attack 50000 tam sınır");
    assert_eq!(c(Some(440.0), 0.9, -20.0, Some(950_001)), 'a', "E15 attack 49999");
    assert_eq!(ev(&gate, good, -60.0, Some(2_000_000), None, 700.0), 'a', "E16 gelecek onset");

    // Geçersiz f0 (Dart oracle gate_aligner_ek.dart): beklenen yoksa hep 'o'; beklenen 440 iken
    // log(∞)=∞ ve log(0)=−∞ sınır dışı → 'r'; log(NaN) ve log(negatif) NaN → karşılaştırma false → 'o'.
    for (f0, none, exp440, name) in [
        (n, 'o', 'o', "E17 f0 NaN"),
        (f64::INFINITY, 'o', 'r', "E18 f0 inf"),
        (0.0, 'o', 'r', "E19 f0 0"),
        (-440.0, 'o', 'o', "E20 f0 negatif"),
    ] {
        let r = ok(Some(f0), 0.9, -20.0);
        assert_eq!(ev(&gate, r, -60.0, None, None, 700.0), none, "{name} beklenen yok");
        assert_eq!(ev(&gate, r, -60.0, None, Some(440.0), 700.0), exp440, "{name} beklenen 440");
    }
}

#[test]
fn gate_config_defaults_and_result_helpers() {
    let c = AudioGateConfig::default();
    assert_eq!(c.min_periodicity, 0.55);
    assert_eq!(c.attack_window_us, 100_000);
    assert_eq!(c.min_level_above_floor_db, 6.0);
    // Varsayılan kapı = varsayılan yapılandırma.
    let a = AudioConfidenceGate::default();
    let b = AudioConfidenceGate::new(AudioGateConfig::default());
    let r = reading(Some(440.0), 0.9, -20.0);
    assert_eq!(
        a.evaluate(&r, -60.0, None, false, None, 700.0),
        b.evaluate(&r, -60.0, None, false, None, 700.0)
    );
    let ok = a.evaluate(&r, -60.0, None, false, None, 700.0);
    assert!(ok.may_judge());
    assert_eq!(ok.verdict, AudioVerdict::Reliable);
    assert_eq!(ok.reason, AudioGateReason::Ok);
    let q = a.evaluate(&r, 0.0, None, false, None, 700.0);
    assert!(!q.may_judge());
    assert_eq!(q.reason, AudioGateReason::TooQuiet);
}

/// Dart yardımcıları (`absCents`, `cents`, `rmsDb`): Dart `math.log` ↔ Rust `ln` aynı libm
/// olmayabilir → mutlak tolerans (cent 1e-9, dB 1e-6 = `yin.rms_db`); özel değerler TAM.
#[rustfmt::skip]
#[test]
fn helpers_match_dart() {
    let close = |a: f64, b: f64, tol: f64, what: &str| {
        assert!((a - b).abs() <= tol, "{what}: {a} vs {b}");
    };
    close(abs_cents(440.0, 220.0), 1200.0, 1e-9, "absCents(440,220)");
    close(abs_cents(220.0, 440.0), 1200.0, 1e-9, "absCents(220,440)");
    close(cents(440.0, 466.163_761_518_089_9), -99.999_999_999_999_94, 1e-9, "cents down");
    close(cents(466.163_761_518_089_9, 440.0), 100.000_000_000_000_09, 1e-9, "cents up");
    assert_eq!(cents(440.0, 440.0), 0.0);
    assert_eq!(abs_cents(0.0, 440.0), f64::INFINITY);
    assert_eq!(abs_cents(440.0, 0.0), f64::INFINITY);
    assert_eq!(rms_db(&[]), -160.0);
    assert_eq!(rms_db(&[0.0, 0.0, 0.0]), -160.0);
    close(rms_db(&[0.5, -0.5]), -6.020_599_913_279_623, 1e-6, "rms 0.5");
    assert_eq!(rms_db(&[1.0, 1.0, 1.0, 1.0]), 0.0);
    assert_eq!(rms_db(&[1e-9]), -160.0);
    close(rms_db(&[1.000_000_1e-9]), -179.999_999_131_411_07, 1e-6, "rms 1e-9+");
    close(rms_db(&[0.3, -0.1, 0.7, 0.2, -0.9]), -5.406_075_122_407_69, 1e-6, "rms mixed");
    assert!(rms_db(&[f64::NAN]).is_nan());
}

proptest! {
    /// Hiçbir girdide panik yok; `may_judge` ⇔ Reliable; coach her şeyi bastırır.
    #[test]
    fn gate_never_panics_and_invariants_hold(
        f0 in proptest::option::of(proptest::num::f64::ANY),
        per in proptest::num::f64::ANY,
        rms in proptest::num::f64::ANY,
        floor in proptest::num::f64::ANY,
        t_start in any::<i64>(),
        onset in proptest::option::of(any::<i64>()),
        coach in any::<bool>(),
        expected in proptest::option::of(proptest::num::f64::ANY),
        tol in proptest::num::f64::ANY,
    ) {
        let r = PitchReading { t_start_us: t_start, t_end_us: t_start, f0_hz: f0, periodicity: per, rms_db: rms };
        let res = AudioConfidenceGate::default().evaluate(&r, floor, onset, coach, expected, tol);
        prop_assert_eq!(res.may_judge(), res.verdict == AudioVerdict::Reliable);
        if coach {
            prop_assert_eq!(res.reason, AudioGateReason::CoachSpeaking);
            prop_assert_eq!(res.verdict, AudioVerdict::Unreliable);
        }
        if res.verdict == AudioVerdict::Reliable {
            prop_assert!(res.reason == AudioGateReason::Ok && f0.is_some());
        }
    }

    /// Sonlu girdilerde `Reliable` ⇒ Dart'ın dört koşulu da sağlanır (bağımsız yeniden ifade).
    #[test]
    fn reliable_implies_every_condition(
        f0 in 20.0f64..2000.0,
        per in 0.0f64..1.0,
        rms in -120.0f64..0.0,
        floor in -90.0f64..-30.0,
        gap in -200_000i64..400_000,
        expected in proptest::option::of(20.0f64..2000.0),
    ) {
        let r = reading(Some(f0), per, rms);
        let onset = Some(START - gap);
        let res = AudioConfidenceGate::default().evaluate(&r, floor, onset, false, expected, 700.0);
        if res.verdict == AudioVerdict::Reliable {
            prop_assert!(rms >= floor + 6.0);
            prop_assert!(gap >= 100_000);
            prop_assert!(per >= 0.55);
            if let Some(e) = expected {
                prop_assert!(abs_cents(f0, e) <= 700.0);
            }
        }
    }
}
