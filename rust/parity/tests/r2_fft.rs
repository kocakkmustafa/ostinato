//! R2 PR-1 (OST-064): Dart `fft.dart` ↔ Rust `dsp::fft` BİREBİR port eşitliği.
//! KIRMIZI önce: `rust/src/dsp/` henüz yok (bu dosya derlenmez).
//!
//! `ostinato_native` rlib üretmediği için modül `#[path]` ile BİREBİR dahil edilir
//! (kopya yok; R1 `api` ile aynı yol). Altın küme Dart oracle'dan gelir
//! (`DftPlan` büyüklükleri + Blackman-Harris `magnitudeSpectrum`); kapı
//! `tolerances.v1.json` `fft.rel_l2` (eşik DEĞİŞMEZ).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/dsp/mod.rs"]
mod dsp;

use std::path::{Path, PathBuf};

use dsp::fft::{
    blackman_harris, fft_convolve, fft_in_place, magnitude_spectrum, next_power_of_two, DftPlan,
};
use ostinato_parity::golden::Golden;
use ostinato_parity::tolerance::{compare, load_rows, Metric, Row};
use proptest::prelude::*;

fn golden() -> Golden {
    Golden::open(&Path::new(env!("CARGO_MANIFEST_DIR")).join("golden")).unwrap()
}

fn gate() -> Row {
    let path: PathBuf = Path::new(env!("CARGO_MANIFEST_DIR")).join("tolerances.v1.json");
    load_rows(&std::fs::read_to_string(path).unwrap())
        .unwrap()
        .into_iter()
        .find(|r| r.id == "fft.rel_l2")
        .unwrap()
}

fn rel_l2(expected: &[f64], actual: &[f64]) -> f64 {
    compare(Metric::RelL2, 1.0, expected, actual).unwrap().error
}

/// Saf O(n²) DFT (sin/cos doğrudan): kıyas için, bağımsız yöntem.
fn naive_dft(x: &[f64]) -> (Vec<f64>, Vec<f64>) {
    let n = x.len();
    let mut re = vec![0.0; n];
    let mut im = vec![0.0; n];
    for k in 0..n {
        for (i, v) in x.iter().enumerate() {
            let a = -2.0 * std::f64::consts::PI * ((k * i) % n) as f64 / n as f64;
            re[k] += v * a.cos();
            im[k] += v * a.sin();
        }
    }
    (re, im)
}

fn mags(re: &[f64], im: &[f64]) -> Vec<f64> {
    re.iter()
        .zip(im)
        .map(|(r, i)| (r * r + i * i).sqrt())
        .collect()
}

// ───────────── Dart altın vektör eşitliği ─────────────

#[test]
fn dft_plan_matches_every_dart_golden_case() {
    let g = golden();
    let row = gate();
    let mut checked = 0;
    for case in g.cases().iter().filter(|c| c.kind == "dft") {
        let x = g.read(case.input.as_ref().unwrap()).unwrap();
        let expected = g.read(case.expected.as_ref().unwrap()).unwrap();
        let plan = DftPlan::new(x.len()).unwrap();
        let (re, im) = plan.transform_real(&x, None).unwrap();
        let half = x.len() / 2 + 1;
        let actual = mags(&re[..half], &im[..half]);
        let c = compare(row.metric, row.threshold, &expected, &actual).unwrap();
        let bit = expected.iter().zip(&actual).filter(|(e, a)| e == a).count();
        println!(
            "R2 {:<22} N={:<5} rel_l2={:.3e} bit_esit={}/{}",
            case.id,
            x.len(),
            c.error,
            bit,
            expected.len()
        );
        assert!(
            c.pass,
            "{}: bağıl L2 {:e} > {:e}",
            case.id, c.error, c.threshold
        );
        checked += 1;
    }
    assert_eq!(checked, 11, "altın kümede 11 DFT vakası olmalı");
}

#[test]
fn blackman_harris_magnitude_matches_every_dart_r2_vector() {
    let g = golden();
    let row = gate();
    for name in [
        "noise1024",
        "noise4096",
        "dc512",
        "silence512",
        "impulse1024",
    ] {
        let x = g.read(&format!("fft.{name}.in")).unwrap();
        let expected = g.read(&format!("fft.{name}.bh.out")).unwrap();
        let n = x.len();
        let actual = magnitude_spectrum(&x, &blackman_harris(n), n).unwrap();
        let c = compare(row.metric, row.threshold, &expected, &actual).unwrap();
        let bit = expected.iter().zip(&actual).filter(|(e, a)| e == a).count();
        println!(
            "R2 fft.{name}.bh  N={n:<5} rel_l2={:.3e} bit_esit={bit}/{}",
            c.error,
            expected.len()
        );
        assert!(c.pass, "{name}: bağıl L2 {:e} > {:e}", c.error, c.threshold);
    }
}

