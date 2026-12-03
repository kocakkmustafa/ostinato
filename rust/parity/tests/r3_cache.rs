//! R3-2 (OST-065): Dart `OnsetFrameCache` + `absoluteStartSample` yolu ↔ Rust `dsp::onset`
//! BİREBİR port eşitliği (KIRMIZI → YEŞİL geçmişi PR gövdesinde).
//!
//! Oracle: `golden/manifest.json` → `onset.sliding` / `onset.cache` (kaydırmalı arabellek: 0,8 s
//! pencere, 0,2 s adım, 48 kHz akış) ve `onset.detect` içindeki R3-2 satırları. Eşitlik ölçütü
//! (plan-r3.md §4): her penceredeki onset `t_us` ve SAYI TAM eşit, `strength` ≤ 1e-9; önbellekli
//! sonuç önbelleksizle BİT eşit; `hits`/`misses` sayaçları TAM eşit.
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

use std::path::{Path, PathBuf};

use dsp::onset::{Onset, OnsetConfig, OnsetDetector, OnsetFrameCache};
use ostinato_parity::golden::sha256_hex;
use proptest::prelude::*;
use serde_json::Value;

/// `onset.strength` tolerans satırı (plan §9-3; R3-1 ile aynı).
const STRENGTH_ABS: f64 = 1e-9;

fn golden_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("golden")
}

fn manifest_onset() -> Value {
    let text = std::fs::read_to_string(golden_dir().join("manifest.json")).unwrap();
    let mut m: Value = serde_json::from_str(&text).unwrap();
    m["onset"].take()
}

/// i16 nicemli dosya girdisi (`stream-48k`); sha256File ve sha256F64 DOĞRULANIR.
fn stream_48k(onset: &Value) -> (i64, Vec<f64>) {
    let spec = onset["inputs"]
        .as_array()
        .unwrap()
        .iter()
        .find(|s| s["id"] == "stream-48k")
        .unwrap();
    let bytes = std::fs::read(golden_dir().join(spec["file"].as_str().unwrap())).unwrap();
    assert_eq!(sha256_hex(&bytes), spec["sha256File"].as_str().unwrap());
    let (pairs, _) = bytes.as_chunks::<2>();
    let x: Vec<f64> = pairs
        .iter()
        .map(|c| f64::from(i16::from_le_bytes(*c)) / 32768.0)
        .collect();
    let mut f64_bytes = Vec::with_capacity(x.len() * 8);
    for v in &x {
        f64_bytes.extend_from_slice(&v.to_le_bytes());
    }
    assert_eq!(sha256_hex(&f64_bytes), spec["sha256F64"].as_str().unwrap());
    (spec["sampleRate"].as_i64().unwrap(), x)
}

