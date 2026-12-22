//! `pitch/guitar_note_verifier.dart`'ın portu (OST-066 R4, O2-137); yalnız sonlu olmayan sınırlar farklıdır (hata).
//!
//! Beklenen notayı bilen doğrulayıcı: doğru / farklı nota / duyulamadı. Kuşku her zaman
//! "duyulamadı"ya düşer. Oktav, tek armoniklerle; beşli, paylaşılmayan armoniklerle ayrılır.
//! İşlem ve toplama sırası Dart ile aynıdır.

use std::f64::consts::{LN_10, LN_2};

use super::attack_locator::{dart_max, AttackLocator};
use super::fft::{blackman_harris, magnitude_spectrum, next_power_of_two};
use super::note_evaluator::{round_i64, NoteError};
use super::onset_cache::OnsetFrameCache;
use super::pitch_source::PitchSource;
use super::yin::{YinConfig, YinPitchSource};

/// Dart `NoteVerdict`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NoteVerdict {
    Correct,
    DifferentNote,
    CouldNotHear,
}

impl NoteVerdict {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Correct => "correct",
            Self::DifferentNote => "differentNote",
            Self::CouldNotHear => "couldNotHear",
        }
    }
}

/// Dart `NoteVerdictReason`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NoteVerdictReason {
    Matched,
    OctaveResolvedToExpected,
    OtherNote,
    FifthResolved,
    OtherOctave,
    InvalidSamples,
    InsufficientSamples,
    TooQuiet,
    NotPeriodic,
    UnstablePitch,
    Ambiguous,
}

impl NoteVerdictReason {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Matched => "matched",
            Self::OctaveResolvedToExpected => "octaveResolvedToExpected",
            Self::OtherNote => "otherNote",
            Self::FifthResolved => "fifthResolved",
            Self::OtherOctave => "otherOctave",
            Self::InvalidSamples => "invalidSamples",
            Self::InsufficientSamples => "insufficientSamples",
            Self::TooQuiet => "tooQuiet",
            Self::NotPeriodic => "notPeriodic",
            Self::UnstablePitch => "unstablePitch",
            Self::Ambiguous => "ambiguous",
        }
    }
}

/// Süreler ms, seviyeler dB (Dart `NoteVerifierConfig`; varsayılanlar aynı).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteVerifierConfig {
    pub skip_after_onset_ms: i64,
    pub analysis_ms: i64,
    pub min_analysis_ms: i64,
    pub yin_window_ms: i64,
    pub yin_threshold: f64,
    pub min_periodicity: f64,
    pub min_frames: i64,
    pub min_inlier_share: f64,
    pub min_hz: f64,
    pub max_hz: f64,
    pub match_tolerance_cents: f64,
    pub octave_odd_power_ratio: f64,
    pub min_explained_share: f64,
    pub max_expected_to_observed_share: f64,
    pub partial_tolerance_cents: f64,
    pub max_partials: i64,
    pub max_analysis_hz: f64,
    pub min_level_above_floor_db: f64,
    pub fifth_rival: bool,
    pub fifth_unique_ratio: f64,
}

impl Default for NoteVerifierConfig {
    fn default() -> Self {
        Self {
            skip_after_onset_ms: 80,
            analysis_ms: 320,
            min_analysis_ms: 200,
            yin_window_ms: 40,
            yin_threshold: 0.15,
            min_periodicity: 0.6,
            min_frames: 3,
            min_inlier_share: 0.6,
            min_hz: 60.0,
            max_hz: 1400.0,
            match_tolerance_cents: 50.0,
            octave_odd_power_ratio: 0.1,
            min_explained_share: 0.5,
            max_expected_to_observed_share: 0.5,
            partial_tolerance_cents: 30.0,
            max_partials: 8,
            max_analysis_hz: 5000.0,
            min_level_above_floor_db: 6.0,
            fifth_rival: true,
            fifth_unique_ratio: 0.3,
        }
    }
}

/// Dart `NoteVerification`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteVerification {
    pub verdict: NoteVerdict,
    pub reason: NoteVerdictReason,
    pub observed_hz: Option<f64>,
    pub observed_midi: Option<i64>,
    pub cents_from_expected: Option<f64>,
}

impl NoteVerification {
    fn unheard(reason: NoteVerdictReason) -> Self {
        Self {
            verdict: NoteVerdict::CouldNotHear,
            reason,
            observed_hz: None,
            observed_midi: None,
            cents_from_expected: None,
        }
    }
}

