//! `packages/ostinato_audio/lib/src/pitch/precise_tuner.dart`'ın BİREBİR portu (OST-066 R4
//! dilim 1): ölçüm çekirdeği (f0 + yayılım + B + okumalar).
//!
//! İşlem sırası, yuvarlama ve çarp-topla sırası Dart ile aynıdır (Rust çarp-topla birleştirmez).
//! Dart'tan bilinçli sapmalar: istisna yerine [`TunerError`] döner (geçersiz ses hızı,
//! sonlu olmayan ara değer, algılayıcı hatası); dizinleme taşması panik değil hatadır.
//!
//! Bu dilimde YOK (sonraki dilim): `envelopePeakIndex` (E36–E38 taban çizgisi),
//! profil `copyWith` varyantları (çağıran alanları doğrudan kurar) ve `name` alanı
//! (hesaba girmez).

use std::f64::consts::{LN_10, LN_2};

use super::attack_locator::{dart_max, AttackLocator};
use super::fft::{blackman_harris, magnitude_spectrum, next_power_of_two, DspError};
use super::onset::OnsetError;
use super::onset_cache::OnsetFrameCache;
use super::pitch_source::PitchSource;
use super::yin::{YinConfig, YinPitchSource};

/// Çalgıya özel ayarlar (Dart `PreciseTunerProfile`; `name` alanı hesaba girmediği için yok).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct PreciseTunerProfile {
    /// Bildirilen en düşük temel (Hz).
    pub min_hz: f64,
    /// Bildirilen en yüksek temel (Hz).
    pub max_hz: f64,
    /// Okuma penceresi (ms).
    pub reading_window_ms: i64,
    /// Esneklik (inharmonicity) önseli.
    pub default_b: f64,
    /// Esneklik üst sınırı.
    pub max_b: f64,
    /// Saldırıdan sonra atlanan süre (ms).
    pub skip_after_attack_ms: i64,
    /// En uzun bölüt (ms).
    pub max_segment_ms: i64,
    /// Okuma adımı (ms).
    pub reading_hop_ms: i64,
    /// En az okuma sayısı.
    pub min_readings: i64,
    /// İzlenen en yüksek kısmi sırası.
    pub max_partials: i64,
    /// Analiz üst sınırı (Hz).
    pub max_analysis_hz: f64,
    /// Kısmi arama aralığı (cent).
    pub partial_search_cents: f64,
    /// Kısmi için en düşük SNR (dB).
    pub min_partial_snr_db: f64,
    /// Uyum için en az kısmi sayısı.
    pub min_partials: i64,
    /// B uyumu için en az kısmi sayısı.
    pub min_partials_for_b: i64,
    /// Okumalar bundan fazla ayrışırsa ret (cent).
    pub max_spread_cents: f64,
    /// Kısmi artığı üst sınırı (cent).
    pub max_partial_residual_cents: f64,
    /// Oda tabanının üstünde en az seviye (dB).
    pub min_level_above_floor_db: f64,
    /// Sıfır doldurma çarpanı.
    pub zero_pad_factor: i64,
    /// YIN eşiği.
    pub yin_threshold: f64,
    /// En düşük periyodiklik.
    pub min_periodicity: f64,
    /// Oktav denetiminde tek kısmi güç payı.
    pub octave_odd_power_ratio: f64,
    /// Uyarlanır pencere (periyot sayısı); `None` = kapalı.
    pub adaptive_window_periods: Option<f64>,
    /// Uyarlanır pencerenin alt sınırı (ms).
    pub min_reading_window_ms: i64,
    /// Geç okuma kuralı için yayılım üst sınırı (cent); `None` = kapalı.
    pub max_late_spread_cents: Option<f64>,
    /// Uyarlanır pencerenin başladığı en düşük MIDI notası.
    pub adaptive_window_min_midi: Option<f64>,
    /// Geç okuma kuralında kullanılan son okuma payı.
    pub late_fraction: f64,
    /// Açık tel aralığı için pay.
    pub late_fraction_open: Option<f64>,
    /// Açık tel aralığının üst MIDI notası.
    pub open_max_midi: i64,
}

