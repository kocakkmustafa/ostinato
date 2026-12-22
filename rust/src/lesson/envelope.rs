//! Çekirdeğin ders zarfı ve `extensions.music` uzantısı (`motion_content`, çekirdek `6f3ccde2`:
//! `lesson_envelope.dart`, `lesson_json.dart`, `music_lesson_extension.dart`).
//!
//! Bu katmandaki her ret Dart'ta `ContentErrorCode.schema`'dır; bu yüzden denetimlerin kendi
//! aralarındaki sırası sonucu değiştirmez.

use super::json::{ContentErrorCode, Json};

type Checked<T> = Result<T, ContentErrorCode>;

const SCHEMA: ContentErrorCode = ContentErrorCode::Schema;

/// Müzik uzantısının adı.
pub const MUSIC: &str = "music";

const REQUIRED: [&str; 11] = [
    "id",
    "title",
    "goal",
    "explanation",
    "minutes",
    "prerequisites",
    "safety",
    "selfCheck",
    "commonErrors",
    "adaptation",
    "expertPending",
];
const MUSIC_REQUIRED: [&str; 5] = ["course", "level", "referenceAudio", "practice", "fallback"];
const MUSIC_OPTIONAL: [&str; 2] = ["repertoire", "legacy"];
/// Düz dosyada müzik uzantısına giden alanlar.
const FLAT_MUSIC_KEYS: [&str; 5] = [
    "referenceAudio",
    "practice",
    "fallback",
    "repertoire",
    "legacy",
];

/// Denetlenmiş zarf; alanlar `V1Lesson` kurallarına olduğu gibi gider.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Envelope {
    fields: Vec<(String, Json)>,
    extensions: Vec<(String, Json)>,
}

/// Denetlenmiş müzik uzantısı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MusicExtension {
    pub course: String,
    pub level: i64,
    fields: Vec<(String, Json)>,
}

/// Dart `String.trim().isEmpty`: Unicode boşlukları ve BOM.
pub(super) fn is_blank(s: &str) -> bool {
    s.chars().all(|c| c.is_whitespace() || c == '\u{feff}')
}

fn check(ok: bool) -> Checked<()> {
    if ok {
        Ok(())
    } else {
        Err(SCHEMA)
    }
}

/// Zorunlu alanlar var, bilinmeyen alan yok, isteğe bağlı alan açıkça `null` değil.
fn object<'a>(
    value: Option<&'a Json>,
    required: &[&str],
    optional: &[&str],
) -> Checked<&'a [(String, Json)]> {
    let value = value.ok_or(SCHEMA)?;
    let fields = value.as_object().ok_or(SCHEMA)?;
    check(required.iter().all(|k| value.get(k).is_some()))?;
    check(fields.iter().all(|(k, v)| {
        let k = k.as_str();
        required.contains(&k) || (optional.contains(&k) && *v != Json::Null)
    }))?;
    Ok(fields)
}

fn string(value: Option<&Json>) -> Checked<&str> {
    let s = value.and_then(Json::as_str).ok_or(SCHEMA)?;
    check(!is_blank(s))?;
    Ok(s)
}

fn each(value: Option<&Json>, item: impl Fn(Option<&Json>) -> Checked<()>) -> Checked<()> {
    let items = value.and_then(Json::as_list).ok_or(SCHEMA)?;
    items.iter().try_for_each(|x| item(Some(x)))
}

fn strings(value: Option<&Json>) -> Checked<()> {
    each(value, |x| string(x).map(|_| ()))
}

/// Dil → boş olmayan metin; en az bir dil.
fn text(value: Option<&Json>) -> Checked<()> {
    let fields = value.and_then(Json::as_object).ok_or(SCHEMA)?;
    check(!fields.is_empty())?;
    fields
        .iter()
        .try_for_each(|(_, v)| string(Some(v)).map(|_| ()))
}

fn common_error(value: Option<&Json>) -> Checked<()> {
    object(value, &["error", "fix"], &[])?;
    text(value.and_then(|v| v.get("error")))?;
    text(value.and_then(|v| v.get("fix")))
}

impl Envelope {
    /// Dart `MotionLessonEnvelope.fromJson`.
    ///
    /// # Errors
    /// Her ret `Schema`.
    pub fn from_json(json: &Json) -> Checked<Self> {
        let fields = object(Some(json), &REQUIRED, &["extensions"])?;
        string(json.get("id"))?;
        check(json.get("minutes").and_then(Json::as_int).unwrap_or(0) >= 1)?;
        check(json.get("expertPending").and_then(Json::as_bool).is_some())?;
        each(json.get("commonErrors"), common_error)?;
        for key in ["title", "goal", "adaptation"] {
            text(json.get(key))?;
        }
        for key in ["explanation", "selfCheck"] {
            each(json.get(key), text)?;
        }
        for key in ["prerequisites", "safety"] {
            strings(json.get(key))?;
        }
        let extensions = match json.get("extensions") {
            None => Vec::new(),
            Some(value) => value.as_object().ok_or(SCHEMA)?.to_vec(),
        };
        check(extensions.iter().all(|(_, v)| v.as_object().is_some()))?;
        Ok(Self {
            fields: fields
                .iter()
                .filter(|(k, _)| k != "extensions")
                .cloned()
                .collect(),
            extensions,
        })
    }