fn config_of(v: &Value) -> OnsetConfig {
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

fn assert_bits_equal(a: &[Onset], b: &[Onset], what: &str) {
    assert_eq!(a.len(), b.len(), "{what}: sayı");
    for (i, (p, q)) in a.iter().zip(b).enumerate() {
        assert_eq!(p.t_us, q.t_us, "{what}: onset {i} t_us");
        assert_eq!(
            p.strength.to_bits(),
            q.strength.to_bits(),
            "{what}: onset {i} strength BİT eşit olmalı"
        );
    }
}

fn assert_matches_oracle(got: &[Onset], want: &Value, what: &str) {
    let want = want.as_array().unwrap();
    assert_eq!(got.len(), want.len(), "{what}: onset sayısı (Rust {got:?})");
    for (i, (g, w)) in got.iter().zip(want).enumerate() {
        assert_eq!(g.t_us, w[0].as_i64().unwrap(), "{what}: onset {i} t_us");
        let diff = (g.strength - w[1].as_f64().unwrap()).abs();
        assert!(
            diff <= STRENGTH_ABS,
            "{what}: onset {i} strength Δ={diff:e}"
        );
    }
}

/// Dart `_slide`: `t = buffer; t ≤ len; t += step` pencereleri, `absoluteStartSample = t - buffer`.
fn slide(
    x: &[f64],
    sr: i64,
    buffer: usize,
    step: usize,
    detector: &dyn Fn(usize) -> OnsetDetector,
    mut cache: Option<&mut OnsetFrameCache>,
) -> Vec<Vec<Onset>> {
    let mut out = Vec::new();
    let (mut t, mut w) = (buffer, 0_usize);
    while t <= x.len() {
        let a = t - buffer;
        let window = &x[a..t];
        let d = detector(w);
        let r = match cache.as_deref_mut() {
            Some(c) => d.detect_with_cache(window, sr, 0, Some(a as i64), c),
            None => d.detect(window, sr, 0, Some(a as i64)),
        };
        out.push(r.unwrap());
        t += step;
        w += 1;
    }
    out
}

fn det0(_: usize) -> OnsetDetector {
    OnsetDetector::default()
}

/// Dart `cacheCase('param-change', …, (w) => w.isEven ? det0 : OnsetDetector(bandCount: 12))`.
fn det_param_change(w: usize) -> OnsetDetector {
    if w.is_multiple_of(2) {
        OnsetDetector::default()
    } else {
        OnsetDetector::new(OnsetConfig {
            band_count: 12,
            ..OnsetConfig::default()
        })
    }
}

// ───────────────────────── oracle: kaydırmalı arabellek ─────────────────────────

#[test]
fn sliding_buffer_matches_dart_and_cached_equals_uncached_bit_for_bit() {
    let onset = manifest_onset();
    let (sr, x) = stream_48k(&onset);
    let row = &onset["sliding"][0];
    let (buffer, step) = (
        row["bufferSamples"].as_u64().unwrap() as usize,
        row["stepSamples"].as_u64().unwrap() as usize,
    );
    assert_eq!(config_of(&row["config"]), OnsetConfig::default());
    let plain = slide(&x, sr, buffer, step, &det0, None);
    let mut cache = OnsetFrameCache::default();
    let cached = slide(&x, sr, buffer, step, &det0, Some(&mut cache));
    let windows = row["windows"].as_array().unwrap();
    assert_eq!(plain.len(), windows.len());
    for (w, (p, c)) in plain.iter().zip(&cached).enumerate() {
        assert_matches_oracle(p, &windows[w]["onsets"], &format!("sliding pencere {w}"));
        assert_bits_equal(
            p,
            c,
            &format!("sliding pencere {w}: önbellekli ≡ önbelleksiz"),
        );
    }
    assert!(row["cachedEqualsPlain"].as_bool().unwrap());
    assert_eq!(cache.hits(), row["hits"].as_u64().unwrap(), "hits");
    assert_eq!(cache.misses(), row["misses"].as_u64().unwrap(), "misses");
    assert!(
        cache.hits() > cache.misses(),
        "E43 amacı: isabet > ıskalama"
    );
}

#[test]
fn cache_variants_match_dart_including_eviction_and_parameter_change() {
    let onset = manifest_onset();
    let (sr, x) = stream_48k(&onset);
    let rows = onset["cache"].as_array().unwrap();
    assert!(rows.len() >= 3);
    for row in rows {
        let variant = row["variant"].as_str().unwrap();
        let (buffer, step) = (
            row["bufferSamples"].as_u64().unwrap() as usize,
            row["stepSamples"].as_u64().unwrap() as usize,
        );
        let detector: &dyn Fn(usize) -> OnsetDetector = if variant == "param-change" {
            &det_param_change
        } else {
            &det0
        };
        let plain = slide(&x, sr, buffer, step, detector, None);
        let mut cache = OnsetFrameCache::new(row["maxFrames"].as_i64().unwrap());
        let cached = slide(&x, sr, buffer, step, detector, Some(&mut cache));
        let windows = row["windows"].as_array().unwrap();
        assert_eq!(cached.len(), windows.len(), "{variant}");
        for (w, (p, c)) in plain.iter().zip(&cached).enumerate() {
            assert_matches_oracle(c, &windows[w]["onsets"], &format!("{variant} pencere {w}"));
            assert_bits_equal(
                p,
                c,
                &format!("{variant} pencere {w}: önbellekli ≡ önbelleksiz"),
            );
        }
        assert!(row["cachedEqualsPlain"].as_bool().unwrap(), "{variant}");
        assert_eq!(
            cache.hits(),
            row["hits"].as_u64().unwrap(),
            "{variant}: hits"
        );
        assert_eq!(
            cache.misses(),
            row["misses"].as_u64().unwrap(),
            "{variant}: misses"
        );
        let max = row["maxFrames"].as_i64().unwrap();
        assert!(
            (cache.len() as i64) <= max.max(0).max(1),
            "{variant}: önbellek sınırı {} > {max}",
            cache.len()
        );
    }
}

// ───────────────────────── önbellek davranışı ─────────────────────────

/// Dart `detect`: önbellek YALNIZ `absoluteStartSample` verilmişse kullanılır
/// (`absoluteStartSample == null ? null : cache`) → yoksa sayaçlar ve içerik değişmez.
#[test]
fn cache_is_ignored_without_absolute_start_sample() {
    let onset = manifest_onset();
    let (sr, x) = stream_48k(&onset);
    let window = &x[..38_400];
    let d = OnsetDetector::default();
    let mut cache = OnsetFrameCache::default();
    let with = d
        .detect_with_cache(window, sr, 7, None, &mut cache)
        .unwrap();
    let without = d.detect(window, sr, 7, None).unwrap();
    assert_bits_equal(&with, &without, "abs yok");
    assert_eq!((cache.hits(), cache.misses(), cache.len()), (0, 0, 0));
}

#[test]
fn clear_resets_frames_and_counters_and_a_repeat_call_is_all_hits() {
    let onset = manifest_onset();
    let (sr, x) = stream_48k(&onset);
    let window = &x[9_600..9_600 + 38_400];
    let d = OnsetDetector::default();
    let mut cache = OnsetFrameCache::default();
    let first = d
        .detect_with_cache(window, sr, 0, Some(9_600), &mut cache)
        .unwrap();
    let (h1, m1) = (cache.hits(), cache.misses());
    assert_eq!(h1, 0);
    assert!(m1 > 100 && cache.len() as u64 == m1);
    // Aynı pencere yeniden: her kare isabet, ıskalama artmaz.
    let again = d
        .detect_with_cache(window, sr, 0, Some(9_600), &mut cache)
        .unwrap();
    assert_bits_equal(&first, &again, "tekrar");
    assert_eq!((cache.hits(), cache.misses()), (m1, m1));
    cache.clear();
    assert_eq!((cache.hits(), cache.misses(), cache.len()), (0, 0, 0));
}

/// Dart `_check`: ses hızı, pencere, adım ya da bant sayısı değişirse önbellek TEMİZLENİR
/// (isabet 0); `delta`/`medianWindow` gibi kare değerini etkilemeyen ayar değişimi temizlemez.
#[test]
fn cache_is_cleared_only_when_frame_defining_parameters_change() {
    let onset = manifest_onset();
    let (sr, x) = stream_48k(&onset);
    let window = &x[..38_400];
    let mut cache = OnsetFrameCache::default();
    let base = OnsetDetector::default();
    base.detect_with_cache(window, sr, 0, Some(0), &mut cache)
        .unwrap();
    let misses = cache.misses();
    // Yalnız eşik ayarı değişti → kareler yeniden kullanılır.
    let delta = OnsetDetector::new(OnsetConfig {
        delta_above_median: 0.2,
        median_window: 5,
        ..OnsetConfig::default()
    });
    delta
        .detect_with_cache(window, sr, 0, Some(0), &mut cache)
        .unwrap();
    assert_eq!(cache.misses(), misses, "eşik ayarı önbelleği temizlememeli");
    assert_eq!(cache.hits(), misses);
    // Bant sayısı / pencere / adım değişti → temizlenir, ardından aynı kare sayısı ıskalanır.
    for cfg in [
        OnsetConfig {
            band_count: 12,
            ..OnsetConfig::default()
        },
        OnsetConfig {
            frame_ms: 23.0,
            ..OnsetConfig::default()
        },
        OnsetConfig {
            hop_ms: 3.0,
            ..OnsetConfig::default()
        },
    ] {
        let mut c = OnsetFrameCache::default();
        base.detect_with_cache(window, sr, 0, Some(0), &mut c)
            .unwrap();
        let before = c.misses();
        OnsetDetector::new(cfg)
            .detect_with_cache(window, sr, 0, Some(0), &mut c)
            .unwrap();
        assert_eq!(c.hits(), 0, "{cfg:?}: temizlenmeli (isabet 0)");
        assert!(c.misses() > before, "{cfg:?}");
    }
    // Ses hızı değişti.
    let mut c = OnsetFrameCache::default();
    base.detect_with_cache(window, sr, 0, Some(0), &mut c)
        .unwrap();
    base.detect_with_cache(&x[..20_000], 44_100, 0, Some(0), &mut c)
        .unwrap();
    assert_eq!(c.hits(), 0, "ses hızı değişince temizlenmeli");

    // Dart `_check` döngüden ÖNCE çağrılır: kare SIĞMASA da parametre değişimi önbelleği
    // temizler (sayaçlar korunur).
    let mut c = OnsetFrameCache::default();
    base.detect_with_cache(window, sr, 0, Some(0), &mut c)
        .unwrap();
    let (h, m) = (c.hits(), c.misses());
    assert!(!c.is_empty());
    base.detect_with_cache(&x[..100], 44_100, 0, Some(0), &mut c)
        .unwrap();
    assert_eq!(c.len(), 0, "kare sığmasa da _check temizlemeli");
    assert_eq!((c.hits(), c.misses()), (h, m), "sayaçlar korunur");

    // Dart `_check` `minAnalysisHz`/`maxAnalysisHz`'i İZLEMEZ: bant kenarları bunlara bağlı
    // olduğu hâlde bayat kareler yeniden kullanılır. Dart davranışı OLDUĞU GİBİ taşınır (biri
    // "düzeltirse" eşitlik bozulur); bu test o kararı sabitler.
    let mut c = OnsetFrameCache::default();
    base.detect_with_cache(window, sr, 0, Some(0), &mut c)
        .unwrap();
    let m = c.misses();
    OnsetDetector::new(OnsetConfig {
        min_analysis_hz: 50.0,
        max_analysis_hz: 3000.0,
        ..OnsetConfig::default()
    })
    .detect_with_cache(window, sr, 0, Some(0), &mut c)
    .unwrap();
    assert_eq!((c.hits(), c.misses()), (m, m), "min/maxHz izlenmez (Dart)");
}

/// Çıkarma: yalnız `_put`ta, `key - maxFrames` ve altı silinir (`k <= cut`); `max_frames ≤ 0`
/// kendi eklediği kareyi de siler. Sonuç her durumda önbelleksizle aynı kalır.
#[test]
fn eviction_bounds_the_cache_and_never_changes_results() {
    let onset = manifest_onset();
    let (sr, x) = stream_48k(&onset);
    let window = &x[..38_400];
    let d = OnsetDetector::default();
    let plain = d.detect(window, sr, 0, Some(0)).unwrap();
    for max in [-3_i64, 0, 1, 2, 16, 1024] {
        let mut c = OnsetFrameCache::new(max);
        let got = d.detect_with_cache(window, sr, 0, Some(0), &mut c).unwrap();
        assert_bits_equal(&plain, &got, &format!("max_frames={max}"));
        // Tek pencere, anahtarlar artan: `max ≤ 0` HER eklemede kendi karesini de siler (len 0);
        // `max ≥ 1` iken `key - max` ve altı silindiğinden en çok `max` kare kalır.
        if max <= 0 {
            assert_eq!(c.len(), 0, "max_frames={max}: kendi karesini de silmeli");
        } else {
            assert!(
                (c.len() as i64) <= max,
                "max_frames={max}: {} kare",
                c.len()
            );
        }
    }
}

// ───────────────────────── R3-2 altın satırları (Dart'tan üretilir) ─────────────────────────

fn detect_row<'a>(onset: &'a Value, input: &str, variant: &str) -> &'a Value {
    onset["detect"]
        .as_array()
        .unwrap()
        .iter()
        .find(|r| r["input"] == input && r["variant"] == variant)
        .unwrap_or_else(|| panic!("altın satır yok: {input}/{variant} (exporter R3-2)"))
}