impl PreciseTunerProfile {
    /// Dart `PreciseTunerProfile.guitar` (altı tel gitar).
    pub const GUITAR: Self = Self {
        min_hz: 60.0,
        max_hz: 1400.0,
        reading_window_ms: 400,
        default_b: 1e-4,
        max_b: 1e-3,
        ..Self::BASE
    };

    /// Dart `PreciseTunerProfile.ukulele`.
    pub const UKULELE: Self = Self {
        min_hz: 150.0,
        max_hz: 1400.0,
        reading_window_ms: 300,
        default_b: 3e-5,
        max_b: 5e-4,
        ..Self::BASE
    };

    /// Dart `PreciseTunerProfile.bass`.
    pub const BASS: Self = Self {
        min_hz: 28.0,
        max_hz: 500.0,
        reading_window_ms: 600,
        default_b: 2e-4,
        max_b: 2e-3,
        max_segment_ms: 1800,
        ..Self::BASE
    };

    /// Dart kurucu varsayılanları (çalgıya özel alanlar yer tutucu).
    const BASE: Self = Self {
        min_hz: 0.0,
        max_hz: 0.0,
        reading_window_ms: 0,
        default_b: 0.0,
        max_b: 0.0,
        skip_after_attack_ms: 200,
        max_segment_ms: 1400,
        reading_hop_ms: 200,
        min_readings: 3,
        max_partials: 8,
        max_analysis_hz: 5000.0,
        partial_search_cents: 60.0,
        min_partial_snr_db: 15.0,
        min_partials: 2,
        min_partials_for_b: 4,
        max_spread_cents: 3.0,
        max_partial_residual_cents: 4.0,
        min_level_above_floor_db: 6.0,
        zero_pad_factor: 4,
        yin_threshold: 0.15,
        min_periodicity: 0.5,
        octave_odd_power_ratio: 0.1,
        adaptive_window_periods: Some(40.0),
        min_reading_window_ms: 150,
        max_late_spread_cents: Some(10.0),
        adaptive_window_min_midi: None,
        late_fraction: 0.5,
        late_fraction_open: None,
        open_max_midi: 64,
    };
}

/// "Ölçülemedi" nedenleri (Dart `TunerRefusal`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TunerRefusal {
    /// Sonlu olmayan ya da |x| > 1 örnek.
    InvalidSamples,
    /// Saldırıdan sonra yeterli ses yok.
    InsufficientSamples,
    /// Seviye oda tabanından yeterince yüksek değil.
    TooQuiet,
    /// Perde bulunamadı ya da aralık dışı.
    NoPitch,
    /// Yeterli okuma çıkmadı.
    TooFewPartials,
    /// Okumalar fazla ayrıştı.
    Unstable,
}

impl TunerRefusal {
    /// Dart enum adı (altın dosyada aynen).
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::InvalidSamples => "invalidSamples",
            Self::InsufficientSamples => "insufficientSamples",
            Self::TooQuiet => "tooQuiet",
            Self::NoPitch => "noPitch",
            Self::TooFewPartials => "tooFewPartials",
            Self::Unstable => "unstable",
        }
    }
}

/// Dart'ın istisna fırlattığı girdiler.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TunerError {
    /// `sample_rate <= 0` (Dart `ArgumentError`).
    BadSampleRate,
    /// Sonlu olmayan ara değer (Dart `.round()` `UnsupportedError`).
    NotFinite,
    /// DSP katmanı hatası.
    Dsp(DspError),
    /// Saldırı bulucu hatası.
    Onset(OnsetError),
}

impl From<DspError> for TunerError {
    fn from(e: DspError) -> Self {
        Self::Dsp(e)
    }
}

