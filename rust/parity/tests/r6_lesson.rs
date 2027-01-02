//! OST-068 R6 (O2-140): ders dosyası okumanın Dart ↔ Rust eşitliği. Ortak dosya
//! `fixtures/lesson_parse.v1.json` (cevaplar Dart'tan); Dart yarısı
//! `test/lesson_parse_vectors_test.dart`.
//!
//! Kabul kümesi, hata sınıfı ve hata nedeni (çekirdek hatasında kod) TAM eşit
//! (`lesson.parse_set`); kabul edilen ders
//! yeniden yazıldığında kaynağın aynısıdır. `content/v1/` altındaki her ders de okunur.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/lesson/mod.rs"]
mod lesson;
#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use std::path::{Path, PathBuf};

use lesson::json::{self, Json};
use lesson::v1::{ClapLines, Drill, KeyLine, LessonError, Tempo, Text, V1Lesson};
use serde_json::{json, Map, Value};

fn read(reader: &str, bytes: &[u8]) -> Result<V1Lesson, LessonError> {
    match reader {
        "flat" => V1Lesson::decode(bytes),
        "envelope" => V1Lesson::decode_envelope(bytes),
        "old" => V1Lesson::from_json(&json::decode(bytes)?),
        _ => panic!("{reader}"),
    }
}

fn outcome(result: &Result<V1Lesson, LessonError>) -> String {
    match result {
        Ok(_) => "ok".to_owned(),
        Err(LessonError::Content(code)) => format!("content {}", code.name()),
        Err(LessonError::Format(message)) => format!("format {message}"),
        Err(LessonError::UnknownFallback(name)) => format!("argument {name}"),
        Err(LessonError::NotAList) => "type".to_owned(),
    }
}

fn step<'a>(at: &'a mut Value, key: &Value) -> &'a mut Value {
    match key.as_u64() {
        Some(i) => &mut at[i as usize],
        None => &mut at[key.as_str().unwrap()],
    }
}

fn case_bytes(bases: &Value, case: &Value) -> Vec<u8> {
    if let Some(raw) = case["bytes"].as_array() {
        return raw.iter().map(|b| b.as_u64().unwrap() as u8).collect();
    }
    if let Some(pieces) = case["text"].as_array() {
        let piece = |p: &Value| {
            p[0].as_str()
                .unwrap()
                .repeat(p[1].as_u64().unwrap() as usize)
        };
        return pieces.iter().map(piece).collect::<String>().into_bytes();
    }
    let mut root = bases[case["base"].as_str().unwrap()].clone();
    for edit in case["edits"].as_array().unwrap() {
        let path = edit[0].as_array().unwrap();
        let Some((last, parents)) = path.split_last() else {
            root = edit[1].clone();
            continue;
        };
        let at = parents.iter().fold(&mut root, step);
        match edit.get(1) {
            Some(value) => *step(at, last) = value.clone(),
            None => drop(at.as_object_mut().unwrap().remove(last.as_str().unwrap())),
        }
    }
    serde_json::to_vec(&root).unwrap()
}

// Dersi düz dosya olarak geri yazma; isteğe bağlı alan yalnız doluysa.

fn plain(value: &Json) -> Value {
    match value {
        Json::Null => Value::Null,
        Json::Bool(b) => json!(b),
        Json::Int(i) => json!(i),
        Json::Str(s) => json!(s),
        Json::List(items) => items.iter().map(plain).collect(),
        Json::Object(fields) => fields.iter().map(|(k, v)| (k.clone(), plain(v))).collect(),
    }
}

fn text(t: &Text) -> Value {
    json!({"en": t.en, "tr": t.tr})
}

fn texts(all: &[Text]) -> Value {
    all.iter().map(text).collect()
}

fn tempo(t: &Tempo) -> Value {
    json!({"open": t.open, "target": t.target})
}

fn drill(d: &Drill) -> Value {
    json!({"type": d.kind, "count": d.count, "params": plain(&d.params)})
}

fn clap(c: &ClapLines) -> Value {
    json!({
        "values": c.values, "bars": c.bars, "lines": c.lines, "tempo": tempo(&c.tempo),
        "ties": c.ties, "derivedFrom": c.derived_from,
    })
}

fn put(at: &mut Value, key: &str, value: Option<Value>) {
    if let Some(value) = value {
        at[key] = value;
    }
}

fn key_line(l: &KeyLine) -> Value {
    json!({"form": l.form, "bars": l.bars, "lines": l.lines, "derivedFrom": l.derived_from})
}

