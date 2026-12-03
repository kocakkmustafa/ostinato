//! `packages/ostinato_audio/lib/src/pitch/pitch_source.dart`'ın portu (OST-064 R2).
//!
//! Düz veri yapısı + dar arayüz: perde kestiricisi seçimini (YIN, pYIN, …) uygulamanın
//! geri kalanından ayıran dikiş. Aralık (`t_start_us`..`t_end_us`) taşır, anlık değil.

use super::fft::DspError;

/// Bir ses penceresi üzerinde tek perde kestirimi.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct PitchReading {
    /// Pencere başlangıcı (paylaşılan monoton saat, µs).
    pub t_start_us: i64,
    /// Pencere sonu (µs).
    pub t_end_us: i64,
    /// Temel frekans (Hz); kestirici bir periyodiklik bulamadıysa `None`.
    pub f0_hz: Option<f64>,
    /// 0..1, yüksek = daha periyodik (`1 - aperiodiklik`).
    pub periodicity: f64,
    /// Pencere seviyesi, dBFS.
    pub rms_db: f64,
}

impl PitchReading {
    /// Perde bulundu mu (`f0_hz` dolu mu)?
    #[must_use]
    pub fn has_pitch(&self) -> bool {
        self.f0_hz.is_some()
    }

    /// Pencere uzunluğu, µs (Dart `windowLength`).
    #[must_use]
    pub fn window_length_us(&self) -> i64 {
        self.t_end_us.wrapping_sub(self.t_start_us)
    }
}

/// "Hangi kütüphane perde kestirir" ile uygulamanın geri kalanı arasındaki dar dikiş.
pub trait PitchSource {
    /// [-1, 1] aralığında tek kanallı bir pencereyi inceler; `t_start_us`
    /// `samples[0]`'ın yakalama zamanıdır.
    ///
    /// # Errors
    /// Dart'ın istisna fırlattığı girdilerde (örn. `sample_rate == 0`).
    fn analyze(
        &self,
        samples: &[f64],
        sample_rate: i64,
        t_start_us: i64,
    ) -> Result<PitchReading, DspError>;

    /// Bu kaynağın bildireceği en düşük ve en yüksek temel frekans (Hz).
    fn range(&self) -> (f64, f64);
}
