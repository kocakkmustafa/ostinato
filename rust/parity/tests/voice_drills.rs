//! O2-154: ses kursunun 19 alıştırma bloğu, gerçek ders dosyalarından soru üretir.
//!
//! Örnekler: `content/v1/voc` dersleri ve onlardan üretilen notalar. Dışarıdan kayıt yoktur.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code)]
#[path = "../../src/drill/mod.rs"]
mod drill;
#[allow(dead_code)]
#[path = "../../src/lesson/mod.rs"]
mod lesson;
#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;

use drill::voice::situations::{Source, TeacherAnswer, SETS, SPOTS};
use drill::voice::{round, Reply, Round, Timbre, Tone, VoiceQuestion};
use drill::DrillError;
use lesson::json;
use lesson::v1::{Drill, V1Lesson};

fn lessons() -> BTreeMap<String, V1Lesson> {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../content/v1/voc");
    std::fs::read_dir(dir)
        .unwrap()
        .map(|entry| V1Lesson::decode(&std::fs::read(entry.unwrap().path()).unwrap()).unwrap())
        .map(|lesson| (lesson.id.clone(), lesson))
        .collect()
}

/// Kursun bütün `drill` blokları.
fn blocks() -> Vec<(String, Drill)> {
    lessons()
        .into_values()
        .flat_map(|l| {
            let sections = l.practice.sections.into_iter().filter_map(|s| s.drill);
            let other = l.practice.alternative.map(|a| a.drill);
            let id = l.id;
            let all = l.practice.drill.into_iter().chain(other).chain(sections);
            all.map(move |d| (id.clone(), d)).collect::<Vec<_>>()
        })
        .collect()
}

fn block(id: &str) -> Drill {
    let lesson = lessons().remove(&format!("voc-{id}")).unwrap();
    lesson.practice.drill.unwrap()
}

fn rounds(id: &str) -> impl Iterator<Item = Round> {
    let drill = block(id);
    (0..200).map(move |seed| round(&drill, seed, &[]).unwrap())
}

fn right(q: &VoiceQuestion) -> &str {
    match q.reply {
        Reply::One(at) => &q.options[at],
        _ => panic!("{q:?}"),
    }
}

fn cents(sound: &[Tone]) -> Vec<i32> {
    sound.iter().map(|t| t.cents).collect()
}

fn with(id: &str, params: &str) -> Result<Round, DrillError> {
    let mut drill = block(id);
    drill.params = json::decode(params.as_bytes()).unwrap();
    round(&drill, 1, &[])
}

#[test]
fn all_nineteen_blocks_ask_what_the_lesson_counts() {
    let blocks = blocks();
    assert_eq!(blocks.len(), 19);
    for (id, drill) in &blocks {
        for seed in 0..200 {
            let made = round(drill, seed, &[]).unwrap_or_else(|e| panic!("{id}: {e:?}"));
            assert_eq!(made.questions.len(), drill.count as usize, "{id}");
            for q in &made.questions {
                assert!(q.is_valid(), "{id} {seed}: {q:?}");
                let sounds = q.option_sounds.iter().chain([&q.sound]).flatten();
                for tone in sounds {
                    // Kursun alıştırma aralığı C3–C5'tir; karşılaştırma ve kadans biraz taşar.
                    assert!((4000..=7700).contains(&tone.cents), "{id}: {tone:?}");
                    assert!(tone.length_ms > 0 && (1..=100).contains(&tone.gain));
                }
            }
            assert_eq!(made, round(drill, seed, &[]).unwrap(), "{id}");
        }
        assert_ne!(round(drill, 1, &[]), round(drill, 2, &[]), "{id}");
    }
}

#[test]
fn every_situation_answer_stands_in_a_lesson() {
    let lessons = lessons();
    let english = |l: &V1Lesson| -> String {
        let mut out: Vec<&str> = l.explanation.iter().map(|t| t.en.as_str()).collect();
        for e in &l.common_errors {
            out.extend([e.error.en.as_str(), e.fix.en.as_str()]);
        }
        out.join("\n")
    };
    let mut used = BTreeSet::new();
    for (id, drill) in blocks() {
        let name = drill.params.get("set").and_then(|s| s.as_str());
        let Some(set) = SETS.iter().find(|s| Some(s.name) == name) else {
            continue;
        };
        assert!(used.insert(set.name), "{id}");
        let listed = |key: &str| -> BTreeSet<&str> {
            let list = drill.params.get(key).unwrap().as_list().unwrap();
            list.iter().map(|v| v.as_str().unwrap()).collect()
        };
        let rows: BTreeSet<&str> = set.rows.iter().map(|r| r.situation).collect();
        assert_eq!(rows, listed("situations"), "{id}");
        for row in set.rows {
            for other in row.also_right {
                assert!(listed("choices").contains(other), "{other}");
            }
            if let Source::Lesson {
                answer,
                lesson,
                words,
            } = row.source
            {
                assert!(listed("choices").contains(answer), "{answer}");
                assert!(english(&lessons[lesson]).contains(words), "{words}");
                // Cevap dersin kendisinden ya da öğrencinin geçtiği bir dersten gelir.
                assert!(*lesson <= *id, "{lesson} {id}");
            }
        }
    }
    assert_eq!(used.len(), SETS.len());
}

