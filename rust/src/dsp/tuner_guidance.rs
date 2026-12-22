//! Akort ekranının saf kuralları (OST-066 R4, O2-137). Dart kaynakları:
//! `lib/app/tuner/{tuner_analysis,tuner_guidance,tunings}.dart` ve gitar gözleminin oturum akordu
//! (`lib/app/audio/guitar_note_observation_controller.dart`: `measureSessionTuning`,
//! `nextNoteTuning`).
//!
//! Tel güvenliği sırası Dart ile aynıdır: düşük güven → yeniden çal; oktav kuşkusu → yön yok;
//! dört yarım sesten uzak → tel sor; bir yarım sesten tiz → gevşet; sonra bant.

use std::f64::consts::LN_2;

use super::attack_locator::AttackLocator;
use super::note_evaluator::{round_i64, NoteError};
use super::precise_tuner::{
    MeasureOptions, PreciseTuner, PreciseTunerProfile, TunerError, TunerRefusal, TunerResult,
    TuningMeasurement,
};

/// "Akortlu" bandı (cent), ekranda yazılı.
pub const DEFAULT_TOLERANCE_CENTS: f64 = 5.0;
/// Otomatik kip bu uzaklıktan sonra tele kilitlenmez (yarım ses).
pub const AUTO_LOCK_SEMITONES: f64 = 4.0;
/// Hedefin bu kadar üstünden sonra yalnız "gevşet" denir (yarım ses).
pub const TOO_HIGH_SEMITONES: f64 = 1.0;
/// Oktav kuşkusu penceresi (yarım ses).
pub const OCTAVE_WINDOW_SEMITONES: f64 = 0.5;
/// Saldırının tamponda "görülmüş" sayılması için en az uzaklık (ms).
pub const MIN_VISIBLE_ATTACK_MS: i64 = 20;

/// Dart `TuningPreset`in sayısal kısmı (adlar ekran metnidir, burada yok).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TuningPreset {
    pub id: &'static str,
    /// Kalın telden inceye; ukulelede çalanın tuttuğu sıra.
    pub midis: &'static [i64],
    pub prefer_flats: bool,
}

const fn preset(id: &'static str, midis: &'static [i64], prefer_flats: bool) -> TuningPreset {
    TuningPreset {
        id,
        midis,
        prefer_flats,
    }
}

/// Dart `TuningPresets.all`, aynı sırada.
pub const PRESETS: [TuningPreset; 9] = [
    preset("guitar.standard", &[40, 45, 50, 55, 59, 64], false),
    preset("guitar.drop_d", &[38, 45, 50, 55, 59, 64], false),
    preset("guitar.half_step_down", &[39, 44, 49, 54, 58, 63], true),
    preset("guitar.dadgad", &[38, 45, 50, 55, 57, 62], false),
    preset("guitar.open_g", &[38, 43, 50, 55, 59, 62], false),
    preset("bass.four", &[28, 33, 38, 43], false),
    preset("bass.five", &[23, 28, 33, 38, 43], false),
    preset("ukulele.standard", &[67, 60, 64, 69], false),
    preset("ukulele.low_g", &[55, 60, 64, 69], false),
];

/// MIDI notasının frekansı.
#[must_use]
pub fn midi_to_hz(midi: f64, a4_hz: f64) -> f64 {
    a4_hz * 2.0_f64.powf((midi - 69.0) / 12.0)
}

/// Frekansın kesirli MIDI notası.
#[must_use]
pub fn hz_to_midi(hz: f64, a4_hz: f64) -> f64 {
    69.0 + 12.0 * (hz / a4_hz).ln() / LN_2
}

/// Bilimsel nota adı (`E2`, `D♯3`, `E♭4`; Do4 = 60).
#[must_use]
pub fn midi_note_name(midi: i64, flats: bool) -> String {
    const SHARPS: [&str; 12] = [
        "C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B",
    ];
    const FLATS: [&str; 12] = [
        "C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B",
    ];
    let names = if flats { &FLATS } else { &SHARPS };
    let name = names
        .get(midi.rem_euclid(12) as usize)
        .copied()
        .unwrap_or("");
    format!("{name}{}", midi / 12 - 1)
}

/// Ölçümün ekrana indirgenmiş hâli (Dart `TunerPitch`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TunerPitch {
    pub f0_hz: f64,
    /// Saldırı görüldü, okumalar sıkı yayılımda uyuştu, geç okuma yedeği değil.
    pub confident: bool,
}

/// Dart `TunerAnalysis`: ya okuma ya ret.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum TunerAnalysis {
    Reading(TunerPitch),
    Refused(TunerRefusal),
}

