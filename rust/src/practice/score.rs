//! `practice_score.dart`: `practice.sequence` ayrıştırma ve gitar yardımcıları.

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EventKind {
    Pitch,
    Onset,
    Degree,
}

#[derive(Clone, Debug, PartialEq)]
pub struct PracticeEvent {
    pub index: usize,
    pub kind: EventKind,
    pub start_beat: f64,
    pub duration_beats: f64,
    pub bar: i64,
    pub midi: Option<i64>,
    pub pitch_name: Option<String>,
    pub degree: Option<i64>,
    pub degree_shift: i64,
    pub degree_octave: i64,
}

/// Dart `FormatException` karşılığı.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ScoreError(pub String);

#[derive(Clone, Debug, PartialEq)]
pub struct PracticeScore {
    pub events: Vec<PracticeEvent>,
    pub beats_per_bar: i64,
    pub total_beats: f64,
}

impl PracticeScore {
    pub fn parse(_sequence: &str, _power_chord_labels: bool) -> Result<PracticeScore, ScoreError> {
        todo!()
    }
    pub fn bar_count(&self) -> i64 {
        todo!()
    }
    pub fn has_pitches(&self) -> bool {
        todo!()
    }
    pub fn is_rhythm_only(&self) -> bool {
        todo!()
    }
    pub fn starting_in(&self, _from: f64, _to: f64) -> impl Iterator<Item = &PracticeEvent> {
        self.events.iter().filter(|_| todo!())
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GuitarTabPosition {
    pub string: i64,
    pub fret: i64,
}

/// Standart akort, sesli perde: 1. tel = E4 … 6. tel = E2.
pub const STANDARD_TUNING_MIDI: [i64; 6] = [64, 59, 55, 50, 45, 40];

pub fn guitar_tab_position(
    _midi: i64,
    _tuning: &[i64],
    _max_fret: i64,
) -> Option<GuitarTabPosition> {
    todo!()
}

pub fn midi_name(_midi: i64) -> String {
    todo!()
}

pub fn bar_range(_score: &PracticeScore, _first_bar: i64, _last_bar: i64) -> (f64, f64) {
    todo!()
}
