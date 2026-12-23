//! `pitch/guitar_single_note_evaluator.dart`'ın BİREBİR portu (OST-066 R4, O2-137).
//!
//! Tek notayı önselsiz YIN pencereleriyle gözler: art arda güvenilir pencere yoksa, perde
//! oynaksa ya da iki nota ortasındaysa etiket vermez. Yanlış oktav yalnız "farklı nota" olabilir.
//! İşlem sırası Dart ile aynıdır; Dart'ın istisna fırlattığı girdiler [`NoteError`] olur.

use std::f64::consts::LN_2;

use super::fft::DspError;
use super::gate::{abs_cents, cents, AudioConfidenceGate, AudioGateConfig, AudioGateReason};
use super::onset::OnsetError;
use super::pitch_source::PitchSource;
use super::yin::{YinConfig, YinPitchSource};

/// Dart'ın istisna fırlattığı girdiler.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum NoteError {
    /// Geçersiz yapılandırma (Dart `ArgumentError`; YIN ayarında `assert`).
    BadConfig,
    /// Geçersiz çağrı değeri (Dart `ArgumentError` ya da `RangeError`).
    BadArgument,
    /// Sonlu olmayan ara değer (Dart `.round()` `UnsupportedError`).
    NotFinite,
    /// DSP katmanı hatası.
    Dsp(DspError),
    /// Saldırı bulucu hatası.
    Onset(OnsetError),
}

impl From<DspError> for NoteError {
    fn from(e: DspError) -> Self {
        Self::Dsp(e)
    }
}

impl From<OnsetError> for NoteError {
    fn from(e: OnsetError) -> Self {
        Self::Onset(e)
    }
}

/// Dart `double.round()`: sıfırdan uzağa; sonlu olmayan değerde hata.
pub(crate) fn round_i64(v: f64) -> Result<i64, NoteError> {
    if v.is_finite() {
        Ok(v.round() as i64)
    } else {
        Err(NoteError::NotFinite)
    }
}

/// Hedef notayla karşılaştırma sonucu (Dart `GuitarSingleNoteVerdict`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SingleNoteVerdict {
    Match,
    DifferentNote,
    NoVerdict,
}

impl SingleNoteVerdict {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Match => "match",
            Self::DifferentNote => "differentNote",
            Self::NoVerdict => "noVerdict",
        }
    }
}

/// Etiketin (ya da etiketsizliğin) nedeni (Dart `GuitarSingleNoteReason`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SingleNoteReason {
    Observed,
    InsufficientSamples,
    TooQuiet,
    NotPeriodic,
    AttackWindow,
    CoachSpeaking,
    InsufficientReliableWindows,
    UnstablePitch,
    AmbiguousCenter,
    InvalidSamples,
    ClippedSignal,
    MultipleSources,
}

impl SingleNoteReason {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Observed => "observed",
            Self::InsufficientSamples => "insufficientSamples",
            Self::TooQuiet => "tooQuiet",
            Self::NotPeriodic => "notPeriodic",
            Self::AttackWindow => "attackWindow",
            Self::CoachSpeaking => "coachSpeaking",
            Self::InsufficientReliableWindows => "insufficientReliableWindows",
            Self::UnstablePitch => "unstablePitch",
            Self::AmbiguousCenter => "ambiguousCenter",
            Self::InvalidSamples => "invalidSamples",
            Self::ClippedSignal => "clippedSignal",
            Self::MultipleSources => "multipleSources",
        }
    }
}

/// Eşikler sürümlü uygulama yapılandırmasından gelir (Dart `GuitarSingleNoteConfig`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SingleNoteConfig {
    pub window_size: i64,
    pub hop_size: i64,
    pub min_reliable_windows: i64,
    pub min_hz: f64,
    pub max_hz: f64,
    pub yin_threshold: f64,
    pub min_periodicity: f64,
    pub min_level_above_floor_db: f64,
    pub attack_window_us: i64,
    pub max_spread_cents: f64,
    pub max_center_error_cents: f64,
}