// ───────────── Hata sözleşmesi (Dart ArgumentError ↔ Rust Err) ─────────────

#[test]
fn dft_plan_rejects_zero_length_and_wrong_input_length() {
    assert!(DftPlan::new(0).is_err());
    let plan = DftPlan::new(4).unwrap();
    assert!(plan.transform_real(&[1.0, 2.0, 3.0], None).is_err());
}

#[test]
fn fft_in_place_rejects_empty_non_power_of_two_and_mismatch() {
    assert!(fft_in_place(&mut [], &mut []).is_err());
    assert!(fft_in_place(&mut [0.0; 3], &mut [0.0; 3]).is_err());
    assert!(fft_in_place(&mut [0.0; 6], &mut [0.0; 6]).is_err());
    assert!(fft_in_place(&mut [0.0; 4], &mut [0.0; 2]).is_err());
}

#[test]
fn oversized_requests_are_rejected_not_allocated() {
    assert!(DftPlan::new(usize::MAX).is_err());
    assert!(DftPlan::new(dsp::fft::MAX_LEN + 1).is_err());
    assert!(magnitude_spectrum(&[1.0; 4], &[1.0; 4], 1 << 40).is_err());
}

#[test]
fn magnitude_spectrum_rejects_length_mismatch_and_small_or_odd_fft_size() {
    assert!(magnitude_spectrum(&[1.0; 4], &[1.0; 3], 4).is_err());
    assert!(magnitude_spectrum(&[1.0; 4], &[1.0; 4], 2).is_err());
    assert!(magnitude_spectrum(&[1.0; 4], &[1.0; 4], 6).is_err());
}

// ───────────── Küçük bilinen değerler ve kenar durumlar ─────────────

#[test]
fn fft_in_place_known_small_values() {
    let (mut re, mut im) = (vec![5.0], vec![0.0]);
    fft_in_place(&mut re, &mut im).unwrap();
    assert_eq!((re, im), (vec![5.0], vec![0.0]));

    let (mut re, mut im) = (vec![1.0, 2.0], vec![0.0, 0.0]);
    fft_in_place(&mut re, &mut im).unwrap();
    assert_eq!((re, im), (vec![3.0, -1.0], vec![0.0, 0.0]));

    // Dürtü → her bin 1.
    let (mut re, mut im) = (vec![1.0, 0.0, 0.0, 0.0], vec![0.0; 4]);
    fft_in_place(&mut re, &mut im).unwrap();
    assert!(re.iter().all(|v| (*v - 1.0).abs() < 1e-15));
    assert!(im.iter().all(|v| v.abs() < 1e-15));
}

/// İşaret sözleşmesi: X_k = Σ x_n e^(−2πikn/N). Altın vakalar yalnız BÜYÜKLÜK
/// taşıdığından eşlenik (faz işareti ters) bir hata onlarda görünmez (sabotaj S1
/// bulgusu); bu test re/im'i doğrudan bağlar.
#[test]
fn forward_transform_sign_convention_is_pinned() {
    let (mut re, mut im) = (vec![1.0, 2.0, 3.0, 4.0], vec![0.0; 4]);
    fft_in_place(&mut re, &mut im).unwrap();
    let want_re = [10.0, -2.0, -2.0, -2.0];
    let want_im = [0.0, 2.0, 0.0, -2.0];
    for k in 0..4 {
        assert!((re[k] - want_re[k]).abs() < 1e-12, "re[{k}] = {}", re[k]);
        assert!((im[k] - want_im[k]).abs() < 1e-12, "im[{k}] = {}", im[k]);
    }
    // DftPlan (Bluestein, N=3): X1 = −1,5 + 0,866…i
    let (pre, pim) = DftPlan::new(3)
        .unwrap()
        .transform_real(&[1.0, 2.0, 3.0], None)
        .unwrap();
    assert!((pre[1] + 1.5).abs() < 1e-12 && (pim[1] - 0.75_f64.sqrt()).abs() < 1e-12);
    assert!((pre[2] + 1.5).abs() < 1e-12 && (pim[2] + 0.75_f64.sqrt()).abs() < 1e-12);
}

