//! R3-3 (OST-065): Dart `attack_locator.dart` ↔ Rust `dsp::attack_locator` BİREBİR port
//! eşitliği (KIRMIZI → YEŞİL geçmişi PR gövdesinde).
//!
//! Oracle (altın) yalnız Dart'tan üretilir (`tool/rust_parity_export.dart`, `onset.attacks` ve
//! `onset.levelRise`); elle bayt yok. Girdiler `common_onset` ile yeniden üretilir/okunur ve
//! `sha256F64` ile doğrulanır.
//!
//! Eşitlik ölçütü (plan-r3.md §4, kapı GEVŞEMEZ):
//! * saldırı indeksleri (`attacks`) ve `last_usable_attack` **tam eşit** (`onset.frame_index`
//!   ruhu: tamsayı, eşik 0);
//! * önbellekli çağrıda `hits`/`misses` **tam eşit** (iki çağrı TEK önbelleği paylaşır);
//! * `level_rise_db` (dB, f64): `onset.rise_db` abs ≤ 1e-9 (YENİ satır). En kötü fark testte
//!   ölçülüp yazılır; eşik ölçülen en kötünün ÜSTÜNDE ve 1e-9'u AŞMAZ.
//!
//! Altın satırların ÇOĞU tüm ayarlarda aynı sonucu verirse bayrak/eşik dalları sınanmaz;
//! bu yüzden `golden_rows_discriminate_every_branch` altının seçiciliğini ayrıca sabitler.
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

use common_onset::{config_of, load_inputs, manifest_onset, tolerance};
use dsp::attack_locator::{dart_max, AttackConfig, AttackLocator};
use dsp::onset::{OnsetConfig, OnsetError, OnsetFrameCache};
use proptest::prelude::*;
use serde_json::Value;

fn locator_of(row: &Value) -> AttackLocator {
    let c = &row["config"];
    AttackLocator::new(AttackConfig {
        detector: config_of(&c["detector"]),
        min_relative_strength: c["minRelativeStrength"].as_f64().unwrap(),
        min_rise_db: c["minRiseDb"].as_f64(),
        buffer_start_candidate: c["bufferStartCandidate"].as_bool().unwrap(),
        start_loud_within_db: c["startLoudWithinDb"].as_f64().unwrap(),
        max_below_loudest_db: c["maxBelowLoudestDb"].as_f64(),
    })
}

fn label(row: &Value) -> String {
    format!(
        "{}/{}",
        row["input"].as_str().unwrap(),
        row["variant"].as_str().unwrap()
    )
}

fn ints(v: &Value) -> Vec<i64> {
    v.as_array()
        .unwrap()
        .iter()
        .map(|i| i.as_i64().unwrap())
        .collect()
}

fn attack_rows(onset: &Value) -> &Vec<Value> {
    onset["attacks"].as_array().unwrap()
}

fn row_of<'a>(onset: &'a Value, input: &str, variant: &str) -> &'a Value {
    attack_rows(onset)
        .iter()
        .find(|r| r["input"] == input && r["variant"] == variant)
        .unwrap_or_else(|| panic!("altın satır yok: {input}/{variant}"))
}

fn last_value(row: &Value) -> Option<i64> {
    row["lastUsable"]["value"].as_i64()
}

// ───────────────────────── dart_max ─────────────────────────

#[test]
fn dart_max_propagates_nan_and_orders_signed_zero_like_dart() {
    // Dart `math.max`: iki taraftan biri NaN ⇒ NaN (Rust `f64::max` NaN'ı YUTAR: ayrım budur).
    assert!(dart_max(f64::NAN, 1.0).is_nan());
    assert!(dart_max(1.0, f64::NAN).is_nan());
    assert!(dart_max(f64::NAN, f64::NAN).is_nan());
    assert!(dart_max(f64::NAN, f64::NEG_INFINITY).is_nan());
    assert!(dart_max(f64::INFINITY, f64::NAN).is_nan());
    // Sıradan değerler.
    assert_eq!(dart_max(1.0, 2.0), 2.0);
    assert_eq!(dart_max(2.0, 1.0), 2.0);
    assert_eq!(dart_max(-1.0, -2.0), -1.0);
    assert_eq!(dart_max(f64::NEG_INFINITY, -160.0), -160.0);
    assert_eq!(dart_max(f64::INFINITY, 1.0), f64::INFINITY);
    // İşaretli sıfır: max(-0.0, +0.0) = +0.0 (iki sırada da); max(-0.0, -0.0) = -0.0.
    assert!(dart_max(-0.0, 0.0).is_sign_positive());
    assert!(dart_max(0.0, -0.0).is_sign_positive());
    assert!(dart_max(-0.0, -0.0).is_sign_negative());
    assert!(dart_max(0.0, 0.0).is_sign_positive());
}