impl From<OnsetError> for TunerError {
    fn from(e: OnsetError) -> Self {
        Self::Onset(e)
    }
}

/// Tek analiz penceresinin uyumu (Dart `TunerReading`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TunerReading {
    /// Esneklikten arındırılmış temel (Hz).
    pub f0_hz: f64,
    /// Uyumlanan B.
    pub inharmonicity_b: f64,
    /// Uyuma giren kısmi sayısı.
    pub partials: usize,
    /// 1. kısmi uyumda var mı.
    pub fundamental_found: bool,
}

/// Birleştirilmiş ölçüm (Dart `TuningMeasurement`).
#[derive(Debug, Clone, PartialEq)]
pub struct TuningMeasurement {
    /// Esneklikten arındırılmış temel (Hz).
    pub f0_hz: f64,
    /// Okumaların B medyanı.
    pub inharmonicity_b: f64,
    /// En yakın eşit tamperamanlı MIDI notası.
    pub midi: i64,
    /// En yakın notadan işaretli cent.
    pub cents_from_nearest: f64,
    /// Hedeften cent (hedef verildiyse).
    pub cents_from_target: Option<f64>,
    /// Okuma yayılımı (cent).
    pub spread_cents: f64,
    /// Okumalar.
    pub readings: Vec<TunerReading>,
    /// Değer geç okumaların ortalamasından mı.
    pub from_late_readings: bool,
    /// Okumaların izlediği saldırının indeksi.
    pub attack_index: Option<i64>,
}

/// Ölçüm sonucu (Dart `TunerResult`).
#[derive(Debug, Clone, PartialEq)]
pub enum TunerResult {
    /// Ölçüldü.
    Measured(TuningMeasurement),
    /// Ölçülemedi.
    Refused(TunerRefusal),
}

/// `measure` isteğe bağlı parametreleri (Dart adlandırılmış argümanlar).
#[derive(Debug, Clone, Copy, Default)]
pub struct MeasureOptions {
    /// Saldırı indeksi (verilmezse bulucu seçer).
    pub attack_index: Option<i64>,
    /// Oda tabanı (dB).
    pub room_floor_db: Option<f64>,
    /// Çağıranın hedef teli (Hz).
    pub target_hz: Option<f64>,
    /// Tamponun mutlak başlangıç örneği (önbellek için).
    pub absolute_start_sample: Option<i64>,
}

#[derive(Debug, Clone, Copy)]
struct Partial {
    n: i64,
    hz: f64,
    weight: f64,
}

/// Hassas, esnekliğe duyarlı akort ölçeri (Dart `PreciseTuner`).
#[derive(Debug, Clone, Copy)]
pub struct PreciseTuner {
    profile: PreciseTunerProfile,
    reference_a4_hz: f64,
    attack_locator: AttackLocator,
}

impl PreciseTuner {
    /// Varsayılan saldırı bulucuyla kurar.
    #[must_use]
    pub fn new(profile: PreciseTunerProfile, reference_a4_hz: f64) -> Self {
        Self {
            profile,
            reference_a4_hz,
            attack_locator: AttackLocator::default(),
        }
    }

    /// Saldırı bulucuyu değiştirir (Dart `attackLocator` kurucu parametresi).
    #[must_use]
    pub fn with_attack_locator(mut self, locator: AttackLocator) -> Self {
        self.attack_locator = locator;
        self
    }