fn lesson_json(l: &V1Lesson) -> Value {
    let p = &l.practice;
    let sections: Vec<Value> = p
        .sections
        .iter()
        .map(|s| {
            let mut out = json!({
                "title": text(&s.title), "kind": s.kind.name(), "required": s.required,
                "source": s.source,
            });
            put(&mut out, "drill", s.drill.as_ref().map(drill));
            put(&mut out, "clap", s.clap.as_ref().map(clap));
            put(&mut out, "sequence", s.sequence.as_ref().map(|v| json!(v)));
            put(
                &mut out,
                "hands",
                s.hands.as_ref().map(|h| {
                    let mut hands = json!({});
                    put(&mut hands, "right", h.right.as_ref().map(|v| json!(v)));
                    put(&mut hands, "left", h.left.as_ref().map(|v| json!(v)));
                    hands
                }),
            );
            put(&mut out, "line", s.line.as_ref().map(key_line));
            put(&mut out, "tempo", s.tempo.as_ref().map(tempo));
            put(
                &mut out,
                "items",
                (!s.items.is_empty()).then(|| texts(&s.items)),
            );
            put(
                &mut out,
                "goBack",
                (!s.go_back.is_empty()).then(|| json!(s.go_back)),
            );
            out
        })
        .collect();
    let mut pass = json!({"levelDefault": p.pass.level_default});
    put(&mut pass, "text", p.pass.text.as_ref().map(text));
    put(
        &mut pass,
        "minCorrect",
        p.pass.min_correct.map(|v| json!(v)),
    );
    let mut practice = json!({
        "measurement": p.measurement, "engineSteps": p.engine_steps, "task": text(&p.task),
        "pass": pass,
    });
    put(
        &mut practice,
        "sequence",
        p.sequence.as_ref().map(|v| json!(v)),
    );
    put(&mut practice, "tempo", p.tempo.as_ref().map(tempo));
    put(&mut practice, "drill", p.drill.as_ref().map(drill));
    let alternative = p.alternative.as_ref();
    put(
        &mut practice,
        "alternative",
        alternative.map(|a| json!({"drill": drill(&a.drill), "source": a.source})),
    );
    put(&mut practice, "clap", p.clap.as_ref().map(clap));
    put(
        &mut practice,
        "sections",
        (!sections.is_empty()).then(|| json!(sections)),
    );
    let hands = p.hands.as_ref().map(|h| {
        let mut out = json!({});
        put(&mut out, "right", h.right.as_ref().map(|v| json!(v)));
        put(&mut out, "left", h.left.as_ref().map(|v| json!(v)));
        out
    });
    put(&mut practice, "hands", hands);
    put(&mut practice, "line", p.line.as_ref().map(key_line));
    put(
        &mut practice,
        "goBack",
        (!p.go_back.is_empty()).then(|| json!(p.go_back)),
    );
    let without_camera = p.without_camera.as_ref().map(|w| {
        let mut out = json!({"hide": w.hide, "task": text(&w.task)});
        put(&mut out, "goal", w.goal.as_ref().map(text));
        out
    });
    put(&mut practice, "withoutCamera", without_camera);
    let mut audio = json!({"kinds": l.reference_audio.kinds});
    put(
        &mut audio,
        "brief",
        l.reference_audio.brief.as_ref().map(text),
    );
    let errors: Value = l
        .common_errors
        .iter()
        .map(|e| json!({"error": text(&e.error), "fix": text(&e.fix)}))
        .collect();
    let mut out = json!({
        "id": l.id, "title": text(&l.title), "goal": text(&l.goal),
        "explanation": texts(&l.explanation), "referenceAudio": audio, "practice": practice,
        "fallback": l.fallback.name(), "safety": l.safety, "prerequisites": l.prerequisites,
        "selfCheck": texts(&l.self_check), "commonErrors": errors,
        "adaptation": text(&l.adaptation), "minutes": l.minutes,
        "expertPending": l.expert_pending,
    });
    put(
        &mut out,
        "repertoire",
        l.repertoire.as_ref().map(|v| json!(v)),
    );
    put(&mut out, "legacy", l.legacy.as_ref().map(|v| json!(v)));
    if let Some(p) = &l.programme {
        let mut place = json!({
            "stage": p.stage, "week": p.week, "session": p.session, "sessionsPerWeek": p.sessions_per_week,
        });
        put(
            &mut place,
            "sessionMinutes",
            p.session_minutes.map(|(a, b)| json!([a, b])),
        );
        put(&mut place, "block", p.block.as_ref().map(|v| json!(v)));
        out["practice"]["programme"] = place;
    }
    out
}

