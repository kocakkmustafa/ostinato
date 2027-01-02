//! v1 ders kuralları: `lib/app/curriculum/v1_lesson.dart`'ın OKUMA yarısının portu (OST-068 R6, O2-140);
//! `forSection`, `anyDrill`, `practiceTempo` gibi okuma sonrası yardımcılar burada yok.
//!
//! Okuma katıdır: bilinmeyen ya da eksik alan ret sebebidir. Kuralların SIRASI Dart ile aynıdır,
//! çünkü ilk bozulan kural hata nedenidir; ileti metinleri de aynıdır.

use std::collections::BTreeSet;

use super::envelope::{is_blank, Envelope};
use super::json::{self, ContentErrorCode, Json};

/// Bir dersin neden okunmadığı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LessonError {
    /// Çekirdek katmanı (Dart `ContentException`): yalnız hata kodu, `contentId` taşınmaz.
    Content(ContentErrorCode),
    /// v1 kuralı (Dart `FormatException`), aynı iletiyle.
    Format(String),
    /// Bilinmeyen `fallback` adı (Dart `ArgumentError`, `byName`).
    UnknownFallback(String),
    /// `sections` ya da `items` liste değil (Dart `TypeError`).
    NotAList,
}

impl From<ContentErrorCode> for LessonError {
    fn from(code: ContentErrorCode) -> Self {
        Self::Content(code)
    }
}

type Read<T> = Result<T, LessonError>;

fn fail<T>(message: impl Into<String>) -> Read<T> {
    Err(LessonError::Format(message.into()))
}

/// İngilizce ve Türkçe kaynak metin.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Text {
    pub en: String,
    pub tr: String,
}

/// Motor adımı gecikirse ne olur (Dart `V1Fallback`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Fallback {
    SelfCheck,
    Held,
    Experimental,
    Camera,
    NoEngine,
}

impl Fallback {
    const ALL: [Self; 5] = [
        Self::SelfCheck,
        Self::Held,
        Self::Experimental,
        Self::Camera,
        Self::NoEngine,
    ];

    /// Dart enum adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::SelfCheck => "selfCheck",
            Self::Held => "held",
            Self::Experimental => "experimental",
            Self::Camera => "camera",
            Self::NoEngine => "noEngine",
        }
    }

    /// Ölçüm kodlarından beklenen değer.
    #[must_use]
    pub fn for_measurement(codes: &[String]) -> Self {
        let has = |code: &str| codes.iter().any(|c| c == code);
        if has("M!") {
            Self::Held
        } else if has("M~") {
            Self::Experimental
        } else if has("M") {
            Self::SelfCheck
        } else if has("K") {
            Self::Camera
        } else {
            Self::NoEngine
        }
    }
}

/// Yalnız sentez başvuru sesi.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReferenceAudio {
    pub kinds: Vec<String>,
    pub brief: Option<Text>,
}

/// Tempo merdiveni (vuruş/dk).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Tempo {
    pub open: i64,
    pub target: i64,
}

/// Geçme kuralı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Pass {
    pub level_default: bool,
    pub text: Option<Text>,
    pub min_correct: Option<i64>,
}

/// Ekranda üretilen alıştırma; `params` olduğu gibi taşınır.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Drill {
    pub kind: String,
    pub count: i64,
    pub params: Json,
}

/// Söyleme görevinin ekrandaki seçeneği.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Alternative {
    pub drill: Drill,
    pub source: String,
}

/// Çalışma anında üretilen alkış satırları.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ClapLines {
    pub values: Vec<String>,
    pub bars: i64,
    pub lines: i64,
    pub tempo: Tempo,
    pub ties: bool,
    pub derived_from: String,
}

/// Her denemede yeniden yazılan piyano satırı (Dart `V1KeyLine`). Satırı uygulama yazar.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct KeyLine {
    pub form: String,
    pub bars: i64,
    /// Dersin art arda istediği yeni satır sayısı; sınav bölümünde bir.
    pub lines: i64,
    pub derived_from: String,
}

/// Sınav bölümünün türü.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SectionKind {
    Drill,
    Clap,
    /// Piyanoda çalınır: yazılı bir satır ya da her denemede yeni satır.
    Keys,
    SelfCheck,
}

