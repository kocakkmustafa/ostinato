//! OST-067 R5 (O2-139): pratik yargısının Dart ↔ Rust eşitliği: işaret, neden, mikrofon hâli, ipucu,
//! tek düzeltme. Ortak dosya `fixtures/practice_judge.v1.json` (cevaplar Dart'tan); Dart yarısı
//! `test/practice_judge_vectors_test.dart`.
//!
//! Etiketler, sayaçlar, örnek yerleri ve saatler TAM eşit; cent farkı `tuner.f0_cents`, ses ve
//! düzeyler `sound.sample` eşiğiyle karşılaştırılır.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

mod common_signal;
#[allow(dead_code)]
#[path = "../../src/dsp/mod.rs"]
mod dsp;
#[allow(dead_code)]
#[path = "../../src/judge/mod.rs"]
mod judge;
#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;
#[allow(dead_code)]
#[path = "../../src/sound/mod.rs"]
mod sound;

use common_signal::{build_signal, digest, load, tolerance};
use judge::capture::{AudioChunk, CaptureBuffer, CaptureSlice};
use judge::fix::{CouldNotMeasure, EarlierLesson, FixContext, ListenTryFix};
use judge::hearing::{
    chunk_level_db, is_short_note, median_level_db, HearingHint, HearingHintAction,
    HearingHintInput, HearingMonitor, HearingObservation, RoomNoise, HEARD_ABOVE_FLOOR_DB,
};
use judge::note::{
    judge_note, JudgeConfig, NoteJudgeRequest, NoteJudgement, NoteWindow, WaitStage,
};
use practice::{
    EventKind, HearingReason, NoteOutcome, PassCriteria, PracticeMark, PracticeRunSummary,
    PracticeScore, RunParams,
};
use serde_json::{json, Value};

fn list(v: &Value) -> &[Value] {
    v.as_array().map_or(&[], Vec::as_slice)
}

fn mark(v: &Value) -> PracticeMark {
    PracticeMark::from_name(v.as_str().unwrap()).unwrap()
}

fn reason(v: &Value) -> Option<HearingReason> {
    v.as_str().map(|s| HearingReason::from_name(s).unwrap())
}

fn config(i: &Value) -> JudgeConfig {
    let base = JudgeConfig::default();
    JudgeConfig {
        max_share_of_gap: i["share"].as_f64().unwrap_or(base.max_share_of_gap),
        min_analysis_ms: i["minAnalysisMs"].as_i64().unwrap_or(base.min_analysis_ms),
        clip_peak: i["clipPeak"].as_f64().unwrap_or(base.clip_peak),
        ..base
    }
}

fn note(i: &Value) -> Option<Value> {
    let starts: Option<Vec<i64>> = i["noteStarts"]
        .as_array()
        .map(|a| a.iter().map(|v| v.as_i64().unwrap()).collect());
    let j = judge_note(&NoteJudgeRequest {
        samples: &build_signal(&i["signal"]),
        sample_rate: i["signal"]["rate"].as_i64().unwrap(),
        kind: match i["kind"].as_str() {
            None => EventKind::Pitch,
            Some("onset") => EventKind::Onset,
            Some("degree") => EventKind::Degree,
            Some(other) => panic!("{other}"),
        },
        expected_midi: i["midi"].as_i64(),
        expected_index: i["expected"].as_i64().unwrap(),
        search_from: i["from"].as_i64().unwrap(),
        search_to: i["to"].as_i64().unwrap(),
        analysis_ms: i["analysisMs"].as_i64().unwrap_or(320),
        room_floor_db: i["floor"].as_f64(),
        playback: i["playback"].as_bool().unwrap_or(false),
        incomplete: i["incomplete"].as_bool().unwrap_or(false),
        config: config(i),
        note_starts: starts.as_deref(),
    })
    .ok()?;
    Some(json!({
        "mark": j.mark.name(), "reason": j.reason.map(HearingReason::name),
        "attack": j.attack_index, "midi": j.observed_midi, "cents": j.cents_from_expected,
    }))
}

fn slice(s: &CaptureSlice) -> Value {
    let mut out = digest(&s.samples);
    let more = json!({
        "playback": s.playback, "incomplete": s.incomplete,
        "index": s.index_of(s.start_us + 123_457), "before": s.index_of(s.start_us - 31),
        "time": s.time_of(4321),
    });
    out.as_object_mut()
        .unwrap()
        .extend(more.as_object().unwrap().clone());
    out
}