    /// Dart `measure`.
    ///
    /// # Errors
    /// `sample_rate <= 0`, sonlu olmayan ara değer ya da alt katman hatası.
    pub fn measure(
        &self,
        samples: &[f64],
        sample_rate: i64,
        opts: MeasureOptions,
        cache: Option<&mut OnsetFrameCache>,
    ) -> Result<TunerResult, TunerError> {
        if sample_rate <= 0 {
            return Err(TunerError::BadSampleRate);
        }
        if samples.iter().any(|s| !s.is_finite() || s.abs() > 1.0) {
            return Ok(TunerResult::Refused(TunerRefusal::InvalidSamples));
        }
        let p = &self.profile;
        let sr = sample_rate as f64;
        let skip = round_i64(p.skip_after_attack_ms as f64 * sr / 1000.0)?;
        let mut win = round_i64(p.reading_window_ms as f64 * sr / 1000.0)?;
        let mut hop = round_i64(p.reading_hop_ms as f64 * sr / 1000.0)?;
        let attack = match opts.attack_index {
            Some(a) => Some(a),
            None => self.attack_locator.last_usable_attack(
                samples,
                sample_rate,
                skip.wrapping_add(win)
                    .wrapping_add(hop.wrapping_mul(p.min_readings - 1)),
                opts.absolute_start_sample,
                cache,
            )?,
        };
        let Some(attack) = attack else {
            return Ok(TunerResult::Refused(TunerRefusal::InsufficientSamples));
        };
        let len = samples.len() as i64;
        let start = attack.wrapping_add(skip);
        let end = len.min(start.wrapping_add(round_i64(p.max_segment_ms as f64 * sr / 1000.0)?));
        let mut early_coarse: Option<f64> = None;
        if let Some(periods) = p.adaptive_window_periods {
            if start >= 0 && start < end {
                early_coarse = match opts.target_hz {
                    Some(t) => Some(t),
                    None => self.yin_coarse(samples, sample_rate, start, end)?,
                };
                let high_enough = match early_coarse {
                    None => false,
                    Some(c) => match p.adaptive_window_min_midi {
                        None => true,
                        Some(min_midi) => {
                            69.0 + 12.0 * (c / self.reference_a4_hz).ln() / LN_2 >= min_midi - 0.5
                        }
                    },
                };
                if let (Some(c), true) = (early_coarse, high_enough) {
                    let ms = dart_clamp(
                        periods * 1000.0 / c,
                        p.min_reading_window_ms as f64,
                        p.reading_window_ms as f64,
                    );
                    win = round_i64(ms * sr / 1000.0)?;
                    hop = round_i64(
                        p.reading_hop_ms as f64 * ms / p.reading_window_ms as f64 * sr / 1000.0,
                    )?
                    .max(1);
                }
            }
        }
        let needed = win.wrapping_add(hop.wrapping_mul(p.min_readings - 1));
        if start < 0 || end.wrapping_sub(start) < needed {
            return Ok(TunerResult::Refused(TunerRefusal::InsufficientSamples));
        }
        if win <= 0 || hop <= 0 {
            // Dart'ta sonsuz döngü ya da boş pencere; burada geçersiz yapılandırma.
            return Err(TunerError::Dsp(DspError::BadConfig));
        }
        if let Some(floor) = opts.room_floor_db {
            if rms_db(samples, start, end) < floor + p.min_level_above_floor_db {
                return Ok(TunerResult::Refused(TunerRefusal::TooQuiet));
            }
        }

        let (win_u, start_u, end_u, hop_u) =
            (win as usize, start as usize, end as usize, hop as usize);
        let window = blackman_harris(win_u);
        let fft_size = next_power_of_two(win_u.saturating_mul(p.zero_pad_factor as usize));
        let bin_hz = sr / fft_size as f64;
        let mut spectra: Vec<Vec<f64>> = Vec::new();
        let mut s = start_u;
        while s + win_u <= end_u {
            let chunk = samples
                .get(s..s + win_u)
                .ok_or(TunerError::Dsp(DspError::WindowMismatch))?;
            spectra.push(magnitude_spectrum(chunk, &window, fft_size)?);
            s += hop_u;
        }
        let Some(first) = spectra.first() else {
            return Ok(TunerResult::Refused(TunerRefusal::InsufficientSamples));
        };

        let coarse = if let Some(t) = opts.target_hz {
            self.harmonic_search(first, bin_hz, t, 150.0)
        } else {
            let yin = match early_coarse {
                Some(c) => Some(c),
                None => self.yin_coarse(samples, sample_rate, start, end)?,
            };
            let Some(yin) = yin else {
                return Ok(TunerResult::Refused(TunerRefusal::NoPitch));
            };
            let c = self.resolve_octave(first, bin_hz, yin);
            self.harmonic_search(first, bin_hz, c, 50.0)
        };
        if coarse < p.min_hz * 0.97 || coarse > p.max_hz * 1.03 {
            return Ok(TunerResult::Refused(TunerRefusal::NoPitch));
        }

        let mut readings: Vec<TunerReading> = Vec::new();
        let mut b = p.default_b;
        let mut f = coarse;
        for spec in &spectra {
            let Some(reading) = self.fit_reading(spec, bin_hz, sr, f, b) else {
                continue;
            };
            f = reading.f0_hz;
            b = reading.inharmonicity_b;
            readings.push(reading);
        }
        if (readings.len() as i64) < p.min_readings {
            return Ok(TunerResult::Refused(TunerRefusal::TooFewPartials));
        }

        let ref_hz = median(&readings.iter().map(|r| r.f0_hz).collect::<Vec<_>>());
        let mut cs: Vec<f64> = readings.iter().map(|r| cents(r.f0_hz, ref_hz)).collect();
        cs.sort_by(f64::total_cmp);
        let kept: &[f64] = if cs.len() >= 5 {
            cs.get(1..cs.len() - 1).unwrap_or(&cs)
        } else {
            &cs
        };
        let (Some(&k_first), Some(&k_last)) = (kept.first(), kept.last()) else {
            return Ok(TunerResult::Refused(TunerRefusal::TooFewPartials));
        };
        let spread = k_last - k_first;
        let mut combined = if cs.len() >= 5 {
            seq_sum(kept) / kept.len() as f64
        } else {
            median(&cs)
        };
        let mut from_late = false;
        if spread > p.max_spread_cents {
            match p.max_late_spread_cents {
                Some(limit) if spread <= limit => {}
                _ => return Ok(TunerResult::Refused(TunerRefusal::Unstable)),
            }
            let ref_midi = 69.0 + 12.0 * (ref_hz / self.reference_a4_hz).ln() / LN_2;
            let fraction = match p.late_fraction_open {
                Some(open) if ref_midi <= p.open_max_midi as f64 + 0.5 => open,
                _ => p.late_fraction,
            };
            let count = 2_i64.max(round_i64((readings.len() as f64 * fraction).ceil())?);
            let take = (count as usize).min(readings.len());
            let tail = readings
                .get(readings.len() - take..)
                .ok_or(TunerError::NotFinite)?;
            let mut late: Vec<f64> = tail.iter().map(|r| cents(r.f0_hz, ref_hz)).collect();
            late.sort_by(f64::total_cmp);
            let late_kept: &[f64] = if late.len() >= 5 {
                late.get(1..late.len() - 1).unwrap_or(&late)
            } else {
                &late
            };
            combined = seq_sum(late_kept) / late_kept.len() as f64;
            from_late = true;
        }
        let f0 = ref_hz * 2.0_f64.powf(combined / 1200.0);
        let midi_exact = 69.0 + 12.0 * (f0 / self.reference_a4_hz).ln() / LN_2;
        let midi = round_i64(midi_exact)?;
        let b_median = median(
            &readings
                .iter()
                .map(|r| r.inharmonicity_b)
                .collect::<Vec<_>>(),
        );
        Ok(TunerResult::Measured(TuningMeasurement {
            f0_hz: f0,
            inharmonicity_b: b_median,
            midi,
            cents_from_nearest: (midi_exact - midi as f64) * 100.0,
            cents_from_target: opts.target_hz.map(|t| cents(f0, t)),
            spread_cents: spread,
            readings,
            from_late_readings: from_late,
            attack_index: Some(attack),
        }))
    }