impl SectionKind {
    /// Dosyadaki adı.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Drill => "drill",
            Self::Clap => "clap",
            Self::Keys => "keys",
            Self::SelfCheck => "selfCheck",
        }
    }
}

/// Sınavın bir bölümü; sınavı yalnız `required` olanlar belirler.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TestSection {
    pub title: Text,
    pub kind: SectionKind,
    pub required: bool,
    pub source: String,
    pub drill: Option<Drill>,
    pub clap: Option<ClapLines>,
    pub sequence: Option<String>,
    pub hands: Option<Hands>,
    pub line: Option<KeyLine>,
    pub tempo: Option<Tempo>,
    pub items: Vec<Text>,
    /// Bu bölüm geçilmediğinde önce çalışılacak dersler (O2-096).
    pub go_back: Vec<String>,
}

/// Kamera kısmı kapalıyken kamera dersinin sayfası (Dart `V1WithoutCamera`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WithoutCamera {
    /// Gizlenen açıklama maddelerinin sıra numaraları.
    pub hide: Vec<i64>,
    pub task: Text,
    pub goal: Option<Text>,
}

/// Yazılı dizinin iki eli (piyano, O2-163). Satırları `practice::keys` okur; bu okuyucu yalnız
/// metin olduklarını denetler (Dart `V1Hands`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Hands {
    pub right: Option<String>,
    pub left: Option<String>,
}

/// Dersin alıştırması.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Practice {
    pub measurement: Vec<String>,
    pub engine_steps: Vec<String>,
    pub task: Text,
    pub sequence: Option<String>,
    pub tempo: Option<Tempo>,
    pub pass: Pass,
    pub drill: Option<Drill>,
    pub alternative: Option<Alternative>,
    pub clap: Option<ClapLines>,
    pub sections: Vec<TestSection>,
    pub go_back: Vec<String>,
    pub without_camera: Option<WithoutCamera>,
    pub hands: Option<Hands>,
    /// Okuma dersinin her denemede yenilenen satırları; o zaman `sequence` yoktur.
    pub line: Option<KeyLine>,
}

/// Dersin haftalık programdaki yeri (Dart `V1Programme`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Programme {
    pub stage: i64,
    pub week: i64,
    pub session: i64,
    pub sessions_per_week: i64,
    /// Bir çalışmanın en kısa ve en uzun süresi.
    pub session_minutes: Option<(i64, i64)>,
    pub block: Option<String>,
}

/// İlk dört kurstan sonra kayıtlı altı kurs (Dart `ostinatoNewCourses`).
const NEW_COURSES: [&str; 6] = ["uke", "bas", "vln", "flt", "rhy", "rth"];

/// Sık yanlış ve çözümü.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CommonError {
    pub error: Text,
    pub fix: Text,
}

/// Bir v1 dersi (Dart `V1Lesson`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct V1Lesson {
    pub id: String,
    pub course: String,
    pub level: i64,
    pub title: Text,
    pub goal: Text,
    pub explanation: Vec<Text>,
    pub reference_audio: ReferenceAudio,
    pub practice: Practice,
    pub fallback: Fallback,
    pub safety: Vec<String>,
    pub prerequisites: Vec<String>,
    pub self_check: Vec<Text>,
    pub common_errors: Vec<CommonError>,
    pub adaptation: Text,
    pub repertoire: Option<String>,
    pub legacy: Option<String>,
    pub minutes: i64,
    pub expert_pending: bool,
    /// `practice.programme`: yalnız yeni kursların derslerinde vardır.
    pub programme: Option<Programme>,
}

