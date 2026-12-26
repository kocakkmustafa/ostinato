//! Kursun dersleri, birimleri ve kapıları (Dart `V1CourseCatalog`, `V1PracticeCatalog.isPracticable`).

use std::collections::{BTreeMap, HashMap};

use crate::lesson::v1::{Drill, Practice, SectionKind, V1Lesson};
use crate::practice::{is_js_ws, PracticeScore};

/// Dersin bu sürümde nasıl çalıştığı (Dart `V1LessonAvailability`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Availability {
    Measured,
    Tuner,
    SelfCheck,
    SelfCheckLesson,
    Camera,
    DrillSoon,
    Held,
}

/// Neden ölçülmüyor (Dart `V1PendingReason`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Pending {
    None,
    Chords,
    PitchTrack,
    Piano,
    Camera,
    Technique,
    Notation,
    Drill,
}

/// Bir dersin kilit kurallarının baktığı yanı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CourseLesson {
    pub id: String,
    pub availability: Availability,
    pub reason: Pending,
    /// Bölüm bölüm ölçülen sınav. Bütün bölümleri öğrencinin kendi kontrolü olan sınav
    /// hiçbir şeyi geçirmez ve burada `false` kalır (O2-116 P3).
    pub has_test_flow: bool,
    /// Ekran alıştırması bu sürümde üretilebiliyor. Seviye sınavının alıştırması yalnız
    /// bir bölümüdür, tek başına sınavı geçirmez (O2-146).
    pub drill_ready: bool,
    /// Sınavın zorunlu bir bölümü mikrofonla ölçülüyor (alkış).
    pub measured_part: bool,
}

impl CourseLesson {
    /// Kendi beyanı yalnız ölçülmeyen derste sunulur.
    #[must_use]
    pub fn self_reportable(&self) -> bool {
        !matches!(
            self.availability,
            Availability::Measured | Availability::Tuner
        )
    }

    /// Bu sürümde sınavıyla ya da ekran alıştırmasıyla geçilebilen bekleyen sınav (O2-096).
    #[must_use]
    pub fn passable(&self) -> bool {
        self.availability == Availability::Held && (self.has_test_flow || self.drill_ready)
    }
}

/// Modül, kol modülü ya da seviye sınavı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CourseUnit {
    pub id: String,
    pub level: i64,
    /// Seviye sınavında yok.
    pub module: Option<i64>,
    /// S4 kolu: `a` ya da `b`.
    pub track: Option<char>,
    pub lessons: Vec<CourseLesson>,
    /// Bu birimi açan dersler; boşsa baştan açık.
    pub required_gates: Vec<String>,
}

impl CourseUnit {
    /// Kapı: yalnız alıştırma olmayan son ders; hepsi öyleyse son ders (YENİ-14).
    #[must_use]
    pub fn gate(&self) -> Option<&CourseLesson> {
        gate_of(&self.lessons)
    }
}

fn gate_of(lessons: &[CourseLesson]) -> Option<&CourseLesson> {
    lessons
        .iter()
        .rev()
        .find(|l| l.availability != Availability::DrillSoon)
        .or(lessons.last())
}

/// Yayımlanmış bir sürümde kapısı başka ders olan birimler (Dart `formerGates`).
pub const FORMER_GATES: [(&str, &str); 1] = [("ear-s1-test", "ear-s1-m04-05")];

/// Bir kursun bütün dersleri, kimlik sırasıyla.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Catalog {
    pub units: Vec<CourseUnit>,
    /// Ders kimliği → (birim, ders) sırası.
    index: HashMap<String, (usize, usize)>,
}

impl Catalog {
    /// `supports_drill`: alıştırmayı bu sürüm üretebiliyor mu (Dart `supportsDrill`). Bunu üretici
    /// bilir; seviye motoru kendi listesini tutmaz.
    ///
    /// # Errors
    /// Birimi okunamayan ilk ders kimliği.
    pub fn new(
        lessons: &[V1Lesson],
        course: &str,
        supports_drill: impl Fn(&Drill) -> bool,
    ) -> Result<Self, String> {
        let mut sorted: Vec<&V1Lesson> = lessons.iter().filter(|l| l.course == course).collect();
        sorted.sort_by(|a, b| a.id.cmp(&b.id));
        // Birimler ilk derslerinin sırasında.
        let mut units: Vec<CourseUnit> = Vec::new();
        let mut first_needs: Vec<&[String]> = Vec::new();
        let mut at: HashMap<&str, usize> = HashMap::new();
        for lesson in sorted {
            let id = unit_id_of(&lesson.id);
            let entry = course_lesson(lesson, &supports_drill);
            if let Some(unit) = at.get(id).and_then(|i| units.get_mut(*i)) {
                unit.lessons.push(entry);
                continue;
            }
            let (level, module, track) = parse_unit(id).ok_or_else(|| lesson.id.clone())?;
            at.insert(id, units.len());
            first_needs.push(&lesson.prerequisites);
            units.push(CourseUnit {
                id: id.to_owned(),
                level,
                module,
                track,
                lessons: vec![entry],
                required_gates: Vec::new(),
            });
        }
        let gates: BTreeMap<String, String> = units
            .iter()
            .filter_map(|u| Some((u.id.clone(), u.gate()?.id.clone())))
            .collect();
        let mut previous: Option<String> = None;
        for (unit, first) in units.iter_mut().zip(first_needs) {
            unit.required_gates = required_gates(unit, first, &gates, previous.as_deref(), course);
            previous = Some(unit.id.clone());
        }
        let index = units
            .iter()
            .enumerate()
            .flat_map(|(u, unit)| {
                let lessons = unit.lessons.iter().enumerate();
                lessons.map(move |(l, lesson)| (lesson.id.clone(), (u, l)))
            })
            .collect();
        Ok(Self { units, index })
    }