/// Bir doğrulama çağrısının ses dışındaki girdileri (Dart adlandırılmış parametreleri).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct VerifyRequest {
    pub sample_rate: i64,
    pub expected_midi: i64,
    /// `None`: son kullanılabilir saldırı aranır.
    pub onset_index: Option<i64>,
    pub room_floor_db: Option<f64>,
    pub tuning_offset_cents: f64,
    pub absolute_start_sample: Option<i64>,
}

/// Dart `GuitarNoteVerifier`.
#[derive(Debug, Clone)]
pub struct NoteVerifier {
    config: NoteVerifierConfig,
    reference_a4_hz: f64,
    attack_locator: AttackLocator,
}

impl NoteVerifier {
    /// Varsayılan saldırı bulucuyla kurar.
    #[must_use]
    pub fn new(config: NoteVerifierConfig, reference_a4_hz: f64) -> Self {
        Self {
            config,
            reference_a4_hz,
            attack_locator: AttackLocator::default(),
        }
    }

    /// Bütün kesirli ayarlar sonlu mu? Dart'ta bu denetim yoktur: bazı sonsuz sınırları kabul
    /// eder, bazılarında hata ya da yanlış etiket verir; burada her zaman [`NoteError::BadConfig`].
    fn config_is_finite(&self) -> bool {
        let c = &self.config;
        [
            self.reference_a4_hz,
            c.yin_threshold,
            c.min_periodicity,
            c.min_inlier_share,
            c.min_hz,
            c.max_hz,
            c.match_tolerance_cents,
            c.octave_odd_power_ratio,
            c.min_explained_share,
            c.max_expected_to_observed_share,
            c.partial_tolerance_cents,
            c.max_analysis_hz,
            c.min_level_above_floor_db,
            c.fifth_unique_ratio,
        ]
        .iter()
        .all(|v| v.is_finite())
    }

    /// `ms` süresinin örnek sayısı (Dart `(ms * sampleRate / 1000).round()`).
    fn span(ms: i64, sample_rate: i64) -> Result<i64, NoteError> {
        round_i64(ms.wrapping_mul(sample_rate) as f64 / 1000.0)
    }

    /// Saldırı aranırken istenen en kısa süre: atlama + en kısa inceleme (örnek).
    ///
    /// # Errors
    /// Sonlu olmayan ara değer.
    pub fn required_samples(&self, sample_rate: i64) -> Result<i64, NoteError> {
        let c = &self.config;
        Ok(Self::span(c.skip_after_onset_ms, sample_rate)?
            .wrapping_add(Self::span(c.min_analysis_ms, sample_rate)?))
    }