const LESSON_KEYS: [&str; 14] = [
    "id",
    "title",
    "goal",
    "explanation",
    "referenceAudio",
    "practice",
    "fallback",
    "safety",
    "prerequisites",
    "selfCheck",
    "commonErrors",
    "adaptation",
    "minutes",
    "expertPending",
];
const SAFETY_CODES: [&str; 12] = [
    "Ç", "G1", "G2", "G3", "V1", "V2", "V3", "V4", "V5", "P1", "P2", "E1",
];
const AUDIO_KINDS: [&str; 4] = ["S", "SE", "DR", "KL"];
const MEASUREMENT_CODES: [&str; 7] = ["M", "M!", "M~", "MIDI", "K", "Ö", "D"];
const ENGINE_CODES: [&str; 9] = ["A0", "A1", "A2", "A3", "A4", "A5", "A6", "A6p", "A7"];
const CLAP_VALUES: [&str; 8] = [
    "whole",
    "half",
    "dottedQuarter",
    "quarter",
    "eighthPair",
    "eighth",
    "quarterRest",
    "halfRest",
];
/// Üretilen piyano satırlarının biçimleri (Dart `V1KeyForm`).
const KEY_FORMS: [&str; 16] = [
    "namedKeys",
    "rightHand",
    "handsInTurn",
    "bassAndMelody",
    "reading",
    "accompaniment",
    "leadSheet",
    "firstReading",
    "readingC",
    "readingG",
    "readingF",
    "readingInThree",
    "readingAcrossHands",
    "readingCheckpoint",
    "newLeadSheet",
    "leadSheetCheckpoint",
];
const DRILL_TYPES: [&str; 16] = [
    "tempo_compare",
    "pitch_direction",
    "same_different",
    "interval_name",
    "triad_quality",
    "scale_degree",
    "key_signature",
    "note_name",
    "rhythm_dictation",
    "melodic_dictation",
    "symbol_match",
    "diagram_match",
    "ordering",
    "half_step_place",
    "degree_over_drone",
    "staff_match",
];

/// Alanları denetlenmiş nesne; eksik ve `null` alan aynı okunur (Dart `m['x'] == null`).
struct Fields<'a>(&'a Json);

impl<'a> Fields<'a> {
    fn read(value: Option<&'a Json>, required: &[&str], optional: &[&str]) -> Read<Self> {
        let known = |k: &str| required.contains(&k) || optional.contains(&k);
        match value {
            Some(v)
                if v.as_object()
                    .is_some_and(|o| o.iter().all(|(k, _)| known(k)))
                    && required.iter().all(|k| v.get(k).is_some()) =>
            {
                Ok(Self(v))
            }
            _ => fail(format!(
                "Invalid v1 lesson fields: expected {{{}}} (+{{{}}})",
                required.join(", "),
                optional.join(", ")
            )),
        }
    }

    fn get(&self, key: &str) -> Option<&'a Json> {
        self.0.get(key).filter(|v| **v != Json::Null)
    }

    fn int(&self, key: &str, range: std::ops::RangeInclusive<i64>) -> Option<i64> {
        self.get(key)
            .and_then(Json::as_int)
            .filter(|v| range.contains(v))
    }

    fn optional<T>(
        &self,
        key: &str,
        read: impl Fn(Option<&'a Json>) -> Read<T>,
    ) -> Read<Option<T>> {
        self.get(key).map(|v| read(Some(v))).transpose()
    }
}

fn string(value: Option<&Json>) -> Read<String> {
    match value.and_then(Json::as_str) {
        Some(s) if !is_blank(s) => Ok(s.to_owned()),
        _ => fail("Expected a non-empty string"),
    }
}

fn list<T>(value: Option<&Json>, item: impl Fn(Option<&Json>) -> Read<T>) -> Read<Vec<T>> {
    match value.and_then(Json::as_list) {
        Some(items) => items.iter().map(|x| item(Some(x))).collect(),
        None => fail("Expected a list"),
    }
}

/// Dart `as List`: liste değilse tür hatası.
fn cast_list<T>(value: &Json, item: impl Fn(Option<&Json>) -> Read<T>) -> Read<Vec<T>> {
    let items = value.as_list().ok_or(LessonError::NotAList)?;
    items.iter().map(|x| item(Some(x))).collect()
}

fn text(value: Option<&Json>) -> Read<Text> {
    let m = Fields::read(value, &["en", "tr"], &[])?;
    Ok(Text {
        en: string(m.get("en"))?,
        tr: string(m.get("tr"))?,
    })
}

fn all_known(values: &[String], known: &[&str]) -> bool {
    values.iter().all(|v| known.contains(&v.as_str()))
}

fn has(values: &[String], code: &str) -> bool {
    values.iter().any(|v| v == code)
}

