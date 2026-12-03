//! R2 PR-3 (OST-064): Dart `metronome_aligner.dart` ↔ Rust `dsp::aligner` BİREBİR port
//! eşitliği (kırmızı → yeşil geçmişi PR gövdesinde).
//!
//! Dart oracle verisi `scratch/…/ost-064/gate_aligner_oracle.dart` betiğinden (macOS arm64,
//! Dart 3.13.4); altın JSON/exporter DEĞİŞMEZ. Çıktı TAM eşit (eşik 0): eşleşme sayıları,
//! sapmalar ve medyan/IQR double'ları BİT düzeyinde (libm çağrısı yok: yalnız çıkarma, bölme,
//! çarpma, `floor`, sıralama). Aligner Dart'ta `Onset.tUs` dışında alan kullanmaz; `Onset`
//! yapısı R3'te (onset) taşınacak, bu yüzden Rust'ta onset zamanları `&[i64]` verilir.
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

use dsp::aligner::{AlignerConfig, MetronomeAligner, TimingBias};
use proptest::prelude::*;

type Dev = (i64, i64, f64);

struct Case {
    name: &'static str,
    /// (matchWindowMs, biasThresholdMs); `None` → Dart varsayılanı (150, 15).
    cfg: Option<(f64, f64)>,
    onsets: &'static [i64],
    beats: &'static [i64],
    matched: usize,
    total: usize,
    median: f64,
    spread: f64,
    bias: TimingBias,
    coverage: f64,
    devs: &'static [Dev],
}

const fn case(
    name: &'static str,
    onsets: &'static [i64],
    beats: &'static [i64],
    matched: usize,
    total: usize,
    median: f64,
    spread: f64,
    bias: TimingBias,
    coverage: f64,
    devs: &'static [Dev],
) -> Case {
    Case {
        name,
        cfg: None,
        onsets,
        beats,
        matched,
        total,
        median,
        spread,
        bias,
        coverage,
        devs,
    }
}

const fn case_cfg(cfg: (f64, f64), c: Case) -> Case {
    Case {
        cfg: Some(cfg),
        ..c
    }
}

use TimingBias::{Centred as C, Dragging as D, Rushing as R};