#[test]
fn what_no_lesson_says_waits_for_the_teacher() {
    let waiting: BTreeMap<String, Vec<String>> = blocks()
        .iter()
        .map(|(id, d)| (id.clone(), round(d, 7, &[]).unwrap().waiting))
        .filter(|(_, w)| !w.is_empty())
        .collect();
    let expected: BTreeMap<String, Vec<String>> = [
        (
            "voc-s1-m01-01",
            vec![
                "speaking_voice_easy",
                "mouth_a_little_dry",
                "voice_tired_after_long_talking",
                "high_note_needs_pushing",
            ],
        ),
        ("voc-s1-m01-07", vec!["voice_tired_after_loud_evening"]),
        (
            "voc-s2-m08-06",
            vec!["between_two_tied_notes", "after_a_comma_in_the_words"],
        ),
        ("voc-s3-m11-11", vec!["voice_tired_after_register_work"]),
        ("voc-s4-m15-01", vec!["beat_last_weeks_top_note"]),
        ("voc-s4-m19-01", vec!["joins_between_phrases_break"]),
    ]
    .into_iter()
    .map(|(id, w)| (id.to_owned(), w.into_iter().map(str::to_owned).collect()))
    .collect();
    assert_eq!(waiting, expected);
    for (id, places) in &waiting {
        let short = id.strip_prefix("voc-").unwrap();
        for made in rounds(short) {
            for q in &made.questions {
                assert!(!places.contains(&q.shown[1]), "{id}: {q:?}");
            }
        }
    }
}

#[test]
fn the_teachers_answer_comes_in_as_a_value() {
    // Uydurma örnek değerler: gerçek cevaplar O2-152'den gelir.
    let drill = block("s1-m01-01");
    let answer = |situation: &str, answer: &str| TeacherAnswer {
        set: "voice_stop_signals".to_owned(),
        situation: situation.to_owned(),
        answer: answer.to_owned(),
        also_right: Vec::new(),
    };
    let given = [
        answer("speaking_voice_easy", "sing_on"),
        answer("dizzy", "pause_and_rest"),
    ];
    let mut seen = BTreeSet::new();
    for seed in 0..100 {
        let made = round(&drill, seed, &given).unwrap();
        assert_eq!(made.waiting.len(), 3);
        for q in &made.questions {
            seen.insert((q.shown[1].clone(), right(q).to_owned()));
        }
    }
    assert!(seen.contains(&("speaking_voice_easy".into(), "sing_on".into())));
    assert!(seen.contains(&("dizzy".into(), "pause_and_rest".into())));
    assert!(!seen.contains(&("dizzy".into(), "stop_for_today".into())));

    let bad = |a: TeacherAnswer| round(&drill, 1, &[a]).unwrap_err();
    let unknown = |s: &str| DrillError::UnknownValue(s.to_owned());
    assert_eq!(bad(answer("sneezing", "sing_on")), unknown("sneezing"));
    assert_eq!(bad(answer("dizzy", "shout")), unknown("shout"));
    let twice = [answer("dizzy", "sing_on"), answer("dizzy", "sing_on")];
    let error = round(&drill, 1, &twice).unwrap_err();
    assert_eq!(error, DrillError::Duplicate("dizzy".to_owned()));
    // Başka kümenin cevabı bu bloğu değiştirmez.
    let mut other = answer("dizzy", "sing_on");
    other.set = "voice_rest_rules".to_owned();
    assert_eq!(round(&drill, 1, &[other]), round(&drill, 1, &[]));
}

#[test]
fn a_second_right_choice_is_never_shown() {
    let mut seen = 0;
    for (id, situation, other) in [
        (
            "s4-m17-01",
            "quick_stepwise_notes_on_one_syllable",
            "melisma",
        ),
        ("s4-m17-01", "three_notes_around_one_note", "melisma"),
        ("s3-m11-01", "voice_cracks_on_a_slide", "break_area"),
        (
            "s3-m11-01",
            "few_notes_where_the_voice_flips",
            "lighter_and_slower",
        ),
        (
            "s3-m11-01",
            "colour_changes_suddenly_on_the_way_up",
            "lighter_and_slower",
        ),
        ("s3-m11-01", "top_note_feels_tight", "lighter_and_slower"),
        ("s1-m01-01", "pain_or_burning", "pause_and_rest"),
        ("s1-m01-01", "dizzy", "pause_and_rest"),
        ("s1-m01-01", "effort_keeps_growing", "pause_and_rest"),
        (
            "s3-m11-11",
            "long_talking_day_before_practice",
            "end_for_today",
        ),
    ] {
        for q in rounds(id).flat_map(|r| r.questions) {
            if q.shown[1] == situation {
                assert!(!q.options.iter().any(|o| o == other), "{q:?}");
                seen += 1;
            }
        }
    }
    assert!(seen > 400, "{seen}");
}