fn needed_ms(p: &PreciseTunerProfile) -> i64 {
    let readings = p
        .reading_hop_ms
        .wrapping_mul(p.min_readings.wrapping_sub(1));
    p.skip_after_attack_ms
        .wrapping_add(p.reading_window_ms)
        .wrapping_add(readings)
}

/// Profil başına tampon uzunluğu (ms).
#[must_use]
pub fn tuner_buffer_ms(p: &PreciseTunerProfile) -> i64 {
    needed_ms(p).wrapping_add(600)
}

/// Dart `analyzeTunerBuffer`.
///
/// # Errors
/// Geçersiz ses hızı ya da alt katman hatası.
pub fn analyze_tuner_buffer(
    samples: &[f64],
    sample_rate: i64,
    profile: PreciseTunerProfile,
    room_floor_db: Option<f64>,
    a4_hz: f64,
) -> Result<TunerAnalysis, TunerError> {
    let required = needed_ms(&profile).wrapping_mul(sample_rate) as f64 / 1000.0;
    let attack = AttackLocator::default().last_usable_attack(
        samples,
        sample_rate,
        required.round() as i64,
        None,
        None,
    )?;
    let Some(attack) = attack else {
        return Ok(TunerAnalysis::Refused(TunerRefusal::InsufficientSamples));
    };
    let opts = MeasureOptions {
        attack_index: Some(attack),
        room_floor_db,
        ..MeasureOptions::default()
    };
    let max_spread = profile.max_spread_cents;
    match PreciseTuner::new(profile, a4_hz).measure(samples, sample_rate, opts, None)? {
        TunerResult::Refused(why) => Ok(TunerAnalysis::Refused(why)),
        TunerResult::Measured(m) => {
            let visible = MIN_VISIBLE_ATTACK_MS.wrapping_mul(sample_rate) as f64 / 1000.0;
            let seen = attack as f64 >= visible;
            Ok(TunerAnalysis::Reading(TunerPitch {
                f0_hz: m.f0_hz,
                confident: seen && !m.from_late_readings && m.spread_cents <= max_spread,
            }))
        }
    }
}

/// Dart `measureSessionTuning`: gitar profiliyle oturum akordu; ölçüm yoksa `None`.
///
/// # Errors
/// Geçersiz ses hızı ya da alt katman hatası.
pub fn measure_session_tuning(
    samples: &[f64],
    sample_rate: i64,
    room_floor_db: f64,
) -> Result<Option<TuningMeasurement>, TunerError> {
    if samples.is_empty() {
        return Ok(None);
    }
    let opts = MeasureOptions {
        room_floor_db: Some(room_floor_db),
        ..MeasureOptions::default()
    };
    let tuner = PreciseTuner::new(PreciseTunerProfile::GUITAR, 440.0);
    Ok(match tuner.measure(samples, sample_rate, opts, None)? {
        TunerResult::Measured(m) => Some(m),
        TunerResult::Refused(_) => None,
    })
}

/// Oturum akordunun durumu (Dart `NoteTuning`); sıra kötüye doğru artar.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum NoteTuning {
    Unknown,
    InTune,
    Check,
    TuneFirst,
}

impl NoteTuning {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Unknown => "unknown",
            Self::InTune => "inTune",
            Self::Check => "check",
            Self::TuneFirst => "tuneFirst",
        }
    }
}

/// Yeni ölçümün (mutlak cent) ardından durum: bir durumdan çıkmak sınırı 2 cent geçmeyi ister.
#[must_use]
pub fn next_note_tuning(current: NoteTuning, abs_cents: f64) -> NoteTuning {
    const CHECK_CENTS: f64 = 20.0;
    const FIRST_CENTS: f64 = 30.0;
    const HYSTERESIS_CENTS: f64 = 2.0;
    let band = |a: f64| {
        if a > FIRST_CENTS {
            NoteTuning::TuneFirst
        } else if a > CHECK_CENTS {
            NoteTuning::Check
        } else {
            NoteTuning::InTune
        }
    };
    let plain = band(abs_cents);
    if current == NoteTuning::Unknown || plain == current {
        return plain;
    }
    if plain > current {
        band(abs_cents - HYSTERESIS_CENTS)
    } else {
        band(abs_cents + HYSTERESIS_CENTS)
    }
}

/// Dart `TunerMode`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TunerMode {
    Auto,
    /// Çalan teli kendi seçti (seçim yoksa `None`).
    Manual(Option<i64>),
    Chromatic,
}

/// Dart `TunerReadoutKind`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ReadoutKind {
    Listening,
    CouldNotMeasure,
    PlayAgain,
    OctaveUnclear,
    ChooseString,
    TooHigh,
    Measured,
    InTune,
}