/// Kaynak, varsayılanları yazılmış hâliyle.
fn with_defaults(source: &Value) -> Value {
    fn tidy(m: &mut Map<String, Value>) {
        m.retain(|_, v| !v.is_null() && !v.as_array().is_some_and(Vec::is_empty));
        if let Some(clap) = m.get_mut("clap").and_then(Value::as_object_mut) {
            if clap.get("ties").is_none_or(Value::is_null) {
                clap.insert("ties".to_owned(), json!(false));
            }
        }
        if let Some(line) = m.get_mut("line").and_then(Value::as_object_mut) {
            line.entry("lines").or_insert(json!(1));
        }
    }
    let mut all = source.clone();
    let fields = all.as_object_mut().unwrap();
    // Bugünkü okuyucu düz dosyadaki `extensions` alanını atar.
    fields.retain(|k, v| k != "extensions" && !v.is_null());
    for path in ["/referenceAudio", "/practice/pass"] {
        let part = all.pointer_mut(path).unwrap().as_object_mut().unwrap();
        part.retain(|_, v| !v.is_null());
    }
    let practice = all["practice"].as_object_mut().unwrap();
    tidy(practice);
    if let Some(page) = practice
        .get_mut("withoutCamera")
        .and_then(Value::as_object_mut)
    {
        page.retain(|_, v| !v.is_null());
    }
    let sections = practice.get_mut("sections").and_then(Value::as_array_mut);
    for section in sections.into_iter().flatten() {
        let section = section.as_object_mut().unwrap();
        tidy(section);
        if !section.contains_key("required") {
            let required = section["kind"] != "selfCheck";
            section.insert("required".to_owned(), json!(required));
        }
    }
    all
}

fn to_envelope(flat: &Value) -> Value {
    let id = flat["id"].as_str().unwrap();
    let (mut music, mut fields) = (Map::new(), Map::new());
    for (k, v) in flat.as_object().unwrap() {
        let part = match k.as_str() {
            "referenceAudio" | "practice" | "fallback" | "repertoire" | "legacy" => &mut music,
            _ => &mut fields,
        };
        part.insert(k.clone(), v.clone());
    }
    music.insert("course".to_owned(), json!(&id[..3]));
    music.insert("level".to_owned(), json!(id[5..6].parse::<i64>().unwrap()));
    fields.insert("extensions".to_owned(), json!({ "music": music }));
    Value::Object(fields)
}

fn to_flat(mut envelope: Value) -> Value {
    let fields = envelope.as_object_mut().unwrap();
    let mut extensions = fields.remove("extensions").unwrap();
    let music = extensions["music"].as_object_mut().unwrap();
    music.retain(|k, _| k != "course" && k != "level");
    fields.append(music);
    envelope
}

/// Dosya bugün ve zarf biçiminde aynı derse okunur.
fn assert_same_lesson(reader: &str, bytes: &[u8], source: &Value, id: &str) {
    let lesson = read(reader, bytes).unwrap_or_else(|e| panic!("{id} {reader}: {e:?}"));
    assert_eq!(lesson_json(&lesson), with_defaults(source), "{id} {reader}");
    let name = lesson.id.as_str();
    assert_eq!(lesson.course, name[..3], "{id}");
    assert_eq!(lesson.level.to_string(), name[5..6], "{id}");
}

#[test]
fn every_case_gives_the_dart_answer() {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/fixtures/lesson_parse.v1.json");
    let doc: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    assert_eq!(doc["version"], 1);
    let cases = doc["cases"].as_array().unwrap();
    assert!(cases.len() >= 600, "{}", cases.len());
    let mut wrong = Vec::new();
    for case in cases {
        let bytes = case_bytes(&doc["bases"], case);
        for (reader, want) in case["expect"].as_object().unwrap() {
            let got = outcome(&read(reader, &bytes));
            if *want != got {
                wrong.push(format!("{} {reader}: {want} / {got}", case["id"]));
            } else if got == "ok" {
                let text = std::str::from_utf8(&bytes).unwrap();
                let mut source = serde_json::from_str(text.trim_start_matches('\u{feff}')).unwrap();
                if reader == "envelope" {
                    source = to_flat(source);
                }
                assert_same_lesson(reader, &bytes, &source, &case["id"].to_string());
            }
        }
    }
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

fn lesson_files(dir: &Path, out: &mut Vec<PathBuf>) {
    for entry in std::fs::read_dir(dir).unwrap() {
        let path = entry.unwrap().path();
        if path.is_dir() {
            lesson_files(&path, out);
        } else if path.extension().is_some_and(|e| e == "json") {
            out.push(path);
        }
    }
}

#[test]
fn every_lesson_file_is_read() {
    let mut files = Vec::new();
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../content/v1");
    lesson_files(Path::new(dir), &mut files);
    assert!(!files.is_empty());
    for file in files {
        let bytes = std::fs::read(&file).unwrap();
        let source: Value = serde_json::from_slice(&bytes).unwrap();
        let id = file.display().to_string();
        assert_same_lesson("flat", &bytes, &source, &id);
        assert_same_lesson("old", &bytes, &source, &id);
        let envelope = serde_json::to_vec(&to_envelope(&source)).unwrap();
        assert_same_lesson("envelope", &envelope, &source, &id);
    }
}