    fn yin_coarse(
        &self,
        x: &[f64],
        sample_rate: i64,
        start: i64,
        end: i64,
    ) -> Result<Option<f64>, TunerError> {
        let p = &self.profile;
        let sr = sample_rate as f64;
        let ceil = (2.2 * sr / p.min_hz).ceil();
        if !ceil.is_finite() {
            return Err(TunerError::NotFinite);
        }
        let size = next_power_of_two(ceil as usize).max(2048);
        let source = YinPitchSource::new(YinConfig {
            min_hz: p.min_hz,
            max_hz: p.max_hz,
            threshold: p.yin_threshold,
            ..YinConfig::default()
        })?;
        let mut values: Vec<f64> = Vec::new();
        let mut s = start as usize;
        let end = end as usize;
        while s + size <= end && values.len() < 5 {
            let chunk = x
                .get(s..s + size)
                .ok_or(TunerError::Dsp(DspError::WindowMismatch))?;
            let r = source.analyze(chunk, sample_rate, 0)?;
            if let Some(f0) = r.f0_hz {
                if r.periodicity >= p.min_periodicity {
                    values.push(f0);
                }
            }
            s += size / 2;
        }
        Ok(if values.is_empty() {
            None
        } else {
            Some(median(&values))
        })
    }

    fn resolve_octave(&self, spec: &[f64], bin_hz: f64, f: f64) -> f64 {
        let p = &self.profile;
        let half = f / 2.0;
        if half < p.min_hz {
            return f;
        }
        let (mut odd, mut all) = (0.0_f64, 0.0_f64);
        for n in 1..=(2 * p.max_partials) {
            let nf = n as f64;
            let hz = nf * half * (1.0 + p.default_b * nf * nf).sqrt();
            if hz > p.max_analysis_hz || hz / bin_hz >= spec.len() as f64 - 2.0 {
                break;
            }
            let pw = band_peak(spec, bin_hz, hz, 25.0).powf(2.0);
            all += pw;
            if n % 2 == 1 {
                odd += pw;
            }
        }
        if all > 0.0 && odd / all >= p.octave_odd_power_ratio {
            half
        } else {
            f
        }
    }

