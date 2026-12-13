//! `practice_outcome.dart`: bir turun sonucu ve sonraki dersi açıp açmadığı
//! (F2.5; sözleşme §5–§6, tüm eşikler `expertPending`).
//!
//! Kapsam sınırı: Dart `PassCriteria.forLesson` bir `V1Lesson` alır; `v1_lesson`
//! bu dilimde PORT EDİLMEZ. Ders nesnesinden okunan alanlar düz girdi olarak
//! verilir (düzey, ölçümde `M!` var mı, `minCorrect`, özel kural metni,
//! `expertPending`) ve ders ayrıştırması Dart'ta kalır. Dart `NoteOutcome`'un
//! yalnız hüküm için gereken alanları vardır (`rhythm::NoteOutcome`; beklenen
//! ve gözlenen midi/cent alanları sonuca etki etmez).
//!
//! Saf Rust, bağımlılıksız; Dart'a açılmaz (`api` dışında).

use std::collections::{BTreeMap, BTreeSet};

use super::ladder::GateCheckKind;
use super::marks::PracticeMark;
use super::rhythm::{NoteOutcome, RhythmTiming};
use super::score::PracticeScore;

/// Sözleşme §6.3: hangi tempo sonraki dersi açar.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TempoGate {
    /// Açılış tempoda (ya da hızlısında) geçmek sonraki dersi açar; hedefte
    /// geçmek dersi ayrıca "tamamlandı" yapar.
    OpeningOpensNext,
    /// `M!` dersleri yalnız hedef tempoda geçilir.
    TargetOnly,
}

/// Flutter'sız EN/TR çifti.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GuitarTextLike {
    pub en: String,
    pub tr: String,
}

/// Ölçülen kapı (sözleşme §6.2): duyulan notalarda doğruluk, duyulma oranı,
/// tempo. Ritim satırında `min_accuracy` zamanında oranıdır.
#[derive(Clone, Debug, PartialEq)]
pub struct PassCriteria {
    pub min_accuracy: f64,
    pub min_heard: f64,
    pub tempo_gate: TempoGate,
    pub min_correct: Option<i64>,
    pub custom_text: Option<GuitarTextLike>,
    pub expert_pending: bool,
    /// Ritim satırı: onset bu kadar ms içinde doğrudur. Nota satırında `None`.
    pub on_time_ms: Option<i64>,
}

impl PassCriteria {
    /// Dart yapıcısının varsayılanlarıyla.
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
        self.on_time_ms.is_some()
    }

    /// Düzeye göre nota doğruluğu.
    fn level_accuracy(level: i64) -> Option<f64> {
        match level {
            1 => Some(0.80),
            2 | 3 => Some(0.85),
            4 => Some(0.90),
            _ => None,
        }
    }

    /// `PassCriteria.forLesson`: ders alanları düz girdi. `score` verilir ve
    /// yalnız ritimse satır zamanlama ölçütü alır.
    pub fn for_lesson(
        level: i64,
        measurement_has_m_bang: bool,
        min_correct: Option<i64>,
        custom_text: Option<GuitarTextLike>,
        expert_pending: bool,
        score: Option<&PracticeScore>,
    ) -> PassCriteria {
        let rhythm = score.is_some_and(PracticeScore::is_rhythm_only);
        PassCriteria {
            min_accuracy: if rhythm {
                RhythmTiming::on_time_ratio(level).unwrap_or(0.75)
            } else {
                Self::level_accuracy(level).unwrap_or(0.8)
            },
            min_heard: 0.8,
            tempo_gate: if measurement_has_m_bang {
                TempoGate::TargetOnly
            } else {
                TempoGate::OpeningOpensNext
            },
            min_correct,
            custom_text,
            expert_pending,
            on_time_ms: if rhythm {
                Some(RhythmTiming::on_time_window_ms(level).unwrap_or(90))
            } else {
                None
            },
        }
    }
}

/// Bir kapı denetiminin sonucu. Ritim satırında `OnTime`, `Accuracy`'nin yerini alır.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct GateCheck {
    pub kind: GateCheckKind,
    pub ok: bool,
    pub value: f64,
    pub threshold: f64,
}

/// İyi sayılara rağmen turun neden ders açamadığı.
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
        self.ineligible.is_empty()
    }

    /// Ölçülen kapı geçildi: sonraki ders açılır (§6.3).
    pub fn passed(&self) -> bool {
        self.eligible() && self.checks.iter().all(|c| c.ok)
    }

    /// Hedef tempoda geçildi: bu ders "tamamlandı" (§6.3).
    pub fn completed(&self) -> bool {
        self.passed() && self.bpm >= self.target_bpm
    }

    pub fn heard_too_low(&self) -> bool {
        self.checks
            .iter()
            .any(|c| c.kind == GateCheckKind::Heard && !c.ok)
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

/// `PracticeRunSummary.of`'un girdileri.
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
    /// Son turda ◆ ya da ◯ olan ölçüler (hata haritası, "bunları döngüye al").
    pub error_bars: Vec<i64>,
    /// Olay dizini → son turdaki sonucu.
    pub last_marks: BTreeMap<i64, NoteOutcome>,
    pub median_timing_ms: Option<f64>,
    pub timing_calibrated: bool,
    pub next_step: NextStep,
}

