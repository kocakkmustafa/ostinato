//! `practice_outcome.dart`: bir turun sonucu ve sonraki dersi açıp açmadığı.
//! İSKELET (kırmızı commit): davranış henüz yok.

use std::collections::BTreeMap;

use super::ladder::GateCheckKind;
use super::rhythm::NoteOutcome;
use super::score::PracticeScore;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TempoGate {
    OpeningOpensNext,
    TargetOnly,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GuitarTextLike {
    pub en: String,
    pub tr: String,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PassCriteria {
    pub min_accuracy: f64,
    pub min_heard: f64,
    pub tempo_gate: TempoGate,
    pub min_correct: Option<i64>,
    pub custom_text: Option<GuitarTextLike>,
    pub expert_pending: bool,
    pub on_time_ms: Option<i64>,
}

impl PassCriteria {
    pub fn new(min_accuracy: f64) -> PassCriteria {
        PassCriteria {
            min_accuracy,
            min_heard: 0.8,
            tempo_gate: TempoGate::OpeningOpensNext,
            min_correct: None,
            custom_text: None,
            expert_pending: true,
            on_time_ms: None,
        }
    }

    pub fn rhythm(&self) -> bool {
        todo!()
    }

    pub fn for_lesson(
        _level: i64,
        _measurement_has_m_bang: bool,
        _min_correct: Option<i64>,
        _custom_text: Option<GuitarTextLike>,
        _expert_pending: bool,
        _score: Option<&PracticeScore>,
    ) -> PassCriteria {
        todo!()
    }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct GateCheck {
    pub kind: GateCheckKind,
    pub ok: bool,
    pub value: f64,
    pub threshold: f64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum GateIneligible {
    StoppedEarly,
    LoopUsed,
    WaitUsed,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PassGate {
    pub checks: Vec<GateCheck>,
    pub ineligible: Vec<GateIneligible>,
    pub criteria: PassCriteria,
    pub bpm: i64,
    pub target_bpm: i64,
}

impl PassGate {
    pub fn eligible(&self) -> bool {
        todo!()
    }
    pub fn passed(&self) -> bool {
        todo!()
    }
    pub fn completed(&self) -> bool {
        todo!()
    }
    pub fn heard_too_low(&self) -> bool {
        todo!()
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NextStep {
    NextLesson,
    CheckSetup,
    LoopSlower,
    RaiseTempo,
    PerformanceRun,
    TryAgain,
}

pub struct RunParams<'a> {
    pub score: &'a PracticeScore,
    pub outcomes: &'a [NoteOutcome],
    pub bpm: i64,
    pub open_bpm: i64,
    pub target_bpm: i64,
    pub completed: bool,
    pub loop_used: bool,
    pub wait_used: bool,
    pub criteria: PassCriteria,
    pub timing_calibrated: bool,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PracticeRunSummary {
    pub outcomes: Vec<NoteOutcome>,
    pub correct: i64,
    pub different: i64,
    pub unheard: i64,
    pub bpm: i64,
    pub open_bpm: i64,
    pub target_bpm: i64,
    pub gate: PassGate,
    pub error_bars: Vec<i64>,
    pub last_marks: BTreeMap<i64, NoteOutcome>,
    pub median_timing_ms: Option<f64>,
    pub timing_calibrated: bool,
    pub next_step: NextStep,
}

impl PracticeRunSummary {
    pub fn of(_p: RunParams<'_>) -> PracticeRunSummary {
        todo!()
    }
    pub fn shown_step(&self) -> NextStep {
        todo!()
    }
    pub fn total(&self) -> i64 {
        todo!()
    }
    pub fn accuracy(&self) -> Option<f64> {
        todo!()
    }
    pub fn heard(&self) -> f64 {
        todo!()
    }
    pub fn loop_suggestion(&self) -> Option<(i64, i64)> {
        todo!()
    }
}
