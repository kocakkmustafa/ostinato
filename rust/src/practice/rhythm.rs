//! `practice_rhythm.dart`: A3 onset zamanlaması (yalnız ritim dizileri).

use super::marks::{HearingReason, PracticeMark};

pub struct RhythmTiming;

impl RhythmTiming {
    /// §6.2 "Zamanlama (A3): 'zamanında' penceresi", düzeye göre.
    pub fn on_time_window_ms(level: i64) -> Option<i64> {
        match level {
            1 => Some(90),
            2 => Some(75),
            3 => Some(60),
            4 => Some(50),
            _ => None,
        }
    }

    /// §6.2 "Zamanlama: penceredeki onset oranı", düzeye göre.
    pub fn on_time_ratio(level: i64) -> Option<f64> {
        match level {
            1 => Some(0.75),
            2 | 3 => Some(0.80),
            4 => Some(0.85),
            _ => None,
        }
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
    pub fn new(calibrated: bool, window_ms: i64) -> OnsetTimingReference {
        OnsetTimingReference {
            calibrated,
            window_ms,
            offsets: Vec::new(),
        }
    }

    /// Tam zamanında sayılan kayma (ms): kalibrasyonlu ya da kayıt yoksa 0.
    pub fn reference_ms(&self) -> f64 {
        if self.calibrated {
            0.0
        } else {
            median_of(&self.offsets).unwrap_or(0.0)
        }
    }

    /// Duyulan bir vuruşu kaydeder (negatif = erken) ve yargısını döner.
    pub fn add(&mut self, offset_ms: f64) -> Judgement {
        self.offsets.push(offset_ms);
        self.judge(offset_ms)
    }

    pub fn judge(&self, offset_ms: f64) -> Judgement {
        let timing_ms = offset_ms - self.reference_ms();
        Judgement {
            mark: if timing_ms.abs() <= self.window_ms as f64 {
                PracticeMark::Correct
            } else {
                PracticeMark::DifferentNote
            },
            timing_ms,
        }
    }

    /// Tur sonu: duyulan her vuruş bütün turun referansıyla yeniden yargılanır;
    /// kayması olmayanlar olduğu gibi kalır.
    pub fn remark(&self, outcomes: &[NoteOutcome]) -> Vec<NoteOutcome> {
        outcomes
            .iter()
            .map(|o| match o.offset_ms {
                None => *o,
                Some(off) => {
                    let j = self.judge(off);
                    NoteOutcome {
                        mark: j.mark,
                        timing_ms: Some(j.timing_ms),
                        ..*o
                    }
                }
            })
            .collect()
    }
}

/// Medyan; boş girdide `None` (Dart'ta çağrılmaz).
pub fn median_of(values: &[f64]) -> Option<f64> {
    let mut s = values.to_vec();
    s.sort_by(f64::total_cmp);
    let n = s.len();
    if n == 0 {
        return None;
    }
    if n % 2 == 1 {
        s.get(n / 2).copied()
    } else {
        Some((s.get(n / 2 - 1).copied()? + s.get(n / 2).copied()?) / 2.0)
    }
}
