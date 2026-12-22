//! Gevşetme bekçisi (OST-063 K5): `tolerances.v1.json` Rust Planı §5.2 kapısından
//! GEVŞEK bir eşik taşıyamaz. KIRMIZI önce: API ve dosya henüz yok.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

use ostinato_parity::tolerance::{
    load_rows, loosened_rows, plan_gate, Metric, PLAN_GATES, PLAN_METRICS,
};

const FILE: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/tolerances.v1.json");

fn committed() -> String {
    std::fs::read_to_string(FILE).expect("tolerances.v1.json okunamadı")
}

#[test]
fn committed_file_loads_and_is_not_loosened() {
    let rows = load_rows(&committed()).unwrap();
    assert!(!rows.is_empty());
    assert_eq!(loosened_rows(&rows), Vec::<String>::new());
}

#[test]
fn every_plan_row_is_present_exactly_once() {
    let rows = load_rows(&committed()).unwrap();
    for (id, gate) in PLAN_GATES {
        let hits: Vec<_> = rows.iter().filter(|r| r.id == *id).collect();
        assert_eq!(hits.len(), 1, "{id} satırı {} kez var", hits.len());
        assert_eq!(
            hits[0].plan_gate,
            Some(*gate),
            "{id}: plan_gate gömülü tabloyla eşit olmalı"
        );
        assert_eq!(plan_gate(id), Some(*gate));
    }
}

fn with_threshold(id: &str, threshold: f64) -> String {
    let mut v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
    let mut hit = false;
    for row in v["rows"].as_array_mut().unwrap() {
        if row["id"] == id {
            row["threshold"] = serde_json::json!(threshold);
            hit = true;
        }
    }
    assert!(hit, "{id} yok");
    v.to_string()
}

#[test]
fn loosening_a_threshold_past_the_plan_gate_is_caught() {
    // fft.rel_l2 planı 1e-9; 1e-8'e gevşetmek KIRMIZI olmalı.
    let rows = load_rows(&with_threshold("fft.rel_l2", 1e-8)).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["fft.rel_l2".to_owned()]);
}

#[test]
fn tightening_below_the_plan_gate_is_allowed() {
    let rows = load_rows(&with_threshold("fft.rel_l2", 1e-12)).unwrap();
    assert!(loosened_rows(&rows).is_empty());
}

#[test]
fn exact_rows_cannot_gain_a_nonzero_threshold() {
    let rows = load_rows(&with_threshold("note.verdict", 1.0)).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["note.verdict".to_owned()]);
}

#[test]
fn raising_the_embedded_plan_gate_field_is_caught_too() {
    // Hile yolu: hem eşiği hem dosyadaki plan_gate'i birlikte şişirmek.
    let mut v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
    for row in v["rows"].as_array_mut().unwrap() {
        if row["id"] == "yin.f0_cents" {
            row["threshold"] = serde_json::json!(0.5);
            row["plan_gate"] = serde_json::json!(0.5);
        }
    }
    let rows = load_rows(&v.to_string()).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["yin.f0_cents".to_owned()]);
}

#[test]
fn changing_a_plan_metric_is_caught_even_with_same_threshold() {
    // Gözden geçirme bulgusu: eşik aynı kalıp ölçüt değişirse (cents → abs) birim ve
    // dolayısıyla kapı gevşer; bekçi bunu da yakalamalı.
    for (id, to) in [
        ("yin.f0_cents", "abs"),
        ("tuner.bfit_rel", "abs"),
        ("note.verdict", "abs"),
        ("drill.pure", "abs"),
    ] {
        let mut v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
        for row in v["rows"].as_array_mut().unwrap() {
            if row["id"] == id {
                row["metric"] = serde_json::json!(to);
            }
        }
        let rows = load_rows(&v.to_string()).unwrap();
        assert_eq!(loosened_rows(&rows), vec![id.to_owned()], "{id}");
    }
}