// ───────────────────────── altın: attacks / lastUsableAttack ─────────────────────────

#[test]
fn default_config_equals_dart_defaults() {
    let onset = manifest_onset();
    let row = row_of(&onset, "seq-1", "default");
    let want = locator_of(row);
    assert_eq!(AttackLocator::default().config(), want.config());
    assert_eq!(AttackConfig::default().detector, OnsetConfig::default());
}

#[test]
fn attacks_and_last_usable_match_every_dart_oracle_row_exactly() {
    let onset = manifest_onset();
    let inputs = load_inputs(&onset);
    let rows = attack_rows(&onset);
    assert!(rows.len() >= 33, "altın satır sayısı: {}", rows.len());
    for row in rows {
        let what = label(row);
        assert!(row.get("dartThrows").is_none(), "{what}: Dart fırlattı");
        let (sr, x) = &inputs[row["input"].as_str().unwrap()];
        let x: &[f64] = match row["prefixSamples"].as_i64() {
            Some(n) => &x[..n as usize],
            None => x,
        };
        let loc = locator_of(row);
        let abs = row["absoluteStartSample"].as_i64();
        let required = row["requiredSamples"].as_i64().unwrap();
        let want_attacks = ints(&row["attacks"]);
        let want_last = last_value(row);
        assert_eq!(
            row["lastUsable"]["required"].as_i64().unwrap(),
            required,
            "{what}: altın required"
        );

        if row["useCache"].as_bool().unwrap() {
            // İki çağrı TEK önbelleği paylaşır (Dart oracle gibi) ⇒ ikinci çağrı isabet alır.
            let mut cache = OnsetFrameCache::default();
            let got = loc.attacks(x, *sr, abs, Some(&mut cache)).unwrap();
            let last = loc
                .last_usable_attack(x, *sr, required, abs, Some(&mut cache))
                .unwrap();
            assert_eq!(got, want_attacks, "{what}: attacks (önbellekli)");
            assert_eq!(last, want_last, "{what}: lastUsable (önbellekli)");
            assert_eq!(cache.hits(), row["hits"].as_u64().unwrap(), "{what}: hits");
            assert_eq!(
                cache.misses(),
                row["misses"].as_u64().unwrap(),
                "{what}: misses"
            );
            assert!(cache.hits() > 0, "{what}: ikinci çağrı önbellekten okumalı");
            // Önbellekli ≡ önbelleksiz.
            assert_eq!(
                loc.attacks(x, *sr, abs, None).unwrap(),
                want_attacks,
                "{what}: önbelleksiz"
            );
        } else {
            let got = loc.attacks(x, *sr, abs, None).unwrap();
            let last = loc.last_usable_attack(x, *sr, required, abs, None).unwrap();
            assert_eq!(got, want_attacks, "{what}: attacks");
            assert_eq!(last, want_last, "{what}: lastUsable");
        }
    }
}

