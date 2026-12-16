//! R3-x ortak yardımcılar (R3-1 `r3_onset.rs`'ten TAŞINDI; davranış değişmedi): altın
//! manifest okuma, `burst-v1` üreteci (xorshift64*; yalnız çarpma/toplama, `mul_add` YOK),
//! i16 dosya girdisi ve `sha256F64` doğrulamalı girdi yükleyici.
#![allow(
    dead_code,
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};

use super::dsp::onset::OnsetConfig;
use ostinato_parity::golden::sha256_hex;
use serde_json::Value;

pub fn golden_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("golden")
}

pub fn manifest_onset() -> Value {
    let text = std::fs::read_to_string(golden_dir().join("manifest.json")).unwrap();
    let mut m: Value = serde_json::from_str(&text).unwrap();
    m["onset"].take()
}

// ───────────────────────── üreteç (burst-v1) ─────────────────────────

/// xorshift64* — Dart `BurstRng` ile aynı (64 bit sarar; seed 0 → sabit, seed negatif olabilir).
pub struct BurstRng {
    s: u64,
}

impl BurstRng {
    pub fn new(seed: i64) -> Self {
        Self {
            s: if seed == 0 {
                0x9E37_79B9_7F4A_7C15
            } else {
                seed as u64
            },
        }
    }

    pub fn next_u64(&mut self) -> u64 {
        let mut x = self.s;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        self.s = x;
        x.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }

    pub fn next_unit(&mut self) -> f64 {
        (self.next_u64() >> 11) as f64 * 1.110_223_024_625_156_5e-16
    }
}

pub fn burst_signal(
    sample_rate: i64,
    samples: usize,
    onsets_ms: &[i64],
    decay: f64,
    amp: f64,
    seed: i64,
) -> Vec<f64> {
    let mut rng = BurstRng::new(seed);
    let starts: HashSet<i64> = onsets_ms.iter().map(|ms| ms * sample_rate / 1000).collect();
    let mut env = 0.0_f64;
    let mut out = vec![0.0_f64; samples];
    for (i, o) in out.iter_mut().enumerate() {
        let noise = 2.0 * rng.next_unit() - 1.0;
        if starts.contains(&(i as i64)) {
            env = amp;
        }
        *o = (env + 0.001) * noise;
        env *= decay;
    }
    out
}

pub fn f64_sha256(x: &[f64]) -> String {
    let mut bytes = Vec::with_capacity(x.len() * 8);
    for v in x {
        bytes.extend_from_slice(&v.to_le_bytes());
    }
    sha256_hex(&bytes)
}

pub fn gen_signal(spec: &Value) -> Vec<f64> {
    let n = spec["samples"].as_u64().unwrap() as usize;
    let sr = spec["sampleRate"].as_i64().unwrap();
    match spec["generator"].as_str().unwrap() {
        g @ ("burst-v1" | "nonfinite-burst-v1") => {
            let onsets: Vec<i64> = spec["onsetsMs"]
                .as_array()
                .unwrap()
                .iter()
                .map(|v| v.as_i64().unwrap())
                .collect();
            let mut x = burst_signal(
                sr,
                n,
                &onsets,
                spec["decay"].as_f64().unwrap(),
                spec["amp"].as_f64().unwrap(),
                spec["seed"].as_i64().unwrap(),
            );
            if g == "nonfinite-burst-v1" {
                x[spec["nanAt"].as_u64().unwrap() as usize] = f64::NAN;
                x[spec["infAt"].as_u64().unwrap() as usize] = f64::INFINITY;
            }
            x
        }
        "zeros" => vec![0.0; n],
        "dc" => vec![spec["value"].as_f64().unwrap(); n],
        "impulse" => {
            let mut x = vec![0.0; n];
            x[spec["index"].as_u64().unwrap() as usize] = spec["value"].as_f64().unwrap();
            x
        }
        other => panic!("bilinmeyen üreteç: {other}"),
    }
}

/// i16 (LE) nicemli dosya → `k / 32768` (Dart oracle AYNI nicemli veride koşar).
pub fn read_i16_file(spec: &Value) -> Vec<f64> {
    let rel = spec["file"].as_str().unwrap();
    let bytes = std::fs::read(golden_dir().join(rel)).unwrap();
    assert_eq!(
        sha256_hex(&bytes),
        spec["sha256File"].as_str().unwrap(),
        "{rel}: dosya SHA-256"
    );
    assert_eq!(
        bytes.len(),
        spec["samples"].as_u64().unwrap() as usize * 2,
        "{rel}: bayt uzunluğu"
    );
    // Uzunluk yukarıda `örnek × 2` doğrulandı: artık parça kalmaz.
    let (pairs, _) = bytes.as_chunks::<2>();
    pairs
        .iter()
        .map(|c| f64::from(i16::from_le_bytes(*c)) / 32768.0)
        .collect()
}

/// Tüm girdileri üretir/okur ve `sha256F64` ile doğrular.
pub fn load_inputs(onset: &Value) -> HashMap<String, (i64, Vec<f64>)> {
    let mut out = HashMap::new();
    for spec in onset["inputs"].as_array().unwrap() {
        let id = spec["id"].as_str().unwrap().to_owned();
        let x = match spec["kind"].as_str().unwrap() {
            "gen" => gen_signal(spec),
            "file" => read_i16_file(spec),
            other => panic!("{id}: bilinmeyen girdi türü {other}"),
        };
        assert_eq!(
            x.len(),
            spec["samples"].as_u64().unwrap() as usize,
            "{id}: örnek sayısı"
        );
        assert_eq!(
            f64_sha256(&x),
            spec["sha256F64"].as_str().unwrap(),
            "{id}: sha256F64"
        );
        out.insert(id, (spec["sampleRate"].as_i64().unwrap(), x));
    }
    out
}

pub fn config_of(v: &Value) -> OnsetConfig {
    OnsetConfig {
        frame_ms: v["frameMs"].as_f64().unwrap(),
        hop_ms: v["hopMs"].as_f64().unwrap(),
        median_window: v["medianWindow"].as_i64().unwrap(),
        delta_above_median: v["deltaAboveMedian"].as_f64().unwrap(),
        min_interval_us: v["minIntervalUs"].as_i64().unwrap(),
        band_count: v["bandCount"].as_i64().unwrap(),
        min_analysis_hz: v["minAnalysisHz"].as_f64().unwrap(),
        max_analysis_hz: v["maxAnalysisHz"].as_f64().unwrap(),
    }
}

/// `tolerances.v1.json` satırının eşiği (tek kaynak): testler eşiği KENDİ sabitinden almaz; dosyadaki
/// satır gevşerse/değişirse test de onu izler, `guard.rs` gevşemeyi ayrıca yakalar.
pub fn tolerance(id: &str) -> f64 {
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join("tolerances.v1.json");
    let text = std::fs::read_to_string(path).unwrap();
    let rows = ostinato_parity::tolerance::load_rows(&text).unwrap();
    rows.iter()
        .find(|r| r.id == id)
        .unwrap_or_else(|| panic!("tolerans satırı yok: {id}"))
        .threshold
}
