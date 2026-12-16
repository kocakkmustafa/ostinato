//! R3-3 (OST-065): uçtan uca `OnsetDetector::detect` → `MetronomeAligner::align_onsets` ↔ Dart
//! `MetronomeAligner.align(onsets:…)` GERÇEK `TimingReport`'u (KIRMIZI → YEŞİL geçmişi PR
//! gövdesinde).
//!
//! R2 aligner testi (`r2_aligner.rs`) onset zamanlarını `&[i64]` ile sınar; Rust'ta `Onset`
//! yapısı R3-1'de geldi. Bu test `align_onsets(&[Onset], …)` sarmalayıcısını ve algılayıcıdan
//! hizalayıcıya zincirin Dart ile eşitliğini kilitler. Oracle: `onset.timing` (yalnız Dart).
//!
//! Eşitlik ölçütü: onset zamanları, eşleşme sayıları, sapma çiftleri ve `bias` **tam eşit**;
//! f64 alanları (sapma, medyan, IQR, kapsama) yalnız çıkarma/bölme/çarpma/`floor` içerdiğinden
//! (libm yok) BİT eşit beklenir; bit eşitliği aranır, tolerans kullanılmaz.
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

use common_onset::{load_inputs, manifest_onset};
use dsp::aligner::{AlignerConfig, MetronomeAligner, TimingBias};
use dsp::onset::{Onset, OnsetDetector};
use serde_json::Value;

fn ints(v: &Value) -> Vec<i64> {
    v.as_array()
        .unwrap()
        .iter()
        .map(|i| i.as_i64().unwrap())
        .collect()
}

fn bias_of(name: &str) -> TimingBias {
    match name {
        "rushing" => TimingBias::Rushing,
        "dragging" => TimingBias::Dragging,
        "centred" => TimingBias::Centred,
        other => panic!("bilinmeyen bias: {other}"),
    }
}

#[test]
fn detect_then_align_matches_every_dart_timing_row_bit_for_bit() {
    let onset = manifest_onset();
    let inputs = load_inputs(&onset);
    let rows = onset["timing"].as_array().unwrap();
    assert!(rows.len() >= 10, "timing satır sayısı: {}", rows.len());
    let det = OnsetDetector::default();
    let mut matched_somewhere = false;
    for row in rows {
        let what = format!(
            "{}/{}",
            row["input"].as_str().unwrap(),
            row["variant"].as_str().unwrap()
        );
        let (sr, x) = &inputs[row["input"].as_str().unwrap()];
        let onsets: Vec<Onset> = det
            .detect(x, *sr, row["tStartUs"].as_i64().unwrap(), None)
            .unwrap();
        // Zincirin birinci halkası: onset zamanları Dart ile TAM eşit.
        assert_eq!(
            onsets.iter().map(|o| o.t_us).collect::<Vec<_>>(),
            ints(&row["onsetsUs"]),
            "{what}: onsetsUs"
        );
        let aligner = MetronomeAligner::new(AlignerConfig {
            match_window_ms: row["matchWindowMs"].as_f64().unwrap(),
            bias_threshold_ms: row["biasThresholdMs"].as_f64().unwrap(),
        });
        let beats = ints(&row["beatTimesUs"]);
        let got = aligner.align_onsets(&onsets, &beats);
        // Sarmalayıcı, `align(&[i64])` ile BİREBİR aynı (tek doğruluk kaynağı).
        let t_us: Vec<i64> = onsets.iter().map(|o| o.t_us).collect();
        assert_eq!(got, aligner.align(&t_us, &beats), "{what}: sarmalayıcı");

        let want = &row["report"];
        assert_eq!(
            got.matched_beats as u64,
            want["matchedBeats"].as_u64().unwrap(),
            "{what}: matched"
        );
        assert_eq!(
            got.total_beats as u64,
            want["totalBeats"].as_u64().unwrap(),
            "{what}: total"
        );
        assert_eq!(
            got.bias,
            bias_of(want["bias"].as_str().unwrap()),
            "{what}: bias"
        );
        let devs = want["deviations"].as_array().unwrap();
        assert_eq!(got.deviations.len(), devs.len(), "{what}: sapma sayısı");
        for (i, (g, w)) in got.deviations.iter().zip(devs).enumerate() {
            assert_eq!(
                g.onset_t_us,
                w["onsetTUs"].as_i64().unwrap(),
                "{what}: dev[{i}] onset"
            );
            assert_eq!(
                g.beat_t_us,
                w["beatTUs"].as_i64().unwrap(),
                "{what}: dev[{i}] beat"
            );
            assert_eq!(
                g.deviation_ms.to_bits(),
                w["deviationMs"].as_f64().unwrap().to_bits(),
                "{what}: dev[{i}] ms"
            );
        }
        for (name, g) in [
            ("medianMs", got.median_ms),
            ("spreadMs", got.spread_ms),
            ("coverage", got.coverage()),
        ] {
            assert_eq!(
                g.to_bits(),
                want[name].as_f64().unwrap().to_bits(),
                "{what}: {name} (got {g})"
            );
        }
        matched_somewhere |= got.matched_beats > 0;
    }
    assert!(
        matched_somewhere,
        "hiçbir satır eşleşme üretmedi: altın seçici değil"
    );
}

#[test]
fn timing_golden_is_selective() {
    // Altın, hizalayıcının dallarını ayırır: eşleşen / eşleşmeyen / pencere dışı / sapma işareti.
    let onset = manifest_onset();
    let rows = onset["timing"].as_array().unwrap();
    let report = |variant: &str| {
        &rows
            .iter()
            .find(|r| r["input"] == "burst-44100" && r["variant"] == variant)
            .unwrap_or_else(|| panic!("altın satır yok: burst-44100/{variant}"))["report"]
    };
    // Tüm vuruşlar eşleşir ⇒ kapsama 1; fazladan vuruşlar eşleşmez ⇒ kapsama < 1.
    assert_eq!(
        report("grid4")["matchedBeats"],
        report("grid4")["totalBeats"]
    );
    assert!(
        report("grid6-unmatched")["matchedBeats"].as_u64().unwrap()
            < report("grid6-unmatched")["totalBeats"].as_u64().unwrap()
    );
    // Dar pencere sapmaları eler; geniş pencerede daha çok eşleşme var.
    assert!(
        report("tight-window")["matchedBeats"].as_u64().unwrap()
            < report("grid4")["matchedBeats"].as_u64().unwrap()
    );
    // Onset'ler vuruştan ÖNCE düşer (kare merkezi) ⇒ eşik 0'da "rushing"; kaydırılmış başlangıç
    // onset'leri vuruştan sonraya iter ⇒ "dragging"; erken ızgara ⇒ büyük sapma, "rushing".
    assert_eq!(report("bias0")["bias"], "rushing");
    assert_eq!(report("grid-early")["bias"], "rushing");
    assert_eq!(report("grid4-shifted-start")["bias"], "dragging");
    assert_eq!(report("grid4")["bias"], "centred");
    // Onset yok / vuruş yok ⇒ boş rapor.
    let none = &rows.iter().find(|r| r["input"] == "edge-zeros").unwrap()["report"];
    assert_eq!(none["matchedBeats"], 0);
    assert_eq!(none["bias"], "centred");
}