    fn harmonic_search(&self, spec: &[f64], bin_hz: f64, centre: f64, range_cents: f64) -> f64 {
        let p = &self.profile;
        let (mut best, mut best_s) = (centre, -1.0_f64);
        let mut c = -range_cents;
        while c <= range_cents {
            let f = centre * 2.0_f64.powf(c / 1200.0);
            let mut s = 0.0_f64;
            for n in 1..=p.max_partials {
                let nf = n as f64;
                let hz = nf * f * (1.0 + p.default_b * nf * nf).sqrt();
                if hz > p.max_analysis_hz || hz / bin_hz >= spec.len() as f64 - 2.0 {
                    break;
                }
                s += band_peak(spec, bin_hz, hz, 6.0);
            }
            if s > best_s {
                best_s = s;
                best = f;
            }
            c += 2.0;
        }
        best
    }

    fn fit_reading(
        &self,
        spec: &[f64],
        bin_hz: f64,
        sample_rate: f64,
        f0: f64,
        b: f64,
    ) -> Option<TunerReading> {
        let p = &self.profile;
        let mut partials: Vec<Partial> = Vec::new();
        let search_ratio = 2.0_f64.powf(p.partial_search_cents / 1200.0);
        let len = spec.len() as i64;
        for n in 1..=p.max_partials {
            let nf = n as f64;
            let predicted = nf * f0 * (1.0 + b * nf * nf).sqrt();
            if predicted > p.max_analysis_hz || predicted > 0.45 * sample_rate {
                break;
            }
            let half_band = dart_min(predicted * (search_ratio - 1.0), 0.4 * f0);
            let lo = ((predicted - half_band) / bin_hz).ceil() as i64;
            let lo = lo.max(2);
            let hi = (len - 3).min(((predicted + half_band) / bin_hz).floor() as i64);
            if hi <= lo {
                continue;
            }
            let mut k = lo;
            for j in (lo + 1)..=hi {
                if at(spec, j) > at(spec, k) {
                    k = j;
                }
            }
            if k == lo || k == hi || at(spec, k) <= 0.0 {
                continue;
            }
            let a = db(at(spec, k - 1));
            let c = db(at(spec, k));
            let d = db(at(spec, k + 1));
            let denom = a - 2.0 * c + d;
            let delta = if denom == 0.0 {
                0.0
            } else {
                0.5 * (a - d) / denom
            };
            let hz = (k as f64 + delta) * bin_hz;
            let peak_db = c - 0.25 * (a - d) * delta;
            let noise_db = noise_db(spec, bin_hz, predicted, f0);
            let snr_db = peak_db - noise_db;
            if snr_db < p.min_partial_snr_db {
                continue;
            }
            let snr_pow = 10.0_f64.powf(dart_min(snr_db, 40.0) / 10.0);
            partials.push(Partial {
                n,
                hz,
                weight: (n * n) as f64 * snr_pow,
            });
        }
        while partials.len() as i64 >= p.min_partials {
            let fit = self.fit(&partials);
            let residuals: Vec<f64> = partials
                .iter()
                .map(|q| {
                    let nf = q.n as f64;
                    cents(q.hz, nf * fit.0 * (1.0 + fit.1 * nf * nf).sqrt()).abs()
                })
                .collect();
            let mut worst = 0_usize;
            for i in 1..residuals.len() {
                if at_usize(&residuals, i) > at_usize(&residuals, worst) {
                    worst = i;
                }
            }
            if at_usize(&residuals, worst) <= p.max_partial_residual_cents {
                return Some(TunerReading {
                    f0_hz: fit.0,
                    inharmonicity_b: fit.1,
                    partials: partials.len(),
                    fundamental_found: partials.iter().any(|q| q.n == 1),
                });
            }
            if partials.len() as i64 == p.min_partials {
                return None;
            }
            partials.remove(worst);
        }
        None
    }