fn capture(i: &Value) -> Option<Value> {
    let all = build_signal(&i["signal"]);
    let mut buffer = i["keep"]
        .as_f64()
        .map_or_else(CaptureBuffer::default, CaptureBuffer::new);
    let (mut levels, mut ends) = (Vec::new(), Vec::new());
    for c in list(&i["chunks"]) {
        if list(c).is_empty() {
            buffer.clear();
        } else {
            let first = c[1].as_u64().unwrap() as usize;
            let chunk = AudioChunk {
                samples: &all[first..first + c[2].as_u64().unwrap() as usize],
                sample_rate: c[4].as_i64().or(i["signal"]["rate"].as_i64()).unwrap(),
                start_us: c[0].as_i64().unwrap(),
                playback_active: c[3].as_bool().unwrap(),
            };
            levels.push(buffer.push(&chunk).ok()?);
        }
        ends.push(buffer.end_us());
    }
    let mut slices = Vec::new();
    for s in list(&i["slices"]) {
        let at = |k: usize| s[k].as_i64();
        let flag = at(2).zip(at(3));
        slices.push(slice(&buffer.slice(at(0)?, at(1)?, flag).ok()?));
    }
    Some(json!({
        "levels": levels, "ends": ends, "rate": buffer.sample_rate(), "empty": buffer.is_empty(),
        "slices": slices,
    }))
}

fn window(i: &Value) -> Option<Value> {
    let w = NoteWindow::for_note(
        i["expected"].as_i64().unwrap_or(1_000_000),
        i["duration"].as_i64().unwrap(),
        i["prev"].as_i64(),
        i["next"].as_i64(),
        &config(i),
    )
    .ok()?;
    Some(json!({
        "from": w.search_from_us, "to": w.search_to_us, "analysisMs": w.analysis_ms,
        "readyAt": w.ready_at_us,
    }))
}

fn monitor(i: &Value) -> Value {
    let mut m = HearingMonitor::default();
    let mut seen = Vec::new();
    for s in list(&i["steps"]) {
        let now = list(s).last().unwrap().as_i64().unwrap();
        match s[0].as_str().unwrap() {
            "floor" => m.room_floor_db = s[1].as_f64(),
            "level" => m.observe_level(s[1].as_f64().unwrap()),
            "note" => {
                let j = NoteJudgement {
                    mark: mark(&s[1]),
                    reason: reason(&s[2]),
                    attack_index: None,
                    observed_midi: None,
                    cents_from_expected: None,
                };
                m.observe(&j, now, s[3].as_bool().unwrap());
            }
            "dismiss" => m.dismiss_setup_card(now),
            other => panic!("{other}"),
        }
        let recent: Vec<String> = m
            .recent_unheard()
            .iter()
            .map(|o| format!("{} {}", o.reason.name(), o.short))
            .collect();
        seen.push(json!({
            "state": m.state(now).name(), "meter": m.meter(), "card": m.setup_card_due(),
            "row": m.consecutive_unheard(), "peak": m.peak_level_db(), "recent": recent,
        }));
    }
    json!({ "seen": seen })
}

fn hint(i: &Value) -> Value {
    let flag = |k: &str| i[k].as_bool().unwrap_or(false);
    let h = HearingHint::select(&HearingHintInput {
        permission_denied: flag("denied"),
        recent: list(&i["recent"])
            .iter()
            .map(|o| HearingObservation {
                reason: reason(&o[0]).unwrap(),
                short: o[1].as_bool().unwrap(),
            })
            .collect(),
        floor_db: i["floor"].as_f64(),
        peak_level_db: i["peak"].as_f64(),
        loudest_in_line_db: i["inLine"].as_f64(),
        noisy: match i["room"].as_str().unwrap_or("unknown") {
            "unknown" => None,
            room => Some(room == "noisy"),
        },
        headset_input: flag("headset"),
        voice_isolation: list(&i["warnings"]).iter().any(|w| w == "voiceIsolation"),
    });
    let action = match h.action() {
        HearingHintAction::None => "none",
        HearingHintAction::OpenSettings => "openSettings",
        HearingHintAction::OpenSetup => "openSetup",
    };
    json!({"hint": h.name(), "action": action})
}

