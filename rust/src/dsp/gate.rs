//! `gate/audio_confidence_gate.dart`'ın BİREBİR portu (OST-064 R2 PR-3).
//!
//! Tahminleyicinin bir sayı döndürmesi ile "öğrenciye bunun hakkında bir şey söylemeye razıyız"
//! arasındaki dürüstlük vanası: üç durum (güvenilir / güvenilmez / geçiş). Öncelik zinciri Dart ile
//! aynıdır: koç konuşuyor → çok sessiz → atak penceresi → periyodik değil → beklenen aralık dışı.
//! Hata türü yok (Dart fırlatmaz); NaN karşılaştırmaları Dart gibi `false` döner.

use std::f64::consts::{LN_10, LN_2};

use super::pitch_source::PitchReading;

/// Motorun bir ses penceresiyle ne yapmasına izin verildiği.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AudioVerdict {
    /// Sinyal ölçmek ve yargılamak için yeterince iyi.
    Reliable,
    /// Bir şey duyduk ama arkasında durmuyoruz.
    Unreliable,
    /// Sinyal iyi görünse bile bilerek yargılamadığımız pencere (nota atağı, yay değişimi).
    Transition,
}

/// Bir pencerenin neden yargılanmadığı.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AudioGateReason {
    Ok,
    TooQuiet,
    NotPeriodic,
    OutOfExpectedRange,
    AttackWindow,
    CoachSpeaking,
}

/// Kapının sonucu.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct AudioGateResult {
    pub verdict: AudioVerdict,
    pub reason: AudioGateReason,
}

impl AudioGateResult {
    const fn new(verdict: AudioVerdict, reason: AudioGateReason) -> Self {
        Self { verdict, reason }
    }

    /// Yalnız `Reliable` pencere yargılanabilir.
    #[must_use]
    pub fn may_judge(&self) -> bool {
        self.verdict == AudioVerdict::Reliable
    }
}

/// Eşikler sürümlü yapılandırmadadır (Dart `AudioGateConfig`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct AudioGateConfig {
    pub min_periodicity: f64,
    /// Algılanan bir onset'ten sonra toplanıp yargılanmayan süre (µs).
    pub attack_window_us: i64,
    /// Kalibre oda tabanının ÜSTÜNDE gereken seviye (mutlak dBFS değil).
    pub min_level_above_floor_db: f64,
}

impl Default for AudioGateConfig {
    fn default() -> Self {
        Self {
            min_periodicity: 0.55,
            attack_window_us: 100_000,
            min_level_above_floor_db: 6.0,
        }
    }
}

/// Ses yolunun dürüstlük vanası (Dart `AudioConfidenceGate`).
#[derive(Debug, Clone, Copy, Default)]
pub struct AudioConfidenceGate {
    config: AudioGateConfig,
}

impl AudioConfidenceGate {
    #[must_use]
    pub fn new(config: AudioGateConfig) -> Self {
        Self { config }
    }

    /// Bir pencereyi değerlendirir. `expected_tolerance_cents` Dart'ta varsayılan 700'dür.
    #[must_use]
    pub fn evaluate(
        &self,
        reading: &PitchReading,
        room_floor_db: f64,
        last_onset_t_us: Option<i64>,
        coach_speaking: bool,
        expected_hz: Option<f64>,
        expected_tolerance_cents: f64,
    ) -> AudioGateResult {
        use AudioGateReason as Why;
        use AudioVerdict as V;
        let cfg = &self.config;

        // Koçun sesi mikrofona girer: V1 savunması zaman kapısı (yankı giderme değil).
        if coach_speaking {
            return AudioGateResult::new(V::Unreliable, Why::CoachSpeaking);
        }
        if reading.rms_db < room_floor_db + cfg.min_level_above_floor_db {
            return AudioGateResult::new(V::Unreliable, Why::TooQuiet);
        }
        // Dart `int` çıkarması VM'de sarar.
        if let Some(last) = last_onset_t_us {
            if reading.t_start_us.wrapping_sub(last) < cfg.attack_window_us {
                return AudioGateResult::new(V::Transition, Why::AttackWindow);
            }
        }
        // Dart: `!hasPitch || periodicity < minPeriodicity`.
        let Some(f0) = reading.f0_hz else {
            return AudioGateResult::new(V::Unreliable, Why::NotPeriodic);
        };
        if reading.periodicity < cfg.min_periodicity {
            return AudioGateResult::new(V::Unreliable, Why::NotPeriodic);
        }
        if let Some(expected) = expected_hz {
            if abs_cents(f0, expected) > expected_tolerance_cents {
                return AudioGateResult::new(V::Unreliable, Why::OutOfExpectedRange);
            }
        }
        AudioGateResult::new(V::Reliable, Why::Ok)
    }
}

/// İki frekans arasındaki mutlak uzaklık, cent (Dart `absCents`).
#[must_use]
pub fn abs_cents(a: f64, b: f64) -> f64 {
    (1200.0 * (a / b).ln() / LN_2).abs()
}

/// İşaretli uzaklık, cent: pozitif = `a`, `b`'ye göre diyez (Dart `cents`).
#[must_use]
pub fn cents(a: f64, b: f64) -> f64 {
    1200.0 * (a / b).ln() / LN_2
}

/// dBFS cinsinden RMS seviyesi (Dart `rmsDb`): boş ya da ≈ sessiz → −160.
#[must_use]
pub fn rms_db(samples: &[f64]) -> f64 {
    if samples.is_empty() {
        return -160.0;
    }
    let mut sum = 0.0_f64;
    for v in samples {
        sum += v * v;
    }
    let rms = (sum / samples.len() as f64).sqrt();
    if rms <= 1e-9 {
        return -160.0;
    }
    20.0 * rms.ln() / LN_10
}
