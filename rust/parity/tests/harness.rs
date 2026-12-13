//! Harness: Dart altın vektörü ↔ Rust (OST-063 K4). KIRMIZI önce: `harness` ve
//! `golden` modülleri ve altın küme henüz yok.
//!
//! Konu (`Subject`) iki şeydir: (1) Rust `std` libm (M3: sin/cos/exp/ln/powf/sqrt),
//! (2) R0'daki GERÇEK `dft_magnitude` (M4) — `ostinato_native` rlib üretmediği için
//! `rust/src/api/mod.rs` `#[path]` ile BİREBİR dahil edilir (kopya yok).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/api/mod.rs"]
mod api;

// `api` `crate::srs`'i kullanır (OST-080); aynı dosya BİREBİR dahil edilir.
#[allow(dead_code, unused_imports, clippy::enum_variant_names)]
#[path = "../../src/srs/mod.rs"]
mod srs;

use std::path::{Path, PathBuf};

use ostinato_parity::golden::{Golden, GoldenError};
use ostinato_parity::harness::{run_all, std_libm, Outcome, Subject};
use ostinato_parity::tolerance::load_rows;

fn golden_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("golden")
}

fn rows() -> Vec<ostinato_parity::tolerance::Row> {
    let text =
        std::fs::read_to_string(Path::new(env!("CARGO_MANIFEST_DIR")).join("tolerances.v1.json"))
            .unwrap();
    load_rows(&text).unwrap()
}

/// Gerçek Rust: `std` libm + R0 `dft_magnitude`.
struct RustSubject;

impl Subject for RustSubject {
    fn libm(&self, func: &str, x: &[f64]) -> Option<Vec<f64>> {
        std_libm(func, x)
    }
    fn dft_magnitudes(&self, x: &[f64]) -> Result<Vec<f64>, String> {
        let n = x.len();
        if n == 0 {
            return Err("samples is empty".to_owned());
        }
        (0..=(n / 2))
            .map(|k| api::dft_magnitude(x.to_vec(), k as u32))
            .collect()
    }
}

/// Bilerek bozuk konu: eşik üstü sapma enjekte eder (sabotaj testi).
struct Sabotaged {
    dft_rel: f64,
    libm_ulps: u32,
}

impl Subject for Sabotaged {
    fn libm(&self, func: &str, x: &[f64]) -> Option<Vec<f64>> {
        std_libm(func, x).map(|v| {
            v.into_iter()
                .map(|y| f64::from_bits(y.to_bits().wrapping_add(u64::from(self.libm_ulps))))
                .collect()
        })
    }
    fn dft_magnitudes(&self, x: &[f64]) -> Result<Vec<f64>, String> {
        RustSubject
            .dft_magnitudes(x)
            .map(|v| v.into_iter().map(|y| y * (1.0 + self.dft_rel)).collect())
    }
}

fn failures(outcomes: &[Outcome]) -> Vec<&Outcome> {
    outcomes.iter().filter(|o| !o.pass()).collect()
}

#[test]
fn rust_matches_dart_golden_for_libm_and_dft() {
    let g = Golden::open(&golden_dir()).unwrap();
    let out = run_all(&g, &rows(), &RustSubject).unwrap();
    assert!(out.iter().any(|o| o.kind == "libm"), "libm vakası yok");
    assert!(out.iter().any(|o| o.kind == "dft"), "dft vakası yok");
    assert!(
        out.iter().any(|o| o.kind == "dft-error"),
        "boş girdi vakası yok"
    );
    let bad = failures(&out);
    assert!(bad.is_empty(), "eşitlik bozuldu: {bad:#?}");
}

