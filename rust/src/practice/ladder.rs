//! `practice_tempo_ladder.dart`: FK6 tempo merdiveni (hızlandırma).
//!
//! Dart `PracticeRunSummary`'ye (`practice_outcome`) bağlıdır; burada yalnız
//! merdivenin tükettiği kapı özeti [`RunGate`] vardır.

use super::tempo::PracticeTempo;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GateCheckKind {
    Accuracy,
    OnTime,
    Heard,
    Tempo,
    MinCorrect,
}

/// Merdivenin tükettiği tur özeti: kapı uygunluğu, denetimler, tempo.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RunGate {
    pub eligible: bool,
    pub checks: Vec<(GateCheckKind, bool)>,
    pub bpm: i64,
    pub target_bpm: i64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TempoLadderOutcome {
    Stepped { from_bpm: i64, next_bpm: i64 },
    Held { bpm: i64 },
    AtTarget { target_bpm: i64 },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TempoLadder {
    pub available: bool,
    pub step: i64,
    pub enabled: bool,
}

impl TempoLadder {
    pub fn new(_available: bool, _enabled: Option<bool>, _step: i64) -> TempoLadder {
        todo!()
    }
    pub fn for_lesson(_free_tempo: bool, _tempo: &PracticeTempo) -> TempoLadder {
        todo!()
    }
    pub fn cleared(_s: &RunGate) -> bool {
        todo!()
    }
    pub fn after_run(&self, _s: &RunGate) -> Option<TempoLadderOutcome> {
        todo!()
    }
    pub fn apply(_outcome: Option<&TempoLadderOutcome>, _current: &PracticeTempo) -> PracticeTempo {
        todo!()
    }
}
