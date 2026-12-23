//! Çekilen sert tel (Dart `SyntheticString.pluck`,
//! `packages/ostinato_audio/lib/src/fixture/string_model.dart`) ve ondan yapılan referans nota
//! (`referenceNote`, `lib/app/practice/loop/practice_session_controller.dart`).

use std::f64::consts::PI;

use super::random::DartRandom;
use super::{check, fade_tail, finite, frames, note_hz, peak, SoundError};

/// Tel ayarları; varsayılanlar Dart'ınkilerdir.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Pluck {
    pub f0_hz: f64,
    pub sample_rate: i64,
    pub seconds: f64,
    pub inharmonicity_b: f64,
    pub pluck_position: f64,
    pub fundamental_decay_seconds: f64,
    pub decay_growth_per_partial: f64,
    pub spectral_tilt: f64,
    pub glide_cents: f64,
    pub polarization_detune_cents: f64,
    pub polarization_level: f64,
    pub pick_noise_level: f64,
    pub pre_roll_seconds: f64,
    pub max_partial_hz: f64,
    pub peak: f64,
    pub seed: i64,
}

struct Partial {
    amp: f64,
    hz: f64,
    decay: f64,
    phase_a: f64,
    phase_b: f64,
}

impl Pluck {
    #[must_use]
    pub fn new(f0_hz: f64, sample_rate: i64, seconds: f64) -> Self {
        Self {
            f0_hz,
            sample_rate,
            seconds,
            inharmonicity_b: 1e-4,
            pluck_position: 0.2,
            fundamental_decay_seconds: 2.0,
            decay_growth_per_partial: 0.15,
            spectral_tilt: 1.0,
            glide_cents: 0.0,
            polarization_detune_cents: 0.0,
            polarization_level: 0.0,
            pick_noise_level: 0.05,
            pre_roll_seconds: 0.0,
            max_partial_hz: 8000.0,
            peak: 0.5,
            seed: 1,
        }
    }

    fn partials(&self, rng: &mut DartRandom) -> Vec<Partial> {
        let guard = self.max_partial_hz.min(self.sample_rate as f64 * 0.45);
        let mut out = Vec::new();
        for n in 1..=80 {
            let k = f64::from(n);
            let hz = k * self.f0_hz * (1.0 + self.inharmonicity_b * k * k).sqrt();
            if hz > guard {
                break;
            }
            let comb = (k * PI * self.pluck_position).sin().abs();
            let jitter = 0.85 + 0.3 * rng.next_double();
            let amp = comb * jitter / k.powf(self.spectral_tilt);
            let decay =
                self.fundamental_decay_seconds / (1.0 + self.decay_growth_per_partial * (k - 1.0));
            let phase_a = rng.next_double() * 2.0 * PI;
            out.push(Partial {
                amp,
                hz,
                decay,
                phase_a,
                phase_b: phase_a + 1.3,
            });
        }
        out
    }

    /// Sesi üretir; tepe değeri `peak`.
    ///
    /// # Errors
    /// Frekans, hız ya da süre sıfır veya altıysa, bir ayar sonlu değilse, ses çok uzunsa ya da
    /// hesap sonlu kalmıyorsa.
    pub fn render(&self) -> Result<Vec<f64>, SoundError> {
        finite(&[
            self.f0_hz,
            self.seconds,
            self.inharmonicity_b,
            self.pluck_position,
            self.fundamental_decay_seconds,
            self.decay_growth_per_partial,
            self.spectral_tilt,
            self.glide_cents,
            self.polarization_detune_cents,
            self.polarization_level,
            self.pick_noise_level,
            self.pre_roll_seconds,
            self.max_partial_hz,
            self.peak,
        ])?;
        check(self.f0_hz > 0.0 && self.sample_rate > 0 && self.seconds > 0.0)?;
        let rate = self.sample_rate as f64;
        let pre = frames((self.pre_roll_seconds * rate).round())?;
        let n = frames((self.seconds * rate).round())?;
        let mut rng = DartRandom::new(self.seed);
        let mut partials = self.partials(&mut rng);
        let pol_ratio = 2.0_f64.powf(self.polarization_detune_cents / 1200.0);
        let glide_ratio = 2.0_f64.powf(self.glide_cents / 1200.0) - 1.0;
        let dt = 1.0 / rate;

        let mut out = vec![0.0; pre];
        for i in 0..n {
            let t = i as f64 * dt;
            // Gerilim, temelin genliğinin karesiyle azalır.
            let glide = 1.0 + glide_ratio * (-2.0 * t / self.fundamental_decay_seconds).exp();
            let mut s = 0.0;
            for p in &mut partials {
                let env = (-t / p.decay).exp();
                let w = 2.0 * PI * p.hz * glide * dt;
                p.phase_a += w;
                s += p.amp * env * p.phase_a.sin();
                if self.polarization_level > 0.0 {
                    p.phase_b += w * pol_ratio;
                    s += self.polarization_level * p.amp * env * p.phase_b.sin();
                }
            }
            if self.pick_noise_level > 0.0 && t < 0.01 {
                s += self.pick_noise_level * (rng.next_double() * 2.0 - 1.0) * (1.0 - t / 0.01);
            }
            out.push(s);
        }
        finite(&out)?;
        let top = peak(&out);
        if top > 0.0 {
            let gain = self.peak / top;
            for v in &mut out {
                *v *= gain;
            }
        }
        Ok(out)
    }
}

/// "Bu notayı dinle": 1,2 s, son 50 ms sönerek (Dart `referenceNote`).
///
/// # Errors
/// [`Pluck::render`] ile aynı.
pub fn reference_note(midi: i64, sample_rate: i64) -> Result<Vec<f64>, SoundError> {
    let mut tone = Pluck {
        pick_noise_level: 0.0,
        ..Pluck::new(note_hz(midi as f64), sample_rate, 1.2)
    }
    .render()?;
    fade_tail(&mut tone, frames((sample_rate as f64 * 0.05).round())?);
    Ok(tone)
}
