//! Dinleme vektörlerinin ortak parçaları (O2-137): formülden kurulan ses (Dart eşi
//! `test/support/listening_vectors.dart`) ve beklenen cevapla karşılaştırma.
#![allow(
    dead_code,
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

use std::f64::consts::PI;

use serde_json::{json, Value};

/// `fixtures/<name>` dosyası.
pub fn load(name: &str) -> Value {
    let path = format!("{}/fixtures/{name}", env!("CARGO_MANIFEST_DIR"));
    let doc: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    assert_eq!(doc["version"], 1);
    doc
}

/// `tolerances.v1.json` satırının eşiği.
pub fn tolerance(id: &str) -> f64 {
    let path = format!("{}/tolerances.v1.json", env!("CARGO_MANIFEST_DIR"));
    let doc: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    let rows = doc["rows"].as_array().unwrap();
    let row = rows.iter().find(|r| r["id"] == id).unwrap();
    row["threshold"].as_f64().unwrap()
}

/// Sayılardan ses kurar; son adımda 16 bitlik basamağa yuvarlanır (sistem `sin` farkı girdiye
/// geçmesin). İşlem sırası Dart ile aynıdır.
pub fn build_signal(s: &Value) -> Vec<f64> {
    let rate = s["rate"].as_i64().unwrap() as f64;
    let n = s["n"].as_u64().unwrap() as usize;
    let mut x = vec![0.0_f64; n];
    for t in s["tones"].as_array().unwrap_or(&Vec::new()) {
        let num = |k: &str| t[k].as_f64().unwrap_or(0.0);
        let (hz, amp, decay, glide) = (num("hz"), num("amp"), num("decay"), num("glide"));
        let from = t["from"].as_u64().unwrap_or(0) as usize;
        let to = t["to"].as_u64().map_or(n, |v| n.min(v as usize));
        for (i, v) in x.iter_mut().enumerate().take(to).skip(from) {
            let at = (i - from) as f64 / rate;
            let turns = hz * (at + glide * at * at / 2.0);
            *v += amp * (-decay * at).exp() * (2.0 * PI * turns).sin();
        }
    }
    if let Some(noise) = s["noise"].as_array() {
        let amp = noise[0].as_f64().unwrap();
        let mut state = noise[1].as_i64().unwrap();
        for v in &mut x {
            state = (state * 1_103_515_245 + 12_345) & 0x7fff_ffff;
            *v += amp * (state as f64 / 1_073_741_824.0 - 1.0);
        }
    }
    for v in &mut x {
        *v = (*v * 32768.0).round() / 32768.0;
    }
    for p in s["set"].as_array().unwrap_or(&Vec::new()) {
        let first = p[0].as_u64().unwrap() as usize;
        let count = p[1].as_u64().unwrap() as usize;
        let value = if p[2] == "nan" {
            f64::NAN
        } else {
            p[2].as_f64().unwrap()
        };
        x[first..first + count].fill(value);
    }
    x
}

/// Bir ses, birkaç sayıyla: uzunluk, 40 tek örnek; 16 parçanın düzeyi ve işarete, tek örneklik
/// kaymaya duyarlı ağırlıklı ortalaması (Dart `digest`).
pub fn digest(x: &[f64]) -> Value {
    let n = x.len();
    let at: Vec<f64> = (0..if n > 0 { 40 } else { 0 })
        .map(|i| x[i * (n - 1) / 39])
        .collect();
    let rms: Vec<f64> = (0..16)
        .map(|p| {
            let part = &x[p * n / 16..(p + 1) * n / 16];
            let e = part.iter().fold(0.0, |e, v| e + v * v);
            if part.is_empty() {
                0.0
            } else {
                (e / part.len() as f64).sqrt()
            }
        })
        .collect();
    let mix: Vec<f64> = (0..16)
        .map(|p| {
            let (from, to) = (p * n / 16, (p + 1) * n / 16);
            let sum = (from..to).fold(0.0, |s, i| s + x[i] * ((i * 37 % 101) as f64 - 50.0));
            if to > from {
                sum / (50 * (to - from)) as f64
            } else {
                0.0
            }
        })
        .collect();
    json!({"n": n, "at": at, "rms": rms, "mix": mix})
}

/// Etiket alanları TAM eşit; `hz` alanı cent olarak, öteki kesirli alanlar mutlak farkla `cents`
/// eşiği içinde. İlk farkı söyler.
pub fn first_difference(want: &Value, got: &Value, cents: f64) -> Option<String> {
    let (Some(w), Some(g)) = (want.as_object(), got.as_object()) else {
        return (want != got).then(|| format!("{want} / {got}"));
    };
    if w.len() != g.len() {
        return Some(format!("{want} / {got}"));
    }
    w.iter().find_map(|(key, a)| {
        let Some(b) = g.get(key) else {
            return Some(format!("{key} yok"));
        };
        let same = match (key.as_str(), a.as_f64(), b.as_f64()) {
            ("hz", Some(a), Some(b)) => (1200.0 * (a / b).log2()).abs() <= cents,
            ("cents" | "spread", Some(a), Some(b)) => (a - b).abs() <= cents,
            ("b", Some(a), Some(b)) => (a - b).abs() <= tolerance("tuner.bfit_rel") * a.abs(),
            _ => a == b,
        };
        (!same).then(|| format!("{key}: {a} / {b}"))
    })
}