#[test]
fn every_plan_row_has_a_pinned_metric_matching_the_file() {
    let rows = load_rows(&committed()).unwrap();
    for (id, _) in PLAN_GATES {
        let pinned = PLAN_METRICS.iter().filter(|(k, _)| k == id).count();
        assert_eq!(pinned, 1, "{id}: gömülü ölçüt tam bir kez olmalı");
    }
    for (id, m) in PLAN_METRICS {
        assert_eq!(
            rows.iter().find(|r| r.id == *id).unwrap().metric,
            *m,
            "{id}"
        );
    }
}

#[test]
fn libm_rows_have_a_ceiling_and_a_fixed_metric() {
    let rows = load_rows(&with_threshold("libm.sin", 5.0)).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["libm.sin".to_owned()]);
    let mut v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
    for row in v["rows"].as_array_mut().unwrap() {
        if row["id"] == "libm.cos" {
            row["metric"] = serde_json::json!("abs");
        }
    }
    let rows = load_rows(&v.to_string()).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["libm.cos".to_owned()]);
    // Sıkılaştırma serbest.
    let rows = load_rows(&with_threshold("libm.sin", 1.0)).unwrap();
    assert!(loosened_rows(&rows).is_empty());
}

#[test]
fn removing_a_plan_row_is_caught() {
    let mut v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
    v["rows"]
        .as_array_mut()
        .unwrap()
        .retain(|r| r["id"] != "onset.frame_index");
    let rows = load_rows(&v.to_string()).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["onset.frame_index".to_owned()]);
}

#[test]
fn loader_rejects_malformed_files() {
    assert!(load_rows("{}").is_err());
    assert!(load_rows(r#"{"schema":"x","rows":[{"id":"a"}]}"#).is_err());
    let unknown = r#"{"schema":"ostinato-parity-tolerances-1","rows":[
        {"id":"a","metric":"bilinmeyen","threshold":1.0,"plan_gate":null}]}"#;
    assert!(load_rows(unknown).is_err());
    let dup = r#"{"schema":"ostinato-parity-tolerances-1","rows":[
        {"id":"a","metric":"abs","threshold":1.0,"plan_gate":null},
        {"id":"a","metric":"abs","threshold":1.0,"plan_gate":null}]}"#;
    assert!(load_rows(dup).is_err());
    let nan_threshold = r#"{"schema":"ostinato-parity-tolerances-1","rows":[
        {"id":"a","metric":"abs","threshold":-1.0,"plan_gate":null}]}"#;
    assert!(load_rows(nan_threshold).is_err());
}

#[test]
fn metrics_in_file_match_the_plan_intent() {
    let rows = load_rows(&committed()).unwrap();
    let by = |id: &str| rows.iter().find(|r| r.id == id).unwrap().metric;
    assert_eq!(by("fft.rel_l2"), Metric::RelL2);
    assert_eq!(by("yin.f0_cents"), Metric::Cents);
    assert_eq!(by("onset.frame_index"), Metric::Exact);
    assert_eq!(by("latency.samples"), Metric::Abs);
}

// ───────────────────── R3-3: onset satırları etkin ve kilitli ─────────────────────

fn row_json(id: &str) -> serde_json::Value {
    let v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
    v["rows"]
        .as_array()
        .unwrap()
        .iter()
        .find(|r| r["id"] == id)
        .unwrap_or_else(|| panic!("{id} satırı yok"))
        .clone()
}

#[test]
fn r3_onset_rows_are_active_and_carry_a_measured_justification() {
    for id in [
        "onset.frame_index",
        "onset.time_samples",
        "onset.strength",
        "onset.rise_db",
    ] {
        let r = row_json(id);
        assert_eq!(r["status"], "active-R3", "{id}: durum");
        let note = r["note"].as_str().unwrap();
        assert!(
            note.chars().count() >= 40,
            "{id}: satır başına gerekçe (ölçülen en kötü fark) yok"
        );
    }
}

