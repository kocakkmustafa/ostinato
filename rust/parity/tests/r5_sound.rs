//! OST-067 R5 (O2-138): gecikme ölçümü ve örnek ses üretiminin Dart ↔ Rust eşitliği. Ortak dosyalar
//! `fixtures/{latency,sound}.v1.json` (cevaplar Dart'tan); Dart yarısı
//! `test/sound_vectors_test.dart`.
//!
//! Gecikmeler, sayaçlar, saatler ve etiketler TAM eşit. Ses 40 tek örnek ve 16 parçanın düzeyiyle
//! karşılaştırılır (`sound.sample`; 32 bitlik çıkışta ek olarak yarım basamak yuvarlama).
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
#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;
#[allow(dead_code)]
#[path = "../../src/sound/mod.rs"]
mod sound;

use common_signal::{build_signal, load, tolerance};
use dsp::latency::{
    calibration_frames_per_beat, estimate_route_latency, CalibrationRecording, LatencyCalibration,
    LoopbackLatencyEstimator,
};
use practice::PracticeScore;
use serde_json::{json, Value};
use sound::click::{
    metronome_click, practice_test_click, ClickTrackRenderer, MetronomeClicks, MetronomePlan,
};
use sound::drill::{render_drill_sound, DrillNote, DrillTimbre};
use sound::passage::{render_reference_passage, MAX_REFERENCE_SECONDS};
use sound::random::DartRandom;
use sound::string::{reference_note, Pluck};
use sound::timeline::{BeatState, CaptureClock, MetronomeTimeline};

/// Bir ses, birkaç sayıyla (Dart `digest`).
fn digest(x: &[f64]) -> Value {
    let n = x.len();
    let at: Vec<f64> = (0..if n > 0 { 40 } else { 0 })
        .map(|i| x[i * (n - 1) / 39])
        .collect();
    let rms: Vec<f64> = (0..16)
        .map(|p| {
            let part = &x[p * n / 16..(p + 1) * n / 16];
            let e = part.iter().fold(0.0, |e, v| e + v * v);
            if part.is_empty() {
                0.0
            } else {
                (e / part.len() as f64).sqrt()
            }
        })
        .collect();
    json!({"n": n, "at": at, "rms": rms})
}

fn output(x: &[f32]) -> Value {
    digest(&x.iter().map(|v| f64::from(*v)).collect::<Vec<_>>())
}

fn with(mut head: Value, more: Value) -> Value {
    let more = more.as_object().unwrap().clone();
    head.as_object_mut().unwrap().extend(more);
    head
}

/// Formül sesi ve üstüne kalibrasyon tıkları `[yer, kazanç]` (Dart `buildRecording`).
fn build_recording(s: &Value) -> Vec<f64> {
    let mut x = build_signal(s);
    let rate = s["rate"].as_i64().unwrap();
    let click = LoopbackLatencyEstimator::click(rate, 6000.0, 4.0, 0.5).unwrap();
    for c in s["clicks"].as_array().unwrap() {
        let (at, gain) = (c[0].as_u64().unwrap() as usize, c[1].as_f64().unwrap());
        for (slot, v) in x.iter_mut().skip(at).zip(&click) {
            *slot += gain * v;
        }
    }
    for v in &mut x {
        *v = (*v * 32768.0).round() / 32768.0;
    }
    x
}

fn estimate(i: &Value) -> Value {
    let recording = &i["recording"];
    let rate = recording["rate"].as_i64().unwrap();
    let template = match i["template"].as_array() {
        Some(t) => t.iter().map(|v| v.as_f64().unwrap()).collect(),
        None => LoopbackLatencyEstimator::click(rate, 6000.0, 4.0, 0.5).unwrap(),
    };
    let times: Vec<i64> = i["times"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v.as_i64().unwrap())
        .collect();
    let e = LoopbackLatencyEstimator {
        min_correlation: i["min"].as_f64().unwrap_or(0.3),
        first_arrival_ratio: i["ratio"].as_f64(),
    }
    .estimate(
        &build_recording(recording),
        &template,
        &times,
        i["maxLag"].as_i64().unwrap(),
    );
    json!({
        "lag": e.map(|e| e.latency_samples), "heard": e.map(|e| e.heard_clicks),
        "total": e.map(|e| e.total_clicks), "spread": e.map(|e| e.spread_samples),
    })
}

