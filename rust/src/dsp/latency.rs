//! Hoparlör → oda → mikrofon gecikmesi (OST-067 R5, O2-138). Dart kaynakları:
//! `packages/ostinato_audio/lib/src/rhythm/latency_estimator.dart` ve
//! `lib/app/practice/setup/latency_calibration.dart`.
//!
//! Sonuç ortanca gecikme ile en büyük eksi en küçük farktır (örnek; yol sonucunda µs). Ölçümün saati
//! ve saklanması çağıranındır. Dart'ın istisna fırlattığı girdiler [`DspError`] olur.

use std::cmp::Ordering;
use std::f64::consts::PI;

use super::attack_locator::dart_max;
use super::fft::{fft_convolve, DspError, MAX_LEN};

/// Bir tık dizisinin gecikmesi.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LatencyEstimate {
    pub latency_samples: i64,
    pub heard_clicks: usize,
    pub total_clicks: usize,
    /// En büyük eksi en küçük gecikme: büyükse yankı ya da değişen yol vardır.
    pub spread_samples: i64,
}

/// Bilinen tık dizisinden gidiş-dönüş gecikmesi (Dart `LoopbackLatencyEstimator`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct LoopbackLatencyEstimator {
    /// Bunun altındaki en iyi ilinti "duyulmadı" sayılır.
    pub min_correlation: f64,
    /// Doluysa: ham ilintisi pencere tepesinin bu payına ulaşan İLK gecikme (yankı yerine doğrudan
    /// ses); boşsa normalize en yüksek ilinti.
    pub first_arrival_ratio: Option<f64>,
}

impl Default for LoopbackLatencyEstimator {
    fn default() -> Self {
        Self {
            min_correlation: 0.3,
            first_arrival_ratio: None,
        }
    }
}

impl LoopbackLatencyEstimator {
    /// Ortanca gecikme; tıkların yarısından azı duyulduysa `None`.
    #[must_use]
    pub fn estimate(
        &self,
        recording: &[f64],
        template: &[f64],
        click_times: &[i64],
        max_lag_samples: i64,
    ) -> Option<LatencyEstimate> {
        let energy = template.iter().fold(0.0, |e, v| e + v * v);
        if template.is_empty() || click_times.is_empty() || energy <= 0.0 {
            return None;
        }
        let reversed: Vec<f64> = template.iter().rev().copied().collect();
        let mut lags: Vec<i64> = click_times
            .iter()
            .filter_map(|&c| self.click_lag(recording, &reversed, energy, c, max_lag_samples))
            .collect();
        if lags.len() * 2 < click_times.len() {
            return None;
        }
        lags.sort_unstable();
        Some(LatencyEstimate {
            latency_samples: *lags.get(lags.len() / 2)?,
            heard_clicks: lags.len(),
            total_clicks: click_times.len(),
            spread_samples: lags.last()? - lags.first()?,
        })
    }