#[test]
fn next_power_of_two_table() {
    for (n, p) in [
        (0, 1),
        (1, 1),
        (2, 2),
        (3, 4),
        (1000, 1024),
        (1024, 1024),
        (1025, 2048),
    ] {
        assert_eq!(next_power_of_two(n), p, "n={n}");
    }
}

#[test]
fn blackman_harris_edge_cases_and_symmetry() {
    assert!(blackman_harris(0).is_empty());
    assert_eq!(blackman_harris(1), vec![1.0]);
    let w = blackman_harris(2);
    let end = 0.35875 - 0.48829 + 0.14128 - 0.01168; // x = 0 → cos 1
    assert!((w[0] - end).abs() < 1e-15 && (w[1] - end).abs() < 1e-12);
    let w = blackman_harris(9);
    for i in 0..9 {
        assert!((w[i] - w[8 - i]).abs() < 1e-15, "i={i}");
    }
    assert!((w[4] - 1.0).abs() < 1e-12, "tepe 1");
}

#[test]
fn dft_plan_bins_argument_truncates_and_clamps() {
    let x: Vec<f64> = (0..10).map(|i| f64::from(i).sin()).collect();
    let plan = DftPlan::new(10).unwrap();
    let full = plan.transform_real(&x, None).unwrap();
    let part = plan.transform_real(&x, Some(3)).unwrap();
    assert_eq!(part.0, full.0[..3]);
    assert_eq!(part.1, full.1[..3]);
    let over = plan.transform_real(&x, Some(99)).unwrap();
    assert_eq!(over.0.len(), 10);
    let none = plan.transform_real(&x, Some(0)).unwrap();
    assert!(none.0.is_empty() && none.1.is_empty());
}

/// Gözden geçiren bulgusu: `k*k` 32 bit hedefte (armv7) k ≥ 65536'da taşardı. Burada
/// N = 70000 (k² > 2³²); 64 bit ana makinede de bin 5 doğrudan toplamla tutmalı.
#[test]
fn large_plan_matches_direct_sum_for_single_bins() {
    let n = 70_000_usize;
    let x: Vec<f64> = (0..n)
        .map(|i| (2.0 * std::f64::consts::PI * 5.0 * i as f64 / n as f64).sin())
        .collect();
    let (re, im) = DftPlan::new(n)
        .unwrap()
        .transform_real(&x, Some(8))
        .unwrap();
    for bin in [0_usize, 5] {
        let (mut dr, mut di) = (0.0_f64, 0.0_f64);
        for (i, v) in x.iter().enumerate() {
            let a = -2.0 * std::f64::consts::PI * ((bin * i) % n) as f64 / n as f64;
            dr += v * a.cos();
            di += v * a.sin();
        }
        let direct = (dr * dr + di * di).sqrt();
        let got = (re[bin] * re[bin] + im[bin] * im[bin]).sqrt();
        assert!(
            (direct - got).abs() < 1e-6 * (1.0 + direct),
            "bin {bin}: {direct} vs {got}"
        );
    }
}

/// Gözden geçiren bulgusu: sıfırla doldurma yolu (`fft_size > samples.len()`).
#[test]
fn magnitude_spectrum_zero_padding_matches_naive_dft() {
    let x: Vec<f64> = (0..100).map(|i| f64::from(i).cos()).collect();
    let w = blackman_harris(100);
    let size = 256;
    let got = magnitude_spectrum(&x, &w, size).unwrap();
    assert_eq!(got.len(), size / 2 + 1);
    let mut padded: Vec<f64> = x.iter().zip(&w).map(|(a, b)| a * b).collect();
    padded.resize(size, 0.0);
    let (nre, nim) = naive_dft(&padded);
    let want = mags(&nre[..size / 2 + 1], &nim[..size / 2 + 1]);
    assert!(rel_l2(&want, &got) < 1e-9);
}

#[test]
fn fft_convolve_matches_direct_convolution() {
    let cases: [(usize, usize); 5] = [(1, 1), (3, 5), (100, 37), (1000, 1), (64, 64)];
    for (la, lb) in cases {
        let a: Vec<f64> = (0..la).map(|i| ((i * 7 + 1) % 13) as f64 - 6.0).collect();
        let b: Vec<f64> = (0..lb).map(|i| ((i * 5 + 3) % 11) as f64 * 0.25).collect();
        let mut direct = vec![0.0; la + lb - 1];
        for (i, x) in a.iter().enumerate() {
            for (j, y) in b.iter().enumerate() {
                direct[i + j] += x * y;
            }
        }
        let got = fft_convolve(&a, &b);
        assert_eq!(got.len(), la + lb - 1);
        assert!(rel_l2(&direct, &got) < 1e-9, "({la},{lb})");
    }
    assert!(fft_convolve(&[], &[1.0]).is_empty());
    assert!(fft_convolve(&[1.0], &[]).is_empty());
}

