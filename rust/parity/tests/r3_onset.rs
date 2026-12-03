//! R3-1 (OST-065): Dart `onset_detector.dart` ↔ Rust `dsp::onset` BİREBİR port eşitliği
//! (KIRMIZI → YEŞİL geçmişi PR gövdesinde).
//!
//! Dart oracle çıktısı `golden/manifest.json` → `onset` bölümündedir (R3-0/R3-0b; bu PR
//! altın kümeyi DEĞİŞTİRMEZ). Girdiler ya SEED'Lİ üreteçten (`burst-v1`: yalnız çarpma/toplama,
//! libm yok → platformlar arası bit eşit; Rust'ta `mul_add` KULLANILMAZ) yeniden üretilir ya
//! da i16 nicemli dosyadan okunur; her girdi `sha256F64` ile DOĞRULANIR (bayat/bozuk girdi
//! sessizce koşulmaz).
//!
//! Eşitlik ölçütü (plan-r3.md §4, kapı GEVŞEMEZ):
//! * `t_us` (i64) ve onset SAYISI **tam eşit** (eşik 0; kare indeksi `t_us`'ten tek anlamlı
//!   türer: hop ≥ 1 örnek ⇒ komşu kareler farklı µs);
//! * `band_edges` vektörü, `frame_size_for`, `hop_size_for` **tam eşit**;
//! * `strength` (f64): `onset.strength` abs ≤ 1e-9 (YENİ satır; hiçbir mevcut eşik gevşemez).
//!
//! Kapsam dışı (sonraki PR'lar): `OnsetFrameCache` (R3-2), `AttackLocator` (R3-3).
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
use common_onset::{
    burst_signal, config_of, f64_sha256, golden_dir, load_inputs, manifest_onset, BurstRng,
};

use std::collections::{HashMap, HashSet};

use dsp::onset::{Onset, OnsetConfig, OnsetDetector, OnsetError};
use proptest::prelude::*;
use serde_json::Value;

/// `onset.strength` tolerans satırı (plan §9-3; Yönetim onaylı yeni satır).
const STRENGTH_ABS: f64 = 1e-9;

fn label(row: &Value) -> String {
    format!(
        "{}/{}",
        row["input"].as_str().unwrap_or("-"),
        row["variant"].as_str().unwrap_or("-")
    )
}

// ───────────────────────── girdi kapıları ─────────────────────────

#[test]
fn generator_known_answers_match_dart_and_python() {
    let mut r = BurstRng::new(1);
    assert_eq!(r.next_unit(), 0.280_835_050_050_359_47);
    assert_eq!(r.next_unit(), 0.671_137_253_026_676_4);
    assert_eq!(r.next_unit(), 0.725_846_145_283_366_8);
    assert_eq!(r.next_unit(), 0.303_529_299_965_799);
    // seed 0 sabit tohuma eşlenir (Dart: -7046029254386353131 işaretli karşılığı).
    assert_eq!(
        BurstRng::new(0).next_u64(),
        BurstRng::new(-7_046_029_254_386_353_131).next_u64()
    );

    let x = burst_signal(8000, 2000, &[50, 100], 0.999, 0.5, 7);
    assert_eq!(x[0], 0.000_640_493_333_082_397_6);
    assert_eq!(x[400], 0.034_019_182_005_633_516);
    assert_eq!(x[800], 0.313_274_204_940_581_7);
    assert_eq!(
        f64_sha256(&x),
        "ed753fb2294d3e015b80f6ef49c62be86be13d376f003358d8148138ed08ce1e"
    );
}

#[test]
fn every_golden_input_reproduces_dart_bit_for_bit() {
    let onset = manifest_onset();
    let inputs = load_inputs(&onset);
    assert!(inputs.len() >= 25, "girdi sayısı: {}", inputs.len());
    // NaN bit kalıbı Dart'la aynı (0x7FF8…); sha256F64 zaten doğruladı, burada açıkça sabitlenir.
    assert_eq!(f64::NAN.to_bits(), 0x7FF8_0000_0000_0000);
    let (_, nonfinite) = &inputs["edge-nonfinite"];
    assert_eq!(nonfinite[3000].to_bits(), 0x7FF8_0000_0000_0000);
    assert_eq!(nonfinite[5000], f64::INFINITY);
}