#[rustfmt::skip]
const CASES: &[Case] = &[
    case("A1 perfect", &[0, 500000, 1000000, 1500000], &[0, 500000, 1000000, 1500000], 4, 4, 0.0, 0.0, C, 1.0,
        &[(0, 0, 0.0), (500000, 500000, 0.0), (1000000, 1000000, 0.0), (1500000, 1500000, 0.0)]),
    case("A2 late 30ms", &[30000, 530000, 1030000, 1530000], &[0, 500000, 1000000, 1500000], 4, 4, 30.0, 0.0, D, 1.0,
        &[(30000, 0, 30.0), (530000, 500000, 30.0), (1030000, 1000000, 30.0), (1530000, 1500000, 30.0)]),
    case("A3 early 20ms", &[-20000, 480000, 980000, 1480000], &[0, 500000, 1000000, 1500000], 4, 4, 20.0, 0.0, R, 1.0,
        &[(-20000, 0, -20.0), (480000, 500000, -20.0), (980000, 1000000, -20.0), (1480000, 1500000, -20.0)]),
    case("A4 scatter", &[-60000, 480000, 1010000, 1540000, 2080000], &[0, 500000, 1000000, 1500000, 2000000], 5, 5, 40.0, 60.0, C, 1.0,
        &[(-60000, 0, -60.0), (480000, 500000, -20.0), (1010000, 1000000, 10.0), (1540000, 1500000, 40.0), (2080000, 2000000, 80.0)]),
    case("A5 tie two onsets equidistant from one beat", &[-50000, 50000], &[0], 1, 1, 50.0, 0.0, R, 1.0,
        &[(-50000, 0, -50.0)]),
    case("A5b tie one onset between two beats", &[50000], &[0, 100000], 1, 2, 50.0, 0.0, D, 0.5,
        &[(50000, 0, 50.0)]),
    case("A6 window exact 150ms", &[150000], &[0], 1, 1, 150.0, 0.0, D, 1.0,
        &[(150000, 0, 150.0)]),
    case("A6b window 150.001ms", &[150001], &[0], 0, 1, 0.0, 0.0, C, 0.0, &[]),
    case("A7 two beats near one onset", &[40000], &[0, 100000], 1, 2, 40.0, 0.0, D, 0.5,
        &[(40000, 0, 40.0)]),
    case("A8 empty onsets", &[], &[0, 500000], 0, 2, 0.0, 0.0, C, 0.0, &[]),
    case("A8b empty beats", &[0, 500000], &[], 0, 0, 0.0, 0.0, C, 0.0, &[]),
    case("A8c both empty", &[], &[], 0, 0, 0.0, 0.0, C, 0.0, &[]),
    case("A9 unsorted", &[1530000, 30000, 1030000, 530000], &[1500000, 0, 1000000, 500000], 4, 4, 30.0, 0.0, D, 1.0,
        &[(1530000, 1500000, 30.0), (30000, 0, 30.0), (1030000, 1000000, 30.0), (530000, 500000, 30.0)]),
    case("A10 bias exactly +15ms", &[15000, 515000, 1015000], &[0, 500000, 1000000], 3, 3, 15.0, 0.0, C, 1.0,
        &[(15000, 0, 15.0), (515000, 500000, 15.0), (1015000, 1000000, 15.0)]),
    case("A10b bias exactly -15ms", &[-15000, 485000, 985000], &[0, 500000, 1000000], 3, 3, 15.0, 0.0, C, 1.0,
        &[(-15000, 0, -15.0), (485000, 500000, -15.0), (985000, 1000000, -15.0)]),
    case("A10c bias +15.001ms", &[15001, 515001, 1015001], &[0, 500000, 1000000], 3, 3, 15.001, 0.0, D, 1.0,
        &[(15001, 0, 15.001), (515001, 500000, 15.001), (1015001, 1000000, 15.001)]),
    case("A10d bias -15.001ms", &[-15001, 484999, 984999], &[0, 500000, 1000000], 3, 3, 15.001, 0.0, R, 1.0,
        &[(-15001, 0, -15.001), (484999, 500000, -15.001), (984999, 1000000, -15.001)]),
    case("A11 percentile interpolation", &[-40000, 510000, 1035000, 1590000], &[0, 500000, 1000000, 1500000], 4, 4, 37.5, 51.25, D, 1.0,
        &[(-40000, 0, -40.0), (510000, 500000, 10.0), (1035000, 1000000, 35.0), (1590000, 1500000, 90.0)]),
    case("A11b single", &[12345], &[0], 1, 1, 12.345, 0.0, C, 1.0,
        &[(12345, 0, 12.345)]),
    case("A11c two", &[10000, 520000], &[0, 500000], 2, 2, 15.0, 5.0, C, 1.0,
        &[(10000, 0, 10.0), (520000, 500000, 20.0)]),
    case("A12 int max onset", &[9223372036854775807], &[-1], 0, 1, 0.0, 0.0, C, 0.0, &[]),
    case("A12b int min onset", &[-9223372036854775808], &[1], 0, 1, 0.0, 0.0, C, 0.0, &[]),
    case("A12c wraps to small", &[-9223372036854775808], &[9223372036854775807], 1, 1, 0.001, 0.0, C, 1.0,
        &[(-9223372036854775808, 9223372036854775807, 0.001)]),
    case_cfg((50.0, 5.0),
        case("A13 custom window 50ms bias 5ms", &[30000, 520000, 1070000, 1590000], &[0, 500000, 1000000, 1500000], 2, 4, 25.0, 5.0, D, 0.5,
            &[(30000, 0, 30.0), (520000, 500000, 20.0)])),
    case_cfg((0.0, 15.0),
        case("A13b window 0", &[0, 1], &[0, 1], 2, 2, 0.0, 0.0, C, 1.0,
            &[(0, 0, 0.0), (1, 1, 0.0)])),
    case("A14 duplicate onsets", &[10000, 10000, 10000], &[0, 0, 0], 3, 3, 10.0, 0.0, C, 1.0,
        &[(10000, 0, 10.0), (10000, 0, 10.0), (10000, 0, 10.0)]),
    case("A15 negative beats", &[-980000, -520000], &[-1000000, -500000], 2, 2, 20.0, 20.0, C, 1.0,
        &[(-980000, -1000000, 20.0), (-520000, -500000, -20.0)]),
    // Dart oracle (gate_aligner_ek.dart): geçersiz pencere. NaN → `best_abs > NaN` hep false:
    // en yakın onset pencere ne kadar uzak olursa olsun eşleşir; ∞ aynı; negatif → hiç eşleşmez.
    case_cfg((f64::NAN, 15.0),
        case("N1 window NaN far onset", &[500000], &[0], 1, 1, 500.0, 0.0, D, 1.0,
            &[(500000, 0, 500.0)])),
    case_cfg((f64::NAN, 15.0),
        case("N2 window NaN two onsets", &[200000, 0], &[0, 600000], 2, 2, 200.0, 200.0, R, 1.0,
            &[(0, 0, 0.0), (200000, 600000, -400.0)])),
    case_cfg((f64::INFINITY, 15.0),
        case("N3 window inf", &[9000000], &[0], 1, 1, 9000.0, 0.0, D, 1.0,
            &[(9000000, 0, 9000.0)])),
    case_cfg((-1.0, 15.0),
        case("N4 window negative", &[0], &[0], 0, 1, 0.0, 0.0, C, 0.0, &[])),
];