#[test]
fn golden_rows_discriminate_every_branch() {
    // Altının kendisinin seçici olduğunu sabitler: her bayrak/eşik en az bir satırda SONUCU
    // değiştirir. Aksi halde "tüm varyantlar aynı" ⇒ Rust'ta o dal yanlış olsa fark edilmezdi.
    let o = manifest_onset();
    let at = |i: &str, v: &str| ints(&row_of(&o, i, v)["attacks"]);
    let la = |i: &str, v: &str| last_value(row_of(&o, i, v));

    // bufferStartCandidate: tampon başı adayı (0) yalnız açıkken seçilir.
    assert_eq!(la("burst-open-44100", "default-req40000"), Some(0));
    assert_eq!(la("burst-open-44100", "noBufferStart-req40000"), None);
    assert_eq!(la("burst-open2-44100", "default-req40000"), Some(0));
    assert_eq!(la("burst-open2-44100", "noBufferStart-req40000"), None);
    // maxBelowLoudestDb: 1 dB aday 0'ı eler (None), 3 dB tutar (Some(0)).
    assert_eq!(la("burst-open-44100", "below1-req40000"), None);
    assert_eq!(la("burst-open-44100", "below3-req40000"), Some(0));
    // minRiseDb: eşik saldırıları eler; eşik 22 dB, 12940'ın yükselişi 21,98 dB ⇒ elenir.
    assert_eq!(at("burst-44100", "rise22"), vec![3929, 22479]);
    assert_eq!(at("burst-44100", "rise44"), vec![3929]);
    assert_eq!(at("burst-open-44100", "rise44"), Vec::<i64>::new());
    // minRelativeStrength: zayıf ilk saldırı 0,9 ile elenir, 0,6 ile kalır.
    assert!(at("burst-open2-44100", "rel0.6").contains(&4194));
    assert!(!at("burst-open2-44100", "rel0.9").contains(&4194));
    // requiredSamples: son kullanılabilir saldırı gereken örnek sayısına göre değişir.
    assert_eq!(la("burst-44100", "req30000"), Some(12940));
    assert_eq!(la("burst-44100", "req40000"), Some(3929));
    assert_eq!(la("burst-open-44100", "default-req11025"), Some(30429));
    // Eşitlik sınırı: 44100 − 30429 = 13671 ⇒ `>=`: tam eşitse seçilir, bir fazlaysa bir önceki.
    assert_eq!(la("burst-44100", "req13671"), Some(30429));
    assert_eq!(la("burst-44100", "req13672"), Some(22479));
    // `_opensLoud` false dalı: sessiz açılan tampona 0 EKLENMEZ (Some(0) olsaydı `opens_loud`
    // hep true olan mutant sızardı); startLoudWithinDb 60 ⇒ eklenir (eşik parametresi etkili).
    assert_eq!(la("burst-44100", "req42000-silent-open"), None);
    assert_eq!(la("burst-44100", "req42000-startLoud60"), Some(0));
    // `minRiseDb: null` dalı: seviyesi DÜŞEN tepe (−7,97 dB) ancak süzgeç kapalıyken kalır;
    // 0,56 eşiği 0,57'yi tutar, 0,55'i eler (`None => rise >= 0,5` mutantı yakalanır).
    assert_eq!(at("noteoff-48k", "delta0.005-default"), vec![63312, 73392]);
    assert_eq!(
        at("noteoff-48k", "delta0.005-noRise"),
        vec![52368, 63312, 73392]
    );
    assert_eq!(at("noteoff-48k", "delta0.005-rise0.56"), vec![63312, 69360]);
    assert!(at("ringing-48k", "delta0.02-default").is_empty());
    assert_eq!(at("ringing-48k", "delta0.02-noRise"), vec![1392, 4272]);
}

// ───────────────────────── altın: levelRiseDb ─────────────────────────

fn num(v: &Value) -> f64 {
    match v {
        Value::String(s) => match s.as_str() {
            "NaN" => f64::NAN,
            "Infinity" => f64::INFINITY,
            "-Infinity" => f64::NEG_INFINITY,
            other => panic!("sayı değil: {other}"),
        },
        other => other.as_f64().unwrap(),
    }
}

#[test]
fn level_rise_db_matches_dart_within_the_rise_db_row() {
    let onset = manifest_onset();
    let inputs = load_inputs(&onset);
    let rows = onset["levelRise"].as_array().unwrap();
    assert!(rows.len() >= 15, "levelRise satır sayısı: {}", rows.len());
    // `onset.rise_db` tolerans satırı (tolerances.v1.json; guard.rs 1e-9'dan gevşemesini engeller).
    let rise_db_abs = tolerance("onset.rise_db");
    let mut worst = 0.0_f64;
    for row in rows {
        let what = label(row);
        assert!(row.get("dartThrows").is_none(), "{what}: Dart fırlattı");
        let (sr, x) = &inputs[row["input"].as_str().unwrap()];
        let want = num(&row["db"]);
        let got = AttackLocator::level_rise_db(x, *sr, row["index"].as_i64().unwrap());
        assert_eq!(got.is_nan(), want.is_nan(), "{what}: NaN");
        if want.is_finite() {
            let d = (got - want).abs();
            worst = worst.max(d);
            assert!(
                d <= rise_db_abs,
                "{what}: |Δ|={d:e} > {rise_db_abs:e} (got {got} want {want})"
            );
        } else {
            assert_eq!(got, want, "{what}");
        }
    }
    eprintln!("onset.rise_db en kötü |Δ| = {worst:e} (eşik {rise_db_abs:e})");
}