fn route(i: &Value) -> Option<Value> {
    let int = |k: &str| i[k].as_i64().unwrap();
    let samples = build_recording(&i["recording"]);
    let r = CalibrationRecording {
        samples: &samples,
        sample_rate: i["recording"]["rate"].as_i64().unwrap(),
        start_us: int("start"),
        anchor_us: int("anchor"),
        frames_per_beat: int("framesPerBeat"),
        clicks: i["count"]
            .as_u64()
            .map_or(dsp::latency::CALIBRATION_CLICKS, |v| v as usize),
    };
    let head = json!({"indices": r.click_indices(), "end": r.end_us().ok()?});
    let tail = match estimate_route_latency(&r).ok()? {
        LatencyCalibration::NotHeard { heard_clicks } => {
            json!({"result": "notHeard", "heard": heard_clicks})
        }
        LatencyCalibration::Unsteady { spread_us } => {
            json!({"result": "unsteady", "spread": spread_us})
        }
        LatencyCalibration::Measured(l) => json!({
            "result": "measured", "roundTrip": l.round_trip_us, "spread": l.spread_us,
            "heard": l.heard_clicks, "total": l.total_clicks,
            "correction": l.latency_correction_us(21_000),
        }),
    };
    Some(with(head, tail))
}

fn timeline(i: &Value, rate: i64) -> Option<Value> {
    let int = |k: &str| i[k].as_i64().unwrap();
    let t = MetronomeTimeline::new(
        int("anchor"),
        rate,
        int("framesPerBeat"),
        int("output"),
        int("correction"),
    )
    .ok()?;
    let now = int("now");
    let s = BeatState::at(&t, now, int("perBar"), int("countInBeats")).ok()?;
    Some(json!({
        "beatUs": t.beat_us(), "time": t.beat_time_us(i["beat"].as_f64().unwrap()).ok()?,
        "beatAt": t.beat_at(now), "beat": s.beat, "inBar": s.beat_in_bar, "phase": s.phase,
        "countIn": s.count_in_remaining,
    }))
}

fn clock(i: &Value) -> Option<Value> {
    let mut clock = CaptureClock::default();
    let mut now = Vec::new();
    for step in i["steps"].as_array().unwrap() {
        let v: Vec<i64> = step
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_i64().unwrap())
            .collect();
        match v[..] {
            [] => clock.reset(),
            [local] => now.push(clock.now_us(local)),
            _ => clock.observe_chunk(v[0], v[1], v[2], v[3]).ok()?,
        }
    }
    Some(json!({"now": now, "ready": clock.ready()}))
}

fn drill(i: &Value, rate: i64) -> Option<Value> {
    let notes: Vec<DrillNote> = i["notes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|n| DrillNote {
            timbre: match n[0].as_str().unwrap() {
                "piano" => DrillTimbre::Piano,
                "string" => DrillTimbre::String,
                _ => DrillTimbre::Click,
            },
            at: n[1].as_f64().unwrap(),
            midi: n[2].as_f64().unwrap(),
            seconds: n[3].as_f64().unwrap(),
            gain: n[4].as_f64().unwrap(),
        })
        .collect();
    Some(output(&render_drill_sound(&notes, rate).ok()?))
}

