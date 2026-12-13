//! `practice_transport.dart`: `PracticeTransport`, `ReachedEvent`,
//! `TransportStep` (`PracticeTempo` ayrı: `tempo.rs`).

use super::score::{PracticeEvent, PracticeScore};

/// Dart `ArgumentError('Loop outside the score')` karşılığı.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TransportError;

#[derive(Clone, Debug, PartialEq)]
pub struct ReachedEvent {
    pub event: PracticeEvent,
    pub pass: i64,
    /// Bu notanın beklendiği metronom vuruşu (yakalama saati ızgarası).
    pub metronome_beat: f64,
}

#[derive(Clone, Debug, PartialEq)]
pub struct TransportStep {
    /// NOW çizgisinin altındaki ders vuruşu.
    pub display_beat: f64,
    pub reached: Vec<ReachedEvent>,
    pub finished: bool,
}

#[derive(Clone, Debug)]
pub struct PracticeTransport {
    pub score: PracticeScore,
    pub count_in_beats: i64,
    pub loop_range: Option<(f64, f64)>,
    pub wait_mode: bool,
    pub resume_at_beat: Option<f64>,
    pub start_pass: i64,
    shift: f64,
    started: bool,
    floor: f64,
    pass: i64,
    next_event: usize,
    held: Option<usize>,
    held_pass: Option<i64>,
    held_metronome_beat: Option<f64>,
    finished: bool,
}

impl PracticeTransport {
    pub fn new(
        score: PracticeScore,
        count_in_beats: i64,
        loop_range: Option<(f64, f64)>,
        wait_mode: bool,
        resume_at_beat: Option<f64>,
        start_pass: i64,
    ) -> Result<PracticeTransport, TransportError> {
        let _ = (
            score,
            count_in_beats,
            loop_range,
            wait_mode,
            resume_at_beat,
            start_pass,
        );
        todo!()
    }

    pub fn pass(&self) -> i64 {
        todo!()
    }

    pub fn finished(&self) -> bool {
        todo!()
    }

    pub fn held_event(&self) -> Option<usize> {
        todo!()
    }

    pub fn held_since_metronome_beat(&self) -> Option<f64> {
        todo!()
    }

    pub fn held_pass(&self) -> Option<i64> {
        todo!()
    }

    pub fn metronome_beat_for(&self, lesson_beat: f64) -> f64 {
        let _ = lesson_beat;
        todo!()
    }

    pub fn advance(&mut self, m: f64) -> TransportStep {
        let _ = m;
        todo!()
    }

    pub fn release_held(&mut self, m: f64) {
        let _ = m;
        todo!()
    }
}