fn short(i: &Value) -> Value {
    let score = PracticeScore::parse(i["line"].as_str().unwrap(), false).unwrap();
    let bpm = i["bpm"].as_f64().unwrap();
    let all = |events| -> Vec<bool> {
        let short = |e| is_short_note(e, events, bpm);
        score.events.iter().map(short).collect()
    };
    json!({"short": all(&score.events), "alone": all(&[])})
}

fn room(i: &Value) -> Value {
    let mut levels: Vec<f64> = list(&i["signals"])
        .iter()
        .map(|s| chunk_level_db(&build_signal(s)))
        .collect();
    levels.extend(list(&i["levels"]).iter().map(|v| v.as_f64().unwrap()));
    let floor = median_level_db(&levels, -120.0);
    let stages: Vec<&str> = [-1, 0, 3_999_999, 4_000_000, 7_999_999, 8_000_000]
        .map(|us| WaitStage::of(us).name())
        .to_vec();
    json!({
        "levels": levels, "floor": floor, "floorOf": median_level_db(&levels, -70.0),
        "noise": RoomNoise::of(floor).name(), "heardAbove": HEARD_ABOVE_FLOOR_DB,
        "stages": stages,
    })
}

fn fix(i: &Value) -> Option<Value> {
    let outcomes: Vec<NoteOutcome> = list(&i["notes"])
        .iter()
        .map(|o| NoteOutcome {
            event_index: o[0].as_i64().unwrap(),
            bar: o[1].as_i64().unwrap(),
            pass: o[2].as_i64().unwrap(),
            mark: mark(&o[3]),
            reason: reason(&o[4]),
            timing_ms: o[5].as_f64(),
            offset_ms: None,
        })
        .collect();
    let summary = PracticeRunSummary::of(RunParams {
        score: &PracticeScore::parse(i["line"].as_str().unwrap(), false).unwrap(),
        outcomes: &outcomes,
        bpm: i["bpm"].as_i64().unwrap_or(60),
        open_bpm: 60,
        target_bpm: i["target"].as_i64().unwrap_or(80),
        completed: true,
        loop_used: false,
        wait_used: false,
        criteria: PassCriteria {
            on_time_ms: i["onTimeMs"].as_i64(),
            ..PassCriteria::new(i["minAccuracy"].as_f64().unwrap_or(0.8))
        },
        timing_calibrated: false,
    });
    let pool: Vec<(&str, &str, Option<PracticeScore>)> = list(&i["pool"])
        .iter()
        .map(|l| {
            let course = l[1].as_str().unwrap();
            let line = l[2].as_str();
            let score = line.and_then(|s| PracticeScore::parse(s, course == "gtr").ok());
            (l[0].as_str().unwrap(), course, score)
        })
        .collect();
    let pool: Vec<EarlierLesson> = pool
        .iter()
        .map(|(id, course, score)| EarlierLesson {
            id,
            course,
            score: score.as_ref(),
        })
        .collect();
    let context = FixContext {
        lesson_id: i["lesson"].as_str().unwrap_or("gtr-s1-m03-04"),
        course: "gtr",
        free_tempo: i["free"].as_bool().unwrap_or(false),
        anchor_bpm: i["anchor"].as_i64(),
        pool: &pool,
    };
    Some(match ListenTryFix::of(&summary, &context).ok()? {
        ListenTryFix::Unmeasured(CouldNotMeasure::WeakSignal) => json!({"result": "weakSignal"}),
        ListenTryFix::Unmeasured(CouldNotMeasure::TooFewNotes) => json!({"result": "tooFewNotes"}),
        ListenTryFix::Clear { next_bpm } => json!({"result": "clear", "next": next_bpm}),
        ListenTryFix::NoClearDifference => json!({"result": "noClearDifference"}),
        ListenTryFix::Correction {
            kind,
            bar,
            count,
            plan,
        } => json!({
            "result": kind.name(), "bar": bar, "count": count, "steps": plan.steps,
            "next": plan.next_bpm, "loop": plan.repeat_bars, "exercise": plan.next_exercise,
        }),
    })
}