/// Dart `V1Lesson.idPattern`: ders kodu ve seviye.
#[must_use]
pub fn parse_id(id: &str) -> Option<(&str, i64)> {
    let (course, rest) = id.split_once("-s")?;
    if !NEW_COURSES.contains(&course) && !["gtr", "voc", "pno", "ear"].contains(&course) {
        return None;
    }
    let (level, rest) = rest.split_once('-')?;
    let level = match level {
        "1" => 1,
        "2" => 2,
        "3" => 3,
        "4" => 4,
        _ => return None,
    };
    let two_digits = |s: &str| s.len() == 2 && s.chars().all(|c| c.is_ascii_digit());
    let known = match rest.strip_prefix('m') {
        Some(module) => module.split_once('-').is_some_and(|(m, lesson)| {
            two_digits(m.strip_suffix(['a', 'b']).unwrap_or(m)) && two_digits(lesson)
        }),
        None => ["test", "test-a", "test-b"].contains(&rest),
    };
    known.then_some((course, level))
}

fn reference_audio(value: Option<&Json>) -> Read<ReferenceAudio> {
    let m = Fields::read(value, &["kinds"], &["brief"])?;
    let kinds = list(m.get("kinds"), string)?;
    if !all_known(&kinds, &AUDIO_KINDS) {
        return fail("Unknown reference audio kind");
    }
    Ok(ReferenceAudio {
        kinds,
        brief: m.optional("brief", text)?,
    })
}

fn tempo(value: Option<&Json>) -> Read<Tempo> {
    let m = Fields::read(value, &["open", "target"], &[])?;
    match (
        m.int("open", 30..=i64::MAX),
        m.int("target", i64::MIN..=240),
    ) {
        (Some(open), Some(target)) if target >= open => Ok(Tempo { open, target }),
        _ => fail("Invalid tempo ladder"),
    }
}

fn pass(value: Option<&Json>) -> Read<Pass> {
    let m = Fields::read(value, &["levelDefault"], &["text", "minCorrect"])?;
    let Some(level_default) = m.get("levelDefault").and_then(Json::as_bool) else {
        return fail("pass.levelDefault must be a bool");
    };
    if !level_default && m.get("text").is_none() {
        return fail("Custom pass rule needs text");
    }
    let min_correct = m.int("minCorrect", 1..=i64::MAX);
    if m.get("minCorrect").is_some() && min_correct.is_none() {
        return fail("Invalid pass.minCorrect");
    }
    Ok(Pass {
        level_default,
        text: m.optional("text", text)?,
        min_correct,
    })
}

pub fn drill(value: Option<&Json>) -> Read<Drill> {
    let m = Fields::read(value, &["type", "count", "params"], &[])?;
    let kind = string(m.get("type"))?;
    if !DRILL_TYPES.contains(&kind.as_str()) {
        return fail(format!("Unknown drill type {kind}"));
    }
    let Some(count) = m.int("count", 1..=40) else {
        return fail("Drill count must be 1–40");
    };
    match m.get("params") {
        Some(params @ Json::Object(_)) => Ok(Drill {
            kind,
            count,
            params: params.clone(),
        }),
        _ => fail("Drill params must be an object"),
    }
}

fn alternative(value: Option<&Json>) -> Read<Alternative> {
    let m = Fields::read(value, &["drill", "source"], &[])?;
    Ok(Alternative {
        drill: drill(m.get("drill"))?,
        source: string(m.get("source"))?,
    })
}

fn clap_lines(value: Option<&Json>) -> Read<ClapLines> {
    let m = Fields::read(
        value,
        &["values", "bars", "lines", "tempo", "derivedFrom"],
        &["ties"],
    )?;
    let values = list(m.get("values"), string)?;
    if values.is_empty() || !all_known(&values, &CLAP_VALUES) {
        return fail("Unknown clap value");
    }
    let Some(bars) = m.int("bars", 1..=4) else {
        return fail("Clap bars must be 1–4");
    };
    let Some(lines) = m.int("lines", 1..=8) else {
        return fail("Clap lines must be 1–8");
    };
    let ties = match m.get("ties") {
        None => false,
        Some(Json::Bool(ties)) => *ties,
        Some(_) => return fail("ties must be a boolean"),
    };
    Ok(ClapLines {
        values,
        bars,
        lines,
        tempo: tempo(m.get("tempo"))?,
        ties,
        derived_from: string(m.get("derivedFrom"))?,
    })
}