#[test]
fn only_two_blocks_have_two_choices() {
    // Bilerek: "breathe here / keep singing" ve "safe / forcing" iki yanlıdır.
    let two: Vec<String> = blocks()
        .into_iter()
        .filter(|(_, d)| {
            let choices = d.params.get("choices").and_then(|c| c.as_list());
            choices.is_some_and(|c| c.len() == 2)
        })
        .map(|(id, _)| id)
        .collect();
    assert_eq!(two, ["voc-s2-m08-06", "voc-s4-m15-01"]);
}

#[test]
fn no_situation_repeats_before_the_others_are_asked() {
    for id in ["s1-m01-01", "s1-m01-07", "s2-m08-06", "s4-m15-01"] {
        for made in rounds(id) {
            let asked: Vec<&String> = made.questions.iter().map(|q| &q.shown[1]).collect();
            assert!(asked.windows(2).all(|w| w[0] != w[1]), "{id}: {asked:?}");
            let distinct: BTreeSet<_> = asked.iter().collect();
            let deck = match id {
                "s1-m01-01" => 4,
                "s4-m15-01" => 6,
                _ => 5,
            };
            assert_eq!(distinct.len(), deck, "{id}: {asked:?}");
        }
    }
}

#[test]
fn interval_numbers_count_both_ends() {
    let mut kinds = BTreeSet::new();
    let mut falling = 0;
    for q in rounds("s2-m06-01").flat_map(|r| r.questions) {
        let (size, semitones) = if q.sound.is_empty() {
            let d: Vec<i32> = q.shown.iter().map(|s| s.parse().unwrap()).collect();
            falling += usize::from(d[1] < d[0]);
            ((d[1] - d[0]).abs(), None)
        } else {
            assert!(q.shown.is_empty());
            let c = cents(&q.sound);
            falling += usize::from(c[1] < c[0]);
            let s = (c[1] - c[0]).abs() / 100;
            let size = match s {
                1 | 2 => 1,
                3 | 4 => 2,
                5 => 3,
                7 => 4,
                12 => 7,
                _ => panic!("{s}"),
            };
            (size, Some(s))
        };
        let answer = right(&q);
        kinds.insert((answer.to_owned(), semitones.is_some()));
        match answer {
            "step" => assert_eq!(size, 1),
            "skip" => assert!(size > 1),
            number => assert_eq!(number, format!("interval_number_{}", size + 1)),
        }
        // Karşılaştırma aynı notadan aynı yöne gider; doğru seçenek sorulan iki notadır.
        let ends: Vec<i32> = q
            .option_sounds
            .iter()
            .map(|s| s[1].cents - s[0].cents)
            .collect();
        let starts: BTreeSet<i32> = q.option_sounds.iter().map(|s| s[0].cents).collect();
        assert_eq!(starts.len(), 1);
        assert!(ends.iter().all(|e| *e > 0) || ends.iter().all(|e| *e < 0));
        let distinct: BTreeSet<&i32> = ends.iter().collect();
        assert_eq!(distinct.len(), ends.len());
        if let Some(s) = semitones {
            let Reply::One(at) = q.reply else { panic!() };
            assert_eq!(q.option_sounds[at], q.sound);
            assert_eq!(ends[at].abs(), s * 100);
        }
    }
    assert_eq!(kinds.len(), 14, "{kinds:?}");
    assert!(falling > 100);
}

#[test]
fn degrees_have_their_syllables() {
    let names = ["do", "re", "mi", "fa", "sol", "la", "ti"];
    let mut seen = BTreeSet::new();
    for made in rounds("s3-m13-09") {
        let mut own = BTreeSet::new();
        for q in &made.questions {
            let degree: usize = q.shown[0].parse().unwrap();
            assert_eq!(right(q), names[degree - 1]);
            assert_eq!(q.options.len(), 5);
            own.insert(degree);
        }
        assert_eq!(own.len(), 4);
        seen.extend(own);
    }
    assert_eq!(seen.len(), 7);
}