// ───────────── Özellik tabanlı (proptest) ─────────────

fn cfg() -> ProptestConfig {
    ProptestConfig {
        cases: 48,
        failure_persistence: None,
        ..ProptestConfig::default()
    }
}

proptest! {
    #![proptest_config(cfg())]

    /// FFT (2^k) ↔ bağımsız O(n²) DFT.
    #[test]
    fn fft_agrees_with_naive_dft(k in 0_u32..=8, seed in proptest::collection::vec(-1.0_f64..1.0, 256)) {
        let n = 1_usize << k;
        let x = &seed[..n];
        let (nre, nim) = naive_dft(x);
        let (mut re, mut im) = (x.to_vec(), vec![0.0; n]);
        fft_in_place(&mut re, &mut im).unwrap();
        let mut e = nre; e.extend(nim);
        let mut a = re; a.extend(im);
        prop_assume!(e.iter().any(|v| v.abs() > 1e-9));
        prop_assert!(rel_l2(&e, &a) < 1e-9);
    }

    /// DftPlan (her uzunluk) ↔ bağımsız O(n²) DFT.
    #[test]
    fn dft_plan_agrees_with_naive_dft(n in 1_usize..=120, seed in proptest::collection::vec(-1.0_f64..1.0, 120)) {
        let x = &seed[..n];
        let (nre, nim) = naive_dft(x);
        let (re, im) = DftPlan::new(n).unwrap().transform_real(x, None).unwrap();
        let mut e = nre; e.extend(nim);
        let mut a = re; a.extend(im);
        prop_assume!(e.iter().any(|v| v.abs() > 1e-9));
        prop_assert!(rel_l2(&e, &a) < 1e-9);
    }

    /// Hiçbir girdide panik yok (NaN/Inf/aşırı büyük dahil).
    #[test]
    fn no_panic_on_any_input(
        k in 0_u32..=6,
        xs in proptest::collection::vec(proptest::num::f64::ANY, 64),
        ys in proptest::collection::vec(proptest::num::f64::ANY, 64),
        n in 1_usize..=64,
        ln_a in 0_usize..=40,
        ln_b in 0_usize..=40,
    ) {
        let m = 1_usize << k;
        let (mut re, mut im) = (xs[..m].to_vec(), ys[..m].to_vec());
        let _ = fft_in_place(&mut re, &mut im);
        let _ = DftPlan::new(n).unwrap().transform_real(&xs[..n], None);
        let _ = fft_convolve(&xs[..ln_a], &ys[..ln_b]);
        let _ = magnitude_spectrum(&xs[..m], &blackman_harris(m), m);
    }

    /// Durumsuzluk: aynı girdi → bit-eşit çıktı (plan yeniden kullanılsa da).
    #[test]
    fn same_input_same_output(n in 1_usize..=64, xs in proptest::collection::vec(-1.0_f64..1.0, 64)) {
        let plan = DftPlan::new(n).unwrap();
        let a = plan.transform_real(&xs[..n], None).unwrap();
        let b = plan.transform_real(&xs[..n], None).unwrap();
        let c = DftPlan::new(n).unwrap().transform_real(&xs[..n], None).unwrap();
        prop_assert_eq!(&a, &b);
        prop_assert_eq!(&a, &c);
    }

    /// Genlik ölçeği değişmezliği: 2^j ile ölçekleme çıktıyı BİREBİR 2^j ile ölçekler.
    #[test]
    fn power_of_two_scaling_is_exact(n in 1_usize..=48, j in 0_i32..=8, xs in proptest::collection::vec(-1.0_f64..1.0, 48)) {
        let s = f64::from(2_i32).powi(j);
        let plan = DftPlan::new(n).unwrap();
        let a = plan.transform_real(&xs[..n], None).unwrap();
        let scaled: Vec<f64> = xs[..n].iter().map(|v| v * s).collect();
        let b = plan.transform_real(&scaled, None).unwrap();
        let ar: Vec<f64> = a.0.iter().map(|v| v * s).collect();
        let ai: Vec<f64> = a.1.iter().map(|v| v * s).collect();
        prop_assert_eq!(ar, b.0);
        prop_assert_eq!(ai, b.1);
    }
}