fn key_line(value: Option<&Json>) -> Read<KeyLine> {
    let m = Fields::read(value, &["form", "bars", "derivedFrom"], &["lines"])?;
    let form = string(m.get("form"))?;
    if !KEY_FORMS.contains(&form.as_str()) {
        return fail("Unknown key line form");
    }
    let Some(bars) = m.int("bars", 4..=16).filter(|bars| bars % 4 == 0) else {
        return fail("Key line bars must be 4, 8, 12 or 16");
    };
    let lines = if m.0.get("lines").is_some() {
        m.int("lines", 1..=8)
    } else {
        Some(1)
    };
    let Some(lines) = lines else {
        return fail("Key lines must be 1–8");
    };
    Ok(KeyLine {
        form,
        bars,
        lines,
        derived_from: string(m.get("derivedFrom"))?,
    })
}

fn section(value: Option<&Json>) -> Read<TestSection> {
    let m = Fields::read(
        value,
        &["title", "kind", "source"],
        &[
            "drill", "clap", "sequence", "hands", "line", "tempo", "items", "required", "goBack",
        ],
    )?;
    let kind = match m.get("kind").and_then(Json::as_str) {
        Some("drill") => SectionKind::Drill,
        Some("clap") => SectionKind::Clap,
        Some("keys") => SectionKind::Keys,
        Some("selfCheck") => SectionKind::SelfCheck,
        _ => return fail("Unknown section kind"),
    };
    let drill = m.optional("drill", drill)?;
    let clap = m.optional("clap", clap_lines)?;
    let sequence = m.optional("sequence", string)?;
    let hands = m.optional("hands", hands)?;
    let line = m.optional("line", key_line)?;
    let tempo = m.optional("tempo", tempo)?;
    let items = match m.get("items") {
        None => Vec::new(),
        Some(v) => cast_list(v, text)?,
    };
    let fits = match kind {
        SectionKind::Drill => drill.is_some() && clap.is_none() && sequence.is_none(),
        SectionKind::Clap => drill.is_none() && clap.is_some() != sequence.is_some(),
        SectionKind::Keys => drill.is_none() && clap.is_none() && items.is_empty(),
        // Varsa soruları, işaretlemenin yerine cevaplanabilir (O2-116 P3).
        SectionKind::SelfCheck => clap.is_none() && !items.is_empty(),
    };
    let keys = match kind {
        // Yazılı satırın elleri ve dizisi birlikte gelir. Üretilen satır klikle çalınır; tek tek
        // aranan tuşların temposu yoktur.
        SectionKind::Keys => match &line {
            None => hands.is_some() && sequence.is_some(),
            Some(l) => {
                l.lines == 1
                    && hands.is_none()
                    && sequence.is_none()
                    && tempo.is_some() == (l.form != "namedKeys")
            }
        },
        _ => hands.is_none() && line.is_none(),
    };
    if !fits || !keys {
        return fail("Section fields do not fit its kind");
    }
    let required = match m.get("required") {
        None => kind != SectionKind::SelfCheck,
        Some(Json::Bool(required)) => *required,
        Some(_) => return fail("required: boolean"),
    };
    if kind == SectionKind::SelfCheck && required {
        return fail("A self-check cannot decide a test");
    }
    Ok(TestSection {
        title: text(m.get("title"))?,
        kind,
        required,
        source: string(m.get("source"))?,
        drill,
        clap,
        sequence,
        hands,
        line,
        tempo,
        items,
        go_back: go_back(m.get("goBack"))?,
    })
}

/// Listede bir değer birden çok kez geçiyor.
fn repeats<T: Ord>(items: &[T]) -> bool {
    items.iter().collect::<BTreeSet<_>>().len() != items.len()
}

/// Bir `goBack` listesi; yoksa boş (Dart `_goBack`).
fn go_back(value: Option<&Json>) -> Read<Vec<String>> {
    let Some(value) = value else {
        return Ok(Vec::new());
    };
    let ids = list(Some(value), string)?;
    if ids.is_empty() || repeats(&ids) {
        return fail("goBack needs one or more different lessons");
    }
    Ok(ids)
}

