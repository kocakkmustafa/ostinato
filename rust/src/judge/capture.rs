//! Son saniyelerin kaydı ve metronom bandını atan süzgeç (Dart `CaptureBuffer`, `CaptureSlice`,
//! `ClickBandReject`; `practice_judge.dart`). Yalnız bellekte; [`CaptureBuffer::clear`] tuttuğunu
//! sıfırlar.

use std::collections::VecDeque;
use std::f64::consts::{LN_10, PI};

use crate::dsp::attack_locator::dart_max;
use crate::dsp::note_evaluator::{round_i64, NoteError};
use crate::sound::{click::CLICK_HZ, MAX_FRAMES};

/// İki parça arasında boşluk sayılmayan kayma (Dart `AudioContinuity.schedulingJitterUs`).
const JITTER_US: i64 = 20_000;

/// Mikrofondan gelen bir parça.
#[derive(Debug, Clone, Copy)]
pub struct AudioChunk<'a> {
    pub samples: &'a [f64],
    pub sample_rate: i64,
    pub start_us: i64,
    /// Parça alınırken uygulamanın sesi çalıyordu.
    pub playback_active: bool,
}

#[derive(Debug)]
struct Chunk {
    start_us: i64,
    end_us: i64,
    samples: Vec<f64>,
    playback: bool,
}

/// Yakalama saatinde son [`Self::new`] saniyenin süzülmüş kaydı.
#[derive(Debug)]
pub struct CaptureBuffer {
    keep_seconds: f64,
    chunks: VecDeque<Chunk>,
    filter: Option<(i64, ClickBandReject)>,
}

impl Default for CaptureBuffer {
    fn default() -> Self {
        Self::new(8.0)
    }
}

impl CaptureBuffer {
    #[must_use]
    pub fn new(keep_seconds: f64) -> Self {
        Self {
            keep_seconds,
            chunks: VecDeque::new(),
            filter: None,
        }
    }

    #[must_use]
    pub fn sample_rate(&self) -> Option<i64> {
        self.filter.as_ref().map(|(rate, _)| *rate)
    }

    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.chunks.is_empty()
    }

    #[must_use]
    pub fn end_us(&self) -> Option<i64> {
        self.chunks.back().map(|c| c.end_us)
    }

    /// Parçayı süzüp ekler; süzülmüş parçanın düzeyini (dBFS) verir. Hız değişirse baştan başlar.
    ///
    /// # Errors
    /// Hız sıfır ya da altıysa, saklama süresi sonlu değilse. Kayıt değişmez (Dart aynı girdide önce
    /// kaydı boşaltır, sonra fırlatır).
    pub fn push(&mut self, chunk: &AudioChunk) -> Result<f64, NoteError> {
        let rate = chunk.sample_rate;
        if rate <= 0 {
            return Err(NoteError::BadArgument);
        }
        let keep = round_i64(self.keep_seconds * 1e6)?;
        if self.sample_rate() != Some(rate) {
            self.clear();
        }
        let (_, filter) = self
            .filter
            .get_or_insert_with(|| (rate, ClickBandReject::new(rate)));
        let mut samples = chunk.samples.to_vec();
        filter.process(&mut samples);
        let level = rms_db(&samples);
        let end_us = chunk
            .start_us
            .wrapping_add(round_i64(samples.len() as f64 * 1e6 / rate as f64)?);
        self.chunks.push_back(Chunk {
            start_us: chunk.start_us,
            end_us,
            samples,
            playback: chunk.playback_active,
        });
        let keep_from = end_us.wrapping_sub(keep);
        while self.chunks.len() > 1 && self.chunks.front().is_some_and(|c| c.end_us < keep_from) {
            if let Some(mut old) = self.chunks.pop_front() {
                old.samples.fill(0.0);
            }
        }
        Ok(level)
    }

    /// `[from_us, to_us)` aralığının örnekleri; boşluklar sıfırdır. `flag`, uygulama sesinin
    /// arandığı aralıktır (verilmezse aynısı).
    ///
    /// # Errors
    /// Aralık [`MAX_FRAMES`] örnekten uzunsa (48 kHz'te yaklaşık 349 s; Dart bellek yettikçe ayırır).
    pub fn slice(
        &self,
        from_us: i64,
        to_us: i64,
        flag: Option<(i64, i64)>,
    ) -> Result<CaptureSlice, NoteError> {
        let sample_rate = self.sample_rate().unwrap_or(48_000);
        let frame = |us: i64| round_i64(us.wrapping_mul(sample_rate) as f64 / 1e6);
        let n = usize::try_from(frame(to_us.wrapping_sub(from_us))?.max(0))
            .ok()
            .filter(|n| *n <= MAX_FRAMES)
            .ok_or(NoteError::BadArgument)?;
        let mut samples = vec![0.0; n];
        let (mut playback, mut incomplete) = (false, false);
        let mut covered = from_us;
        let (flag_from, flag_to) = flag.unwrap_or((from_us, to_us));
        for c in &self.chunks {
            playback |= c.playback && c.end_us > flag_from && c.start_us < flag_to;
            if c.end_us <= from_us || c.start_us >= to_us {
                continue;
            }
            incomplete |= c.start_us.wrapping_sub(covered) > JITTER_US;
            covered = covered.max(c.end_us);
            let offset = frame(c.start_us.wrapping_sub(from_us))?;
            let (skip, at) = if offset < 0 {
                (offset.unsigned_abs() as usize, 0)
            } else {
                (0, offset as usize)
            };
            for (slot, v) in samples.iter_mut().skip(at).zip(c.samples.iter().skip(skip)) {
                *slot = *v;
            }
        }
        incomplete |= to_us.wrapping_sub(covered) > JITTER_US;
        Ok(CaptureSlice {
            samples,
            start_us: from_us,
            sample_rate,
            playback,
            incomplete,
        })
    }

    pub fn clear(&mut self) {
        for c in &mut self.chunks {
            c.samples.fill(0.0);
        }
        self.chunks.clear();
        self.filter = None;
    }
}