impl PracticeRunSummary {
    pub fn of(p: RunParams<'_>) -> PracticeRunSummary {
        let criteria = p.criteria;
        let (mut c, mut d, mut u) = (0_i64, 0_i64, 0_i64);
        for o in p.outcomes {
            match o.mark {
                PracticeMark::Correct => c += 1,
                PracticeMark::DifferentNote => d += 1,
                PracticeMark::CouldNotHear => u += 1,
                PracticeMark::Pending => {}
            }
        }
        let accuracy = if c + d == 0 {
            0.0
        } else {
            c as f64 / (c + d) as f64
        };
        let total = c + d + u;
        let gate_bpm = if criteria.tempo_gate == TempoGate::TargetOnly {
            p.target_bpm
        } else {
            p.open_bpm.min(p.target_bpm)
        };
        let heard = if total == 0 {
            0.0
        } else {
            (c + d) as f64 / total as f64
        };
        let mut checks = vec![
            GateCheck {
                kind: if criteria.rhythm() {
                    GateCheckKind::OnTime
                } else {
                    GateCheckKind::Accuracy
                },
                ok: c + d > 0 && accuracy >= criteria.min_accuracy - 1e-9,
                value: accuracy,
                threshold: criteria.min_accuracy,
            },
            GateCheck {
                kind: GateCheckKind::Heard,
                ok: total > 0 && heard >= criteria.min_heard - 1e-9,
                value: heard,
                threshold: criteria.min_heard,
            },
            GateCheck {
                kind: GateCheckKind::Tempo,
                ok: p.bpm >= gate_bpm,
                value: p.bpm as f64,
                threshold: gate_bpm as f64,
            },
        ];
        if let Some(min) = criteria.min_correct {
            checks.push(GateCheck {
                kind: GateCheckKind::MinCorrect,
                ok: c >= min,
                value: c as f64,
                threshold: min as f64,
            });
        }
        // Tam tek tur her notayı bir kez kapsamalı.
        let all_covered = p.completed
            && p.score
                .events
                .iter()
                .all(|e| p.outcomes.iter().any(|o| o.event_index == e.index as i64));
        let mut ineligible = Vec::new();
        if !all_covered {
            ineligible.push(GateIneligible::StoppedEarly);
        }
        if p.loop_used {
            ineligible.push(GateIneligible::LoopUsed);
        }
        if p.wait_used {
            ineligible.push(GateIneligible::WaitUsed);
        }
        let gate = PassGate {
            checks,
            ineligible,
            criteria: criteria.clone(),
            bpm: p.bpm,
            target_bpm: p.target_bpm,
        };
        let mut last: BTreeMap<i64, NoteOutcome> = BTreeMap::new();
        for o in p.outcomes {
            let newer = last
                .get(&o.event_index)
                .is_none_or(|prev| o.pass >= prev.pass);
            if newer {
                last.insert(o.event_index, *o);
            }
        }
        let error_bars: Vec<i64> = last
            .values()
            .filter(|o| o.mark != PracticeMark::Correct)
            .map(|o| o.bar)
            .collect::<BTreeSet<i64>>()
            .into_iter()
            .collect();
        let mut timings: Vec<f64> = p
            .outcomes
            .iter()
            .filter_map(|o| o.timing_ms.map(f64::abs))
            .collect();
        timings.sort_by(f64::total_cmp);
        let median = timings.get(timings.len() / 2).copied();
        let next = if gate.passed() {
            NextStep::NextLesson
        } else if total > 0 && heard < criteria.min_heard {
            NextStep::CheckSetup
        } else if !gate.eligible() {
            // Kısmi veri (erken durdu / döngü / bekleme) asla döngü, tempo ya da
            // performans önerisi vermez; "Ölçülmedi" ile çelişirdi.
            NextStep::TryAgain
        } else if c + d > 0 && accuracy < criteria.min_accuracy {
            NextStep::LoopSlower
        } else if p.bpm < gate_bpm {
            NextStep::RaiseTempo
        } else {
            NextStep::TryAgain
        };
        PracticeRunSummary {
            outcomes: p.outcomes.to_vec(),
            correct: c,
            different: d,
            unheard: u,
            bpm: p.bpm,
            open_bpm: p.open_bpm,
            target_bpm: p.target_bpm,
            gate,
            error_bars,
            last_marks: last,
            median_timing_ms: median,
            timing_calibrated: p.timing_calibrated,
            next_step: next,
        }
    }

    /// Öğrenciye gösterilen adım: ölçülmemiş turda döngü / tempo / performans
    /// önerisi yapılmaz.
    pub fn shown_step(&self) -> NextStep {
        let partial = matches!(
            self.next_step,
            NextStep::LoopSlower | NextStep::RaiseTempo | NextStep::PerformanceRun
        );
        if !self.gate.eligible() && partial {
            NextStep::TryAgain
        } else {
            self.next_step
        }
    }

    pub fn total(&self) -> i64 {
        self.correct + self.different + self.unheard
    }

    /// doğru / (doğru + farklı); hiç karar yoksa `None`.
    pub fn accuracy(&self) -> Option<f64> {
        if self.correct + self.different == 0 {
            None
        } else {
            Some(self.correct as f64 / (self.correct + self.different) as f64)
        }
    }

    /// (doğru + farklı) / tümü.
    pub fn heard(&self) -> f64 {
        if self.total() == 0 {
            0.0
        } else {
            (self.correct + self.different) as f64 / self.total() as f64
        }
    }

    /// "%70'te döngüye al" için hata ölçüleri tek aralık olarak (ilk, son).
    pub fn loop_suggestion(&self) -> Option<(i64, i64)> {
        let first = *self.error_bars.first()?;
        let last = *self.error_bars.last()?;
        Some((first, last.min(first + 1)))
    }
}