#[test]
fn level_rise_db_edges_are_defined() {
    // Pencere tamponun dışında ⇒ sessizlik (−160 dB); sr ≤ 0 ve taşan indeks panik YAPMAZ.
    let x = vec![0.1_f64; 4800];
    assert_eq!(AttackLocator::level_rise_db(&[], 48000, 0), 0.0);
    let _ = AttackLocator::level_rise_db(&x, 0, 100);
    let _ = AttackLocator::level_rise_db(&x, -48000, 100);
    let _ = AttackLocator::level_rise_db(&x, 48000, i64::MAX);
    let _ = AttackLocator::level_rise_db(&x, 48000, i64::MIN);
    let _ = AttackLocator::level_rise_db(&x, i64::MAX, 100);
}

// ───────────────────────── hatalar ─────────────────────────

#[test]
fn detector_errors_propagate_instead_of_panicking() {
    let x = vec![0.1_f64; 4800];
    let loc = AttackLocator::default();
    for sr in [0_i64, -1, i64::MIN] {
        assert_eq!(
            loc.attacks(&x, sr, None, None),
            Err(OnsetError::DegenerateFrame),
            "sr={sr}"
        );
        assert_eq!(
            loc.last_usable_attack(&x, sr, 100, None, None),
            Err(OnsetError::DegenerateFrame),
            "sr={sr}"
        );
    }
    let bad = AttackLocator::new(AttackConfig {
        detector: OnsetConfig {
            band_count: 0,
            ..OnsetConfig::default()
        },
        ..AttackConfig::default()
    });
    assert_eq!(
        bad.attacks(&x, 48000, None, None),
        Err(OnsetError::BadConfig)
    );
}

// ───────────────────────── değişmezler (proptest) ─────────────────────────

fn small_signal() -> impl Strategy<Value = (i64, Vec<f64>)> {
    (
        prop::sample::select(vec![8000_i64, 16000, 22050, 44100]),
        prop::collection::vec(-1.0_f64..1.0, 0..6000),
    )
}

proptest! {
    #![proptest_config(ProptestConfig { cases: 24, ..ProptestConfig::default() })]

    #[test]
    fn attack_invariants_hold(
        (sr, x) in small_signal(),
        required in 0_i64..8000,
        abs in prop::option::of(-5000_i64..5000),
    ) {
        let loc = AttackLocator::default();
        let at = loc.attacks(&x, sr, abs, None).unwrap();
        // Zaman sırasında ve tampon içinde.
        prop_assert!(at.windows(2).all(|w| w[0] <= w[1]));
        prop_assert!(at.iter().all(|&i| i >= 0 && i <= x.len() as i64 + 1));
        // Aynı girdi ⇒ aynı sonuç; önbellekli ≡ önbelleksiz (abs verilmişse).
        let mut cache = OnsetFrameCache::default();
        prop_assert_eq!(&loc.attacks(&x, sr, abs, Some(&mut cache)).unwrap(), &at);
        // minRise kapalı ve göreli güç eşiği 0 ⇒ süzgeçsiz küme; varsayılan sonuç onun ALT kümesi
        // (yalnız minRise kapalı olsaydı "en güçlü" değişebilir ⇒ ⊇ garanti OLMAZ).
        let loose = AttackLocator::new(AttackConfig {
            min_rise_db: None,
            min_relative_strength: 0.0,
            ..AttackConfig::default()
        });
        let at_loose = loose.attacks(&x, sr, abs, None).unwrap();
        prop_assert!(at.iter().all(|i| at_loose.contains(i)));
        // lastUsable: sonuç adaylardan biri (ya da 0) ve gereken örnek sayısı kalır.
        let last = loc.last_usable_attack(&x, sr, required, abs, None).unwrap();
        if let Some(i) = last {
            prop_assert!(i == 0 || at.contains(&i));
            prop_assert!(x.len() as i64 - i >= required);
        }
        // Yükseliş her zaman sonlu (taban −160 dB).
        for &i in &at {
            prop_assert!(AttackLocator::level_rise_db(&x, sr, i).is_finite());
        }
    }
}