fn without_camera(value: Option<&Json>) -> Read<WithoutCamera> {
    let m = Fields::read(value, &["hide", "task"], &["goal"])?;
    let hide: Option<Vec<i64>> = m.get("hide").and_then(Json::as_list).and_then(|places| {
        places
            .iter()
            .map(|p| p.as_int().filter(|i| *i >= 0))
            .collect()
    });
    let hide = match hide {
        Some(h) if !h.is_empty() && !repeats(&h) => h,
        _ => return fail("withoutCamera.hide needs different places"),
    };
    Ok(WithoutCamera {
        hide,
        task: text(m.get("task"))?,
        goal: m.optional("goal", text)?,
    })
}

fn hands(value: Option<&Json>) -> Read<Hands> {
    let m = Fields::read(value, &[], &["right", "left"])?;
    // `null` bir el yok sayılmaz: Dart'taki gibi metin beklenir.
    let line = |key| m.0.get(key).map(|v| string(Some(v))).transpose();
    let hands = Hands {
        right: line("right")?,
        left: line("left")?,
    };
    if hands.right.is_none() && hands.left.is_none() {
        return fail("A hand must play");
    }
    Ok(hands)
}

fn read_programme(value: &Json) -> Read<Programme> {
    let m = Fields::read(
        Some(value),
        &["stage", "week", "session", "sessionsPerWeek"],
        &["sessionMinutes", "block"],
    )?;
    let Some(stage) = m.int("stage", 0..=4) else {
        return fail("programme.stage must be 0–4");
    };
    let Some(week) = m.int("week", 1..=52) else {
        return fail("programme.week must be 1–52");
    };
    let Some(per) = m.int("sessionsPerWeek", 1..=7) else {
        return fail("programme.sessionsPerWeek must be 1–7");
    };
    let Some(session) = m.int("session", 1..=per) else {
        return fail("programme.session must fit the week");
    };
    let session_minutes = match m.get("sessionMinutes") {
        None => None,
        Some(span) => match span
            .as_list()
            .map(|l| l.iter().map(Json::as_int).collect::<Vec<_>>())
        {
            Some(v) => match v[..] {
                [Some(low), Some(high)] if low >= 1 && high >= low && high <= 90 => {
                    Some((low, high))
                }
                _ => return fail("programme.sessionMinutes: two numbers"),
            },
            None => return fail("programme.sessionMinutes: two numbers"),
        },
    };
    Ok(Programme {
        stage,
        week,
        session,
        sessions_per_week: per,
        session_minutes,
        block: m.optional("block", string)?,
    })
}