#[test]
fn new_r3_rows_are_pinned_in_code_and_cannot_loosen() {
    for id in ["onset.strength", "onset.rise_db"] {
        assert_eq!(plan_gate(id), Some(1e-9), "{id}: kodda gömülü kapı");
        assert!(
            PLAN_METRICS
                .iter()
                .any(|(k, m)| *k == id && *m == Metric::Abs),
            "{id}: ölçüt kodda sabit olmalı"
        );
        let r = row_json(id);
        assert_eq!(r["metric"], "abs");
        assert!(
            r["threshold"].as_f64().unwrap() <= 1e-9,
            "{id}: eşik 1e-9'u aşamaz"
        );
        // Gevşetme yakalanır; sıkılaştırma serbest.
        let rows = load_rows(&with_threshold(id, 1e-8)).unwrap();
        assert_eq!(loosened_rows(&rows), vec![id.to_owned()], "{id}: gevşetme");
        let rows = load_rows(&with_threshold(id, 1e-12)).unwrap();
        assert!(loosened_rows(&rows).is_empty(), "{id}: sıkılaştırma");
    }
}

#[test]
fn removing_a_new_r3_row_is_caught() {
    for id in ["onset.strength", "onset.rise_db"] {
        let mut v: serde_json::Value = serde_json::from_str(&committed()).unwrap();
        v["rows"].as_array_mut().unwrap().retain(|r| r["id"] != id);
        let rows = load_rows(&v.to_string()).unwrap();
        assert_eq!(loosened_rows(&rows), vec![id.to_owned()], "{id}");
    }
}

// ───────────────────── R4 dilim 1: tuner f0/spread satırları etkin ve kilitli ─────────────────────

#[test]
fn r4_tuner_f0_and_spread_rows_are_active_and_carry_a_measured_justification() {
    for id in ["tuner.f0_cents", "tuner.spread_cents"] {
        let r = row_json(id);
        assert_eq!(r["status"], "active-R4", "{id}: durum");
        let note = r["note"].as_str().unwrap();
        assert!(
            note.chars().count() >= 40,
            "{id}: satır başına gerekçe (ölçülen en kötü fark) yok"
        );
        // Eşik gevşemez: kodda gömülü 0,01 kapısı; sıkılaştırma serbest.
        assert_eq!(plan_gate(id), Some(0.01), "{id}: kodda gömülü kapı");
        assert!(
            r["threshold"].as_f64().unwrap() <= 0.01,
            "{id}: eşik 0,01'i aşamaz"
        );
        let rows = load_rows(&with_threshold(id, 0.02)).unwrap();
        assert_eq!(loosened_rows(&rows), vec![id.to_owned()]);
    }
    // O2-137: kalan tuner ve nota satırları da etkin, gerekçeli ve plan kapısında.
    for (id, gate) in [
        ("tuner.bfit_rel", 1e-6),
        ("tuner.exact_fields", 0.0),
        ("note.verdict", 0.0),
        ("note.attack_index", 0.0),
    ] {
        let r = row_json(id);
        assert_eq!(r["status"], "active-R4", "{id}: durum");
        assert!(
            r["note"].as_str().unwrap().chars().count() >= 40,
            "{id}: gerekçe yok"
        );
        assert_eq!(plan_gate(id), Some(gate), "{id}: kodda gömülü kapı");
        assert!(r["threshold"].as_f64().unwrap() <= gate, "{id}: eşik");
    }
}

/// R5 (O2-138): gecikme ve örnek ses satırları etkindir ve ölçülmüş bir gerekçe taşır.
#[test]
fn r5_latency_and_sound_rows_are_active_and_carry_a_measured_justification() {
    for (id, gate) in [
        ("latency.samples", 1.0),
        ("latency.median_iqr_ms", 1e-6),
        ("sound.sample", 1e-9),
    ] {
        let r = row_json(id);
        assert_eq!(r["status"], "active-R5", "{id}: durum");
        assert_eq!(r["plan_gate"], gate, "{id}: kapı");
        let note = r["note"].as_str().unwrap();
        assert!(note.chars().count() >= 40, "{id}: gerekçe");
    }
    let rows = load_rows(&with_threshold("sound.sample", 1e-8)).unwrap();
    assert_eq!(loosened_rows(&rows), vec!["sound.sample".to_owned()]);
}
