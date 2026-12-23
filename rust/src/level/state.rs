//! Öğrencinin kayıtlarından açık birimler, ders durumları ve sıradaki ders (Dart `V1CourseState`,
//! `mergeLessonCheck`). Kayıt değişmez; yalnız okunur.

use std::collections::{HashMap, HashSet};

use super::catalog::{unit_id_of, Availability, Catalog, CourseLesson, CourseUnit, FORMER_GATES};

/// Pratik döngüsünün kaydından kuralların baktığı yan (Dart `V1PracticeRecord`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct PracticeRecord {
    pub runs: i64,
    /// Açılış temposunda ölçülmüş geçiş.
    pub passed: bool,
    /// Hedef tempoda ölçülmüş geçiş.
    pub completed: bool,
}

/// Döngü dışındaki bir bitişin dayanağı (Dart `V1CheckEvidence`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Evidence {
    SelfReport,
    TunerCheck,
    /// Dersin bilgi yanı sorulu alıştırmada geçti; çalma yanı ölçülmedi.
    DrillPass,
    TestPass,
}

impl Evidence {
    #[must_use]
    pub fn measured(self) -> bool {
        matches!(self, Self::TunerCheck | Self::TestPass)
    }
}

/// Döngü dışında biten ders (Dart `V1LessonCheck`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LessonCheck {
    pub evidence: Evidence,
    /// Epoch'tan beri milisaniye.
    pub at_ms: i64,
    /// Ölçüt sürümü; yok = kendi beyanı ya da sürümlerden önce.
    pub criteria: Option<i64>,
}

impl LessonCheck {
    /// İlk bitiş kalır; ölçülen, ölçülmeyenin; geçilen alıştırma, kendi beyanının yerini alır.
    #[must_use]
    pub fn merge(old: Option<Self>, next: Self) -> Self {
        match old {
            Some(old)
                if (old.evidence.measured() || !next.evidence.measured())
                    && (old.evidence != Evidence::SelfReport
                        || next.evidence != Evidence::DrillPass) =>
            {
                old
            }
            _ => next,
        }
    }
}

/// Bir kapı neyle geçildi (Dart `V1GateClear`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum GateClear {
    None,
    Measured,
    SelfReported,
}

/// Birim açık mı, neye dayanarak (Dart `V1UnitOpen`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UnitOpen {
    Locked,
    Open,
    /// En az bir kapı yalnız kendi beyanıyla geçildi: "ölçülmedi" etiketiyle açık.
    OpenNotMeasured,
    /// Kapı geçilmedi ama öğrenci birimde ilerlemişti ya da birimi eski kapısıyla açmıştı.
    OpenEarlierProgress,
}

/// Bir dersin bitmesi, onu kapı olarak isteyen birimlere ne yaptı (Dart `V1ReaderUnlock`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ReaderUnlock {
    OpenedMeasured,
    OpenedNotMeasured,
    NeedsPass,
    OpensNothing,
}

/// Ders durumu (Dart `V1LessonStatus`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LessonStatus {
    Locked,
    Open,
    Played,
    Passed,
    Completed,
    Tuned,
    SelfReported,
    DrillPassed,
    TestPassed,
    RepeatWithMeasurement,
    Held,
    HeldSelfReported,
}

/// Bütün kursun açılma durumu. Açık birimde her ders açıktır.
#[derive(Debug, Clone)]
pub struct CourseState<'a> {
    catalog: &'a Catalog,
    records: &'a HashMap<String, PracticeRecord>,
    checks: &'a HashMap<String, LessonCheck>,
    /// Sınavının kayıtlı bölümü olan dersler.
    started_tests: &'a HashSet<String>,
    open: HashMap<&'a str, UnitOpen>,
}