fn aligner(cfg: Option<(f64, f64)>) -> MetronomeAligner {
    match cfg {
        None => MetronomeAligner::default(),
        Some((w, b)) => MetronomeAligner::new(AlignerConfig {
            match_window_ms: w,
            bias_threshold_ms: b,
        }),
    }
}

/// Çift karşılaştırması BİT düzeyinde (−0.0 ≠ +0.0).
fn same(name: &str, what: &str, got: f64, want: f64) {
    assert_eq!(
        got.to_bits(),
        want.to_bits(),
        "{name}: {what} {got} vs {want}"
    );
}

fn check_report(name: &str, r: &dsp::aligner::TimingReport, c: &Case) {
    assert_eq!(r.matched_beats, c.matched, "{name}: matched");
    assert_eq!(r.total_beats, c.total, "{name}: total");
    same(name, "median", r.median_ms, c.median);
    same(name, "spread", r.spread_ms, c.spread);
    assert_eq!(r.bias, c.bias, "{name}: bias");
    same(name, "coverage", r.coverage(), c.coverage);
    assert_eq!(r.deviations.len(), c.devs.len(), "{name}: deviation count");
    for (i, (d, w)) in r.deviations.iter().zip(c.devs).enumerate() {
        assert_eq!(d.onset_t_us, w.0, "{name}: dev[{i}] onset");
        assert_eq!(d.beat_t_us, w.1, "{name}: dev[{i}] beat");
        same(name, &format!("dev[{i}]"), d.deviation_ms, w.2);
    }
}

#[test]
fn aligner_matches_dart_on_scenarios() {
    for c in CASES {
        let r = aligner(c.cfg).align(c.onsets, c.beats);
        check_report(c.name, &r, c);
    }
    assert_eq!(CASES.len(), 31);
}

