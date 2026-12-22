//! Metronom tıkı, planı ve tık akışı (Dart `lib/app/practice/loop/metronome.dart`) ile deneme tıkı
//! (`lib/app/audio/practice_cue.dart`).
//!
//! `n`. vuruş, akışın `n * frames_per_beat` karesinde başlar; vuruş ızgarası bu yüzden örneği
//! örneğine kesindir.

use std::f64::consts::PI;

use super::{check, frames, player_rate, SoundError, MAX_FRAMES};

/// Tık bandı: başlangıç algılayıcının 4 kHz sınırının üstünde.
pub const CLICK_HZ: f64 = 6000.0;
/// Tık akışının tempo aralığı (BPM).
pub const MIN_BPM: f64 = 20.0;
pub const MAX_BPM: f64 = 300.0;

/// Kosinüs yükseliş, sonda yaklaşık −60 dB'e inen üstel sönüm. `level(yükseliş, sönüm)`: iki Dart
/// işlevi genliği farklı sırayla çarpar.
fn burst(
    rate: f64,
    hz: f64,
    count: usize,
    attack_seconds: f64,
    level: impl Fn(f64, f64) -> f64,
) -> Vec<f64> {
    let attack = (rate * attack_seconds).round().max(1.0);
    let decay = 1000.0_f64.ln() / count as f64;
    (0..count)
        .map(|i| {
            let i = i as f64;
            let rise = if i < attack {
                0.5 - 0.5 * (PI * i / attack).cos()
            } else {
                1.0
            };
            level(rise, (-decay * i).exp()) * (2.0 * PI * hz * i / rate).sin()
        })
        .collect()
}

/// Tek tık (Dart `metronomeClick`).
///
/// # Errors
/// Hız 44,1/48 kHz değilse, genlik `(0, 1]` ya da süre 2..=100 ms dışındaysa, frekans sonlu değilse.
pub fn metronome_click(
    sample_rate: i64,
    frequency_hz: f64,
    amplitude: f64,
    milliseconds: i64,
) -> Result<Vec<f64>, SoundError> {
    let rate = player_rate(sample_rate)?;
    check(frequency_hz.is_finite() && amplitude > 0.0 && amplitude <= 1.0)?;
    check((2..=100).contains(&milliseconds))?;
    let count = frames(((sample_rate * milliseconds) as f64 / 1000.0).round())?;
    Ok(burst(rate, frequency_hz, count, 0.001, |rise, decay| {
        amplitude * rise * decay
    }))
}

/// Çıkış yolunu denemek için kısa ton (Dart `practiceTestClick`).
///
/// # Errors
/// Hız 44,1/48 kHz değilse; frekans `(0, hız/2)`, genlik `(0, 1]` ya da süre (0, 2 s] dışındaysa.
pub fn practice_test_click(
    sample_rate: i64,
    frequency_hz: f64,
    duration_us: i64,
    amplitude: f64,
) -> Result<Vec<f64>, SoundError> {
    let rate = player_rate(sample_rate)?;
    check(frequency_hz > 0.0 && frequency_hz < rate / 2.0)?;
    check(amplitude > 0.0 && amplitude <= 1.0)?;
    let count = frames((sample_rate.saturating_mul(duration_us) as f64 / 1e6).round())?;
    check(count > 0 && count as f64 <= rate * 2.0)?;
    Ok(burst(rate, frequency_hz, count, 0.002, |rise, decay| {
        amplitude * (rise * decay)
    }))
}

/// Bir çıkış akışındaki metronom ayarı (Dart `MetronomePlan`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct MetronomePlan {
    bpm: f64,
    sample_rate: i64,
    beats_per_bar: i64,
    count_in_bars: i64,
}