impl ReadoutKind {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Listening => "listening",
            Self::CouldNotMeasure => "couldNotMeasure",
            Self::PlayAgain => "playAgain",
            Self::OctaveUnclear => "octaveUnclear",
            Self::ChooseString => "chooseString",
            Self::TooHigh => "tooHigh",
            Self::Measured => "measured",
            Self::InTune => "inTune",
        }
    }
}

/// Dart `CouldNotMeasureReason`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CouldNotMeasureReason {
    TooQuiet,
    Unclear,
}

impl CouldNotMeasureReason {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::TooQuiet => "tooQuiet",
            Self::Unclear => "unclear",
        }
    }
}

/// Dart `TuneDirection`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TuneDirection {
    Tighten,
    Loosen,
    None,
}

impl TuneDirection {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Tighten => "tighten",
            Self::Loosen => "loosen",
            Self::None => "none",
        }
    }
}

/// Dart `TunerReadout`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TunerReadout {
    pub kind: ReadoutKind,
    pub string_index: Option<usize>,
    pub target_midi: Option<i64>,
    /// Yalnız `Measured` ve `InTune` için dolu.
    pub cents: Option<f64>,
    pub nearest_midi: Option<i64>,
    pub direction: TuneDirection,
    pub reason: Option<CouldNotMeasureReason>,
}

impl TunerReadout {
    /// Yalnız türü olan sonuç.
    #[must_use]
    pub fn of(kind: ReadoutKind) -> Self {
        Self {
            kind,
            string_index: None,
            target_midi: None,
            cents: None,
            nearest_midi: None,
            direction: TuneDirection::None,
            reason: None,
        }
    }

    /// Bant kararı: akortlu, yoksa gevşet ya da ger.
    fn banded(cents: f64, tolerance: f64) -> Self {
        let (kind, direction) = if cents.abs() <= tolerance {
            (ReadoutKind::InTune, TuneDirection::None)
        } else if cents > 0.0 {
            (ReadoutKind::Measured, TuneDirection::Loosen)
        } else {
            (ReadoutKind::Measured, TuneDirection::Tighten)
        };
        Self {
            cents: Some(cents),
            direction,
            ..Self::of(kind)
        }
    }
}

/// Dart `guideTuner`; `analysis` yoksa henüz ölçüm yoktur (dinleniyor).
///
/// # Errors
/// Boş akort ya da sonlu olmayan ara değer (`a4_hz` sıfır gibi).
pub fn guide_tuner(
    mode: TunerMode,
    midis: &[i64],
    analysis: Option<TunerAnalysis>,
    a4_hz: f64,
    tolerance_cents: f64,
) -> Result<TunerReadout, NoteError> {
    let reading = match analysis {
        None | Some(TunerAnalysis::Refused(TunerRefusal::InsufficientSamples)) => {
            return Ok(TunerReadout::of(ReadoutKind::Listening));
        }
        Some(TunerAnalysis::Refused(why)) => {
            return Ok(TunerReadout {
                reason: Some(if why == TunerRefusal::TooQuiet {
                    CouldNotMeasureReason::TooQuiet
                } else {
                    CouldNotMeasureReason::Unclear
                }),
                ..TunerReadout::of(ReadoutKind::CouldNotMeasure)
            });
        }
        Some(TunerAnalysis::Reading(r)) => r,
    };
    if !reading.confident || !reading.f0_hz.is_finite() || reading.f0_hz <= 0.0 {
        return Ok(TunerReadout::of(ReadoutKind::PlayAgain));
    }
    let exact = hz_to_midi(reading.f0_hz, a4_hz);
    let nearest = round_i64(exact)?;
    let near = |kind: ReadoutKind| TunerReadout {
        nearest_midi: Some(nearest),
        ..TunerReadout::of(kind)
    };

    let index = match mode {
        TunerMode::Chromatic => {
            return Ok(TunerReadout {
                nearest_midi: Some(nearest),
                target_midi: Some(nearest),
                ..TunerReadout::banded((exact - nearest as f64) * 100.0, tolerance_cents)
            });
        }
        TunerMode::Manual(selected) => {
            let chosen = selected.and_then(|i| usize::try_from(i).ok());
            match chosen.filter(|&i| i < midis.len()) {
                Some(i) => i,
                None => return Ok(near(ReadoutKind::ChooseString)),
            }
        }
        TunerMode::Auto => {
            // Eşit uzaklıkta ilk tel kalır (kesin küçük).
            let mut best = (0_usize, f64::INFINITY);
            for (i, &m) in midis.iter().enumerate() {
                let distance = (exact - m as f64).abs();
                if distance < best.1 {
                    best = (i, distance);
                }
            }
            best.0
        }
    };
    let target = midis.get(index).copied().ok_or(NoteError::BadArgument)?;
    let semitones = exact - target as f64;
    let manual = mode != TunerMode::Auto;
    let named = manual.then_some(index);

    // Elle kipte yalnız seçilen telin oktavı kuşkulu; otomatikte her telinki olabilir.
    let octave_of = |m: i64| {
        [-24, -12, 12, 24]
            .iter()
            .any(|k| (exact - m.wrapping_add(*k) as f64).abs() <= OCTAVE_WINDOW_SEMITONES)
    };
    let octave_unclear = if manual {
        octave_of(target)
    } else {
        midis.iter().any(|&m| octave_of(m))
    };
    if semitones.abs() > TOO_HIGH_SEMITONES && octave_unclear {
        return Ok(TunerReadout {
            string_index: named,
            ..near(ReadoutKind::OctaveUnclear)
        });
    }
    if semitones.abs() > AUTO_LOCK_SEMITONES {
        return Ok(TunerReadout {
            string_index: named,
            ..near(ReadoutKind::ChooseString)
        });
    }
    if semitones > TOO_HIGH_SEMITONES {
        return Ok(TunerReadout {
            string_index: Some(index),
            target_midi: Some(target),
            direction: TuneDirection::Loosen,
            ..near(ReadoutKind::TooHigh)
        });
    }
    Ok(TunerReadout {
        string_index: Some(index),
        target_midi: Some(target),
        nearest_midi: Some(nearest),
        ..TunerReadout::banded(semitones * 100.0, tolerance_cents)
    })
}