/// Rust cevabı; hata `None`.
fn answer(kind: &str, i: &Value) -> Option<Value> {
    let rate = i["rate"].as_i64().unwrap_or(48_000);
    let num = |k: &str, or: f64| i[k].as_f64().unwrap_or(or);
    let int = |k: &str, or: i64| i[k].as_i64().unwrap_or(or);
    match kind {
        "estimate" => Some(estimate(i)),
        "route" => route(i),
        "calibrationClick" => {
            let x = LoopbackLatencyEstimator::click(
                rate,
                num("hz", 6000.0),
                num("ms", 4.0),
                num("peak", 0.5),
            );
            let head = json!({"framesPerBeat": calibration_frames_per_beat(rate)});
            Some(with(head, digest(&x.ok()?)))
        }
        "random" => {
            let mut r = DartRandom::new(i["seed"].as_i64().unwrap());
            let values: Vec<f64> = (0..12).map(|_| r.next_double()).collect();
            Some(json!({ "values": values }))
        }
        "pluck" => {
            let base = Pluck::new(num("f0", 0.0), rate, num("seconds", 0.3));
            let string = Pluck {
                inharmonicity_b: num("b", base.inharmonicity_b),
                pluck_position: num("position", base.pluck_position),
                fundamental_decay_seconds: num("decay", base.fundamental_decay_seconds),
                decay_growth_per_partial: num("growth", base.decay_growth_per_partial),
                spectral_tilt: num("tilt", base.spectral_tilt),
                glide_cents: num("glide", base.glide_cents),
                polarization_detune_cents: num("detune", base.polarization_detune_cents),
                polarization_level: num("polarization", base.polarization_level),
                pick_noise_level: num("pick", base.pick_noise_level),
                pre_roll_seconds: num("pre", base.pre_roll_seconds),
                max_partial_hz: num("maxHz", base.max_partial_hz),
                peak: num("peak", base.peak),
                seed: int("seed", base.seed),
                ..base
            };
            Some(digest(&string.render().ok()?))
        }
        "note" => Some(digest(&reference_note(int("midi", 0), rate).ok()?)),
        "click" => {
            let x = metronome_click(
                rate,
                num("hz", sound::click::CLICK_HZ),
                num("amp", 0.6),
                int("ms", 15),
            );
            Some(digest(&x.ok()?))
        }
        "cue" => {
            let x =
                practice_test_click(rate, num("hz", 1000.0), int("us", 30_000), num("amp", 0.5));
            Some(digest(&x.ok()?))
        }
        "stream" => {
            let plan =
                MetronomePlan::new(num("bpm", 0.0), rate, int("perBar", 4), int("countIn", 1));
            let plan = plan.ok()?;
            let clicks = MetronomeClicks::for_sample_rate(rate).ok()?;
            let stream = ClickTrackRenderer::new(plan, clicks).ok()?;
            let x = stream.render(int("from", 0), int("count", 0)).ok()?;
            let head = json!({
                "framesPerBeat": plan.frames_per_beat(), "countInBeats": plan.count_in_beats(),
                "frameOfNine": plan.click_frame(9),
            });
            Some(with(head, digest(&x)))
        }
        "timeline" => timeline(i, rate),
        "clock" => clock(i),
        "passage" => {
            let score = PracticeScore::parse(i["line"].as_str().unwrap(), false).unwrap();
            let click = i["click"].as_bool().unwrap_or(true);
            let max = int("max", MAX_REFERENCE_SECONDS);
            let p = render_reference_passage(&score, int("bpm", 0), rate, click, max).ok()?;
            let head = json!({
                "played": p.bars_played, "bars": p.bar_count, "truncated": p.truncated(),
            });
            Some(with(head, output(&p.samples)))
        }
        "drill" => drill(i, rate),
        _ => panic!("{kind}"),
    }
}