#[test]
fn the_melody_map_agrees_with_the_lesson() {
    let lesson = lessons().remove("voc-s2-m09-10").unwrap();
    let phrase = lesson.practice.sequence.unwrap();
    let own = drill::voice::AU_CLAIR[..4].join(" | ");
    assert_eq!(phrase, own);
    // 3. cümle dersin yazdığı yolu izler: dört re, alttaki la, re-do-ti-la, alttaki sol.
    let sound = &round(&block("s2-m09-10"), 1, &[]).unwrap().questions[0].sound;
    assert_eq!(sound.iter().map(|t| t.length_ms).sum::<u32>(), 16 * 4 * 750);
    let third: Vec<i32> = sound
        .iter()
        .filter(|t| (8 * 3000..12 * 3000).contains(&t.at_ms))
        .map(|t| t.cents / 100 - 60)
        .collect();
    assert_eq!(third, [2, 2, 2, 2, -3, -3, 2, 0, -1, -3, -5]);
    let bpm = lesson.practice.tempo.unwrap().target;
    assert_eq!(60_000 / bpm, 750);

    let mut seen = BTreeSet::new();
    for made in rounds("s2-m09-10") {
        let kinds: BTreeSet<&str> = made.questions.iter().map(|q| q.kind).collect();
        assert_eq!(kinds.len(), 5);
        for q in &made.questions {
            let expected = match q.kind {
                "map_phrase_end" | "map_breath_point" => {
                    (q.shown[1].parse::<i32>().unwrap() * 4).to_string()
                }
                "map_repeated_phrases" => "1, 2, 4".to_owned(),
                _ => "3".to_owned(),
            };
            assert_eq!(right(q), expected, "{q:?}");
            assert_eq!(q.options.len(), 4);
            seen.insert((q.kind, q.shown.get(1).cloned()));
        }
    }
    assert_eq!(seen.len(), 4 + 4 + 3);
}

#[test]
fn the_blues_form_is_ordered_and_counted() {
    let form = "I I I I IV IV I I V IV I V";
    for made in rounds("s4-m16-10") {
        let Reply::InOrder(order) = &made.questions[0].reply else {
            panic!("{made:?}");
        };
        let options = &made.questions[0].options;
        let lines: Vec<&str> = order.iter().map(|i| options[*i].as_str()).collect();
        assert_eq!(lines.join(" "), form);
        assert_ne!(options.join(" "), form);
        for q in &made.questions[1..] {
            let bar: usize = q.shown[0].parse().unwrap();
            assert_eq!(right(q), form.split(' ').nth(bar - 1).unwrap());
        }
    }
}

#[test]
fn every_do_in_the_line_is_a_target() {
    let mut kinds = BTreeSet::new();
    for q in rounds("s3-m13-01").flat_map(|r| r.questions) {
        assert!((4..=6).contains(&q.shown.len()));
        let dos: Vec<usize> = (0..q.shown.len())
            .filter(|i| q.shown[*i].starts_with('C'))
            .collect();
        assert_eq!(q.reply, Reply::Every(dos.clone()), "{q:?}");
        let names: BTreeSet<&String> = dos.iter().map(|i| &q.shown[*i]).collect();
        kinds.insert(names.into_iter().cloned().collect::<Vec<_>>().join(" "));
    }
    let expected = ["C4", "C4 C5", "C5"].map(str::to_owned);
    assert_eq!(kinds, BTreeSet::from(expected));
}

#[test]
fn the_louder_note_is_not_the_answer() {
    let mut cases = BTreeSet::new();
    for made in rounds("s1-m02-01") {
        for (i, q) in made.questions.iter().enumerate() {
            let step = q.sound[1].cents - q.sound[0].cents;
            assert_eq!(
                right(q),
                if step > 0 {
                    "second_note"
                } else {
                    "first_note"
                }
            );
            // İlk turlarda fark geniştir: 2–12 yarım sesin üst yarısı.
            let least = if i < 3 { 700 } else { 200 };
            assert!((least..=1200).contains(&step.abs()), "{i}: {step}");
            let louder = q.sound[1].gain.cmp(&q.sound[0].gain) as i32;
            cases.insert((step > 0, louder));
        }
    }
    assert_eq!(cases.len(), 6);
}

#[test]
fn the_contour_names_both_moves() {
    let mut shapes = BTreeSet::new();
    for q in rounds("s2-m09-05").flat_map(|r| r.questions) {
        let c = cents(&q.sound);
        let word = |a: i32, b: i32| match b.cmp(&a) {
            std::cmp::Ordering::Greater => "up",
            std::cmp::Ordering::Less => "down",
            std::cmp::Ordering::Equal => "same",
        };
        let expected = format!("{}-{}", word(c[0], c[1]), word(c[1], c[2]));
        assert_eq!(right(&q), expected);
        assert!(c.iter().all(|c| (4800..=7200).contains(c)));
        shapes.insert(expected);
    }
    assert_eq!(shapes.len(), 9);
}

#[test]
fn some_pairs_use_a_voice_like_tone() {
    let mut cases = BTreeSet::new();
    for made in rounds("s1-m02-05") {
        for (i, q) in made.questions.iter().enumerate() {
            let gap = (q.sound[1].cents - q.sound[0].cents).abs();
            assert_eq!(right(q), if gap == 0 { "same" } else { "different" });
            let least = if i < 4 { 125 } else { 50 };
            assert!(gap == 0 || (least..=200).contains(&gap), "{i}: {gap}");
            let voice = |t: &Tone| t.timbre == Timbre::VoiceLike;
            cases.insert((gap == 0, voice(&q.sound[0]), voice(&q.sound[1])));
        }
        let voices: BTreeSet<bool> = made
            .questions
            .iter()
            .map(|q| q.sound[0].timbre == Timbre::VoiceLike)
            .collect();
        assert_eq!(voices.len(), 2);
    }
    assert_eq!(cases.len(), 8);
}