/// Dart `StringTuneState`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StringTuneState {
    Pending,
    Low,
    High,
    InTune,
}

impl StringTuneState {
    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Pending => "pending",
            Self::Low => "low",
            Self::High => "high",
            Self::InTune => "inTune",
        }
    }
}

/// Tel başına ilerleme (Dart `TunerSessionState`): tel ancak art arda `confirmations` akortlu
/// sonuçtan sonra işaretlenir.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TunerSession {
    states: Vec<StringTuneState>,
    confirmations: i64,
    streak: Option<(usize, i64)>,
    focus: usize,
}

impl TunerSession {
    /// Ekran `confirmations` için 2 kullanır.
    #[must_use]
    pub fn new(string_count: usize, confirmations: i64) -> Self {
        Self {
            states: vec![StringTuneState::Pending; string_count],
            confirmations,
            streak: None,
            focus: 0,
        }
    }

    #[must_use]
    pub fn states(&self) -> &[StringTuneState] {
        &self.states
    }

    #[must_use]
    pub fn focus(&self) -> usize {
        self.focus
    }

    #[must_use]
    pub fn in_tune_count(&self) -> usize {
        let done = |s: &&StringTuneState| **s == StringTuneState::InTune;
        self.states.iter().filter(done).count()
    }

    #[must_use]
    pub fn all_in_tune(&self) -> bool {
        self.in_tune_count() == self.states.len()
    }

    /// Çalan bir tel seçti; geçersiz indeks yok sayılır.
    pub fn select(&mut self, index: i64) {
        let chosen = usize::try_from(index).ok();
        if let Some(i) = chosen.filter(|&i| i < self.states.len()) {
            self.focus = i;
        }
    }

    /// Sonucu işler; bu sonuç bir teli YENİ doğruladıysa `true`.
    pub fn apply(&mut self, readout: &TunerReadout) -> bool {
        let slot = readout
            .string_index
            .and_then(|i| self.states.get_mut(i).map(|s| (i, s)));
        let Some((i, state)) = slot else {
            if readout.kind != ReadoutKind::Listening {
                self.streak = None;
            }
            return false;
        };
        match readout.kind {
            ReadoutKind::InTune => {
                let count = match self.streak {
                    Some((string, n)) if string == i => n + 1,
                    _ => 1,
                };
                self.streak = Some((i, count));
                if count >= self.confirmations && *state != StringTuneState::InTune {
                    *state = StringTuneState::InTune;
                    self.move_focus_from(i);
                    return true;
                }
            }
            ReadoutKind::Measured | ReadoutKind::TooHigh => {
                self.streak = None;
                *state = if readout.direction == TuneDirection::Loosen {
                    StringTuneState::High
                } else {
                    StringTuneState::Low
                };
                self.focus = i;
            }
            _ => self.streak = None,
        }
        false
    }

    /// Odağı sıradaki akortsuz tele taşır; hepsi akortluysa yerinde kalır.
    fn move_focus_from(&mut self, i: usize) {
        let count = self.states.len();
        let next = (1..count)
            .map(|step| (i + step) % count)
            .find(|&s| self.states.get(s) != Some(&StringTuneState::InTune));
        if let Some(next) = next {
            self.focus = next;
        }
    }
}
