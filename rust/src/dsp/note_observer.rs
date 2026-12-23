//! `pitch/guitar_pitch_observer.dart`'ın portu (OST-066 R4, O2-137); yalnız sonlu olmayan sınırlar farklıdır (hata).
//!
//! Gözlem için ek ret bekçisi: kırpılma, tek armonik aile dışındaki enerji ve zayıf temel
//! (kalın tellerde tek armonik kuralı). Akor sınıflandırıcısı DEĞİLDİR.
//!
//! Dart kendi Hann penceresi ve yürüyen döndürme çarpanlı FFT'sini kullanır; `fft.rs` farklı
//! toplama sırasıdır, bu yüzden buradaki dönüşüm ayrıca taşındı (sınır kararları aynı kalsın).

use std::f64::consts::PI;

use super::note_evaluator::{
    round_i64, NoteContext, NoteError, NoteObservationResult, SingleNoteConfig,
    SingleNoteEvaluator, SingleNoteReason,
};

/// Dart `GuitarObservationGuardConfig`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ObservationGuardConfig {
    pub max_residual_power_ratio: f64,
    pub min_fundamental_power_ratio: f64,
    pub clipping_peak: f64,
    pub max_clipped_fraction: f64,
    pub harmonic_tolerance_cents: f64,
    pub min_analysis_hz: f64,
    pub max_analysis_hz: f64,
    pub min_fft_samples: i64,
    /// Kalın tel kuralı: ikisi birlikte dolu ya da ikisi birlikte boş.
    pub low_string_max_midi: Option<i64>,
    pub low_string_min_odd_harmonic_power_ratio: Option<f64>,
}

/// Dart `GuitarPitchObserver`.
#[derive(Debug, Clone, Copy)]
pub struct PitchObserver {
    evaluator: SingleNoteEvaluator,
    guard: ObservationGuardConfig,
}

impl PitchObserver {
    /// # Errors
    /// Dart kurucusunun reddettiği yapılandırmada [`NoteError::BadConfig`].
    pub fn new(config: SingleNoteConfig, guard: ObservationGuardConfig) -> Result<Self, NoteError> {
        let evaluator = SingleNoteEvaluator::new(config)?;
        let g = &guard;
        // Dart yalnız ilk alanda sonluluk arar; öteki sınırlarda bazı sonsuz değerleri kabul eder,
        // bazılarında hata ya da yanlış etiket verir. Burada hepsi baştan reddedilir.
        let limits = [
            g.max_residual_power_ratio,
            g.min_fundamental_power_ratio,
            g.clipping_peak,
            g.max_clipped_fraction,
            g.harmonic_tolerance_cents,
            g.min_analysis_hz,
            g.max_analysis_hz,
        ];
        if limits.iter().any(|v| !v.is_finite())
            || g.max_residual_power_ratio <= 0.0
            || g.max_residual_power_ratio >= 1.0
            || g.min_fundamental_power_ratio <= 0.0
            || g.min_fundamental_power_ratio >= 1.0
            || g.clipping_peak <= 0.0
            || g.clipping_peak > 1.0
            || g.max_clipped_fraction < 0.0
            || g.max_clipped_fraction >= 1.0
            || g.harmonic_tolerance_cents <= 0.0
            || g.min_analysis_hz <= 0.0
            || g.max_analysis_hz <= g.min_analysis_hz
            || g.min_fft_samples < 4096
        {
            return Err(NoteError::BadConfig);
        }
        let low = (
            g.low_string_max_midi,
            g.low_string_min_odd_harmonic_power_ratio,
        );
        let low_ok = match low {
            (None, None) => true,
            (Some(midi), Some(odd)) => (28..=64).contains(&midi) && odd > 0.0 && odd < 1.0,
            _ => false,
        };
        if !low_ok {
            return Err(NoteError::BadConfig);
        }
        Ok(Self { evaluator, guard })
    }

    /// Dart `observe` (koç konuşması bayrağı bu yolda yoktur; `ctx.coach_speaking` okunmaz).
    ///
    /// # Errors
    /// Alt katman hatası; geçersiz örnek hata değil, `InvalidSamples` sonucudur.
    pub fn observe(
        &self,
        samples: &[f64],
        ctx: &NoteContext,
    ) -> Result<NoteObservationResult, NoteError> {
        let g = &self.guard;
        if samples.iter().any(|s| !s.is_finite() || s.abs() > 1.0) {
            return Ok(NoteObservationResult::refused(
                SingleNoteReason::InvalidSamples,
                0,
                0,
            ));
        }
        let clipped = samples.iter().filter(|s| s.abs() >= g.clipping_peak);
        if clipped.count() as f64 > samples.len() as f64 * g.max_clipped_fraction {
            return Ok(NoteObservationResult::refused(
                SingleNoteReason::ClippedSignal,
                0,
                0,
            ));
        }
        let result = self.evaluator.observe(
            samples,
            &NoteContext {
                coach_speaking: false,
                ..*ctx
            },
        )?;
        let Some(value) = result.observation else {
            return Ok(result);
        };
        let one_family = harmonic_energy(samples, ctx.sample_rate, value.hz, g)?
            .is_some_and(|e| self.single_harmonic_family(&e, value.midi));
        if one_family {
            return Ok(result);
        }
        Ok(NoteObservationResult::refused(
            SingleNoteReason::MultipleSources,
            result.total_windows,
            result.reliable_windows,
        ))
    }

