//! Alıştırma sorusunun sesi (Dart `lib/app/drill/drill_sound.dart`).

use std::f64::consts::PI;

use super::click::MetronomeClicks;
use super::string::Pluck;
use super::{add, check, fade_tail, finite, frames, note_hz, player_rate, to_output, SoundError};

/// Notanın ses rengi.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DrillTimbre {
    /// Sönen harmonikler, yumuşak atak.
    Piano,
    /// Pratik ekranının sert tel modeli.
    String,
    /// Metronom tıkı; `gain` 0,75 ve üstünde vurgulu.
    Click,
}

/// Bir nota; `midi` kesirli olabilir (60,5 = C4 + 50 cent).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct DrillNote {
    pub at: f64,
    pub midi: f64,
    pub seconds: f64,
    pub gain: f64,
    pub timbre: DrillTimbre,
}

fn piano(midi: f64, seconds: f64, rate: f64) -> Result<Vec<f64>, SoundError> {
    let f0 = note_hz(midi);
    let n = frames((seconds * rate).round())?;
    let mut out = vec![0.0; n];
    let attack = frames((0.006 * rate).round())?;
    let release = frames((0.08 * rate).round())?.min(n);
    for k in 1..=10 {
        let k = f64::from(k);
        let f = k * f0 * (1.0 + 3e-4 * k * k).sqrt();
        if f > rate * 0.45 {
            break;
        }
        let amp = 0.35 / k.powf(1.3);
        let decay = 1.4 / k.sqrt();
        let w = 2.0 * PI * f / rate;
        for (i, v) in out.iter_mut().enumerate() {
            let i = i as f64;
            *v += amp * (-i / rate / decay).exp() * (w * i).sin();
        }
    }
    for (i, v) in out.iter_mut().take(attack).enumerate() {
        *v *= i as f64 / attack as f64;
    }
    fade_tail(&mut out, release);
    Ok(out)
}

fn string(midi: f64, seconds: f64, sample_rate: i64) -> Result<Vec<f64>, SoundError> {
    let mut tone = Pluck {
        pick_noise_level: 0.0,
        ..Pluck::new(note_hz(midi), sample_rate, seconds)
    }
    .render()?;
    let release = frames((0.05 * sample_rate as f64).round())?.min(tone.len());
    fade_tail(&mut tone, release);
    Ok(tone)
}

/// Tek kanallı ses, tepe en çok 0,8 (Dart `renderDrillSound`).
///
/// # Errors
/// Oynatıcının almadığı hız, boş nota listesi, negatif ya da sonlu olmayan değer.
pub fn render_drill_sound(notes: &[DrillNote], sample_rate: i64) -> Result<Vec<f32>, SoundError> {
    let rate = player_rate(sample_rate)?;
    check(!notes.is_empty())?;
    for n in notes {
        finite(&[n.at, n.midi, n.seconds, n.gain])?;
    }
    let end = notes.iter().fold(0.0, |m, n| f64::max(m, n.at + n.seconds));
    let mut mix = vec![0.0; frames(((end + 0.4) * rate).ceil())?];
    let clicks = MetronomeClicks::for_sample_rate(sample_rate)?;
    for n in notes {
        let start = frames((n.at * rate).round())?;
        match n.timbre {
            DrillTimbre::Piano => add(&mut mix, &piano(n.midi, n.seconds, rate)?, start, n.gain),
            DrillTimbre::String => {
                add(
                    &mut mix,
                    &string(n.midi, n.seconds, sample_rate)?,
                    start,
                    n.gain,
                );
            }
            DrillTimbre::Click if n.gain >= 0.75 => add(&mut mix, &clicks.accent, start, 1.0),
            DrillTimbre::Click => add(&mut mix, &clicks.beat, start, 1.0),
        }
    }
    finite(&mix)?;
    Ok(to_output(&mix))
}