/// 50 vuruş × LCG sapması (±100 ms), her yedide bir onset atlanır: Dart özeti ile TAM eşit.
#[test]
fn aligner_matches_dart_on_lcg_series() {
    let mut s: i64 = 987_654_321;
    let mut beats = Vec::new();
    let mut onsets = Vec::new();
    for i in 0..50_i64 {
        let beat = i * 500_000;
        beats.push(beat);
        s = (s * 1_103_515_245 + 12345) & 0x7fff_ffff;
        let jitter = (s % 200_001) - 100_000;
        if s % 7 == 0 {
            continue;
        }
        onsets.push(beat + jitter);
    }
    assert_eq!((onsets.len(), beats.len()), (45, 50));
    let r = MetronomeAligner::default().align(&onsets, &beats);
    assert_eq!((r.matched_beats, r.total_beats), (45, 50));
    same("L", "median", r.median_ms, 51.536);
    same("L", "spread", r.spread_ms, 102.265);
    assert_eq!(r.bias, TimingBias::Centred);
    same("L", "coverage", r.coverage(), 0.9);
    let d = &r.deviations;
    let want: [(usize, Dev); 5] = [
        (0, (-14852, 0, -14.852)),
        (1, (478_174, 500_000, -21.826)),
        (2, (1_040_775, 1_000_000, 40.775)),
        (43, (23_967_512, 24_000_000, -32.488)),
        (44, (24_487_807, 24_500_000, -12.193)),
    ];
    for (i, w) in want {
        assert_eq!((d[i].onset_t_us, d[i].beat_t_us), (w.0, w.1), "L dev[{i}]");
        same("L", &format!("dev[{i}]"), d[i].deviation_ms, w.2);
    }
}

#[test]
fn aligner_config_defaults() {
    let c = AlignerConfig::default();
    assert_eq!(c.match_window_ms, 150.0);
    assert_eq!(c.bias_threshold_ms, 15.0);
}

proptest! {
    /// Hiçbir girdide panik yok; eşleşme invariantları (Dart tanımından).
    #[test]
    fn aligner_invariants_hold(
        onsets in proptest::collection::vec(any::<i64>(), 0..40),
        beats in proptest::collection::vec(any::<i64>(), 0..40),
    ) {
        let r = MetronomeAligner::default().align(&onsets, &beats);
        prop_assert_eq!(r.total_beats, beats.len());
        prop_assert_eq!(r.matched_beats, r.deviations.len());
        prop_assert!(r.matched_beats <= beats.len().min(onsets.len()));
        prop_assert!((0.0..=1.0).contains(&r.coverage()));
        for d in &r.deviations {
            prop_assert!(d.deviation_ms.abs() <= 150.0);
        }
        if r.matched_beats == 0 {
            prop_assert_eq!(r.median_ms, 0.0);
            prop_assert_eq!(r.spread_ms, 0.0);
            prop_assert_eq!(r.bias, TimingBias::Centred);
        }
    }

    /// Yakın aralıkta (taşma yok): her onset en fazla bir kez kullanılır; medyan ≥ 0.
    #[test]
    fn aligner_uses_each_onset_at_most_once(
        onsets in proptest::collection::vec(-5_000_000i64..5_000_000, 0..30),
        beats in proptest::collection::vec(-5_000_000i64..5_000_000, 0..30),
    ) {
        let r = MetronomeAligner::default().align(&onsets, &beats);
        let mut pool = onsets.clone();
        for d in &r.deviations {
            let pos = pool.iter().position(|&t| t == d.onset_t_us);
            prop_assert!(pos.is_some(), "onset {} fazla kullanıldı", d.onset_t_us);
            pool.swap_remove(pos.unwrap());
        }
        prop_assert!(r.median_ms >= 0.0);
        // Başlıca tanım: sapma = (onset − vuruş) / 1000 (bit düzeyinde).
        for d in &r.deviations {
            prop_assert_eq!(d.deviation_ms.to_bits(), (((d.onset_t_us - d.beat_t_us) as f64) / 1000.0).to_bits());
        }
    }
}