/// İlk fark; ölçülen kesirli sayılarda eşik, geri kalan her şeyde TAM eşitlik. `worst`: kabul edilen
/// en büyük fark.
fn difference(key: &str, want: &Value, got: &Value, worst: &mut f64) -> Option<String> {
    let wrong = || Some(format!("{key}: {want} / {got}"));
    match (want, got) {
        (Value::Object(w), Value::Object(g)) if w.len() == g.len() => w
            .iter()
            .find_map(|(k, a)| difference(k, a, g.get(k).unwrap_or(&json!("yok")), worst)),
        (Value::Array(w), Value::Array(g)) if w.len() == g.len() => w
            .iter()
            .zip(g)
            .find_map(|(a, b)| difference(key, a, b, worst)),
        (Value::Number(w), Value::Number(g)) => {
            let allowed = match key {
                "cents" => tolerance("tuner.f0_cents"),
                "at" | "rms" | "mix" | "levels" | "floor" | "floorOf" => tolerance("sound.sample"),
                _ => 0.0,
            };
            let d = (w.as_f64().unwrap() - g.as_f64().unwrap()).abs();
            *worst = worst.max(d);
            if d <= allowed {
                None
            } else {
                wrong()
            }
        }
        _ if want == got => None,
        _ => wrong(),
    }
}

#[test]
fn practice_judge_gives_the_dart_answer() {
    let doc = load("practice_judge.v1.json");
    let cases = list(&doc["cases"]);
    assert!(cases.len() >= 365, "{}", cases.len());
    let mut worst = 0.0;
    let mut wrong = Vec::new();
    for case in cases {
        let i = &case["input"];
        let got = match case["kind"].as_str().unwrap() {
            "judge" => note(i),
            "capture" => capture(i),
            "window" => window(i),
            "monitor" => Some(monitor(i)),
            "hint" => Some(hint(i)),
            "short" => Some(short(i)),
            "room" => Some(room(i)),
            "fix" => fix(i),
            other => panic!("{other}"),
        };
        let got = got.unwrap_or_else(|| json!({"error": true}));
        if let Some(d) = difference("", &case["expect"], &got, &mut worst) {
            wrong.push(format!("{}: {d}", case["id"]));
        }
    }
    println!("{} vaka, en büyük fark {worst:e}", cases.len());
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

/// Dart'ın belleği bitirdiği ya da hesapta düştüğü girdiler hatadır.
#[test]
fn endless_ranges_and_values_that_are_not_finite_are_refused() {
    let buffer = CaptureBuffer::default();
    assert!(buffer.slice(0, i64::MAX / 100_000, None).is_err());
    let chunk = AudioChunk {
        samples: &[0.0],
        sample_rate: 48_000,
        start_us: 0,
        playback_active: false,
    };
    assert!(CaptureBuffer::new(f64::NAN).push(&chunk).is_err());
    let share = JudgeConfig {
        max_share_of_gap: f64::INFINITY,
        ..JudgeConfig::default()
    };
    assert!(NoteWindow::for_note(0, 0, Some(1), None, &share).is_err());
}

/// JSON'da NaN yoktur; Dart yarısı aynı iki cevabı söyler.
#[test]
fn a_level_that_is_not_a_number() {
    let mut m = HearingMonitor::default();
    m.observe_level(f64::NAN);
    assert_eq!(m.meter(), 1.0);
    assert_eq!(median_level_db(&[-60.0, -50.0, -f64::NAN], -120.0), -50.0);
}

/// En büyük tam sayılar taşma paniği vermez (Dart sarar).
#[test]
fn the_largest_whole_numbers_do_not_panic() {
    let mut events = PracticeScore::parse("4/4: q q q q", false).unwrap().events;
    events[0].index = usize::MAX;
    assert!(!is_short_note(&events[0], &events, 60.0));

    let mut i = json!({"line": "4/4: q q q q | q q q q", "onTimeMs": 90, "notes": []});
    for k in 0..8 {
        let heard = k < 6;
        i["notes"].as_array_mut().unwrap().push(json!([
            k,
            if heard { 0 } else { i64::MAX },
            0,
            if heard { "correct" } else { "couldNotHear" },
            if heard {
                Value::Null
            } else {
                json!("noAttack")
            },
            if heard { json!(5.0) } else { Value::Null },
        ]));
    }
    let got = fix(&i).unwrap();
    assert_eq!(got["result"], "missed");
    assert_eq!(got["loop"], json!([i64::MAX, i64::MIN]));
}
