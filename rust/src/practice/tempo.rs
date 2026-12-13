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
    pub fn new(_open: i64, _target: i64, _bpm: Option<i64>) -> Result<PracticeTempo, TempoError> {
        todo!()
    }
    pub fn min_bpm(_target: i64) -> i64 {
        todo!()
    }
    pub fn max_bpm(_target: i64) -> i64 {
        todo!()
    }
    pub fn percent(&self) -> i64 {
        todo!()
    }
    pub fn at_target(&self) -> bool {
        todo!()
    }
    pub fn at_opening(&self) -> bool {
        todo!()
    }
    pub fn with_bpm(&self, _next: i64) -> PracticeTempo {
        todo!()
    }
    pub fn stepped(&self, _delta: i64) -> PracticeTempo {
        todo!()
    }
}