fn practice(value: Option<&Json>) -> Read<Practice> {
    let m = Fields::read(
        value,
        &["measurement", "engineSteps", "task", "pass"],
        &[
            "sequence",
            "tempo",
            "drill",
            "clap",
            "alternative",
            "sections",
            "goBack",
            "hands",
            "line",
            "withoutCamera",
        ],
    )?;
    let measurement = list(m.get("measurement"), string)?;
    let steps = list(m.get("engineSteps"), string)?;
    if measurement.is_empty() || !all_known(&measurement, &MEASUREMENT_CODES) {
        return fail("Unknown measurement code");
    }
    if steps.is_empty() || !all_known(&steps, &ENGINE_CODES) {
        return fail("Unknown engine step");
    }
    let screen_only = all_known(&measurement, &["D", "Ö"]);
    let no_engine = has(&steps, "A0");
    if no_engine != screen_only || (no_engine && steps.len() > 1) {
        return fail("A0 iff measurement is D/Ö only");
    }
    let drill = m.optional("drill", drill)?;
    let needs_drill = has(&measurement, "D");
    let checkpoint = has(&measurement, "M!");
    if (needs_drill && drill.is_none()) || (drill.is_some() && !needs_drill && !checkpoint) {
        return fail("Drill only on D lessons and checkpoints");
    }
    let alternative = m.optional("alternative", alternative)?;
    if alternative.is_some() && !has(&steps, "A5") {
        return fail("An alternative replaces singing (A5)");
    }
    let clap = m.optional("clap", clap_lines)?;
    if clap.is_some()
        && (m.get("sequence").is_some()
            || !all_known(&steps, &["A3"])
            || !(has(&measurement, "M") || checkpoint))
    {
        return fail("A clap block is for A3 microphone lessons without a sequence");
    }
    let sections = match m.get("sections") {
        None => Vec::new(),
        Some(v) => cast_list(v, section)?,
    };
    if !sections.is_empty() {
        if !checkpoint {
            return fail("Sections belong to checkpoints (M!)");
        }
        // Bütün bölümleri öğrencinin kendi kontrolü olan sınav hiçbir şeye karar vermez (O2-116 P3).
        if !sections.iter().any(|s| s.required)
            && sections.iter().any(|s| s.kind != SectionKind::SelfCheck)
        {
            return fail("A test needs a required section");
        }
    }
    let hands = m.optional("hands", hands)?;
    if hands.is_some() && m.get("sequence").is_none() {
        return fail("Hands belong to a written sequence");
    }
    let line = m.optional("line", key_line)?;
    if line.as_ref().is_some_and(|l| {
        !has(&measurement, "M")
            || m.get("sequence").is_some()
            || m.get("tempo").is_none()
            || clap.is_some()
            || l.form == "namedKeys"
    }) {
        return fail("A made line is for M lessons with a tempo and no written line");
    }
    let without_camera = m.optional("withoutCamera", without_camera)?;
    let go_back = go_back(m.get("goBack"))?;
    Ok(Practice {
        measurement,
        engine_steps: steps,
        task: text(m.get("task"))?,
        sequence: m.optional("sequence", string)?,
        tempo: m.optional("tempo", tempo)?,
        pass: pass(m.get("pass"))?,
        drill,
        alternative,
        clap,
        sections,
        go_back,
        without_camera,
        hands,
        line,
    })
}

fn common_error(value: Option<&Json>) -> Read<CommonError> {
    let m = Fields::read(value, &["error", "fix"], &[])?;
    Ok(CommonError {
        error: text(m.get("error"))?,
        fix: text(m.get("fix"))?,
    })
}

impl V1Lesson {
    /// Düz ders dosyası, bugünkü yol (Dart `V1Lesson.decode`).
    ///
    /// # Errors
    /// Dart'ın aynı dosyada verdiği neden.
    pub fn decode(bytes: &[u8]) -> Read<Self> {
        Self::from_envelope(&Envelope::split_flat(&json::decode(bytes)?)?)
    }

    /// Zarf biçiminde yazılmış ders (Dart `V1Lesson.fromEnvelope(MotionLessonEnvelope.decode(…))`).
    ///
    /// # Errors
    /// Dart'ın aynı dosyada verdiği neden.
    pub fn decode_envelope(bytes: &[u8]) -> Read<Self> {
        Self::from_envelope(&Envelope::from_json(&json::decode(bytes)?)?)
    }

    fn from_envelope(envelope: &Envelope) -> Read<Self> {
        let id = envelope.id();
        let music = match envelope.music()? {
            Some(music) if envelope.extension_count() == 1 => music,
            _ => return fail(format!("{id}: needs exactly the music extension")),
        };
        let lesson = Self::from_json(&envelope.flatten(&music))?;
        if lesson.course != music.course || lesson.level != music.level {
            return fail(format!("{id}: course or level differs from id"));
        }
        Ok(lesson)
    }

