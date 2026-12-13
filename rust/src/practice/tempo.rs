//! `PracticeTempo` (`practice_transport.dart`; yalnız bu sınıf).

/// Dart `ArgumentError` karşılığı.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TempoError {
    OpenAboveTarget,
    EmptyRange,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PracticeTempo {
    pub open_bpm: i64,
    pub target_bpm: i64,
    pub bpm: i64,
}

impl PracticeTempo {
    /// Dart kurucusu: `bpm` verilmezse açılış tempo; `[min, max]` aralığına
    /// kıstırılır; `open > target` ya da boş aralık (Dart `clamp` hatası)
    /// reddedilir.
    pub fn new(open: i64, target: i64, bpm: Option<i64>) -> Result<PracticeTempo, TempoError> {
        if open > target {
            return Err(TempoError::OpenAboveTarget);
        }
        let (lo, hi) = (Self::min_bpm(target), Self::max_bpm(target));
        if lo > hi {
            return Err(TempoError::EmptyRange);
        }
        Ok(PracticeTempo {
            open_bpm: open,
            target_bpm: target,
            bpm: bpm.unwrap_or(open).max(lo).min(hi),
        })
    }

    /// `max(20, round(target * .4))` (yarım sıfırdan uzağa, Dart `round`).
    pub fn min_bpm(target: i64) -> i64 {
        (((target as f64) * 0.4).round() as i64).max(20)
    }

    /// `min(300, round(target * 1.2))`.
    pub fn max_bpm(target: i64) -> i64 {
        (((target as f64) * 1.2).round() as i64).min(300)
    }

    pub fn percent(&self) -> i64 {
        ((self.bpm * 100) as f64 / self.target_bpm as f64).round() as i64
    }

    pub fn at_target(&self) -> bool {
        self.bpm >= self.target_bpm
    }

    pub fn at_opening(&self) -> bool {
        self.bpm >= self.open_bpm
    }

    /// Aralık kurucuda doğrulandığı için bu hata vermez.
    pub fn with_bpm(&self, next: i64) -> PracticeTempo {
        let lo = Self::min_bpm(self.target_bpm);
        let hi = Self::max_bpm(self.target_bpm);
        PracticeTempo {
            bpm: next.max(lo).min(hi),
            ..*self
        }
    }

    /// Tempo merdiveni (FK6): +5 BPM, %120'yi aşmaz.
    pub fn stepped(&self, delta: i64) -> PracticeTempo {
        self.with_bpm(self.bpm + delta)
    }
}