#[test]
fn default_config_equals_dart_defaults() {
    let onset = manifest_onset();
    let dart_default = config_of(&onset["detect"][0]["config"]);
    assert_eq!(OnsetConfig::default(), dart_default);
}

// ───────────────────────── band_edges ─────────────────────────

#[test]
fn band_edges_match_dart_exactly_and_are_not_on_a_rounding_knife_edge() {
    let onset = manifest_onset();
    let rows = onset["bandEdges"].as_array().unwrap();
    assert!(rows.len() >= 12);
    let mut worst_margin = f64::INFINITY;
    for row in rows {
        let sr = row["sampleRate"].as_i64().unwrap();
        let d = OnsetDetector::new(config_of(&row["config"]));
        let l = label(&serde_json::json!({"input": sr.to_string(), "variant": row["variant"]}));
        assert_eq!(
            d.frame_size_for(sr),
            row["frameSize"].as_i64().unwrap(),
            "{l}: frame"
        );
        assert_eq!(
            d.hop_size_for(sr),
            row["hopSize"].as_i64().unwrap(),
            "{l}: hop"
        );
        let want: Vec<usize> = row["edges"]
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_u64().unwrap() as usize)
            .collect();
        assert_eq!(d.band_edges(sr), want, "{l}: band_edges");
        // `hz/binHz`'in .5'e uzaklığı (Dart ölçümü): < 1e-9 ise libm farkı bandı kaydırır → ENGEL.
        let margin = row["minHalfMargin"].as_f64().unwrap();
        assert!(margin > 1e-9, "{l}: yuvarlama bıçak sırtı {margin:e}");
        worst_margin = worst_margin.min(margin);
    }
    eprintln!(
        "band_edges: en küçük .5 uzaklığı = {worst_margin:e} ({} satır)",
        rows.len()
    );
}

// ───────────────────────── detect ─────────────────────────

#[test]
fn detect_matches_every_dart_oracle_case_with_exact_times() {
    let onset = manifest_onset();
    let inputs = load_inputs(&onset);
    let rows = onset["detect"].as_array().unwrap();
    assert!(rows.len() >= 50, "vaka sayısı: {}", rows.len());
    let mut worst = 0.0_f64;
    let mut total_onsets = 0_usize;
    for row in rows {
        let l = label(row);
        let (sr, x) = &inputs[row["input"].as_str().unwrap()];
        let d = OnsetDetector::new(config_of(&row["config"]));
        let abs = row["absoluteStartSample"].as_i64();
        let t0 = row["tStartUs"].as_i64().unwrap();
        let got = d
            .detect(x, *sr, t0, abs)
            .unwrap_or_else(|e| panic!("{l}: Dart sonuç verdi, Rust hata: {e:?}"));
        let want = row["onsets"].as_array().unwrap();
        assert_eq!(got.len(), want.len(), "{l}: onset sayısı (Rust {got:?})");
        for (i, (g, w)) in got.iter().zip(want).enumerate() {
            assert_eq!(g.t_us, w[0].as_i64().unwrap(), "{l}: onset {i} t_us");
            let diff = (g.strength - w[1].as_f64().unwrap()).abs();
            assert!(diff <= STRENGTH_ABS, "{l}: onset {i} strength Δ={diff:e}");
            worst = worst.max(diff);
        }
        total_onsets += got.len();
    }
    eprintln!(
        "detect: {} vaka, {total_onsets} onset; strength en kötü |Δ| = {worst:e}",
        rows.len()
    );
    assert!(
        total_onsets >= 60,
        "oracle anlamlı onset içermiyor: {total_onsets}"
    );
}