/// `round` yarı-eşitliği: 48 kHz'de ofset ≡ 3 (mod 6) ise `merkez·1e6/sr` TAM `.5` düşer
/// (merkez = ofset + i·288 + 1104 ≡ 3 mod 6 ⇒ merkez·125/6 = k + ½). Dart `round` yarıyı
/// sıfırdan UZAĞA yuvarlar; `round_ties_even` bir µs aşağı düşerdi. Satırların gerçekten
/// yarı-eşitlik içerdiği oracle zamanlarından yeniden kurularak doğrulanır. Bu test Rust'ı
/// ÇAĞIRMAZ (altın satırın anlamını sabitler); Rust ≡ Dart karşılaştırmasını `r3_onset.rs`
/// `detect_matches_every_dart_oracle_case_with_exact_times` manifestteki TÜM detect satırlarında
/// (bu 4 satır dahil) yapar. `abs-neg9` yarı-eşitlikleri tek µs (…187,5) düştüğü için
/// `round_ties_even` ile aynı sonucu verir; ayrımı yalnız `abs-neg3` (…062,5 → 063) yapar.
#[test]
fn round_half_ties_are_in_the_golden_and_round_away_from_zero() {
    let onset = manifest_onset();
    for variant in ["abs-neg3", "abs-neg9"] {
        let row = detect_row(&onset, "burst-48000", variant);
        let onsets = row["onsets"].as_array().unwrap();
        assert!(onsets.len() >= 3, "{variant}: anlamlı onset yok");
        for o in onsets {
            let t = o[0].as_i64().unwrap();
            // merkez örnek: t = round(c·1e6/48000) ⇒ c = round(t·0.048) (tek anlamlı).
            let c = ((t as f64) * 0.048).round() as i64;
            let exact_num = c * 1_000_000;
            assert_eq!(
                exact_num % 48_000,
                24_000,
                "{variant}: t={t} merkez={c} yarı-eşitlik DEĞİL"
            );
            assert_eq!(
                t,
                (exact_num + 24_000) / 48_000,
                "{variant}: sıfırdan uzağa yuvarlama"
            );
        }
    }
}

