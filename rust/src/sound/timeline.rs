//! Vuruş ↔ mikrofon saati (Dart `MetronomeTimeline`, `MetronomeBeatState`, `CaptureClockEstimator`;
//! `lib/app/practice/loop/metronome.dart`). Saatler girdidir; burada saat okunmaz.

use super::{check, SoundError};

/// Vuruş sayılarını yakalama saatine bağlar. `source` ve `calibrated` alanları ekran bilgisidir,
/// hesabı değiştirmez; burada yoktur.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MetronomeTimeline {
    sample_rate: i64,
    frames_per_beat: i64,
    origin_us: i64,
}

impl MetronomeTimeline {
    /// `latency_correction_us`: ölçülen gidiş-dönüş eksi `output_latency_us`.
    ///
    /// # Errors
    /// Hız ya da vuruş uzunluğu sıfır veya altıysa (Dart burada kabul eder, hesapta hata verir).
    pub fn new(
        anchor_us: i64,
        sample_rate: i64,
        frames_per_beat: i64,
        output_latency_us: i64,
        latency_correction_us: i64,
    ) -> Result<Self, SoundError> {
        check(sample_rate > 0 && frames_per_beat > 0)?;
        Ok(Self {
            sample_rate,
            frames_per_beat,
            origin_us: anchor_us
                .wrapping_add(output_latency_us)
                .wrapping_add(latency_correction_us),
        })
    }

    #[must_use]
    pub fn beat_us(&self) -> f64 {
        self.frames_per_beat as f64 * 1e6 / self.sample_rate as f64
    }

    /// `beat` vuruşunun duyulduğu an (kesirli vuruş olur).
    ///
    /// # Errors
    /// Sonlu olmayan vuruş.
    pub fn beat_time_us(&self, beat: f64) -> Result<i64, SoundError> {
        let at = (beat * self.frames_per_beat as f64 * 1e6 / self.sample_rate as f64).round();
        check(at.is_finite())?;
        Ok(self.origin_us.wrapping_add(at as i64))
    }

    /// `t_us` anında duyulan kesirli vuruş (ilk tıktan önce negatif).
    #[must_use]
    pub fn beat_at(&self, t_us: i64) -> f64 {
        t_us.wrapping_sub(self.origin_us) as f64 / self.beat_us()
    }
}

/// Metronomun bir andaki yeri.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct BeatState {
    /// İlk tıktan önce −1.
    pub beat: i64,
    pub beat_in_bar: i64,
    /// Tıkta 0, sonraki tıktan hemen önce 1'e yakın.
    pub phase: f64,
    /// Kalan ön sayım vuruşu, şimdiki dahil; ders başlayınca 0.
    pub count_in_remaining: i64,
}

impl BeatState {
    /// # Errors
    /// Ölçüdeki vuruş sayısı sıfır ya da altıysa.
    pub fn at(
        timeline: &MetronomeTimeline,
        now_us: i64,
        beats_per_bar: i64,
        count_in_beats: i64,
    ) -> Result<Self, SoundError> {
        check(beats_per_bar > 0)?;
        let b = timeline.beat_at(now_us);
        if b < 0.0 {
            return Ok(Self {
                beat: -1,
                beat_in_bar: -1,
                phase: 0.0,
                count_in_remaining: count_in_beats,
            });
        }
        let beat = b.floor() as i64;
        Ok(Self {
            beat,
            beat_in_bar: beat % beats_per_bar,
            phase: b - beat as f64,
            count_in_remaining: count_in_beats.saturating_sub(beat).max(0),
        })
    }
}

/// İki ses parçası arasında yakalama saatini yerel saatten tahmin eder; geriye gitmez.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CaptureClock {
    /// Son parçanın sonu: yakalama saati, yerel saat.
    end: Option<(i64, i64)>,
    last_us: i64,
}

impl Default for CaptureClock {
    fn default() -> Self {
        Self {
            end: None,
            last_us: -1 << 62,
        }
    }
}

impl CaptureClock {
    #[must_use]
    pub fn ready(&self) -> bool {
        self.end.is_some()
    }

    /// # Errors
    /// Hız sıfır ya da altıysa.
    pub fn observe_chunk(
        &mut self,
        start_us: i64,
        sample_count: i64,
        sample_rate: i64,
        local_now_us: i64,
    ) -> Result<(), SoundError> {
        check(sample_rate > 0)?;
        let length = (sample_count as f64 * 1e6 / sample_rate as f64).round() as i64;
        self.end = Some((start_us.wrapping_add(length), local_now_us));
        Ok(())
    }

    /// Yakalama saatinde "şimdi"; henüz parça gelmediyse `None`.
    pub fn now_us(&mut self, local_now_us: i64) -> Option<i64> {
        let (end, local) = self.end?;
        let now = end.wrapping_add(local_now_us.wrapping_sub(local));
        self.last_us = self.last_us.max(now);
        Some(self.last_us)
    }

    pub fn reset(&mut self) {
        *self = Self::default();
    }
}
