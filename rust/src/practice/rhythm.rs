//! `practice_rhythm.dart`: A3 onset zamanlaması (yalnız ritim dizileri).

use super::marks::{HearingReason, PracticeMark};

pub struct RhythmTiming;

impl RhythmTiming {
    pub fn on_time_window_ms(_level: i64) -> Option<i64> {
        todo!()
    }
    pub fn on_time_ratio(_level: i64) -> Option<f64> {
        todo!()
    }
}

/// Dart `NoteOutcome`'un yeniden yargıda gereken alanları.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct NoteOutcome {
    pub event_index: i64,
    pub bar: i64,
    pub pass: i64,
    pub mark: PracticeMark,
    pub reason: Option<HearingReason>,
    pub timing_ms: Option<f64>,
    pub offset_ms: Option<f64>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Judgement {
    pub mark: PracticeMark,
    pub timing_ms: f64,
}

pub struct OnsetTimingReference {
    pub calibrated: bool,
    pub window_ms: i64,
    offsets: Vec<f64>,
}

impl OnsetTimingReference {
    pub fn new(_calibrated: bool, _window_ms: i64) -> OnsetTimingReference {
        todo!()
    }
    pub fn reference_ms(&self) -> f64 {
        todo!()
    }
    pub fn add(&mut self, _offset_ms: f64) -> Judgement {
        todo!()
    }
    pub fn judge(&self, _offset_ms: f64) -> Judgement {
        todo!()
    }
    pub fn remark(&self, _outcomes: &[NoteOutcome]) -> Vec<NoteOutcome> {
        todo!()
    }
}

/// Boş girdide `None` (Dart'ta çağrılmaz).
pub fn median_of(_values: &[f64]) -> Option<f64> {
    todo!()
}