impl<'a> CourseState<'a> {
    #[must_use]
    pub fn new(
        catalog: &'a Catalog,
        records: &'a HashMap<String, PracticeRecord>,
        checks: &'a HashMap<String, LessonCheck>,
        started_tests: &'a HashSet<String>,
    ) -> Self {
        let mut state = Self {
            catalog,
            records,
            checks,
            started_tests,
            open: HashMap::new(),
        };
        state.open = catalog
            .units
            .iter()
            .map(|u| (u.id.as_str(), state.open_of(u)))
            .collect();
        state
    }

    fn record(&self, id: &str) -> PracticeRecord {
        self.records.get(id).copied().unwrap_or_default()
    }

    #[must_use]
    pub fn unit_open(&self, unit: &str) -> UnitOpen {
        self.open.get(unit).copied().unwrap_or(UnitOpen::Locked)
    }

    #[must_use]
    pub fn is_open(&self, lesson: &str) -> bool {
        self.unit_open(unit_id_of(lesson)) != UnitOpen::Locked
    }

    #[must_use]
    pub fn gate_clear(&self, lesson: &CourseLesson) -> GateClear {
        if self.record(&lesson.id).passed {
            return GateClear::Measured;
        }
        let Some(check) = self.checks.get(&lesson.id) else {
            return GateClear::None;
        };
        // Bütün zorunlu bölümleri ekranda cevaplanan sınav "ölçülmedi" diye açar.
        if check.evidence == Evidence::TunerCheck
            || check.evidence == Evidence::TestPass && lesson.measured_part
        {
            return GateClear::Measured;
        }
        // Bu sürümün ölçebildiği bir sınavı işaretlemek hiçbir şey açmaz (O2-092-R1).
        let needs_pass = lesson.passable() && check.evidence == Evidence::SelfReport;
        if needs_pass || !lesson.self_reportable() {
            GateClear::None
        } else {
            GateClear::SelfReported
        }
    }

    fn open_of(&self, unit: &CourseUnit) -> UnitOpen {
        let clears: Vec<GateClear> = unit
            .required_gates
            .iter()
            .map(|id| {
                self.catalog
                    .lesson(id)
                    .map_or(GateClear::None, |l| self.gate_clear(l))
            })
            .collect();
        if clears.iter().all(|c| *c == GateClear::Measured) {
            return UnitOpen::Open;
        }
        if clears.iter().all(|c| *c != GateClear::None) {
            return UnitOpen::OpenNotMeasured;
        }
        // Yarım kalmış sınav, kapısı ne olursa olsun açık kalır.
        let progress = |l: &CourseLesson| {
            self.record(&l.id).passed
                || self.checks.contains_key(&l.id)
                || self.started_tests.contains(&l.id)
        };
        if unit.lessons.iter().any(progress) || self.opened_by_former_gate(unit) {
            UnitOpen::OpenEarlierProgress
        } else {
            UnitOpen::Locked
        }
    }

    /// 1.0.2'de geçilen alıştırmanın açtığı birim, güncelleme kapısını değiştirince kapanmaz.
    /// Yalnız o geçişlerin ölçüt sürümü yoktur.
    fn opened_by_former_gate(&self, unit: &CourseUnit) -> bool {
        FORMER_GATES
            .iter()
            .filter(|(id, _)| *id == unit.id)
            .filter_map(|(_, gate)| self.checks.get(*gate))
            .any(|check| check.evidence == Evidence::DrillPass && check.criteria.is_none())
    }

    #[must_use]
    pub fn reader_unlock(&self, lesson: &CourseLesson) -> ReaderUnlock {
        let units = self.catalog.units.iter();
        let dependents: Vec<UnitOpen> = units
            .filter(|u| u.required_gates.contains(&lesson.id))
            .map(|u| self.unit_open(&u.id))
            .collect();
        if dependents.is_empty() {
            return ReaderUnlock::OpensNothing;
        }
        match self.gate_clear(lesson) {
            GateClear::None => ReaderUnlock::NeedsPass,
            GateClear::Measured if dependents.contains(&UnitOpen::Open) => {
                ReaderUnlock::OpenedMeasured
            }
            GateClear::SelfReported if dependents.contains(&UnitOpen::OpenNotMeasured) => {
                ReaderUnlock::OpenedNotMeasured
            }
            _ => ReaderUnlock::OpensNothing,
        }
    }