impl MetronomePlan {
    /// # Errors
    /// Hız 44,1/48 kHz, tempo 20..=300, ölçü 1..=12 vuruş, ön sayım 0..=2 ölçü dışındaysa.
    pub fn new(
        bpm: f64,
        sample_rate: i64,
        beats_per_bar: i64,
        count_in_bars: i64,
    ) -> Result<Self, SoundError> {
        player_rate(sample_rate)?;
        check((MIN_BPM..=MAX_BPM).contains(&bpm))?;
        check((1..=12).contains(&beats_per_bar) && (0..=2).contains(&count_in_bars))?;
        Ok(Self {
            bpm,
            sample_rate,
            beats_per_bar,
            count_in_bars,
        })
    }

    /// Vuruş başına tam kare: her vuruş tam bir karede başlar.
    #[must_use]
    pub fn frames_per_beat(&self) -> i64 {
        ((self.sample_rate * 60) as f64 / self.bpm).round() as i64
    }

    #[must_use]
    pub fn count_in_beats(&self) -> i64 {
        self.count_in_bars * self.beats_per_bar
    }

    /// `beat` vuruşunun başladığı kare (0 = ilk ön sayım tıkı).
    #[must_use]
    pub fn click_frame(&self, beat: i64) -> i64 {
        beat.wrapping_mul(self.frames_per_beat())
    }

    #[must_use]
    pub fn is_accent(&self, beat: i64) -> bool {
        beat % self.beats_per_bar == 0
    }
}

/// İki tık biçimi: vurgulu olan daha yüksek ve biraz daha uzun (Dart `MetronomeClicks`).
#[derive(Debug, Clone, PartialEq)]
pub struct MetronomeClicks {
    pub accent: Vec<f64>,
    pub beat: Vec<f64>,
}

impl MetronomeClicks {
    /// # Errors
    /// Hız 44,1/48 kHz değilse.
    pub fn for_sample_rate(sample_rate: i64) -> Result<Self, SoundError> {
        Ok(Self {
            accent: metronome_click(sample_rate, CLICK_HZ, 0.8, 22)?,
            beat: metronome_click(sample_rate, CLICK_HZ, 0.5, 14)?,
        })
    }
}

/// Sonsuz tık akışının herhangi bir aralığını üretir (Dart `ClickTrackRenderer`).
#[derive(Debug, Clone)]
pub struct ClickTrackRenderer {
    plan: MetronomePlan,
    clicks: MetronomeClicks,
}

impl ClickTrackRenderer {
    /// # Errors
    /// Bir tık bir vuruştan uzunsa.
    pub fn new(plan: MetronomePlan, clicks: MetronomeClicks) -> Result<Self, SoundError> {
        let beat = plan.frames_per_beat();
        check(clicks.accent.len() as i64 <= beat && clicks.beat.len() as i64 <= beat)?;
        Ok(Self { plan, clicks })
    }

    /// Akışın `[start_frame, start_frame + frame_count)` kareleri.
    ///
    /// # Errors
    /// Negatif, çok uzun ya da `i64`'ü taşıran aralık.
    pub fn render(&self, start_frame: i64, frame_count: i64) -> Result<Vec<f64>, SoundError> {
        check(start_frame >= 0 && (0..=MAX_FRAMES as i64).contains(&frame_count))?;
        // Son vuruşun bir ötesi de hesaplanır.
        let room = MAX_FRAMES as i64 * 2;
        check(start_frame <= i64::MAX - room)?;
        let end = start_frame + frame_count;
        let mut out = vec![0.0; frame_count as usize];
        // Önceki vuruşun tıkı hâlâ sürüyor olabilir.
        let mut beat = (start_frame / self.plan.frames_per_beat() - 1).max(0);
        while self.plan.click_frame(beat) < end {
            let click = if self.plan.is_accent(beat) {
                &self.clicks.accent
            } else {
                &self.clicks.beat
            };
            let at = self.plan.click_frame(beat);
            let into = (start_frame - at).max(0) as usize;
            let from = (at - start_frame).max(0) as usize;
            for (slot, v) in out.iter_mut().skip(from).zip(click.iter().skip(into)) {
                *slot += v;
            }
            beat += 1;
        }
        Ok(out)
    }
}
