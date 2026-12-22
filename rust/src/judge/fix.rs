//! "Dinle → dene → düzelt → tekrarla": ölçülmüş bir turdan TEK düzeltme, "ölçemedim" ya da "belirgin
//! fark yok" (Dart `ListenTryFix`, `listen_try_fix.dart`). Düşük sinyal hiçbir zaman yargıya dönmez.
//!
//! Dart dersleri ve satırlarını kendisi okur (`V1PracticeCatalog.scoreOf`); burada önceki derslerin
//! kimliği, kursu ve okunmuş satırı girdidir ([`EarlierLesson`]).

use crate::practice::{
    HearingReason, NoteOutcome, PracticeMark, PracticeRunSummary, PracticeScore, PracticeTempo,
};

/// Duyulan pay bunun altındaysa yargı yok.
const MIN_HEARD: f64 = 0.7;
/// Bir şey söylemek için gereken karar verilmiş nota.
const MIN_DECIDED: usize = 3;
/// Bir türün adını koymak için gereken nota ve bütün notalar içindeki payı.
const MIN_EVIDENCE: usize = 2;
const MIN_SHARE: f64 = 0.25;

/// Düzeltmenin türü; eşit sıklıkta önce gelen kazanır (Dart `ListenTryFix.priority`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FixKind {
    PitchOff,
    Early,
    Late,
    /// Vuruş beklenirken saldırı duyulmadı (sinyal iyiydi).
    Missed,
}

impl FixKind {
    pub const PRIORITY: [Self; 4] = [Self::PitchOff, Self::Early, Self::Late, Self::Missed];

    /// Dart `enum.name`.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::PitchOff => "pitchOff",
            Self::Early => "early",
            Self::Late => "late",
            Self::Missed => "missed",
        }
    }

    /// Bir notanın son sonucunun söylediği; bir şey söylemiyorsa `None` (Dart `kindOf`).
    #[must_use]
    pub fn of(o: &NoteOutcome, rhythm: bool) -> Option<Self> {
        match o.mark {
            PracticeMark::DifferentNote if !rhythm => Some(Self::PitchOff),
            PracticeMark::DifferentNote => match o.timing_ms {
                None => None,
                Some(0.0) => None,
                Some(t) if t < 0.0 => Some(Self::Early),
                Some(_) => Some(Self::Late),
            },
            // Zayıf ya da yüksek sinyal, uygulama sesi ve atlama kurulumun konusudur; nota
            // satırında "vuruş duyulmadı" yanlış ad olur.
            PracticeMark::CouldNotHear => {
                (rhythm && o.reason == Some(HearingReason::NoAttack)).then_some(Self::Missed)
            }
            PracticeMark::Correct | PracticeMark::Pending => None,
        }
    }
}

/// Tekrar planı: aynı yer önce yavaş, sonra hedefe.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FixRepeatPlan {
    /// Artan tempo basamakları; serbest tempoda boş.
    pub steps: Vec<i64>,
    pub next_bpm: Option<i64>,
    /// Çapa tempodan yavaş basamakta tekrarlanan ölçüler (ilk, son); `None` bütün satır.
    pub repeat_bars: Option<(i64, i64)>,
    /// Aynı kursta bu türü çalıştıran daha önceki ders.
    pub next_exercise: Option<String>,
}

/// Neden düzeltme verilemediği (Dart `CouldNotMeasure`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CouldNotMeasure {
    WeakSignal,
    TooFewNotes,
}

/// Dart `ListenTryFixResult`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ListenTryFix {
    Unmeasured(CouldNotMeasure),
    /// Doğruluk ölçütü tutuyor ve öne çıkan fark yok; `next_bpm` süren düzeltmede bir üst basamak.
    Clear {
        next_bpm: Option<i64>,
    },
    /// Ölçüt tutmuyor ama tek bir tür öne çıkmıyor: bir şey iddia edilmez.
    NoClearDifference,
    Correction {
        kind: FixKind,
        /// Türün ilk ölçüldüğü ölçü (0'dan).
        bar: i64,
        count: usize,
        plan: FixRepeatPlan,
    },
}

/// Sonraki alıştırmanın seçilebileceği bir ders.
#[derive(Debug, Clone, Copy)]
pub struct EarlierLesson<'a> {
    pub id: &'a str,
    pub course: &'a str,
    /// Okunmuş satır; satırsız ya da okunamayan derste `None`.
    pub score: Option<&'a PracticeScore>,
}

/// [`ListenTryFix::of`]'un tur dışındaki girdileri.
#[derive(Debug, Clone, Copy)]
pub struct FixContext<'a> {
    pub lesson_id: &'a str,
    pub course: &'a str,
    pub free_tempo: bool,
    /// Süren düzeltmenin başladığı tempo; `None` yeni düzeltme.
    pub anchor_bpm: Option<i64>,
    pub pool: &'a [EarlierLesson<'a>],
}

/// Hedef temponun aralığı boş (Dart `clamp` `ArgumentError`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct EmptyTempoRange;