/// Refrakter sınırı: `tUs - lastTUs < minIntervalUs`. `minIntervalUs` = iki onset arası TAM
/// fark iken ikincisi KALIR (`g < g` yanlış); `g + 1` iken DÜŞER. Dart `<` yerine `<=`
/// yazılsaydı ilk satır farklı çıkardı.
#[test]
fn refractory_boundary_rows_pin_strict_less_than() {
    let onset = manifest_onset();
    let base = detect_row(&onset, "burst-48000", "default");
    let times: Vec<i64> = base["onsets"]
        .as_array()
        .unwrap()
        .iter()
        .map(|o| o[0].as_i64().unwrap())
        .collect();
    assert!(times.len() >= 2);
    let gap = times[1] - times[0];
    let eq = detect_row(&onset, "burst-48000", "interval-eq");
    let over = detect_row(&onset, "burst-48000", "interval-eq+1");
    assert_eq!(config_of(&eq["config"]).min_interval_us, gap);
    assert_eq!(config_of(&over["config"]).min_interval_us, gap + 1);
    let eq_times: Vec<i64> = eq["onsets"]
        .as_array()
        .unwrap()
        .iter()
        .map(|o| o[0].as_i64().unwrap())
        .collect();
    let over_times: Vec<i64> = over["onsets"]
        .as_array()
        .unwrap()
        .iter()
        .map(|o| o[0].as_i64().unwrap())
        .collect();
    assert!(eq_times.contains(&times[1]), "g < g yanlış → ikinci KALIR");
    assert!(
        !over_times.contains(&times[1]),
        "g < g+1 doğru → ikinci DÜŞER"
    );
}

