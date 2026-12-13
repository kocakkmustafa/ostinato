//! M3/M4/M6 ölçüm raporu (OST-063): Rust ↔ Dart altın vektör farkının DAĞILIMI.
//! Geçer/kalır kararı vermez (karar `harness.rs` + `tolerances.v1.json`); sayıları
//! basar ve `CARGO_TARGET_TMPDIR/parity-measure.txt`'e yazar. CI günlüğü için:
//! `cargo test --locked -p ostinato_parity --test measure -- --nocapture`.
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

use std::fmt::Write as _;
use std::path::Path;

use ostinato_parity::golden::Golden;
use ostinato_parity::harness::{std_libm, std_rms_db};
use ostinato_parity::tolerance::{compare, ulp_distance, Metric};

fn percentile(sorted: &[u64], p: f64) -> u64 {
    if sorted.is_empty() {
        return 0;
    }
    let idx = ((sorted.len() as f64 - 1.0) * p).round() as usize;
    sorted[idx.min(sorted.len() - 1)]
}

#[test]
fn report_libm_dft_rms_differences() {
    let g = Golden::open(&Path::new(env!("CARGO_MANIFEST_DIR")).join("golden")).unwrap();
    let mut report = String::new();
    for case in g.cases() {
        let input = case
            .input
            .as_ref()
            .map(|id| g.read(id).unwrap())
            .unwrap_or_default();
        match case.kind.as_str() {
            "libm" => {
                let expected = g.read(case.expected.as_ref().unwrap()).unwrap();
                let actual = std_libm(case.func.as_deref().unwrap(), &input).unwrap();
                let mut d: Vec<u64> = expected
                    .iter()
                    .zip(&actual)
                    .map(|(e, a)| ulp_distance(*e, *a).unwrap_or(u64::MAX))
                    .collect();
                d.sort_unstable();
                let nonzero = d.iter().filter(|x| **x > 0).count();
                let _ = writeln!(
                    report,
                    "M3 {:<12} n={:<5} bit_esit={:<5} max_ulp={:<3} p99_ulp={:<3} p50_ulp={}",
                    case.id,
                    d.len(),
                    d.len() - nonzero,
                    d.last().copied().unwrap_or(0),
                    percentile(&d, 0.99),
                    percentile(&d, 0.5)
                );
            }
            "dft" => {
                let expected = g.read(case.expected.as_ref().unwrap()).unwrap();
                let n = input.len();
                let actual: Vec<f64> = (0..=n / 2)
                    .map(|k| api::dft_magnitude(input.clone(), k as u32).unwrap())
                    .collect();
                let c = compare(Metric::RelL2, 1.0, &expected, &actual).unwrap();
                let bit = expected.iter().zip(&actual).filter(|(e, a)| e == a).count();
                let _ = writeln!(
                    report,
                    "M4 {:<18} N={:<5} bins={:<5} rel_l2={:.3e} bit_esit={}",
                    case.id,
                    n,
                    expected.len(),
                    c.error,
                    bit
                );
            }
            "rms_db" => {
                let expected = g.read(case.expected.as_ref().unwrap()).unwrap();
                let actual = std_rms_db(&input);
                let _ = writeln!(
                    report,
                    "M6 {:<18} N={:<5} bit_esit={} ulp={:?} fark_db={:.3e}",
                    case.id,
                    input.len(),
                    expected.first().copied() == Some(actual),
                    ulp_distance(expected[0], actual),
                    (expected[0] - actual).abs()
                );
            }
            _ => {}
        }
    }
    println!("{report}");
    std::fs::write(
        Path::new(env!("CARGO_TARGET_TMPDIR")).join("parity-measure.txt"),
        &report,
    )
    .unwrap();
    assert!(
        report.lines().count() >= 20,
        "ölçüm satırı eksik:\n{report}"
    );
}