/// Hedefsiz ölçüm: kestiricinin ne gözlediği (Dart `GuitarNoteObservation`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteObservation {
    pub hz: f64,
    pub midi: i64,
    /// En yakın nota merkezine göre işaretli cent.
    pub cents_from_center: f64,
}

/// Dart `GuitarNoteObservationResult`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteObservationResult {
    pub reason: SingleNoteReason,
    pub total_windows: i64,
    pub reliable_windows: i64,
    pub observation: Option<NoteObservation>,
}

impl NoteObservationResult {
    pub(crate) fn refused(reason: SingleNoteReason, total: i64, reliable: i64) -> Self {
        Self {
            reason,
            total_windows: total,
            reliable_windows: reliable,
            observation: None,
        }
    }
}

/// Dart `GuitarSingleNoteResult`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SingleNoteResult {
    pub verdict: SingleNoteVerdict,
    pub reason: SingleNoteReason,
    pub total_windows: i64,
    pub reliable_windows: i64,
    pub observed_hz: Option<f64>,
    pub observed_midi: Option<i64>,
    pub signed_cents_from_target: Option<f64>,
}

/// Bir gözlem çağrısının ses dışındaki girdileri.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteContext {
    pub sample_rate: i64,
    pub t_start_us: i64,
    pub room_floor_db: f64,
    pub last_onset_t_us: Option<i64>,
    pub coach_speaking: bool,
}

/// Dart `GuitarSingleNoteEvaluator`.
#[derive(Debug, Clone, Copy)]
pub struct SingleNoteEvaluator {
    config: SingleNoteConfig,
}

/// Notanın merkez frekansı (La4 = 440 Hz).
fn center_hz(midi: i64) -> f64 {
    440.0 * 2.0_f64.powf((midi - 69) as f64 / 12.0)
}

impl SingleNoteEvaluator {
    /// # Errors
    /// Dart kurucusunun reddettiği yapılandırmada [`NoteError::BadConfig`].
    pub fn new(config: SingleNoteConfig) -> Result<Self, NoteError> {
        let c = &config;
        // Karşılaştırmalar Dart'taki yönüyle: NaN burada geçer, YIN kurucusunda reddedilir.
        if c.window_size <= 0
            || c.hop_size <= 0
            || c.min_reliable_windows < 2
            || c.min_hz <= 0.0
            || c.max_hz <= c.min_hz
            || c.yin_threshold <= 0.0
            || c.yin_threshold >= 1.0
            || c.min_periodicity < 0.0
            || c.min_periodicity > 1.0
            || c.max_spread_cents <= 0.0
            || c.max_center_error_cents <= 0.0
        {
            return Err(NoteError::BadConfig);
        }
        Ok(Self { config })
    }

    /// Hedef notayla karşılaştırır (Dart `evaluate`).
    ///
    /// # Errors
    /// `expected_midi` 0..=127 dışındaysa ya da [`Self::observe`] hata verirse.
    pub fn evaluate(
        &self,
        samples: &[f64],
        ctx: &NoteContext,
        expected_midi: i64,
    ) -> Result<SingleNoteResult, NoteError> {
        if !(0..=127).contains(&expected_midi) {
            return Err(NoteError::BadArgument);
        }
        let r = self.observe(samples, ctx)?;
        let verdict = match r.observation {
            None => SingleNoteVerdict::NoVerdict,
            Some(o) if o.midi == expected_midi => SingleNoteVerdict::Match,
            Some(_) => SingleNoteVerdict::DifferentNote,
        };
        Ok(SingleNoteResult {
            verdict,
            reason: r.reason,
            total_windows: r.total_windows,
            reliable_windows: r.reliable_windows,
            observed_hz: r.observation.map(|o| o.hz),
            observed_midi: r.observation.map(|o| o.midi),
            signed_cents_from_target: r.observation.map(|o| cents(o.hz, center_hz(expected_midi))),
        })
    }