// ───────────────────────── proptest ─────────────────────────

proptest! {
    #![proptest_config(ProptestConfig::with_cases(32))]

    /// Önbellekli ≡ önbelleksiz (BİT), akışa sabit ızgarada (NEGATİF `absoluteStartSample`
    /// dahil), her çıkarma sınırında ve rastgele pencere/adım değerlerinde. NOT: `len ≤ max`
    /// değişmezi burada YOKTUR — Dart'ta da pencere önbellekten geniş ve adım küçükse eski
    /// anahtarlar yeniden eklenirken `len > max` kalabilir (çıkarma yalnız `k <= key - max`).
    #[test]
    fn cached_equals_uncached_for_random_sliding_windows(
        x in proptest::collection::vec(-1.0_f64..1.0, 4500..9000),
        buffer in 2500_usize..4000,
        step in 100_usize..1500,
        max in -2_i64..40,
        abs0 in -50_000_i64..50_000,
        sr in prop::sample::select(vec![8000_i64, 16_000, 22_050, 44_100, 48_000]),
    ) {
        let d = OnsetDetector::default();
        let mut cache = OnsetFrameCache::new(max);
        let mut t = buffer;
        while t <= x.len() {
            let a = t - buffer;
            let abs = abs0 + a as i64;
            let window = &x[a..t];
            let plain = d.detect(window, sr, 5, Some(abs)).unwrap();
            let cached = d
                .detect_with_cache(window, sr, 5, Some(abs), &mut cache)
                .unwrap();
            prop_assert_eq!(plain.len(), cached.len());
            for (p, q) in plain.iter().zip(&cached) {
                prop_assert_eq!(p.t_us, q.t_us);
                prop_assert_eq!(p.strength.to_bits(), q.strength.to_bits());
            }
            t += step;
        }
    }
}