    /// `(f0, b)` ağırlıklı en küçük kareler uyumu.
    fn fit(&self, ps: &[Partial]) -> (f64, f64) {
        let p = &self.profile;
        let max_n = ps.iter().map(|q| q.n).max().unwrap_or(0);
        let min_n = ps.iter().map(|q| q.n).min().unwrap_or(0);
        let spans_octave = max_n >= 2 * min_n;
        if ps.len() as i64 >= p.min_partials_for_b && spans_octave {
            let (mut sw, mut sx, mut sy, mut sxx, mut sxy) = (0.0, 0.0, 0.0, 0.0, 0.0);
            for q in ps {
                let x = (q.n * q.n) as f64;
                let y = (q.hz / q.n as f64) * (q.hz / q.n as f64);
                sw += q.weight;
                sx += q.weight * x;
                sy += q.weight * y;
                sxx += q.weight * x * x;
                sxy += q.weight * x * y;
            }
            let det = sw * sxx - sx * sx;
            if det > 0.0 {
                let c = (sw * sxy - sx * sy) / det;
                let a = (sy - c * sx) / sw;
                if a > 0.0 {
                    let b_fit = c / a;
                    if b_fit >= 0.0 && b_fit <= p.max_b {
                        return (a.sqrt(), b_fit);
                    }
                    let clamped = dart_clamp(b_fit, 0.0, p.max_b);
                    return (fixed_b(ps, clamped), clamped);
                }
            }
        }
        (fixed_b(ps, p.default_b), p.default_b)
    }
}