#[test]
fn oracle_is_self_consistent_for_abs0_and_tstart() {
    // Dart'ın kendi çıktısında: abs=0 ≡ abs yok; tStart yalnız zaman ofsetidir. Rust'ın bu
    // özellikleri sağladığı proptest'te (aşağıda) ayrıca sınanır.
    let onset = manifest_onset();
    let rows = onset["detect"].as_array().unwrap();
    let find = |input: &str, variant: &str| {
        rows.iter()
            .find(|r| r["input"] == input && r["variant"] == variant)
            .unwrap()["onsets"]
            .clone()
    };
    for id in ["burst-44100", "burst-48000"] {
        assert_eq!(find(id, "abs0"), find(id, "default"), "{id}");
        let base = find(id, "default");
        let shifted = find(id, "tstart");
        let (b, s) = (base.as_array().unwrap(), shifted.as_array().unwrap());
        assert_eq!(b.len(), s.len(), "{id}");
        for (x, y) in b.iter().zip(s) {
            assert_eq!(
                y[0].as_i64().unwrap() - x[0].as_i64().unwrap(),
                1_234_567,
                "{id}"
            );
            assert_eq!(x[1], y[1], "{id}: strength tStart'tan bağımsız");
        }
    }
}

// ───────────────────────── Dart'ta tanımsız girişler (bilinçli sapma) ─────────────────────────

/// Plan §5-10 (gözden geçiren düzeltmesi: Dart'ın GERÇEK davranışı, kaynak kodundan):
/// * `sampleRate ≤ 0` her durumda istisna (sr=0: `bandEdges`'te `NaN.round()`; sr<0 ya da
///   `frameSize ≤ 0`: ilk karede `DftPlan(n ≤ 0)` `ArgumentError`) → Rust `Err`;
/// * `hopSize ≤ 0` ∧ `frameSize ≥ 1`: `absoluteStartSample` verilirse `% 0` istisnası → `Err`;
///   verilmezse döngü yalnız `frame ≤ girdi` iken girer (hop=0: SONSUZ DÖNGÜ, hop<0: dizin
///   hatası → `Err`); girdi pencereden kısaysa döngü hiç girmez ve Dart `[]` döner → `Ok(boş)`.
///
/// Dart oracle sonsuz döngü/istisna vakalarını koşamaz → altın vaka YOK; Rust'ta panik/asılma
/// YASAK. (`hop<0` ∧ `abs` verilmiş köşesi Dart'ta belgesiz; Rust `Err` verir, PR gövdesinde.)
#[test]
fn degenerate_rates_match_dart_error_or_empty_and_never_panic_or_hang() {
    let x = vec![0.25_f64; 200];
    let d = OnsetDetector::default();
    // sr ≤ 0 ya da frame ≤ 0 (sr 1..10): her girdi, her abs → Err.
    for sr in [i64::MIN, -48_000, -1, 0, 1, 2, 10] {
        for abs in [None, Some(0), Some(-7), Some(1_000_003)] {
            for input in [&x[..], &[][..]] {
                assert_eq!(
                    d.detect(input, sr, 0, abs),
                    Err(OnsetError::DegenerateFrame),
                    "sr={sr} abs={abs:?} len={}",
                    input.len()
                );
            }
        }
    }
    // sr=11: frame=1, hop=0; sr=83: frame=4, hop=0 (sr=84 → hop=1 geçerli sınır).
    for (sr, frame) in [(11_i64, 1_usize), (83, 4)] {
        assert_eq!(
            (d.frame_size_for(sr), d.hop_size_for(sr)),
            (frame as i64, 0)
        );
        for abs in [Some(0), Some(-7), Some(1_000_003)] {
            // abs verilmiş: `% 0` → Err (girdi boş olsa da).
            for input in [&x[..], &[][..]] {
                assert_eq!(
                    d.detect(input, sr, 0, abs),
                    Err(OnsetError::DegenerateFrame),
                    "sr={sr} abs={abs:?}"
                );
            }
        }
        // abs yok: girdi ≥ pencere → sonsuz döngü (Dart) → Err; girdi < pencere → `[]`.
        assert_eq!(
            d.detect(&x, sr, 0, None),
            Err(OnsetError::DegenerateFrame),
            "sr={sr}"
        );
        assert_eq!(d.detect(&[], sr, 0, None), Ok(Vec::new()), "sr={sr}");
        assert_eq!(
            d.detect(&x[..frame - 1], sr, 0, None),
            Ok(Vec::new()),
            "sr={sr}"
        );
        assert_eq!(
            d.detect(&x[..frame], sr, 0, None),
            Err(OnsetError::DegenerateFrame),
            "sr={sr}: girdi = pencere"
        );
    }
    assert!(d.detect(&x, 84, 0, None).is_ok());
    // hop_ms ≤ 0 / NaN / çok küçük: aynı kural (sr=44,1 kHz → frame=2029).
    let long = vec![0.25_f64; 3000];
    for hop_ms in [0.0, -6.0, f64::NAN, 0.0001] {
        let cfg = OnsetConfig {
            hop_ms,
            ..OnsetConfig::default()
        };
        let d = OnsetDetector::new(cfg);
        assert_eq!(
            d.detect(&long, 44_100, 0, None),
            Err(OnsetError::DegenerateFrame),
            "hop_ms={hop_ms}: girdi ≥ pencere"
        );
        assert_eq!(
            d.detect(&x, 44_100, 0, None),
            Ok(Vec::new()),
            "hop_ms={hop_ms}: girdi < pencere"
        );
        assert_eq!(
            d.detect(&x, 44_100, 0, Some(5)),
            Err(OnsetError::DegenerateFrame),
            "hop_ms={hop_ms}: abs verilmiş"
        );
    }
}