/// Örneklerin en büyük farkı; başka bir alan farklıysa hangisi olduğu.
fn difference(want: &Value, got: &Value) -> Result<f64, String> {
    let (w, g) = (want.as_object().unwrap(), got.as_object().unwrap());
    if w.len() != g.len() {
        return Err(format!("{want} / {got}"));
    }
    let mut worst = 0.0_f64;
    for (key, a) in w {
        let b = g.get(key).ok_or_else(|| format!("{key} yok"))?;
        let sound = matches!(key.as_str(), "at" | "rms");
        let same_shape = a.as_array().map(Vec::len) == b.as_array().map(Vec::len);
        if !sound || !same_shape {
            if a != b {
                return Err(format!("{key}: {a} / {b}"));
            }
            continue;
        }
        for (a, b) in a.as_array().unwrap().iter().zip(b.as_array().unwrap()) {
            // JSON'a yazılamayan (sonlu olmayan) sayı `null` olur: fark sayılır.
            let d = a.as_f64().unwrap() - b.as_f64().unwrap_or(f64::MAX);
            worst = worst.max(d.abs());
        }
    }
    Ok(worst)
}

fn compare(file: &str, least: usize) {
    let doc = load(file);
    let cases = doc["cases"].as_array().unwrap();
    assert!(cases.len() >= least, "{}", cases.len());
    let mut worst = [(0.0, String::new()), (0.0, String::new())];
    let mut wrong = Vec::new();
    for case in cases {
        let kind = case["kind"].as_str().unwrap();
        let got = answer(kind, &case["input"]).unwrap_or_else(|| json!({"error": true}));
        let float32 = matches!(kind, "passage" | "drill");
        let allowed = tolerance("sound.sample") + if float32 { 2.0_f64.powi(-24) } else { 0.0 };
        match difference(&case["expect"], &got) {
            Err(e) => wrong.push(format!("{}: {e}", case["id"])),
            Ok(d) => {
                if d > worst[usize::from(float32)].0 {
                    worst[usize::from(float32)] = (d, case["id"].to_string());
                }
                if d > allowed {
                    wrong.push(format!("{}: {d:e}", case["id"]));
                }
            }
        }
    }
    println!("{file}: en büyük fark {worst:?}");
    assert!(wrong.is_empty(), "{}", wrong.join("\n"));
}

#[test]
fn latency_gives_the_dart_answer() {
    compare("latency.v1.json", 86);
}

#[test]
fn sounds_give_the_dart_answer() {
    compare("sound.v1.json", 139);
}

/// Dart'ın sessizce işlediği ya da belleği bitirdiği girdiler burada hatadır.
#[test]
fn values_that_are_not_finite_and_endless_sounds_are_refused() {
    let base = Pluck::new(110.0, 48_000, 0.1);
    for bad in [
        Pluck {
            f0_hz: f64::NAN,
            ..base
        },
        Pluck {
            seconds: f64::INFINITY,
            ..base
        },
        Pluck {
            seconds: 1e6,
            ..base
        },
        Pluck {
            pre_roll_seconds: 1e6,
            ..base
        },
        Pluck {
            fundamental_decay_seconds: 0.0,
            ..base
        },
    ] {
        assert!(bad.render().is_err(), "{bad:?}");
    }
    let note = DrillNote {
        at: 0.0,
        midi: 60.0,
        seconds: 0.1,
        gain: f64::NAN,
        timbre: DrillTimbre::Piano,
    };
    assert!(render_drill_sound(&[note], 48_000).is_err());
    assert!(MetronomePlan::new(f64::NAN, 48_000, 4, 1).is_err());
    assert!(MetronomeTimeline::new(0, 0, 1, 0, 0).is_err());
    let t = MetronomeTimeline::new(0, 48_000, 28_800, 0, 0).unwrap();
    assert!(t.beat_time_us(f64::NAN).is_err());
    assert!(BeatState::at(&t, 0, 0, 0).is_err());
    assert!(CaptureClock::default().observe_chunk(0, 1, 0, 0).is_err());
    let r = CalibrationRecording {
        samples: &[],
        sample_rate: 0,
        start_us: 0,
        anchor_us: 0,
        frames_per_beat: 1,
        clicks: 8,
    };
    assert!(estimate_route_latency(&r).is_err() && r.end_us().is_err());
}