#[test]
fn every_case_is_bound_to_its_plan_row_and_counts_are_pinned() {
    // Gözden geçirme bulgusu: manifestte bir vakayı gevşek bir tolerans satırına
    // bağlamak ya da vaka kırpmak sessiz geçmemeli.
    let g = Golden::open(&golden_dir()).unwrap();
    let (mut dft, mut rms, mut libm, mut dft_err) = (0, 0, 0, 0);
    for c in g.cases() {
        match c.kind.as_str() {
            "dft" => {
                dft += 1;
                assert_eq!(c.tolerance, "fft.rel_l2", "{}", c.id);
            }
            "dft-error" => {
                dft_err += 1;
                assert_eq!(c.tolerance, "fft.rel_l2", "{}", c.id);
            }
            "rms_db" => {
                rms += 1;
                assert_eq!(c.tolerance, "yin.rms_db", "{}", c.id);
            }
            "libm" => {
                libm += 1;
                let f = c.func.as_deref().unwrap_or("");
                assert_eq!(c.tolerance, format!("libm.{f}"), "{}", c.id);
            }
            other => panic!("bilinmeyen vaka türü {other}: {}", c.id),
        }
    }
    assert_eq!((dft, dft_err, rms, libm), (11, 1, 11, 7));
}

#[test]
fn sabotage_above_threshold_turns_the_harness_red() {
    let g = Golden::open(&golden_dir()).unwrap();
    // DFT'de 1e-6 bağıl sapma (kapı 1e-9): dft vakaları KIRMIZI olmalı.
    let out = run_all(
        &g,
        &rows(),
        &Sabotaged {
            dft_rel: 1e-6,
            libm_ulps: 0,
        },
    )
    .unwrap();
    let bad = failures(&out);
    assert!(
        bad.iter().any(|o| o.kind == "dft"),
        "dft sabotajı yakalanmadı"
    );
    assert!(
        bad.iter().all(|o| o.kind != "libm"),
        "libm bozulmadı ama kırmızı"
    );
    // libm'de 1000 ULP sapma: libm vakaları KIRMIZI olmalı.
    let out = run_all(
        &g,
        &rows(),
        &Sabotaged {
            dft_rel: 0.0,
            libm_ulps: 1000,
        },
    )
    .unwrap();
    let bad = failures(&out);
    assert!(
        bad.iter().any(|o| o.kind == "libm"),
        "libm sabotajı yakalanmadı"
    );
}

#[test]
fn a_tampered_golden_file_is_rejected_by_sha256() {
    let src = golden_dir();
    let dst = Path::new(env!("CARGO_TARGET_TMPDIR")).join("tampered-golden");
    std::fs::create_dir_all(&dst).unwrap();
    // Tüm dosyaları kopyala (alt dizinler dahil), birini boz.
    let mut tampered = None;
    for entry in walk(&src) {
        let rel = entry.strip_prefix(&src).unwrap().to_owned();
        let target = dst.join(&rel);
        std::fs::create_dir_all(target.parent().unwrap()).unwrap();
        let mut bytes = std::fs::read(&entry).unwrap();
        if tampered.is_none() && rel.extension().is_some_and(|e| e == "f64") && bytes.len() > 8 {
            bytes[3] ^= 0x01;
            tampered = Some(rel.clone());
        }
        std::fs::write(&target, bytes).unwrap();
    }
    let rel = tampered.expect("bozulacak .f64 dosyası bulunamadı");
    let g = Golden::open(&dst).unwrap();
    let id = g.file_id_for_path(rel.to_str().unwrap()).unwrap();
    assert!(matches!(
        g.read(&id),
        Err(GoldenError::Sha256Mismatch { .. })
    ));
}

fn walk(dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    for e in std::fs::read_dir(dir).unwrap() {
        let p = e.unwrap().path();
        if p.is_dir() {
            out.extend(walk(&p));
        } else {
            out.push(p);
        }
    }
    out
}

#[test]
fn manifest_lists_every_case_input_and_output_file() {
    let g = Golden::open(&golden_dir()).unwrap();
    for case in g.cases() {
        for id in case.files() {
            assert!(g.read(&id).is_ok(), "{}: {id} okunamadı", case.id);
        }
    }
}