#[test]
fn intervals_and_qualities_sound_as_named() {
    for q in rounds("s2-m06-07").flat_map(|r| r.questions) {
        let c = cents(&q.sound);
        let semitones = match right(&q) {
            "M2" => 2,
            "M3" => 4,
            "P5" => 7,
            other => panic!("{other}"),
        };
        assert_eq!(c[1] - c[0], semitones * 100);
        let sizes: Vec<i32> = q
            .option_sounds
            .iter()
            .map(|s| s[1].cents - s[0].cents)
            .collect();
        assert_eq!(sizes, [200, 400, 700]);
        assert!(q.option_sounds.iter().all(|s| s[0].cents == c[0]));
    }
    let mut cases = BTreeSet::new();
    for made in rounds("s3-m12-03") {
        for q in &made.questions {
            let c = cents(&q.sound);
            let steps: Vec<i32> = c.iter().map(|x| (x - c[0]) / 100).collect();
            let third = if right(q) == "major" { 4 } else { 3 };
            if steps.len() == 3 {
                assert_eq!(steps, [0, third, 7]);
            } else {
                assert_eq!(steps, [0, 2, third, 5, 7]);
            }
            assert_eq!(q.options, ["major", "minor"]);
            let at = steps.len() / 2;
            let thirds: Vec<i32> = q.option_sounds.iter().map(|s| s[at].cents - c[0]).collect();
            assert_eq!(thirds, [400, 300]);
            cases.insert((steps.len(), third));
        }
    }
    assert_eq!(cases.len(), 4);
}

#[test]
fn the_relative_home_shares_the_notes() {
    let pc = |name: &str| drill::ear::note_to_midi(&format!("{name}4")).unwrap() % 12;
    let scale = |home: i32, steps: [i32; 7]| -> BTreeSet<i32> {
        steps.iter().map(|s| (home + s) % 12).collect()
    };
    let major = |home| scale(home, [0, 2, 4, 5, 7, 9, 11]);
    let minor = |home| scale(home, [0, 2, 3, 5, 7, 8, 10]);
    let mut seen = BTreeSet::new();
    for made in rounds("s3-m12-07") {
        let keys: BTreeSet<&String> = made.questions.iter().map(|q| &q.shown[1]).collect();
        assert_eq!(keys.len(), 2, "iki yön de sorulur");
        for q in &made.questions {
            let home = pc(&q.shown[0]);
            let from_major = q.shown[1] == "major";
            for option in &q.options {
                let same = if from_major {
                    major(home) == minor(pc(option))
                } else {
                    minor(home) == major(pc(option))
                };
                assert_eq!(same, option == right(q), "{q:?}");
            }
            // Kadans tonun ana akoruyla başlar ve biter.
            let c = cents(&q.sound);
            let third = if from_major { 400 } else { 300 };
            assert_eq!([c[1] - c[0], c[2] - c[0]], [third, 700]);
            assert_eq!(c[..3], c[9..]);
            let chord = |at: usize| -> BTreeSet<i32> {
                c[at..at + 3]
                    .iter()
                    .map(|x| (x - c[0]).rem_euclid(1200))
                    .collect()
            };
            let sixth = if from_major { 900 } else { 800 };
            assert_eq!(chord(3), BTreeSet::from([0, 500, sixth]));
            assert_eq!(chord(6), BTreeSet::from([200, 700, 1100]));
            // Minör ev do'nun altında, majör ev minörün üstünde çalınır.
            for (option, sound) in q.options.iter().zip(&q.option_sounds) {
                assert_eq!(sound[1].cents / 100 % 12, pc(option));
                assert_eq!(sound[1].cents < sound[0].cents, from_major);
            }
            assert_eq!(c[0] / 100 % 12, home);
            seen.insert((q.shown[0].clone(), from_major));
        }
    }
    assert_eq!(seen.len(), 8);
}

