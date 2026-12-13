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
    /// `enabled` verilmezse varsayılan açık; merdiven yoksa kapalı.
    pub fn new(available: bool, enabled: Option<bool>, step: i64) -> TempoLadder {
        TempoLadder {
            available,
            step,
            enabled: available && enabled.unwrap_or(true),
        }
    }

    /// Serbest tempoda (tık yok) ve açılış zaten hedefse merdiven yoktur.
    pub fn for_lesson(free_tempo: bool, tempo: &PracticeTempo) -> TempoLadder {
        TempoLadder::new(!free_tempo && tempo.open_bpm < tempo.target_bpm, None, 5)
    }

    /// Tur kendi tempoda varsayılan ölçütü geçti (tempo denetimi dışarıda).
    pub fn cleared(s: &RunGate) -> bool {
        s.eligible
            && s.checks
                .iter()
                .filter(|(k, _)| *k != GateCheckKind::Tempo)
                .all(|(_, ok)| *ok)
    }

    /// Turdan sonra merdivenin kararı; merdiven kapalı/yoksa `None`.
    pub fn after_run(&self, s: &RunGate) -> Option<TempoLadderOutcome> {
        if !self.available || !self.enabled {
            return None;
        }
        if s.bpm >= s.target_bpm {
            return Some(TempoLadderOutcome::AtTarget {
                target_bpm: s.target_bpm,
            });
        }
        if !Self::cleared(s) {
            return Some(TempoLadderOutcome::Held { bpm: s.bpm });
        }
        Some(TempoLadderOutcome::Stepped {
            from_bpm: s.bpm,
            next_bpm: (s.bpm + self.step).min(s.target_bpm),
        })
    }

    /// Sonraki turun tempo: adım atıldıysa o, yoksa `current`.
    pub fn apply(outcome: Option<&TempoLadderOutcome>, current: &PracticeTempo) -> PracticeTempo {
        match outcome {
            Some(TempoLadderOutcome::Stepped { next_bpm, .. }) => current.with_bpm(*next_bpm),
            _ => *current,
        }
    }
}