/// Dart'ta `.round()`/`sublist` istisnası atan yapılandırmalar Rust'ta açık hata (Dart'ta
/// tanımsız; altın vaka YOK): `bandCount = 0` (b/0 = NaN), `bandCount < 0` (kare varsa
/// `List.filled(-1)`), sonlu olmayan bant sınırı,
/// `medianWindow ≤ -2` (`half < 0` → `sublist(lo, hi+1)` aralık hatası; -1/0/1 geçerli).
#[test]
fn invalid_config_is_an_explicit_error() {
    let base = OnsetConfig::default();
    let x = burst_signal(44_100, 44_100, &[100, 300, 520, 700], 0.9995, 0.5, 44_100);
    for cfg in [
        OnsetConfig {
            band_count: 0,
            ..base
        },
        OnsetConfig {
            band_count: -3,
            ..base
        },
        OnsetConfig {
            min_analysis_hz: f64::NAN,
            ..base
        },
        OnsetConfig {
            max_analysis_hz: f64::INFINITY,
            ..base
        },
        OnsetConfig {
            min_analysis_hz: 0.0,
            ..base
        },
    ] {
        let d = OnsetDetector::new(cfg);
        assert_eq!(
            d.detect(&x, 44_100, 0, None),
            Err(OnsetError::BadConfig),
            "{cfg:?}"
        );
        assert!(d.band_edges(44_100).is_empty(), "{cfg:?}");
    }
    // Kare yoksa (kısa girdi): bandCount < 0 Dart'ta ATMAZ (`edges=[]`; `List.filled(-1)`
    // yalnız ilk karede) → Ok(boş); bandCount = 0 ise `bandEdges`'te `NaN.round()` HEP atar.
    let tiny = &x[..1000];
    let neg = OnsetDetector::new(OnsetConfig {
        band_count: -3,
        ..base
    });
    assert_eq!(neg.detect(tiny, 44_100, 0, None), Ok(Vec::new()));
    let zero = OnsetDetector::new(OnsetConfig {
        band_count: 0,
        ..base
    });
    assert_eq!(
        zero.detect(tiny, 44_100, 0, None),
        Err(OnsetError::BadConfig)
    );
    let with_window = |w: i64| {
        OnsetDetector::new(OnsetConfig {
            median_window: w,
            ..base
        })
        .detect(&x, 44_100, 0, None)
    };
    assert!(with_window(11).unwrap().len() >= 3, "anlamlı onset yok");
    // `~/` sıfıra doğru keser: -1 ~/ 2 = 0 → pencere 1, geçerli. (Pencere 1'de eşik = akı +
    // delta olduğundan oracle'da da onset yoktur: 'median1' vakası.)
    assert_eq!(with_window(1), Ok(Vec::new()));
    assert_eq!(with_window(-1), with_window(1));
    assert_eq!(with_window(0), with_window(1));
    assert_eq!(with_window(-2), Err(OnsetError::BadConfig));
    assert_eq!(with_window(-5001), Err(OnsetError::BadConfig));
    // Akı boşsa (kare sığmaz) Dart da medyana hiç varmaz → boş sonuç, hata yok.
    let short = OnsetDetector::new(OnsetConfig {
        median_window: -2,
        ..base
    });
    assert_eq!(short.detect(&x[..1000], 44_100, 0, None), Ok(Vec::new()));
}