#[test]
fn a_block_that_asks_for_something_else_is_refused() {
    let unknown = |s: &str| DrillError::UnknownValue(s.to_owned());
    let empty = DrillError::EmptyParam;
    let choices = r#""choices":["sing_on","stop_for_today"]"#;
    for (id, params, error) in [
        ("s1-m01-01", "{}".to_owned(), empty("set")),
        ("s1-m01-01", r#"{"set":"x"}"#.to_owned(), unknown("x")),
        (
            "s1-m01-01",
            r#"{"set":"voice_stop_signals"}"#.to_owned(),
            empty("choices"),
        ),
        (
            "s1-m01-01",
            r#"{"set":"voice_stop_signals","choices":["a"],"situations":["dizzy"]}"#.to_owned(),
            DrillError::TooFewOptions,
        ),
        (
            "s1-m01-01",
            r#"{"set":"voice_stop_signals","choices":["a","b"],"situations":["dizzy"]}"#.to_owned(),
            unknown("stop_for_today"),
        ),
        (
            "s1-m01-01",
            format!(r#"{{"set":"voice_stop_signals",{choices},"situations":["x"]}}"#),
            unknown("x"),
        ),
        // Yalnız öğretmeni bekleyen durum varsa soru uydurulmaz.
        (
            "s1-m01-01",
            format!(
                r#"{{"set":"voice_stop_signals",{choices},"situations":["speaking_voice_easy"]}}"#
            ),
            empty("situations"),
        ),
        (
            "s2-m06-01",
            r#"{"set":["step"],"show":["audio"]}"#.to_owned(),
            DrillError::TooFewOptions,
        ),
        (
            "s2-m06-01",
            r#"{"set":["step","skip"],"show":["staff"]}"#.to_owned(),
            unknown("staff"),
        ),
        (
            "s2-m06-01",
            r#"{"set":["step","leap"],"show":["audio"]}"#.to_owned(),
            unknown("leap"),
        ),
        (
            "s3-m13-09",
            r#"{"set":"degree_syllables","degrees":[1,2],"syllables":["do"]}"#.to_owned(),
            empty("syllables"),
        ),
        (
            "s3-m13-09",
            r#"{"set":"degree_syllables","degrees":[1],"syllables":["do"]}"#.to_owned(),
            DrillError::TooFewOptions,
        ),
        (
            "s3-m13-09",
            r#"{"set":"degree_syllables","degrees":[1,2],"syllables":["re","do"]}"#.to_owned(),
            unknown("re"),
        ),
        (
            "s2-m09-10",
            r#"{"set":"melody_map","melody":"x"}"#.to_owned(),
            unknown("x"),
        ),
        (
            "s2-m09-10",
            r#"{"set":"melody_map","melody":"au_clair_de_la_lune","bars":8}"#.to_owned(),
            empty("bars"),
        ),
        (
            "s2-m09-10",
            r#"{"set":"melody_map","melody":"au_clair_de_la_lune","bars":16,"questions":["x"]}"#
                .to_owned(),
            unknown("x"),
        ),
        ("s4-m16-10", r#"{"form":"rondo"}"#.to_owned(), unknown("rondo")),
        (
            "s4-m16-10",
            r#"{"form":"twelve_bar_blues","items":["I I","IV ii"]}"#.to_owned(),
            unknown("ii"),
        ),
        (
            "s4-m16-10",
            r#"{"form":"twelve_bar_blues","items":["I I","IV V"]}"#.to_owned(),
            empty("items"),
        ),
        (
            "s4-m16-10",
            r#"{"form":"twelve_bar_blues","items":["I I I I","IV IV I I","V IV I V"]}"#.to_owned(),
            empty("askChordInBar"),
        ),
        (
            "s3-m13-01",
            r#"{"clef":"treble","key":"C","range":["C4","C5"],"answerAs":"degree","targets":[3]}"#
                .to_owned(),
            empty("targets"),
        ),
        (
            "s3-m13-01",
            r#"{"clef":"treble","key":"C","range":["D4","B4"],"answerAs":"degree","targets":[1]}"#
                .to_owned(),
            DrillError::BadRange,
        ),
        (
            "s3-m13-01",
            r#"{"clef":"treble","key":"C","range":["C4","E4"],"answerAs":"degree","targets":[1]}"#
                .to_owned(),
            DrillError::BadRange,
        ),
        (
            "s1-m02-01",
            r#"{"range":"C5-C3","minSemitones":2,"notes":2}"#.to_owned(),
            DrillError::BadRange,
        ),
        (
            "s1-m02-01",
            r#"{"range":["C3"],"minSemitones":2,"notes":2}"#.to_owned(),
            DrillError::BadRange,
        ),
        ("s1-m02-01", r#"{"notes":2}"#.to_owned(), empty("range")),
        (
            "s1-m02-01",
            r#"{"range":"C3-C5","minSemitones":13,"notes":2}"#.to_owned(),
            DrillError::BadRange,
        ),
        (
            "s1-m02-01",
            r#"{"range":"C3-C5","minSemitones":2,"notes":4}"#.to_owned(),
            empty("notes"),
        ),
        (
            "s1-m02-01",
            r#"{"range":"C3-C5","minSemitones":2,"notes":2,"varyVolume":1}"#.to_owned(),
            empty("varyVolume"),
        ),
        (
            "s1-m02-05",
            r#"{"range":"C3-C5","minCents":300,"maxCents":200}"#.to_owned(),
            DrillError::BadRange,
        ),
        (
            "s2-m06-07",
            r#"{"intervals":["M2"],"direction":"ascending","range":"C3-C5"}"#.to_owned(),
            DrillError::TooFewOptions,
        ),
        (
            "s2-m06-07",
            r#"{"intervals":["M2","M9"],"direction":"ascending","range":"C3-C5"}"#.to_owned(),
            unknown("M9"),
        ),
        (
            "s2-m06-07",
            r#"{"intervals":["M2","M2"],"direction":"ascending","range":"C3-C5"}"#.to_owned(),
            DrillError::Duplicate("M2".to_owned()),
        ),
        (
            "s2-m06-07",
            r#"{"intervals":["M2","M3"],"direction":"both","range":"C3-C5"}"#.to_owned(),
            unknown("both"),
        ),
        (
            "s2-m06-07",
            r#"{"intervals":["M2","P8"],"direction":"ascending","range":"C3-E3"}"#.to_owned(),
            DrillError::BadRange,
        ),
        (
            "s2-m06-07",
            r#"{"intervals":["M2","M3"],"direction":"ascending","cadence":true}"#.to_owned(),
            unknown("cadence"),
        ),
        (
            "s3-m12-03",
            r#"{"qualities":["major"],"material":["triad"]}"#.to_owned(),
            DrillError::TooFewOptions,
        ),
        (
            "s3-m12-03",
            r#"{"qualities":["major","minor"],"material":["triad"],"inversions":true}"#.to_owned(),
            unknown("inversions"),
        ),
        (
            "s3-m12-03",
            r#"{"qualities":["major","minor"],"material":["triad"]}"#.to_owned(),
            empty("arpeggiate"),
        ),
        (
            "s3-m12-03",
            r#"{"qualities":["major","sus4"],"material":["triad"],"arpeggiate":true,"range":"C3-C5"}"#
                .to_owned(),
            unknown("sus4"),
        ),
        (
            "s3-m12-03",
            r#"{"qualities":["major","minor"],"material":["song"],"arpeggiate":true,"range":"C3-C5"}"#
                .to_owned(),
            unknown("song"),
        ),
        (
            "s3-m12-07",
            r#"{"question":"relative_home","key":["C"],"directions":["major_to_minor"]}"#.to_owned(),
            empty("cadenceEachQuestion"),
        ),
        (
            "s3-m12-07",
            r#"{"question":"relative_home","key":["A"],"directions":["major_to_minor"],"cadenceEachQuestion":true}"#
                .to_owned(),
            unknown("A"),
        ),
        (
            "s3-m12-07",
            r#"{"question":"relative_home","key":["C"],"directions":["up"],"cadenceEachQuestion":true}"#
                .to_owned(),
            unknown("up"),
        ),
    ] {
        assert_eq!(with(id, &params), Err(error), "{id} {params}");
    }
    let huge =
        r#"{"set":"degree_syllables","degrees":[-9223372036854775808,2],"syllables":["do","re"]}"#;
    assert_eq!(with("s3-m13-09", huge), Err(unknown("do")));
    let alone = r#"{"set":"voice_load_plan","choices":["shorter_lighter_session","end_for_today"],
        "situations":["long_talking_day_before_practice"]}"#;
    assert_eq!(with("s3-m11-11", alone), Err(DrillError::TooFewOptions));
    let mut drill = block("s1-m01-01");
    drill.count = 41;
    assert_eq!(round(&drill, 1, &[]), Err(empty("count")));
    drill.count = 0;
    assert_eq!(round(&drill, 1, &[]), Err(empty("count")));
    drill.count = 3;
    drill.kind = "essay".to_owned();
    assert_eq!(round(&drill, 1, &[]), Err(unknown("essay")));
}

/// Cevap anahtarı ayrı yazılıdır: satır değişirse bu liste de bilerek değişir.
#[test]
fn the_answer_key_is_pinned() {
    let key: BTreeMap<&str, Vec<&str>> = SETS
        .iter()
        .map(|set| {
            let answers = set.rows.iter().map(|r| match r.source {
                Source::Lesson { answer, .. } => answer,
                Source::Teacher => "?",
            });
            (set.name, answers.collect())
        })
        .collect();
    let (stop, sip, rest, end) = (
        "stop_for_today",
        "sip_and_go_on",
        "quiet_break",
        "end_for_today",
    );
    let (breathe, sing) = ("breathe_here", "keep_singing");
    let (safe, forcing) = ("safe_range_work", "forcing");
    let expected = BTreeMap::from([
        (
            "voice_stop_signals",
            vec!["?", "?", "?", stop, stop, stop, stop, "?"],
        ),
        ("voice_rest_rules", vec![sip, sip, rest, "?", end, end]),
        (
            "breath_places",
            vec![breathe, breathe, sing, sing, "?", "?", sing],
        ),
        (
            "voice_registers",
            vec![
                "chest_voice",
                "head_voice",
                "break_area",
                "lighter_and_slower",
                "turn_back_or_skip",
                "break_area",
            ],
        ),
        (
            "voice_load_plan",
            vec!["shorter_lighter_session", "?", end, rest, sip, end],
        ),
        (
            "range_work_principles",
            vec![
                safe, safe, safe, safe, safe, forcing, forcing, forcing, "?", forcing,
            ],
        ),
        (
            "melisma_figures",
            vec![
                "syllabic",
                "melisma",
                "run",
                "turn",
                "scoop",
                "fall_off",
                "grace_note",
            ],
        ),
        (
            "song_learning_plan",
            vec![
                "map_the_piece",
                "mark_breath_points",
                "one_phrase_slowly",
                "add_the_words",
                "rest_now",
                "?",
            ],
        ),
    ]);
    assert_eq!(key, expected);
    // Sorulan sorunun cevabı anahtardaki cevaptır.
    for (id, drill) in blocks() {
        for q in round(&drill, 3, &[]).unwrap().questions {
            let Some(set) = SETS
                .iter()
                .find(|s| q.kind == "situation" && s.name == q.shown[0])
            else {
                continue;
            };
            let at = set
                .rows
                .iter()
                .position(|r| r.situation == q.shown[1])
                .unwrap();
            assert_eq!(right(&q), expected[set.name][at], "{id}");
        }
    }
}

#[test]
fn one_block_measures_nothing_until_the_teacher_answers() {
    let same: Vec<String> = blocks()
        .into_iter()
        .filter(|(_, d)| round(d, 1, &[]).unwrap().one_answer)
        .map(|(id, _)| id)
        .collect();
    assert_eq!(same, ["voc-s1-m01-01"]);
    let given = TeacherAnswer {
        set: "voice_stop_signals".to_owned(),
        situation: "speaking_voice_easy".to_owned(),
        answer: "sing_on".to_owned(),
        also_right: Vec::new(),
    };
    assert!(!round(&block("s1-m01-01"), 1, &[given]).unwrap().one_answer);
}

#[test]
fn a_teachers_yes_keeps_the_other_right_choices_hidden() {
    let drill = block("s3-m11-11");
    let answer = |also: &[&str]| TeacherAnswer {
        set: "voice_load_plan".to_owned(),
        situation: "long_talking_day_before_practice".to_owned(),
        answer: "shorter_lighter_session".to_owned(),
        also_right: also.iter().map(|s| (*s).to_owned()).collect(),
    };
    for seed in 0..50 {
        for (also, hidden) in [
            (&[][..], &["end_for_today"][..]),
            (&["quiet_break"][..], &["end_for_today", "quiet_break"][..]),
        ] {
            for q in round(&drill, seed, &[answer(also)]).unwrap().questions {
                if q.shown[1] == "long_talking_day_before_practice" {
                    assert!(hidden.iter().all(|h| !q.options.iter().any(|o| o == h)));
                }
            }
        }
    }
    let error = round(&drill, 1, &[answer(&["shorter_lighter_session"])]).unwrap_err();
    assert_eq!(
        error,
        DrillError::Duplicate("shorter_lighter_session".to_owned())
    );
    let error = round(&drill, 1, &[answer(&["shout"])]).unwrap_err();
    assert_eq!(error, DrillError::UnknownValue("shout".to_owned()));
}

#[test]
fn a_breath_question_shows_its_spot() {
    let lesson = lessons().remove("voc-s2-m08-06").unwrap();
    let line = lesson.practice.sequence.unwrap();
    for q in rounds("s2-m08-06").flat_map(|r| r.questions) {
        let spot = SPOTS
            .iter()
            .find(|(name, _)| *name == q.shown[1])
            .unwrap()
            .1;
        assert_eq!(q.shown[2], spot);
        assert_eq!(spot.matches('‸').count(), 1);
        let own =
            !["inside_a_run_of_short_notes", "middle_of_a_word"].contains(&q.shown[1].as_str());
        let plain = spot.replace(" ‸", "");
        assert_eq!(line.contains(&plain), own, "{plain}");
    }
}

#[test]
fn the_place_of_an_option_does_not_tell_the_answer() {
    let mut places: BTreeMap<(String, &str), BTreeSet<usize>> = BTreeMap::new();
    for (id, drill) in blocks() {
        for seed in 0..100 {
            for q in round(&drill, seed, &[]).unwrap().questions {
                if let Reply::One(at) = q.reply {
                    places.entry((id.clone(), q.kind)).or_default().insert(at);
                }
            }
        }
    }
    for (block, seen) in places {
        assert!(seen.len() > 1, "{block:?}");
    }
}

#[test]
fn three_notes_fit_a_narrow_range_on_every_seed() {
    for seed in 0..300 {
        let mut drill = block("s2-m09-05");
        drill.params =
            json::decode(br#"{"range":["C3","G4"],"minSemitones":1,"notes":3,"allowSame":true}"#)
                .unwrap();
        for q in round(&drill, seed, &[]).unwrap().questions {
            assert!(cents(&q.sound).iter().all(|c| (4800..=6700).contains(c)));
        }
    }
}

#[test]
fn too_few_options_does_not_depend_on_the_seed() {
    let given = TeacherAnswer {
        set: "range_work_principles".to_owned(),
        situation: "beat_last_weeks_top_note".to_owned(),
        answer: "forcing".to_owned(),
        also_right: vec!["safe_range_work".to_owned()],
    };
    let drill = block("s4-m15-01");
    for seed in 0..50 {
        let result = round(&drill, seed, std::slice::from_ref(&given));
        assert_eq!(result, Err(DrillError::TooFewOptions), "{seed}");
    }
}