    /// Dart `verify`.
    ///
    /// # Errors
    /// Geçersiz ses hızı, beklenen nota, saldırı indeksi ya da yapılandırma.
    pub fn verify(
        &self,
        samples: &[f64],
        req: &VerifyRequest,
        cache: Option<&mut OnsetFrameCache>,
    ) -> Result<NoteVerification, NoteError> {
        use NoteVerdict as V;
        use NoteVerdictReason as Why;
        let c = &self.config;
        let sr = req.sample_rate;
        let unheard = |why: Why| Ok(NoteVerification::unheard(why));
        if !self.config_is_finite() {
            return Err(NoteError::BadConfig);
        }
        if sr <= 0 || !(0..=127).contains(&req.expected_midi) {
            return Err(NoteError::BadArgument);
        }
        if samples.iter().any(|s| !s.is_finite() || s.abs() > 1.0) {
            return unheard(Why::InvalidSamples);
        }
        let onset = match req.onset_index {
            Some(i) => Some(i),
            None => self.attack_locator.last_usable_attack(
                samples,
                sr,
                self.required_samples(sr)?,
                req.absolute_start_sample,
                cache,
            )?,
        };
        let Some(onset) = onset else {
            return unheard(Why::InsufficientSamples);
        };
        let start = onset.wrapping_add(Self::span(c.skip_after_onset_ms, sr)?);
        let end = (samples.len() as i64).min(start.wrapping_add(Self::span(c.analysis_ms, sr)?));
        if end.wrapping_sub(start) < Self::span(c.min_analysis_ms, sr)? {
            return unheard(Why::InsufficientSamples);
        }
        // Dart negatif başlangıçta ilk örneği okurken `RangeError` fırlatır; hiç okumayacak kadar
        // kısa ya da ters aralık (yalnız varsayılan dışı süreler) burada da hatadır.
        let segment = usize::try_from(start)
            .ok()
            .zip(usize::try_from(end).ok())
            .and_then(|(a, b)| samples.get(a..b))
            .ok_or(NoteError::BadArgument)?;
        if let Some(floor) = req.room_floor_db {
            if rms_db(segment) < floor + c.min_level_above_floor_db {
                return unheard(Why::TooQuiet);
            }
        }

        let observed = match self.observed_pitch(segment, sr)? {
            Ok(hz) => hz,
            Err(why) => return unheard(why),
        };
        let offset = 2.0_f64.powf(req.tuning_offset_cents / 1200.0);
        let expected_hz =
            self.reference_a4_hz * 2.0_f64.powf((req.expected_midi - 69) as f64 / 12.0) * offset;
        let observed_midi =
            round_i64(69.0 + 12.0 * (observed / offset / self.reference_a4_hz).ln() / LN_2)?;
        let distance = cents(observed, expected_hz);
        let result = |verdict: V, reason: Why| {
            Ok(NoteVerification {
                verdict,
                reason,
                observed_hz: Some(observed),
                observed_midi: Some(observed_midi),
                cents_from_expected: Some(distance),
            })
        };
        if distance.abs() <= c.match_tolerance_cents {
            return result(V::Correct, Why::Matched);
        }

        let win = segment.len();
        let fft_size = next_power_of_two(win.saturating_mul(2));
        let spec = Spectrum {
            mag: magnitude_spectrum(segment, &blackman_harris(win), fft_size)?,
            bin_hz: sr as f64 / fft_size as f64,
            config: c,
        };

        let k = round_i64(distance / 1200.0)?;
        let residual = distance - (1200 * k) as f64;
        if k != 0 && residual.abs() <= c.match_tolerance_cents {
            let lower_hz = if k > 0 { expected_hz } else { observed };
            let lower_has_odd = spec.odd_share(lower_hz) >= c.octave_odd_power_ratio;
            let expected_present = if k > 0 { lower_has_odd } else { !lower_has_odd };
            if expected_present {
                return Ok(NoteVerification {
                    verdict: V::Correct,
                    reason: Why::OctaveResolvedToExpected,
                    observed_hz: Some(observed),
                    observed_midi: Some(req.expected_midi),
                    cents_from_expected: Some(distance),
                });
            }
            return result(V::DifferentNote, Why::OtherOctave);
        }

        let semitones = round_i64(distance / 100.0)?.abs();
        if c.fifth_rival && (semitones == 7 || semitones == 19) {
            let own_observed = spec.unique_power(observed, expected_hz)?;
            let own_expected = spec.unique_power(expected_hz, observed)?;
            if own_observed > 0.0 && own_expected <= c.fifth_unique_ratio * own_observed {
                return result(V::DifferentNote, Why::FifthResolved);
            }
        }
        let total = spec.band_power(c.min_hz * 0.9, c.max_analysis_hz);
        if total <= 0.0 {
            return unheard(Why::Ambiguous);
        }
        let explained_observed = spec.harmonic_power(observed) / total;
        let explained_expected = spec.harmonic_power(expected_hz) / total;
        if explained_observed >= c.min_explained_share
            && explained_expected < c.max_expected_to_observed_share * explained_observed
        {
            return result(V::DifferentNote, Why::OtherNote);
        }
        result(V::CouldNotHear, Why::Ambiguous)
    }

    /// Önselsiz YIN karelerinin sağlam ortancası; bulunamazsa "duyulamadı" nedeni.
    fn observed_pitch(
        &self,
        segment: &[f64],
        sample_rate: i64,
    ) -> Result<Result<f64, NoteVerdictReason>, NoteError> {
        let c = &self.config;
        let size_of = |n: i64| next_power_of_two(usize::try_from(n).unwrap_or(0));
        let by_ms = size_of(Self::span(c.yin_window_ms, sample_rate)?);
        let by_pitch = size_of(round_i64((2.1 * sample_rate as f64 / c.min_hz).ceil())?);
        let yin_size = by_ms.max(by_pitch);
        let yin = YinPitchSource::new(YinConfig {
            min_hz: c.min_hz,
            max_hz: c.max_hz,
            threshold: c.yin_threshold,
            ..YinConfig::default()
        })
        .map_err(|_| NoteError::BadConfig)?;
        let mut frames: Vec<f64> = Vec::new();
        // Dart'ta 1 örneklik pencerede (ses hızı < ~29 Hz) adım 0 olur ve döngü bitmez; burada 1.
        for window in segment.windows(yin_size).step_by((yin_size / 2).max(1)) {
            let r = yin.analyze(window, sample_rate, 0)?;
            if let Some(f0) = r.f0_hz {
                if r.periodicity >= c.min_periodicity {
                    frames.push(f0);
                }
            }
        }
        if (frames.len() as i64) < c.min_frames {
            return Ok(Err(NoteVerdictReason::NotPeriodic));
        }
        let centre = median(&frames);
        let inliers: Vec<f64> = frames
            .iter()
            .copied()
            .filter(|&f| cents(f, centre).abs() <= 50.0)
            .collect();
        if (inliers.len() as i64) < c.min_frames
            || (inliers.len() as f64) < c.min_inlier_share * frames.len() as f64
        {
            return Ok(Err(NoteVerdictReason::UnstablePitch));
        }
        Ok(Ok(median(&inliers)))
    }
}