    fn single_harmonic_family(&self, energy: &HarmonicEnergy, midi: i64) -> bool {
        let g = &self.guard;
        if energy.residual > g.max_residual_power_ratio {
            return false;
        }
        if energy.fundamental >= g.min_fundamental_power_ratio {
            return true;
        }
        match (
            g.low_string_max_midi,
            g.low_string_min_odd_harmonic_power_ratio,
        ) {
            (Some(low_midi), Some(low_odd)) => midi <= low_midi && energy.odd_harmonics >= low_odd,
            _ => false,
        }
    }
}

/// Tek Hann/FFT penceresinde, gözlenen temelin çevresindeki güç payları.
struct HarmonicEnergy {
    fundamental: f64,
    residual: f64,
    odd_harmonics: f64,
}

/// Yürüyen çarpanlı radix-2 FFT (Dart `_harmonicEnergy` içindeki dönüşüm; `n` 2'nin kuvveti).
fn running_twiddle_fft(re: &mut [f64], im: &mut [f64]) {
    let n = re.len();
    let mut j = 0_usize;
    for i in 1..n {
        let mut bit = n >> 1;
        while j & bit != 0 {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        // Sanal kısım bu noktada hep sıfır (Dart da yalnız `re`yi yer değiştirir).
        if i < j {
            re.swap(i, j);
        }
    }
    let mut size = 2_usize;
    while size <= n {
        let angle = -2.0 * PI / size as f64;
        let (step_re, step_im) = (angle.cos(), angle.sin());
        for (block_re, block_im) in re.chunks_exact_mut(size).zip(im.chunks_exact_mut(size)) {
            let (a_re, b_re) = block_re.split_at_mut(size / 2);
            let (a_im, b_im) = block_im.split_at_mut(size / 2);
            let (mut wr, mut wi) = (1.0_f64, 0.0_f64);
            let upper = a_re.iter_mut().zip(a_im.iter_mut());
            let lower = b_re.iter_mut().zip(b_im.iter_mut());
            for ((ar, ai), (br, bi)) in upper.zip(lower) {
                let tr = *br * wr - *bi * wi;
                let ti = *br * wi + *bi * wr;
                *br = *ar - tr;
                *bi = *ai - ti;
                *ar += tr;
                *ai += ti;
                let next = wr * step_re - wi * step_im;
                wi = wr * step_im + wi * step_re;
                wr = next;
            }
        }
        size *= 2;
    }
}

fn harmonic_energy(
    samples: &[f64],
    rate: i64,
    fundamental: f64,
    guard: &ObservationGuardConfig,
) -> Result<Option<HarmonicEnergy>, NoteError> {
    let mut n = 1_usize;
    while n * 2 <= samples.len() {
        n *= 2;
    }
    if (n as i64) < guard.min_fft_samples {
        return Ok(None);
    }
    let mut re: Vec<f64> = samples
        .iter()
        .take(n)
        .enumerate()
        .map(|(i, s)| s * (0.5 - 0.5 * (2.0 * PI * i as f64 / (n - 1) as f64).cos()))
        .collect();
    let mut im = vec![0.0_f64; n];
    running_twiddle_fft(&mut re, &mut im);

    let hz_per_bin = rate as f64 / n as f64;
    let first = (guard.min_analysis_hz / hz_per_bin).ceil() as usize;
    let last = (guard.max_analysis_hz.min(rate as f64 / 2.0) / hz_per_bin).floor() as usize;
    let mut total = 0.0_f64;
    let mut residual = 0.0_f64;
    let mut fundamental_power = 0.0_f64;
    let mut odd_power = 0.0_f64;
    let bins = re
        .iter()
        .zip(&im)
        .enumerate()
        .take(last.saturating_add(1))
        .skip(first);
    for (bin, (r, i)) in bins {
        let power = r * r + i * i;
        total += power;
        let frequency = bin as f64 * hz_per_bin;
        let harmonic = round_i64(frequency / fundamental)?;
        let center = harmonic as f64 * fundamental;
        let tolerance = (2.0 * hz_per_bin)
            .max(center * (2.0_f64.powf(guard.harmonic_tolerance_cents / 1200.0) - 1.0));
        let near = (frequency - center).abs() <= tolerance;
        if harmonic == 1 && near {
            fundamental_power += power;
        }
        if near && harmonic % 2 != 0 && harmonic <= 7 {
            odd_power += power;
        }
        if harmonic < 1 || !near {
            residual += power;
        }
    }
    Ok((total > 0.0).then(|| HarmonicEnergy {
        fundamental: fundamental_power / total,
        residual: residual / total,
        odd_harmonics: odd_power / total,
    }))
}
