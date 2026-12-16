//! `rhythm/metronome_aligner.dart`'ın BİREBİR portu (OST-064 R2 PR-3).
//!
//! Algılanan onset'leri beklenen vuruş zamanlarına eşler. Dart yalnız `Onset.tUs` kullanır;
//! `align` onset zamanlarını `&[i64]` (µs) alır, `align_onsets` (R3-3) `Onset` dilimini kabul eder.
//! Dart `int` çıkarması VM'de sarar → `wrapping_sub`; sapma `(onset − vuruş) / 1000.0`.
//! Hata türü yok (Dart fırlatmaz); libm çağrısı yok (yalnız çıkarma, bölme, çarpma, `floor`).

use super::onset::Onset;

/// Notanın vuruşa göre nasıl oturduğu.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TimingDeviation {
    pub onset_t_us: i64,
    pub beat_t_us: i64,
    /// Negatif = erken (acele), pozitif = geç (sürükleme).
    pub deviation_ms: f64,
}

/// Süre eğilimi.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TimingBias {
    Rushing,
    Dragging,
    Centred,
}

/// Bir tekrarın zamanlama özeti.
#[derive(Debug, Clone, PartialEq)]
pub struct TimingReport {
    pub deviations: Vec<TimingDeviation>,
    pub matched_beats: usize,
    pub total_beats: usize,
    /// Mutlak sapmanın medyanı.
    pub median_ms: f64,
    /// İşaretli sapmanın çeyrekler açıklığı (tutarlılık).
    pub spread_ms: f64,
    pub bias: TimingBias,
}

impl TimingReport {
    /// Eşleşen vuruş oranı (Dart `coverage`); vuruş yoksa 0.
    #[must_use]
    pub fn coverage(&self) -> f64 {
        if self.total_beats == 0 {
            0.0
        } else {
            self.matched_beats as f64 / self.total_beats as f64
        }
    }
}

/// Eşleştirici yapılandırması (Dart `MetronomeAligner` kurucusu).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct AlignerConfig {
    /// Hiçbir vuruşa bu kadardan yakın olmayan onset farklı bir olaydır (öksürük, sayfa çevirme).
    pub match_window_ms: f64,
    pub bias_threshold_ms: f64,
}

impl Default for AlignerConfig {
    fn default() -> Self {
        Self {
            match_window_ms: 150.0,
            bias_threshold_ms: 15.0,
        }
    }
}

/// Onset'leri beklenen vuruş zamanlarına eşler (Dart `MetronomeAligner`).
#[derive(Debug, Clone, Copy, Default)]
pub struct MetronomeAligner {
    config: AlignerConfig,
}

impl MetronomeAligner {
    #[must_use]
    pub fn new(config: AlignerConfig) -> Self {
        Self { config }
    }

    /// `OnsetDetector` çıktısını doğrudan hizalar (Dart `align(onsets: …)`): yalnız `t_us`
    /// kullanılır; `align` ile BİREBİR aynıdır (tek doğruluk kaynağı).
    #[must_use]
    pub fn align_onsets(&self, onsets: &[Onset], beat_times_us: &[i64]) -> TimingReport {
        let t_us: Vec<i64> = onsets.iter().map(|o| o.t_us).collect();
        self.align(&t_us, beat_times_us)
    }

    /// Her vuruş sırayla, henüz kullanılmamış en yakın onset'i alır (eşitlikte İLK onset).
    #[must_use]
    pub fn align(&self, onset_t_us: &[i64], beat_times_us: &[i64]) -> TimingReport {
        let mut deviations: Vec<TimingDeviation> = Vec::new();
        let mut used = vec![false; onset_t_us.len()];

        for &beat in beat_times_us {
            let mut best: Option<usize> = None;
            let mut best_abs = f64::INFINITY;
            for (i, (&t, &is_used)) in onset_t_us.iter().zip(used.iter()).enumerate() {
                if is_used {
                    continue;
                }
                let dev_ms = t.wrapping_sub(beat) as f64 / 1000.0;
                let abs_ms = dev_ms.abs();
                if abs_ms < best_abs {
                    best_abs = abs_ms;
                    best = Some(i);
                }
            }

            let Some(idx) = best else { continue };
            if best_abs > self.config.match_window_ms {
                continue;
            }
            let (Some(slot), Some(&onset)) = (used.get_mut(idx), onset_t_us.get(idx)) else {
                continue;
            };
            *slot = true;
            deviations.push(TimingDeviation {
                onset_t_us: onset,
                beat_t_us: beat,
                deviation_ms: onset.wrapping_sub(beat) as f64 / 1000.0,
            });
        }

        if deviations.is_empty() {
            return TimingReport {
                deviations: Vec::new(),
                matched_beats: 0,
                total_beats: beat_times_us.len(),
                median_ms: 0.0,
                spread_ms: 0.0,
                bias: TimingBias::Centred,
            };
        }

        let mut abs: Vec<f64> = deviations.iter().map(|d| d.deviation_ms.abs()).collect();
        let mut signed: Vec<f64> = deviations.iter().map(|d| d.deviation_ms).collect();
        abs.sort_by(f64::total_cmp);
        signed.sort_by(f64::total_cmp);
        let median_signed = percentile(&signed, 0.5);
        let bias_ms = self.config.bias_threshold_ms;

        TimingReport {
            matched_beats: deviations.len(),
            total_beats: beat_times_us.len(),
            median_ms: percentile(&abs, 0.5),
            spread_ms: percentile(&signed, 0.75) - percentile(&signed, 0.25),
            bias: if median_signed < -bias_ms {
                TimingBias::Rushing
            } else if median_signed > bias_ms {
                TimingBias::Dragging
            } else {
                TimingBias::Centred
            },
            deviations,
        }
    }
}

/// Doğrusal ara değerli yüzdelik (Dart `_percentile`): `sorted` artan sıralı olmalı.
fn percentile(sorted: &[f64], p: f64) -> f64 {
    if sorted.is_empty() {
        return 0.0;
    }
    let idx = (sorted.len() - 1) as f64 * p;
    let lo = idx.floor();
    let lo_i = lo as usize;
    let hi_i = (lo_i + 1).min(sorted.len() - 1);
    let (Some(&a), Some(&b)) = (sorted.get(lo_i), sorted.get(hi_i)) else {
        return 0.0;
    };
    a + (b - a) * (idx - lo)
}