/// Kaydın bir aralığı.
#[derive(Debug, Clone, PartialEq)]
pub struct CaptureSlice {
    pub samples: Vec<f64>,
    pub start_us: i64,
    pub sample_rate: i64,
    pub playback: bool,
    /// Aralığın bir kısmı hiç kaydedilmedi (`samples` içinde sıfırdır).
    pub incomplete: bool,
}

impl CaptureSlice {
    #[must_use]
    pub fn index_of(&self, t_us: i64) -> i64 {
        let us = t_us.wrapping_sub(self.start_us);
        (us.wrapping_mul(self.sample_rate) as f64 / 1e6).round() as i64
    }

    #[must_use]
    pub fn time_of(&self, index: i64) -> i64 {
        let us = (index as f64 * 1e6 / self.sample_rate as f64).round() as i64;
        self.start_us.wrapping_add(us)
    }
}

/// Bir parçanın düzeyi, dBFS (Dart `CaptureBuffer.rmsDb`).
#[must_use]
pub fn rms_db(x: &[f64]) -> f64 {
    if x.is_empty() {
        return -160.0;
    }
    let e = x.iter().fold(0.0, |e, v| e + v * v);
    10.0 * dart_max(e / x.len() as f64, 1e-16).ln() / LN_10
}

/// 4,8 kHz'te 4. derece Butterworth alçak geçiren ve tık frekansında çentik; durum parçalar arasında
/// sürer.
#[derive(Debug, Clone)]
pub struct ClickBandReject {
    stages: [Biquad; 3],
}

impl ClickBandReject {
    #[must_use]
    pub fn new(sample_rate: i64) -> Self {
        let rate = sample_rate as f64;
        Self {
            stages: [
                Biquad::low_pass(rate, 4800.0, 0.5412),
                Biquad::low_pass(rate, 4800.0, 1.3066),
                Biquad::notch(rate, CLICK_HZ, 2.0),
            ],
        }
    }

    pub fn process(&mut self, x: &mut [f64]) {
        for s in &mut self.stages {
            s.process(x);
        }
    }
}

#[derive(Debug, Clone, Default)]
struct Biquad {
    b: [f64; 3],
    a: [f64; 2],
    x: [f64; 2],
    y: [f64; 2],
}

impl Biquad {
    fn low_pass(rate: f64, hz: f64, q: f64) -> Self {
        let w = 2.0 * PI * hz / rate;
        let (alpha, c) = (w.sin() / (2.0 * q), w.cos());
        let a0 = 1.0 + alpha;
        let side = (1.0 - c) / 2.0 / a0;
        Self {
            b: [side, (1.0 - c) / a0, side],
            a: [-2.0 * c / a0, (1.0 - alpha) / a0],
            ..Self::default()
        }
    }

    fn notch(rate: f64, hz: f64, q: f64) -> Self {
        let w = 2.0 * PI * hz / rate;
        let (alpha, c) = (w.sin() / (2.0 * q), w.cos());
        let a0 = 1.0 + alpha;
        Self {
            b: [1.0 / a0, -2.0 * c / a0, 1.0 / a0],
            a: [-2.0 * c / a0, (1.0 - alpha) / a0],
            ..Self::default()
        }
    }

    fn process(&mut self, x: &mut [f64]) {
        let ([b0, b1, b2], [a1, a2]) = (self.b, self.a);
        for v in x {
            let y = b0 * *v + b1 * self.x[0] + b2 * self.x[1] - a1 * self.y[0] - a2 * self.y[1];
            self.x = [*v, self.x[0]];
            self.y = [y, self.y[0]];
            *v = y;
        }
    }
}