    #[must_use]
    pub fn status(&self, lesson: &CourseLesson) -> LessonStatus {
        let record = self.record(&lesson.id);
        let check = self.checks.get(&lesson.id).map(|c| c.evidence);
        let open = self.is_open(&lesson.id);
        let or_locked = |status| if open { status } else { LessonStatus::Locked };
        if lesson.availability == Availability::Tuner && check == Some(Evidence::TunerCheck) {
            return LessonStatus::Tuned;
        }
        // Dart ölçülen derste ve akortta önce `completed`e, ötekilerde önce `passed`e bakar.
        if record.completed && (record.passed || !lesson.self_reportable()) {
            return LessonStatus::Completed;
        }
        if record.passed {
            return LessonStatus::Passed;
        }
        match lesson.availability {
            Availability::Measured if check == Some(Evidence::SelfReport) => {
                LessonStatus::RepeatWithMeasurement
            }
            Availability::Measured if record.runs > 0 => or_locked(LessonStatus::Played),
            Availability::Measured | Availability::Tuner => or_locked(LessonStatus::Open),
            Availability::Held => match check {
                Some(Evidence::TestPass) => LessonStatus::TestPassed,
                Some(Evidence::DrillPass) => LessonStatus::DrillPassed,
                Some(_) => LessonStatus::HeldSelfReported,
                // Sınav ya da alıştırma artık geçirebiliyor: beklemede değil.
                None if lesson.passable() => or_locked(LessonStatus::Open),
                None => or_locked(LessonStatus::Held),
            },
            _ => match check {
                Some(Evidence::DrillPass) => LessonStatus::DrillPassed,
                Some(_) => LessonStatus::SelfReported,
                None => or_locked(LessonStatus::Open),
            },
        }
    }

    #[must_use]
    pub fn is_done(&self, lesson: &CourseLesson) -> bool {
        let status = self.status(lesson);
        // İşaretlemek, sınavıyla ya da alıştırmasıyla geçilebilen sınavı bitirmez.
        if status == LessonStatus::HeldSelfReported {
            return !lesson.passable();
        }
        matches!(
            status,
            LessonStatus::Passed
                | LessonStatus::Completed
                | LessonStatus::Tuned
                | LessonStatus::SelfReported
                | LessonStatus::DrillPassed
                | LessonStatus::TestPassed
        )
    }

    /// Kurs sırasında ilk açık ve bitmemiş ders.
    #[must_use]
    pub fn next(&self) -> Option<&'a CourseLesson> {
        self.todo().next()
    }

    /// Hiç kayıt yokken ilk açık ÖLÇÜLEN ders; sonra [`Self::next`] (YENİ-20).
    #[must_use]
    pub fn start_next(&self) -> Option<&'a CourseLesson> {
        let fresh = self.records.is_empty() && self.checks.is_empty();
        let measured = |l: &&CourseLesson| l.availability == Availability::Measured;
        let first = if fresh {
            self.todo().find(measured)
        } else {
            None
        };
        first.or_else(|| self.next())
    }

    fn todo(&self) -> impl Iterator<Item = &'a CourseLesson> + '_ {
        let catalog = self.catalog;
        catalog
            .lessons()
            .filter(|l| self.is_open(&l.id) && !self.is_done(l))
    }

    /// Birimin bir sınavı yalnız kendi beyanıyla bitti: birim geçildi işareti almaz.
    #[must_use]
    pub fn has_held_self_report(&self, unit: &CourseUnit) -> bool {
        let mut lessons = unit.lessons.iter();
        lessons.any(|l| self.status(l) == LessonStatus::HeldSelfReported)
    }

    /// Biten ve bütün dersler.
    #[must_use]
    pub fn unit_progress(&self, unit: &CourseUnit) -> (usize, usize) {
        let done = unit.lessons.iter().filter(|l| self.is_done(l)).count();
        (done, unit.lessons.len())
    }
}