    pub fn lessons(&self) -> impl Iterator<Item = &CourseLesson> {
        self.units.iter().flat_map(|u| &u.lessons)
    }

    #[must_use]
    pub fn lesson(&self, id: &str) -> Option<&CourseLesson> {
        let (unit, lesson) = self.index.get(id)?;
        self.units.get(*unit)?.lessons.get(*lesson)
    }
}

/// `gtr-s1-m02-03` → `gtr-s1-m02`; `gtr-s1-test` → kendisi.
#[must_use]
pub fn unit_id_of(lesson_id: &str) -> &str {
    lesson_id
        .rsplit_once('-')
        .filter(|(unit, number)| {
            number.len() == 2
                && number.bytes().all(|b| b.is_ascii_digit())
                && parse_unit(unit).is_some_and(|(_, module, _)| module.is_some())
        })
        .map_or(lesson_id, |(unit, _)| unit)
}

/// `^[a-z]+-s(\d)-(?:m(\d{2})([ab])?|test(?:-([ab]))?)$` → seviye, modül, kol.
fn parse_unit(id: &str) -> Option<(i64, Option<i64>, Option<char>)> {
    let (course, rest) = id.split_once('-')?;
    if course.is_empty() || !course.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    let (level, rest) = rest.strip_prefix('s')?.split_once('-')?;
    let level = digits(level, 1)?;
    let track = |t: &str| match t {
        "" => Some(None),
        "a" => Some(Some('a')),
        "b" => Some(Some('b')),
        _ => None,
    };
    if let Some(end) = rest.strip_prefix("test") {
        let end = match end {
            "" => "",
            _ => end.strip_prefix('-').filter(|t| !t.is_empty())?,
        };
        return Some((level, None, track(end)?));
    }
    let (module, end) = rest.strip_prefix('m')?.split_at_checked(2)?;
    Some((level, Some(digits(module, 2)?), track(end)?))
}

fn digits(text: &str, len: usize) -> Option<i64> {
    (text.len() == len && text.bytes().all(|b| b.is_ascii_digit()))
        .then(|| text.parse().ok())
        .flatten()
}

/// Ders biçimi sözleşmesi §9: ilk dersin saydığı kapılar, yoksa bir önceki birimin kapısı; S4
/// kolları M15 ile M17'yi ister (biri ötekini beklemez); kol sınavı kendi kolunu.
fn required_gates(
    unit: &CourseUnit,
    first: &[String],
    gates: &BTreeMap<String, String>,
    previous: Option<&str>,
    course: &str,
) -> Vec<String> {
    let level = unit.level;
    let gate = |id: String| gates.get(&id).cloned();
    match (unit.module, unit.track) {
        (None, Some(track)) => gates
            .iter()
            .filter(|(id, _)| {
                parse_unit(id)
                    .is_some_and(|(l, m, t)| l == level && m.is_some() && t == Some(track))
            })
            .map(|(_, gate)| gate.clone())
            .collect(),
        _ if !first.is_empty() => first.to_vec(),
        (Some(_), Some(_)) => [15, 17]
            .into_iter()
            .filter_map(|m| gate(format!("{course}-s{level}-m{m:02}")))
            .collect(),
        _ => previous
            .and_then(|p| gate(p.to_owned()))
            .into_iter()
            .collect(),
    }
}

fn course_lesson(lesson: &V1Lesson, supports_drill: &impl Fn(&Drill) -> bool) -> CourseLesson {
    let (availability, reason) = classify(lesson);
    let practice = &lesson.practice;
    CourseLesson {
        id: lesson.id.clone(),
        availability,
        reason,
        has_test_flow: practice.sections.iter().any(|s| s.required),
        drill_ready: unit_id_of(&lesson.id) != lesson.id
            && matches!(
                availability,
                Availability::DrillSoon | Availability::SelfCheck | Availability::Held
            )
            && any_drill(practice).is_some_and(supports_drill),
        measured_part: practice
            .sections
            .iter()
            .any(|s| s.required && s.kind == SectionKind::Clap),
    }
}

