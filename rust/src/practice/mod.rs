//! Pratik döngüsü saf kümesi (OST-068 R6 dilim 2): puan ayrıştırma, tempo
//! merdiveni, ritim zamanlaması, işaretler. Dart `lib/app/practice/loop/`
//! (`practice_score`, `practice_tempo_ladder`, `practice_rhythm`,
//! `practice_marks` ve `practice_transport`'taki `PracticeTempo`) ile BİREBİR.
//!
//! `keys` ve `key_judge` (O2-163) yalnız Rust'tadır, Dart ikizi YOK: iki elin
//! tuş çizelgesi ve MIDI basışlarının yargısı.
//!
//! Saf Rust, bağımlılıksız; ağ, saat, rastgelelik ve arayüz YOK. Dart'a
//! açılmaz (`api` dışında).

mod key_judge;
mod keys;
mod ladder;
mod marks;
mod outcome;
mod rhythm;
mod score;
mod tempo;
mod transport;

pub use key_judge::{
    judge_keys, KeyClock, KeyJudgeError, KeyLength, KeyOutcome, KeyPress, KeyReport, KeyRun,
    KeyStatus, StrikeOutcome,
};
pub use keys::{Hand, KeySchedule, KeyTarget, Release};
pub use ladder::{GateCheckKind, RunGate, TempoLadder, TempoLadderOutcome};
pub use marks::{HearingReason, PracticeMark};
pub use outcome::{
    GateCheck, GateIneligible, GuitarTextLike, NextStep, PassCriteria, PassGate,
    PracticeRunSummary, RunParams, TempoGate,
};
pub use rhythm::{median_of, Judgement, NoteOutcome, OnsetTimingReference, RhythmTiming};
pub(crate) use score::is_js_ws;
pub use score::{
    bar_range, guitar_tab_position, midi_name, EventKind, GuitarTabPosition, PracticeEvent,
    PracticeScore, ScoreError, STANDARD_TUNING_MIDI,
};
pub use tempo::{PracticeTempo, TempoError};
pub use transport::{PracticeTransport, ReachedEvent, TransportError, TransportStep};