    /// v1 kuralları, zarf denetimi olmadan: zarftan önceki eski yol (Dart `V1Lesson.fromJson`).
    ///
    /// # Errors
    /// Dart'ın aynı nesnede verdiği neden.
    pub fn from_json(value: &Json) -> Read<Self> {
        let m = Fields::read(Some(value), &LESSON_KEYS, &["repertoire", "legacy"])?;
        let id = string(m.get("id"))?;
        let Some((course, level)) = parse_id(&id) else {
            return fail(format!("Invalid v1 lesson id {id}"));
        };
        // Yeni kurs program yerini `practice` içinde taşır; ortak zarf onu olduğu gibi geçirir.
        let added = NEW_COURSES.contains(&course);
        let mut programme = None;
        let practice = if added {
            let Some(raw) = m.get("practice") else {
                return fail(format!("{id}: a lesson of this course needs a programme"));
            };
            let Some((_, place)) = raw
                .as_object()
                .and_then(|o| o.iter().find(|(k, _)| k == "programme"))
            else {
                return fail(format!("{id}: a lesson of this course needs a programme"));
            };
            let place = read_programme(place)?;
            // Giriş aşamasının kendi seviyesi yoktur: 1. seviyenin `m00` modülü.
            let entry = id.get(3..).is_some_and(|r| r.starts_with("-s1-m00-"));
            if place.stage != if entry { 0 } else { level } {
                return fail(format!("{id}: programme.stage differs from the id"));
            }
            programme = Some(place);
            let rest = raw
                .as_object()
                .unwrap_or_default()
                .iter()
                .filter(|(k, _)| k != "programme")
                .cloned()
                .collect();
            practice(Some(&Json::Object(rest)))?
        } else {
            practice(m.get("practice"))?
        };
        let name = string(m.get("fallback"))?;
        let fallback = Fallback::ALL
            .into_iter()
            .find(|f| f.name() == name)
            .ok_or_else(|| LessonError::UnknownFallback(name.clone()))?;
        if fallback != Fallback::for_measurement(&practice.measurement) {
            return fail(format!("{id}: fallback does not follow measurement"));
        }
        let explanation = list(m.get("explanation"), text)?;
        let fewest = if added { 1 } else { 3 };
        if !(fewest..=6).contains(&explanation.len()) {
            return fail(format!("{id}: explanation needs {fewest}–6 points"));
        }
        let safety = list(m.get("safety"), string)?;
        if !has(&safety, "Ç") || !all_known(&safety, &SAFETY_CODES) {
            return fail(format!("{id}: safety must include Ç and known codes"));
        }
        let self_check = list(m.get("selfCheck"), text)?;
        if has(&practice.measurement, "Ö") && !(3..=5).contains(&self_check.len()) {
            return fail(format!("{id}: Ö lessons need a 3–5 item self-check"));
        }
        if m.get("commonErrors").and_then(Json::as_list).is_none() {
            return fail(format!("{id}: commonErrors list"));
        }
        let common_errors = list(m.get("commonErrors"), common_error)?;
        if common_errors.is_empty() && !added || common_errors.len() > 3 {
            return fail(format!("{id}: commonErrors needs 1–3 entries"));
        }
        let prerequisites = list(m.get("prerequisites"), string)?;
        if prerequisites.iter().any(|p| parse_id(p).is_none()) {
            return fail(format!("{id}: invalid prerequisite id"));
        }
        let elsewhere = |g: &String| *g == id || parse_id(g).map(|(c, _)| c) != Some(course);
        if practice.go_back.iter().any(elsewhere)
            || practice
                .sections
                .iter()
                .flat_map(|s| &s.go_back)
                .any(elsewhere)
        {
            return fail(format!("{id}: goBack needs other lessons of this course"));
        }
        if let Some(w) = &practice.without_camera {
            let outside = |i: &i64| usize::try_from(*i).map_or(true, |i| i >= explanation.len());
            if !has(&practice.measurement, "K")
                || w.hide.len() >= explanation.len()
                || w.hide.iter().any(outside)
            {
                return fail(format!("{id}: withoutCamera does not fit this lesson"));
            }
        }
        let Some(minutes) = m.int("minutes", 2..=30) else {
            return fail(format!("{id}: minutes must be 2–30"));
        };
        let Some(expert_pending) = m.get("expertPending").and_then(Json::as_bool) else {
            return fail(format!("{id}: expertPending must be a bool"));
        };
        Ok(Self {
            course: course.to_owned(),
            level,
            title: text(m.get("title"))?,
            goal: text(m.get("goal"))?,
            explanation,
            reference_audio: reference_audio(m.get("referenceAudio"))?,
            practice,
            fallback,
            safety,
            prerequisites,
            self_check,
            common_errors,
            adaptation: text(m.get("adaptation"))?,
            repertoire: m.optional("repertoire", string)?,
            legacy: m.optional("legacy", string)?,
            minutes,
            expert_pending,
            programme,
            id,
        })
    }
}