    /// Düz v1 dosyasını zarfa böler (Dart `MusicLessonExtension.splitFlat`): ders kodu ve seviye
    /// kimlikten gelir. Düz dosyadaki `extensions` alanı Dart'ta olduğu gibi ezilir.
    ///
    /// # Errors
    /// Her ret `Schema`.
    pub fn split_flat(raw: &Json) -> Checked<Self> {
        let all = raw.as_object().ok_or(SCHEMA)?;
        let (course, level) = flat_id(string(raw.get("id"))?).ok_or(SCHEMA)?;
        let (mut music, mut fields): (Vec<_>, Vec<_>) = all
            .iter()
            .filter(|(k, _)| k != "extensions")
            .cloned()
            .partition(|(k, _)| FLAT_MUSIC_KEYS.contains(&k.as_str()));
        music.push(("course".to_owned(), Json::Str(course.to_owned())));
        music.push(("level".to_owned(), Json::Int(level)));
        let extensions = vec![(MUSIC.to_owned(), Json::Object(music))];
        fields.push(("extensions".to_owned(), Json::Object(extensions)));
        let envelope = Self::from_json(&Json::Object(fields))?;
        envelope.music()?;
        Ok(envelope)
    }

    /// Zarftaki müzik uzantısı; yoksa `None`. 2–30 dakika kuralı burada.
    ///
    /// # Errors
    /// Her ret `Schema`.
    pub fn music(&self) -> Checked<Option<MusicExtension>> {
        let Some((_, raw)) = self.extensions.iter().find(|(k, _)| k == MUSIC) else {
            return Ok(None);
        };
        let minutes = self.field("minutes").and_then(Json::as_int);
        check(minutes.is_some_and(|m| (2..=30).contains(&m)))?;
        MusicExtension::from_json(raw).map(Some)
    }

    /// Zarfta kaç uzantı var?
    #[must_use]
    pub fn extension_count(&self) -> usize {
        self.extensions.len()
    }

    /// Dersin kimliği.
    #[must_use]
    pub fn id(&self) -> &str {
        self.field("id").and_then(Json::as_str).unwrap_or("")
    }

    fn field(&self, key: &str) -> Option<&Json> {
        self.fields.iter().find(|(k, _)| k == key).map(|(_, v)| v)
    }

    /// Zarf alanlarıyla müzik alanlarını düz v1 nesnesinde birleştirir (ders kodu ve seviye hariç).
    #[must_use]
    pub fn flatten(&self, music: &MusicExtension) -> Json {
        Json::Object(self.fields.iter().chain(&music.fields).cloned().collect())
    }
}

impl MusicExtension {
    fn from_json(raw: &Json) -> Checked<Self> {
        let fields = object(Some(raw), &MUSIC_REQUIRED, &MUSIC_OPTIONAL)?;
        let level = raw.get("level").and_then(Json::as_int).unwrap_or(0);
        check(level >= 1)?;
        let audio = raw.get("referenceAudio");
        object(audio, &["kinds"], &["brief"])?;
        strings(audio.and_then(|a| a.get("kinds")))?;
        if let Some(brief) = audio.and_then(|a| a.get("brief")) {
            text(Some(brief))?;
        }
        // Uygulama kuralları `v1`de; burada yalnız biçim.
        let practice = raw.get("practice").ok_or(SCHEMA)?;
        strings(practice.get("measurement"))?;
        strings(practice.get("engineSteps"))?;
        text(practice.get("task"))?;
        check(practice.get("pass").and_then(Json::as_object).is_some())?;
        string(raw.get("fallback"))?;
        for key in MUSIC_OPTIONAL {
            if let Some(value) = raw.get(key) {
                string(Some(value))?;
            }
        }
        Ok(Self {
            course: string(raw.get("course"))?.to_owned(),
            level,
            fields: fields
                .iter()
                .filter(|(k, _)| k != "course" && k != "level")
                .cloned()
                .collect(),
        })
    }
}

/// `^([a-z]+)-s([1-9])-`: ders kodu ve seviye.
fn flat_id(id: &str) -> Option<(&str, i64)> {
    let (course, rest) = id.split_once("-s")?;
    let mut rest = rest.chars();
    let level = rest.next()?.to_digit(10).filter(|&d| d >= 1)?;
    let course_ok = !course.is_empty() && course.chars().all(|c| c.is_ascii_lowercase());
    (course_ok && rest.next() == Some('-')).then_some((course, i64::from(level)))
}