/// Devasa ses hızı + kısa girdi: kare sığmaz → boş sonuç; bellek ayrılmaz, panik yok (Dart da
/// `dft` yalnız ilk sığan karede kurar).
#[test]
fn huge_rate_with_short_input_is_empty_without_allocating_a_plan() {
    let x = vec![0.5_f64; 10];
    let sr = i64::MAX / 1000;
    for abs in [None, Some(-5), Some(i64::MIN / 2)] {
        assert_eq!(
            OnsetDetector::default().detect(&x, sr, 0, abs),
            Ok(Vec::<Onset>::new())
        );
    }
}

// ───────────────────────── proptest ─────────────────────────

fn sample_strategy() -> impl Strategy<Value = f64> {
    prop_oneof![
        40 => -1.0_f64..1.0,
        2 => Just(0.0_f64),
        1 => Just(f64::NAN),
        1 => Just(f64::INFINITY),
        1 => Just(f64::NEG_INFINITY),
    ]
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(24))]

    /// Hiçbir girdide panik yok; durumsuz; abs=0 ≡ abs yok; t_start yalnız ofset; sıra ve
    /// refrakter süre korunur; her onset'in `strength`'i eşik üstündedir (> 0).
    #[test]
    fn detect_invariants_hold(
        x in proptest::collection::vec(sample_strategy(), 0..6000),
        sr in prop::sample::select(vec![8000_i64, 16_000, 22_050, 44_100, 48_000]),
        abs in proptest::option::of(-100_000_i64..100_000),
        t0 in 0_i64..1_000_000_000_000,
    ) {
        let d = OnsetDetector::default();
        let a = d.detect(&x, sr, t0, abs).unwrap();
        let b = d.detect(&x, sr, t0, abs).unwrap();
        prop_assert_eq!(a.len(), b.len());
        for (p, q) in a.iter().zip(&b) {
            prop_assert_eq!(p.t_us, q.t_us);
            prop_assert_eq!(p.strength.to_bits(), q.strength.to_bits());
        }

        let none = d.detect(&x, sr, t0, None).unwrap();
        let zero = d.detect(&x, sr, t0, Some(0)).unwrap();
        prop_assert_eq!(none.len(), zero.len());
        for (p, q) in none.iter().zip(&zero) {
            prop_assert_eq!(p.t_us, q.t_us);
            prop_assert_eq!(p.strength.to_bits(), q.strength.to_bits());
        }

        let base = d.detect(&x, sr, 0, abs).unwrap();
        prop_assert_eq!(base.len(), a.len());
        for (p, q) in base.iter().zip(&a) {
            prop_assert_eq!(p.t_us + t0, q.t_us);
            prop_assert_eq!(p.strength.to_bits(), q.strength.to_bits());
        }

        // Izgara ofseti hop periyodiktir: `abs` ile `abs + hop` aynı kareleri üretir.
        if let Some(start) = abs {
            let moved = d
                .detect(&x, sr, t0, Some(start + d.hop_size_for(sr)))
                .unwrap();
            prop_assert_eq!(moved.len(), a.len());
            for (p, q) in moved.iter().zip(&a) {
                prop_assert_eq!(p.t_us, q.t_us);
                prop_assert_eq!(p.strength.to_bits(), q.strength.to_bits());
            }
        }

        let min_gap = OnsetConfig::default().min_interval_us;
        for w in a.windows(2) {
            prop_assert!(w[1].t_us - w[0].t_us >= min_gap);
        }
        let max_t = t0 + (x.len() as i64) * 1_000_000 / sr + 1;
        for o in &a {
            prop_assert!(o.strength > 0.0, "strength {:?}", o.strength);
            prop_assert!(o.t_us >= t0 && o.t_us <= max_t, "t_us {} dışı [{t0}, {max_t}]", o.t_us);
        }
    }
}