    /// `click` tıkının gecikmesi; duyulmadıysa `None`.
    fn click_lag(
        &self,
        recording: &[f64],
        reversed: &[f64],
        energy: f64,
        click: i64,
        max_lag: i64,
    ) -> Option<i64> {
        let n = reversed.len();
        let a = click.max(0);
        let b = (recording.len() as i64).min(click.wrapping_add(max_lag).wrapping_add(n as i64));
        if b.wrapping_sub(a) < n as i64 {
            return None;
        }
        let seg = recording.get(a as usize..b as usize)?;
        // raw[i] = Σ seg[i + k] · template[k].
        let conv = fft_convolve(seg, reversed);
        let raw = conv.get(n - 1..seg.len())?;
        let mut prefix = Vec::with_capacity(seg.len() + 1);
        let mut sum = 0.0;
        prefix.push(sum);
        for v in seg {
            sum += v * v;
            prefix.push(sum);
        }
        let norm = |i: usize, r: f64| {
            let e = prefix.get(i + n).unwrap_or(&0.0) - prefix.get(i).unwrap_or(&0.0);
            if e <= 0.0 {
                0.0
            } else {
                r / (e * energy).sqrt()
            }
        };
        let (at, best) = match self.first_arrival_ratio {
            None => {
                let mut best = (None, -1.0);
                for (i, &r) in raw.iter().enumerate() {
                    let r = norm(i, r);
                    if r > best.1 {
                        best = (Some(i), r);
                    }
                }
                (best.0?, best.1)
            }
            Some(ratio) => {
                let top = raw.iter().fold(0.0, |m, &r| dart_max(m, r));
                if top.is_nan() || top <= 0.0 {
                    return None;
                }
                // `< pay` olmayan ilk yer (NaN pay da durdurur); tepe, bir tık boyu içindedir.
                let below = |r: &f64| r.partial_cmp(&(ratio * top)) == Some(Ordering::Less);
                let first = raw.iter().position(|r| !below(r))?;
                let mut best = (first, *raw.get(first)?);
                for (k, &r) in raw.iter().enumerate().skip(first + 1).take(n) {
                    if r > best.1 {
                        best = (k, r);
                    }
                }
                (best.0, norm(best.0, best.1))
            }
        };
        (best >= self.min_correlation).then(|| a.wrapping_add(at as i64).wrapping_sub(click))
    }

    /// Hann pencereli kısa ton (Dart `LoopbackLatencyEstimator.click`; varsayılanları 6000 Hz, 4 ms,
    /// tepe 0,5).
    ///
    /// # Errors
    /// Negatif, aşırı uzun ya da sonlu olmayan değer.
    pub fn click(sample_rate: i64, hz: f64, ms: f64, peak: f64) -> Result<Vec<f64>, DspError> {
        let rate = sample_rate as f64;
        let count = (ms * rate / 1000.0).round();
        let finite = hz.is_finite() && peak.is_finite();
        if !(finite && (0.0..=MAX_LEN as f64).contains(&count)) {
            return Err(DspError::BadConfig);
        }
        Ok((0..count as usize)
            .map(|i| {
                let i = i as f64;
                let w = 0.5 - 0.5 * (2.0 * PI * i / (count - 1.0)).cos();
                peak * w * (2.0 * PI * hz * i / rate).sin()
            })
            .collect())
    }
}

/// Kalibrasyonda çalınan tık sayısı ve hızı.
pub const CALIBRATION_CLICKS: u8 = 8;
pub const CALIBRATION_BPM: i64 = 100;
pub const CALIBRATION_FIRST_ARRIVAL_RATIO: f64 = 0.5;
/// Aranan en uzun gidiş-dönüş.
pub const CALIBRATION_MAX_LAG_MS: i64 = 500;
/// Kabul: 8 tıktan en az 6'sı duyulur ve gecikmeler birbirinden en çok 8 ms ayrılır.
pub const CALIBRATION_MIN_HEARD: usize = 6;
pub const CALIBRATION_MAX_SPREAD_MS: i64 = 8;

/// Kalibrasyon tık akışının vuruş başına karesi (Dart `calibrationFramesPerBeat`).
#[must_use]
pub fn calibration_frames_per_beat(sample_rate: i64) -> i64 {
    (sample_rate.wrapping_mul(60) as f64 / CALIBRATION_BPM as f64).round() as i64
}

/// Bir yolun ölçümü (Dart `RouteLatency`; ölçüm zamanını çağıran ekler).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RouteLatency {
    pub round_trip_us: i64,
    pub spread_us: i64,
    pub heard_clicks: usize,
    pub total_clicks: usize,
}

impl RouteLatency {
    /// Zaman çizgisinin, eklediği yerel çıkış gecikmesinin üstüne gereken düzeltme.
    #[must_use]
    pub fn latency_correction_us(&self, output_latency_us: i64) -> i64 {
        self.round_trip_us.wrapping_sub(output_latency_us)
    }
}

/// Kalibrasyonun sonucu.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LatencyCalibration {
    Measured(RouteLatency),
    /// Yeterli tık mikrofona ulaşmadı.
    NotHeard {
        heard_clicks: usize,
    },
    /// Tıklar duyuldu ama farklı gecikmelerle: sayı bir gecikme değildir.
    Unsteady {
        spread_us: i64,
    },
}