fn fixed_b(ps: &[Partial], b: f64) -> f64 {
    let (mut num, mut den) = (0.0_f64, 0.0_f64);
    for q in ps {
        let nf = q.n as f64;
        let g = 1.0 + b * nf * nf;
        let y = (q.hz / nf) * (q.hz / nf);
        num += q.weight * y * g;
        den += q.weight * g * g;
    }
    (num / den).sqrt()
}

fn band_peak(spec: &[f64], bin_hz: f64, hz: f64, cents_band: f64) -> f64 {
    let r = 2.0_f64.powf(cents_band / 1200.0);
    let lo = ((hz / r / bin_hz).floor() as i64).max(1);
    let hi = (spec.len() as i64 - 1).min((hz * r / bin_hz).ceil() as i64);
    let mut m = 0.0_f64;
    let mut k = lo;
    while k <= hi {
        let v = at(spec, k);
        if v > m {
            m = v;
        }
        k += 1;
    }
    m
}

/// Yerel taban: `centre` çevresinde ±f0/2 bantta medyan büyüklük (dB).
fn noise_db(spec: &[f64], bin_hz: f64, centre: f64, f0: f64) -> f64 {
    let lo = (((centre - f0 / 2.0) / bin_hz).floor() as i64).max(1);
    let hi = (spec.len() as i64 - 1).min(((centre + f0 / 2.0) / bin_hz).ceil() as i64);
    let mut values: Vec<f64> = (lo..=hi).map(|k| at(spec, k)).collect();
    values.sort_by(f64::total_cmp);
    db(values.get(values.len() / 2).copied().unwrap_or(0.0))
}

fn at(spec: &[f64], k: i64) -> f64 {
    usize::try_from(k)
        .ok()
        .and_then(|i| spec.get(i))
        .copied()
        .unwrap_or(0.0)
}

fn at_usize(v: &[f64], i: usize) -> f64 {
    v.get(i).copied().unwrap_or(0.0)
}

fn db(m: f64) -> f64 {
    20.0 * dart_max(m, 1e-12).ln() / LN_10
}

fn cents(a: f64, b: f64) -> f64 {
    1200.0 * (a / b).ln() / LN_2
}

fn median(v: &[f64]) -> f64 {
    let mut s = v.to_vec();
    s.sort_by(f64::total_cmp);
    let m = s.len() / 2;
    let at = |i: usize| s.get(i).copied().unwrap_or(0.0);
    if s.len() % 2 == 1 {
        at(m)
    } else {
        (at(m.wrapping_sub(1)) + at(m)) / 2.0
    }
}

/// Dart `reduce((a, b) => a + b)`: soldan sırayla, ilk eleman başlangıç.
fn seq_sum(v: &[f64]) -> f64 {
    v.iter().copied().reduce(|a, b| a + b).unwrap_or(0.0)
}

fn rms_db(x: &[f64], start: i64, end: i64) -> f64 {
    let mut e = 0.0_f64;
    for i in start..end {
        let v = at(x, i);
        e += v * v;
    }
    let rms = (e / (end - start).max(1) as f64).sqrt();
    20.0 * dart_max(rms, 1e-9).ln() / LN_10
}

/// Dart `double.round()` (sıfırdan uzağa); sonlu olmayan değerde Dart fırlatır.
fn round_i64(v: f64) -> Result<i64, TunerError> {
    if v.is_finite() {
        Ok(v.round() as i64)
    } else {
        Err(TunerError::NotFinite)
    }
}

/// Dart `math.min` (iki double; NaN yayılır).
fn dart_min(a: f64, b: f64) -> f64 {
    if a.is_nan() || b.is_nan() {
        f64::NAN
    } else if a < b || (a == b && a.is_sign_negative()) {
        a
    } else {
        b
    }
}

/// Dart `num.clamp` (double): alt sınırın altı alt sınır, üstü üst sınır, NaN NaN.
fn dart_clamp(v: f64, lo: f64, hi: f64) -> f64 {
    if v < lo {
        lo
    } else if v > hi {
        hi
    } else {
        v
    }
}