impl ListenTryFix {
    /// Turun tek düzeltmesi. Bütün sayımlar her notanın SON turundandır.
    ///
    /// # Errors
    /// Hedef tempo çok düşükse tempo aralığı boştur.
    pub fn of(s: &PracticeRunSummary, c: &FixContext) -> Result<Self, EmptyTempoRange> {
        let last = || s.last_marks.values();
        let marked = |mark| last().filter(|o| o.mark == mark).count();
        let correct = marked(PracticeMark::Correct);
        let decided = correct + marked(PracticeMark::DifferentNote);
        let total = decided + marked(PracticeMark::CouldNotHear);
        if total == 0 || (decided as f64 / total as f64) < MIN_HEARD {
            return Ok(Self::Unmeasured(CouldNotMeasure::WeakSignal));
        }
        if decided < MIN_DECIDED {
            return Ok(Self::Unmeasured(CouldNotMeasure::TooFewNotes));
        }
        let enough = |n: usize| n >= MIN_EVIDENCE && n as f64 >= MIN_SHARE * total as f64;
        let rhythm = s.gate.criteria.rhythm();
        let mut best: Option<(FixKind, Vec<i64>)> = None;
        for kind in FixKind::PRIORITY {
            let bars: Vec<i64> = last()
                .filter(|o| FixKind::of(o, rhythm) == Some(kind))
                .map(|o| o.bar)
                .collect();
            if enough(bars.len()) && best.as_ref().is_none_or(|(_, b)| bars.len() > b.len()) {
                best = Some((kind, bars));
            }
        }
        if let Some((kind, mut bars)) = best {
            bars.sort_unstable();
            return Ok(Self::Correction {
                kind,
                bar: bars.first().copied().unwrap_or(0),
                count: bars.len(),
                plan: repeat_plan(kind, s, c, &bars)?,
            });
        }
        // Nota satırında sessiz pencere kart göstermez ama kanıttır: "temiz" denmez.
        let silent = last()
            .filter(|o| {
                o.mark == PracticeMark::CouldNotHear && o.reason == Some(HearingReason::NoAttack)
            })
            .count();
        let accuracy = correct as f64 / decided as f64;
        if (!rhythm && enough(silent)) || accuracy < s.gate.criteria.min_accuracy - 1e-9 {
            return Ok(Self::NoClearDifference);
        }
        let next_bpm = match c.anchor_bpm {
            Some(anchor) if !c.free_tempo && s.bpm < anchor => tempo_steps(anchor, s.target_bpm)?
                .into_iter()
                .find(|step| *step > s.bpm),
            _ => None,
        };
        Ok(Self::Clear { next_bpm })
    }
}

/// Önce yavaş, sonra çapa, sonra hedef; artan, yinelemesiz, tempo aralığında (Dart `tempoSteps`).
///
/// # Errors
/// Tempo aralığı boşsa.
pub fn tempo_steps(anchor_bpm: i64, target_bpm: i64) -> Result<Vec<i64>, EmptyTempoRange> {
    let min = PracticeTempo::min_bpm(target_bpm);
    let max = PracticeTempo::max_bpm(target_bpm);
    if min > max {
        return Err(EmptyTempoRange);
    }
    let mut out: Vec<i64> = Vec::new();
    for v in [
        (anchor_bpm as f64 * 0.75).round() as i64,
        anchor_bpm,
        target_bpm,
    ] {
        let v = v.clamp(min, max);
        if out.last().is_none_or(|l| v > *l) {
            out.push(v);
        }
    }
    Ok(out)
}

fn repeat_plan(
    kind: FixKind,
    s: &PracticeRunSummary,
    c: &FixContext,
    bars: &[i64],
) -> Result<FixRepeatPlan, EmptyTempoRange> {
    let anchor = c.anchor_bpm.unwrap_or(s.bpm);
    let steps = if c.free_tempo {
        Vec::new()
    } else {
        tempo_steps(anchor, s.target_bpm)?
    };
    // Yeni düzeltme yavaş basamaktan başlar; sürerken aynı tempo yeniden önerilir.
    let slower = steps
        .iter()
        .copied()
        .find(|step| c.anchor_bpm.is_none() && *step < s.bpm);
    let next_bpm = (!steps.is_empty()).then(|| slower.unwrap_or(s.bpm));
    let repeat_bars = match (next_bpm, bars) {
        (Some(next), [first, .., last]) if next < anchor => {
            Some((*first, (*last).min(first.wrapping_add(1))))
        }
        (Some(next), [only]) if next < anchor => Some((*only, *only)),
        _ => None,
    };
    Ok(FixRepeatPlan {
        steps,
        next_bpm,
        repeat_bars,
        next_exercise: next_exercise(kind, c),
    })
}

/// Aynı kursta, satırı bu türü çalıştıran en yakın ÖNCEKİ ders (Dart `nextExercise`). Kimlikler ASCII'dir
/// (UTF-8 ve UTF-16 sırası aynı).
fn next_exercise(kind: FixKind, c: &FixContext) -> Option<String> {
    let trains = |score: &PracticeScore| {
        if kind == FixKind::PitchOff {
            score.has_pitches()
        } else {
            score.is_rhythm_only()
        }
    };
    c.pool
        .iter()
        .filter(|l| l.course == c.course && l.id < c.lesson_id && l.score.is_some_and(trains))
        .map(|l| l.id)
        .max()
        .map(str::to_owned)
}