/// Kaydı okumak için gerekenler (Dart `CalibrationRecording`).
#[derive(Debug, Clone, Copy)]
pub struct CalibrationRecording<'a> {
    /// İlk örneği `start_us`te olan kesintisiz kayıt.
    pub samples: &'a [f64],
    pub sample_rate: i64,
    pub start_us: i64,
    /// Tık akışının 0. karesinin yakalama saati (çıkış gecikmesi eklenmemiş).
    pub anchor_us: i64,
    pub frames_per_beat: i64,
    pub clicks: u8,
}

impl CalibrationRecording<'_> {
    /// Her tıkın çıkış akışından ayrıldığı örnek.
    #[must_use]
    pub fn click_indices(&self) -> Vec<i64> {
        let ahead = self.anchor_us.wrapping_sub(self.start_us);
        let first = (ahead.wrapping_mul(self.sample_rate) as f64 / 1e6).round() as i64;
        (0..i64::from(self.clicks))
            .map(|k| first.wrapping_add(k.wrapping_mul(self.frames_per_beat)))
            .collect()
    }

    /// Son tıkın yankısının ulaşmış olacağı an.
    ///
    /// # Errors
    /// Hız sıfır ya da altıysa.
    pub fn end_us(&self) -> Result<i64, DspError> {
        let beats = (i64::from(self.clicks) - 1).wrapping_mul(self.frames_per_beat);
        let last = samples_to_us(beats, self.sample_rate)?;
        Ok(self
            .anchor_us
            .wrapping_add(last)
            .wrapping_add(CALIBRATION_MAX_LAG_MS * 1000 + 50_000))
    }
}

fn samples_to_us(samples: i64, sample_rate: i64) -> Result<i64, DspError> {
    if sample_rate <= 0 {
        return Err(DspError::BadSampleRate);
    }
    Ok((samples as f64 * 1e6 / sample_rate as f64).round() as i64)
}

/// Bir kaydın yol gecikmesi (Dart `estimateRouteLatency`).
///
/// # Errors
/// Hız sıfır ya da altıysa (Dart sıfırda "duyulmadı" der, negatifte fırlatır) ya da şablon
/// [`MAX_LEN`]'i aşacak kadar büyükse.
pub fn estimate_route_latency(r: &CalibrationRecording) -> Result<LatencyCalibration, DspError> {
    let rate = r.sample_rate;
    if rate <= 0 {
        return Err(DspError::BadSampleRate);
    }
    let template = LoopbackLatencyEstimator::click(rate, 6000.0, 4.0, 0.5)?;
    let indices = r.click_indices();
    if indices.first().is_none_or(|&i| i < 0) {
        return Ok(LatencyCalibration::NotHeard { heard_clicks: 0 });
    }
    let estimator = LoopbackLatencyEstimator {
        first_arrival_ratio: Some(CALIBRATION_FIRST_ARRIVAL_RATIO),
        ..LoopbackLatencyEstimator::default()
    };
    let max_lag = CALIBRATION_MAX_LAG_MS.wrapping_mul(rate) / 1000;
    let estimate = estimator.estimate(r.samples, &template, &indices, max_lag);
    let heard = estimate.map_or(0, |e| e.heard_clicks);
    let Some(e) = estimate.filter(|_| heard >= CALIBRATION_MIN_HEARD) else {
        return Ok(LatencyCalibration::NotHeard {
            heard_clicks: heard,
        });
    };
    let spread_us = samples_to_us(e.spread_samples, rate)?;
    if spread_us > CALIBRATION_MAX_SPREAD_MS * 1000 {
        return Ok(LatencyCalibration::Unsteady { spread_us });
    }
    Ok(LatencyCalibration::Measured(RouteLatency {
        round_trip_us: samples_to_us(e.latency_samples, rate)?,
        spread_us,
        heard_clicks: heard,
        total_clicks: e.total_clicks,
    }))
}