/// Dersin kendi alıştırması, yoksa söylemenin yerine geçeni (Dart `anyDrill`).
fn any_drill(practice: &Practice) -> Option<&Drill> {
    let own = practice.drill.as_ref();
    own.or(practice.alternative.as_ref().map(|a| &a.drill))
}

/// Dersin bu sürümde nasıl çalıştığı ve nedeni.
#[must_use]
pub fn classify(lesson: &V1Lesson) -> (Availability, Pending) {
    let codes = &lesson.practice.measurement;
    let steps = &lesson.practice.engine_steps;
    let code = |c: &str| codes.iter().any(|x| x == c);
    let step = |s: &str| steps.iter().any(|x| x == s);
    if (code("M") || code("M!")) && steps.iter().all(|s| s == "A1") {
        return (Availability::Tuner, Pending::None);
    }
    if is_practicable(lesson) {
        return (Availability::Measured, Pending::None);
    }
    let dominant = codes.first().map_or("", String::as_str);
    let reason = if step("A7") {
        Pending::Camera
    } else if dominant == "D" {
        Pending::Drill
    } else if step("A5") {
        Pending::PitchTrack
    } else if step("A4") {
        Pending::Chords
    } else if step("A6") || step("A6p") {
        Pending::Piano
    } else if lesson
        .practice
        .sequence
        .as_deref()
        .is_some_and(has_technique)
    {
        Pending::Technique
    } else {
        Pending::Notation
    };
    if dominant == "D" {
        (Availability::DrillSoon, reason)
    } else if code("M!") {
        (Availability::Held, reason)
    } else if dominant == "K" {
        (Availability::Camera, reason)
    } else if code("M") || code("M~") {
        (Availability::SelfCheck, reason)
    } else if codes.iter().all(|c| c == "Ö") {
        (Availability::SelfCheckLesson, Pending::None)
    } else {
        (Availability::DrillSoon, reason)
    }
}

/// Pratik ekranı bu dersin satırını ölçebiliyor mu.
#[must_use]
pub fn is_practicable(lesson: &V1Lesson) -> bool {
    let practice = &lesson.practice;
    let steps = &practice.engine_steps;
    let guitar = lesson.course == "gtr";
    // Üretilen alkış satırı yalnız ritimdir. Doldurulamayan blokta Dart kataloğu hata verir; onu
    // içerik denetimi (`lesson::check` ritim kuralı) daha önce geri çevirir.
    let (pitches, rhythm) = match (&practice.sequence, &practice.clap) {
        (Some(line), _) => match PracticeScore::parse(line, guitar) {
            Ok(score) => (score.has_pitches(), score.is_rhythm_only()),
            Err(_) => return false,
        },
        (None, Some(_)) => (false, true),
        (None, None) => return false,
    };
    let microphone = practice.measurement.iter().any(|c| c == "M" || c == "M!");
    if lesson.course == "ear" {
        return practice.clap.is_some()
            || microphone && !steps.is_empty() && steps.iter().all(|s| s == "A3") && rhythm;
    }
    if !guitar || !microphone || steps.iter().any(|s| s == "A4") {
        return false;
    }
    if pitches {
        return !practice.sequence.as_deref().is_some_and(has_technique);
    }
    rhythm
        && steps.iter().any(|s| s == "A3")
        && steps
            .iter()
            .all(|s| matches!(s.as_str(), "A1" | "A2" | "A3"))
}

/// Tek nota hakeminin okuyamadığı işaret:
/// `(?:^|\s)(?:h|p|b|pb|r|vib|/)(?=\s|$)|[A-G][#b♯♭]?\d/[A-G]`.
fn has_technique(line: &str) -> bool {
    let sign = |w: &str| matches!(w, "h" | "p" | "b" | "pb" | "r" | "vib" | "/");
    if line.split(is_js_ws).any(sign) {
        return true;
    }
    let chars: Vec<char> = line.chars().collect();
    let letter = |c: Option<&char>| c.is_some_and(|c| matches!(c, 'A'..='G'));
    (0..chars.len()).any(|at| {
        let accidental = matches!(chars.get(at + 1), Some('#' | 'b' | '♯' | '♭'));
        let digit = at + 1 + usize::from(accidental);
        letter(chars.get(at))
            && chars.get(digit).is_some_and(char::is_ascii_digit)
            && chars.get(digit + 1) == Some(&'/')
            && letter(chars.get(digit + 2))
    })
}