/// Genlik spektrumu ve kısmi ses bantlarının gücü.
struct Spectrum<'a> {
    mag: Vec<f64>,
    bin_hz: f64,
    config: &'a NoteVerifierConfig,
}

impl Spectrum<'_> {
    fn band_power(&self, lo: f64, hi: f64) -> f64 {
        let a = ((lo / self.bin_hz).ceil() as i64).max(1);
        let b = (self.mag.len() as i64 - 1).min((hi / self.bin_hz).floor() as i64);
        let mut p = 0.0_f64;
        if a <= b {
            for m in self.mag.iter().take(b as usize + 1).skip(a as usize) {
                p += m * m;
            }
        }
        p
    }

    fn partial_ratio(&self) -> f64 {
        2.0_f64.powf(self.config.partial_tolerance_cents / 1200.0)
    }

    fn partial_band(&self, hz: f64, f0: f64) -> f64 {
        let half = (hz * (self.partial_ratio() - 1.0)).min(0.45 * f0);
        self.band_power(hz - half, hz + half)
    }

    /// `f0`'ın 1..=`count` kısmi sesleri, inceleme sınırına kadar.
    fn partials(&self, f0: f64, count: i64) -> impl Iterator<Item = (i64, f64)> {
        let limit = self.config.max_analysis_hz;
        (1..=count)
            .map(move |n| (n, partial_hz(n, f0)))
            .take_while(move |&(_, hz)| hz <= limit)
    }

    fn harmonic_power(&self, f0: f64) -> f64 {
        let mut p = 0.0_f64;
        for (_, hz) in self.partials(f0, self.config.max_partials) {
            p += self.partial_band(hz, f0);
        }
        p
    }

    /// `rival`in hiçbir kısmi sesiyle çakışmayan kısmi seslerin gücü.
    fn unique_power(&self, f0: f64, rival: f64) -> Result<f64, NoteError> {
        let r = self.partial_ratio();
        let mut p = 0.0_f64;
        for (_, hz) in self.partials(f0, self.config.max_partials) {
            let m = round_i64(hz / rival)?;
            if m >= 1 {
                let ratio = hz / partial_hz(m, rival);
                if ratio <= r && ratio >= 1.0 / r {
                    continue;
                }
            }
            p += self.partial_band(hz, f0);
        }
        Ok(p)
    }

    /// Tek sıralı kısmi seslerin (1, 3, 5, …) payı.
    fn odd_share(&self, f0: f64) -> f64 {
        let (mut odd, mut all) = (0.0_f64, 0.0_f64);
        for (n, hz) in self.partials(f0, self.config.max_partials.saturating_mul(2)) {
            let p = self.partial_band(hz, f0);
            all += p;
            if n % 2 != 0 {
                odd += p;
            }
        }
        if all > 0.0 {
            odd / all
        } else {
            0.0
        }
    }
}

fn partial_hz(n: i64, f0: f64) -> f64 {
    let n = n as f64;
    n * f0 * (1.0 + 1e-4 * n * n).sqrt()
}

fn cents(a: f64, b: f64) -> f64 {
    1200.0 * (a / b).ln() / LN_2
}

/// Boş olmayan dizinin ortancası (Dart `_median`).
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

fn rms_db(x: &[f64]) -> f64 {
    let mut e = 0.0_f64;
    for v in x {
        e += v * v;
    }
    let rms = (e / x.len().max(1) as f64).sqrt();
    20.0 * dart_max(rms, 1e-9).ln() / LN_10
}