    /// Hedefsiz gözlem (Dart `observe`).
    ///
    /// # Errors
    /// Ses hızı ≤ 0, sonlu olmayan oda tabanı ya da YIN yapılandırma hatası.
    pub fn observe(
        &self,
        samples: &[f64],
        ctx: &NoteContext,
    ) -> Result<NoteObservationResult, NoteError> {
        use SingleNoteReason as Why;
        let c = &self.config;
        if ctx.sample_rate <= 0 || !ctx.room_floor_db.is_finite() {
            return Err(NoteError::BadArgument);
        }
        let minimum = c
            .window_size
            .saturating_add(c.hop_size.saturating_mul(c.min_reliable_windows - 1));
        if (samples.len() as i64) < minimum {
            return Ok(NoteObservationResult::refused(
                Why::InsufficientSamples,
                0,
                0,
            ));
        }
        // Beklenen nota önseli bilerek yok: o seçenek oktav yukarı sesi hedefe katlar.
        let source = YinPitchSource::new(YinConfig {
            min_hz: c.min_hz,
            max_hz: c.max_hz,
            threshold: c.yin_threshold,
            ..YinConfig::default()
        })
        .map_err(|_| NoteError::BadConfig)?;
        let gate = AudioConfidenceGate::new(AudioGateConfig {
            min_periodicity: c.min_periodicity,
            attack_window_us: c.attack_window_us,
            min_level_above_floor_db: c.min_level_above_floor_db,
        });

        let mut frequencies: Vec<f64> = Vec::new();
        let mut total = 0_i64;
        let mut first_refusal: Option<Why> = None;
        let windows = samples
            .windows(c.window_size as usize)
            .step_by(c.hop_size as usize);
        for (k, window) in windows.enumerate() {
            total += 1;
            let start = (k as i64).wrapping_mul(c.hop_size);
            let offset_us = start.wrapping_mul(1_000_000) as f64 / ctx.sample_rate as f64;
            let reading = source.analyze(
                window,
                ctx.sample_rate,
                ctx.t_start_us.wrapping_add(round_i64(offset_us)?),
            )?;
            let decision = gate.evaluate(
                &reading,
                ctx.room_floor_db,
                ctx.last_onset_t_us,
                ctx.coach_speaking,
                None,
                700.0,
            );
            match reading.f0_hz {
                Some(f0) if decision.may_judge() => frequencies.push(f0),
                _ => {
                    first_refusal.get_or_insert(match decision.reason {
                        AudioGateReason::TooQuiet => Why::TooQuiet,
                        AudioGateReason::NotPeriodic => Why::NotPeriodic,
                        AudioGateReason::AttackWindow => Why::AttackWindow,
                        AudioGateReason::CoachSpeaking => Why::CoachSpeaking,
                        _ => Why::InsufficientReliableWindows,
                    });
                }
            }
        }

        let reliable = frequencies.len() as i64;
        let refuse = |why: Why| Ok(NoteObservationResult::refused(why, total, reliable));
        if reliable < c.min_reliable_windows {
            return refuse(first_refusal.unwrap_or(Why::InsufficientReliableWindows));
        }
        frequencies.sort_by(f64::total_cmp);
        let (Some(&lowest), Some(&highest), Some(&hz)) = (
            frequencies.first(),
            frequencies.last(),
            frequencies.get(frequencies.len() / 2),
        ) else {
            return refuse(Why::InsufficientReliableWindows);
        };
        if abs_cents(highest, lowest) > c.max_spread_cents {
            return refuse(Why::UnstablePitch);
        }
        let midi = round_i64(69.0 + 12.0 * (hz / 440.0).ln() / LN_2)?;
        let center = center_hz(midi);
        if abs_cents(hz, center) > c.max_center_error_cents {
            return refuse(Why::AmbiguousCenter);
        }
        Ok(NoteObservationResult {
            reason: Why::Observed,
            total_windows: total,
            reliable_windows: reliable,
            observation: Some(NoteObservation {
                hz,
                midi,
                cents_from_center: cents(hz, center),
            }),
        })
    }
}
