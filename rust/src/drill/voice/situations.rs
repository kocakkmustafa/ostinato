//! Durum → cevap kümeleri (`symbol_match`, `choices` + `situations`).
//!
//! Doğru cevap yalnız dersin kendi yazısından gelir: her satır, cevabı veren
//! cümleyi ve o cümlenin dersini taşır; testi cümleyi ders dosyasında arar.
//! Yazının açıkça söylemediği durum `Teacher`'dır: SORULMAZ, `Round::waiting`
//! içinde adıyla bekler ve öğretmenin cevabı (O2-152) [`TeacherAnswer`] değeri
//! olarak gelir. Burada tahmin yoktur.

use super::{deal, fail, some_options, strings, Reply, Round, VoiceQuestion};
use crate::drill::rng::SplitMix64;
use crate::drill::DrillError;
use crate::lesson::json::Json;

/// Bir durumun doğru cevabı nereden gelir?
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Source {
    /// `lesson` dersinin İngilizce yazısındaki `words` cümlesi.
    Lesson {
        answer: &'static str,
        lesson: &'static str,
        words: &'static str,
    },
    /// Yazı söylemiyor: öğretmenin cevabını bekler (O2-152).
    Teacher,
}

#[derive(Debug, Clone, Copy)]
pub struct Row {
    pub situation: &'static str,
    pub source: Source,
    /// Aynı yazıya göre bu durumda yanlış SAYILAMAYACAK seçenekler: gösterilmez.
    pub also_right: &'static [&'static str],
}

#[derive(Debug, Clone, Copy)]
pub struct Set {
    pub name: &'static str,
    pub rows: &'static [Row],
}

/// Öğretmenin bir duruma verdiği cevap (O2-152). Yazıdan gelen cevabın önüne geçer.
/// `also_right`: öğretmenin doğru saydığı öbür seçenekler; yanlış diye gösterilmez.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TeacherAnswer {
    pub set: String,
    pub situation: String,
    pub answer: String,
    pub also_right: Vec<String>,
}

const fn says(
    situation: &'static str,
    answer: &'static str,
    lesson: &'static str,
    words: &'static str,
) -> Row {
    Row {
        situation,
        source: Source::Lesson {
            answer,
            lesson,
            words,
        },
        also_right: &[],
    }
}

const fn except(row: Row, also_right: &'static [&'static str]) -> Row {
    Row { also_right, ..row }
}

const fn teacher(situation: &'static str) -> Row {
    Row {
        situation,
        source: Source::Teacher,
        also_right: &[],
    }
}

const STOP: &str = "voc-s1-m01-01";
const REST: &str = "voc-s1-m01-07";
const BREATH: &str = "voc-s2-m08-06";
const REGISTERS: &str = "voc-s3-m11-01";
const SCALE: &str = "voc-s1-m03-04";
const LOW_NOTES: &str = "voc-s1-m03-07";
const LOAD: &str = "voc-s3-m11-11";
const RANGE: &str = "voc-s4-m15-01";
const MELISMA: &str = "voc-s4-m17-01";
const SONG: &str = "voc-s4-m19-01";

const STOP_AT_ONCE: &str =
    "Stop at once for pain, burning, dizziness or effort that keeps growing.";
const HOARSE: &str = "A hoarse, ill or very tired voice means no singing today";
const END_EARLY: &str = "End the session early when singing starts to take more effort.";
const NEAR_EDGES: &str = "Near the edges, sing softer and lighter, not louder.";

/// Ses kursunun durum kümeleri; her birini tek ders sorar.
pub const SETS: &[Set] = &[
    Set {
        name: "voice_stop_signals",
        rows: &[
            teacher("speaking_voice_easy"),
            teacher("mouth_a_little_dry"),
            teacher("voice_tired_after_long_talking"),
            says("hoarse_or_ill_today", "stop_for_today", STOP, HOARSE),
            // Yazı "hemen dur" der; aynı gün dinlenip sürmeyi ayırmaz. O seçenek gösterilmez.
            except(says("pain_or_burning", "stop_for_today", STOP, STOP_AT_ONCE), &["pause_and_rest"]),
            except(says("dizzy", "stop_for_today", STOP, STOP_AT_ONCE), &["pause_and_rest"]),
            except(says("effort_keeps_growing", "stop_for_today", STOP, STOP_AT_ONCE), &["pause_and_rest"]),
            teacher("high_note_needs_pushing"),
        ],
    },
    Set {
        name: "voice_rest_rules",
        rows: &[
            says(
                "mouth_dry_voice_easy",
                "sip_and_go_on",
                REST,
                "take a sip when your mouth feels dry",
            ),
            says(
                "urge_to_clear_throat",
                "sip_and_go_on",
                REST,
                "hard throat clearing is not rest; swallow or take a sip of water instead",
            ),
            says(
                "long_block_without_a_break",
                "quiet_break",
                REST,
                "After a long block, take a quiet break first.",
            ),
            teacher("voice_tired_after_loud_evening"),
            says("hoarse_or_ill_today", "end_for_today", REST, HOARSE),
            says("effort_keeps_growing", "end_for_today", REST, END_EARLY),
        ],
    },
    Set {
        name: "breath_places",
        rows: &[
            says(
                "after_long_note_at_phrase_end",
                "breathe_here",
                BREATH,
                "Good breath places are the ends of phrases, usually after a long note.",
            ),
            says(
                "after_final_note_before_new_phrase",
                "breathe_here",
                BREATH,
                "Good breath places are the ends of phrases",
            ),
            says(
                "middle_of_a_word",
                "keep_singing",
                BREATH,
                "Avoid breaking a run of short notes or the middle of a word.",
            ),
            says(
                "inside_a_run_of_short_notes",
                "keep_singing",
                BREATH,
                "Avoid breaking a run of short notes or the middle of a word.",
            ),
            teacher("between_two_tied_notes"),
            teacher("after_a_comma_in_the_words"),
            says(
                "before_the_last_note_of_a_phrase",
                "keep_singing",
                BREATH,
                "a breath was placed inside a phrase",
            ),
        ],
    },
    Set {
        name: "voice_registers",
        rows: &[
            says(
                "feels_like_speaking_voice",
                "chest_voice",
                REGISTERS,
                "Chest voice feels like your speaking voice.",
            ),
            says(
                "light_high_sound",
                "head_voice",
                REGISTERS,
                "Head voice feels lighter and higher.",
            ),
            except(
                says(
                    "few_notes_where_the_voice_flips",
                    "break_area",
                    REGISTERS,
                    "Those notes are the break",
                ),
                &["lighter_and_slower"],
            ),
            // Çatlama da "break" cümlesinde geçer; ad seçeneği bu soruda gösterilmez.
            except(
                says(
                    "voice_cracks_on_a_slide",
                    "lighter_and_slower",
                    REGISTERS,
                    "Make the sound lighter and slower instead.",
                ),
                &["break_area"],
            ),
            // 1. seviyenin sözü; hafifletmeyi yanlış saymaz.
            except(
                says(
                    "top_note_feels_tight",
                    "turn_back_or_skip",
                    SCALE,
                    "If the top notes feel tight, turn back at la.",
                ),
                &["lighter_and_slower"],
            ),
            except(
                says(
                    "colour_changes_suddenly_on_the_way_up",
                    "break_area",
                    REGISTERS,
                    "a few notes where the voice may flip, crack or change colour",
                ),
                &["lighter_and_slower"],
            ),
        ],
    },
    Set {
        name: "voice_load_plan",
        rows: &[
            // "or a day without singing practice": o gün bitirmek de doğrudur.
            except(
                says(
                    "long_talking_day_before_practice",
                    "shorter_lighter_session",
                    LOAD,
                    "After a heavy talking day, plan a shorter, lighter session.",
                ),
                &["end_for_today"],
            ),
            teacher("voice_tired_after_register_work"),
            says("hoarse_or_ill_today", "end_for_today", LOAD, HOARSE),
            // Bu iki durumu 1. seviyenin aynı adlı satırları söyler.
            says(
                "long_block_without_a_break",
                "quiet_break",
                REST,
                "After a long block, take a quiet break first.",
            ),
            says(
                "mouth_dry_voice_easy",
                "sip_and_go_on",
                REST,
                "take a sip when your mouth feels dry",
            ),
            says("effort_keeps_growing", "end_for_today", LOAD, END_EARLY),
        ],
    },
    Set {
        name: "range_work_principles",
        rows: &[
            says(
                "softer_and_lighter_near_the_top",
                "safe_range_work",
                RANGE,
                NEAR_EDGES,
            ),
            says(
                "skip_or_change_octave_when_tight",
                "safe_range_work",
                RANGE,
                "Skipping a note or changing its octave is part of safe range work.",
            ),
            says(
                "stop_at_first_tight_note",
                "safe_range_work",
                RANGE,
                "Stop for tightness, a scratchy throat, pain or effort that keeps growing.",
            ),
            says(
                "short_regular_sessions",
                "safe_range_work",
                RANGE,
                "Range can grow slowly with short, regular, easy practice.",
            ),
            says(
                "warm_up_before_range_work",
                "safe_range_work",
                RANGE,
                "Warm up first.",
            ),
            says(
                "push_louder_to_reach_a_note",
                "forcing",
                RANGE,
                "Pushing louder is forcing.",
            ),
            says(
                "lift_chin_for_high_note",
                "forcing",
                RANGE,
                "A note that needs a push, a lifted chin or a tight throat is outside your range today.",
            ),
            says(
                "press_down_for_low_note",
                "forcing",
                LOW_NOTES,
                "don't press on the low notes",
            ),
            teacher("beat_last_weeks_top_note"),
            says(
                "keep_going_through_scratchy_throat",
                "forcing",
                RANGE,
                "Stop for tightness, a scratchy throat, pain or effort that keeps growing.",
            ),
        ],
    },
    Set {
        name: "melisma_figures",
        rows: &[
            says(
                "one_note_per_syllable",
                "syllabic",
                MELISMA,
                "One note per syllable is called syllabic singing.",
            ),
            says(
                "several_notes_on_one_vowel",
                "melisma",
                MELISMA,
                "In a melisma, one syllable carries several notes",
            ),
            // "A run is a quick melisma": genel ad da doğrudur.
            except(
                says(
                    "quick_stepwise_notes_on_one_syllable",
                    "run",
                    MELISMA,
                    "A run is a quick melisma that moves by step",
                ),
                &["melisma"],
            ),
            except(
                says(
                    "three_notes_around_one_note",
                    "turn",
                    MELISMA,
                    "A turn is a short three-note figure around a note.",
                ),
                &["melisma"],
            ),
            says(
                "enters_the_note_from_just_below",
                "scoop",
                MELISMA,
                "A scoop enters a note from just below.",
            ),
            says(
                "pitch_drops_at_the_end_of_the_note",
                "fall_off",
                MELISMA,
                "A drop at the end of the note is a fall-off.",
            ),
            says(
                "very_short_note_before_the_main_note",
                "grace_note",
                MELISMA,
                "A grace note is a very short note just before the main one.",
            ),
        ],
    },
    Set {
        name: "song_learning_plan",
        rows: &[
            says(
                "new_piece_never_heard",
                "map_the_piece",
                SONG,
                "Step 1, map: listen to the whole piece once.",
            ),
            says(
                "phrases_known_no_breath_marks",
                "mark_breath_points",
                SONG,
                "Step 2, breath: mark a breath point at the end of each phrase.",
            ),
            says(
                "one_phrase_keeps_slipping",
                "one_phrase_slowly",
                SONG,
                "sing one phrase at a time on 'la' at the slow tempo",
            ),
            says(
                "notes_secure_on_la",
                "add_the_words",
                SONG,
                "Add the words only when the notes feel secure.",
            ),
            says(
                "effort_keeps_growing",
                "rest_now",
                SONG,
                "stop when singing takes more effort",
            ),
            teacher("joins_between_phrases_break"),
        ],
    },
];

/// `breath_places`: işaretlenen yer (`‸`) bir satırda gösterilir. Derece satırları
/// `voc-s2-m08-06`'nın kendi dizisindendir; sekizlikli satır ile heceli satır
/// derste yoktur, bizim yazdığımız yapay örneklerdir.
pub const SPOTS: &[(&str, &str)] = &[
    (
        "after_long_note_at_phrase_end",
        "1-3-5-3 | 4-2-3:h ‸ | 3-4-5-6 | 5-4-3:h",
    ),
    (
        "after_final_note_before_new_phrase",
        "6-5-4-3 | 2-3-4:h ‸ | 5-4-3-2 | 1:w",
    ),
    ("before_the_last_note_of_a_phrase", "5-4-3-2 ‸ | 1:w"),
    ("inside_a_run_of_short_notes", "3:h 4:e 5:e ‸ 6:e 5:e | 3:w"),
    ("middle_of_a_word", "3:q 3:q 5:h | morn- ‸ ing light"),
];

/// Kümenin soruları ve cevabı bekleyen durumların adları.
pub(super) fn questions(
    rng: &mut SplitMix64,
    set: &Set,
    count: usize,
    params: &Json,
    teacher: &[TeacherAnswer],
) -> Result<Round, DrillError> {
    let choices = strings(params, "choices")?;
    let situations = strings(params, "situations")?;
    if choices.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    let given: Vec<&TeacherAnswer> = teacher.iter().filter(|t| t.set == set.name).collect();
    for (i, t) in given.iter().enumerate() {
        if !situations.contains(&t.situation) {
            return Err(fail(&t.situation));
        }
        if let Some(bad) = [&t.answer]
            .into_iter()
            .chain(&t.also_right)
            .find(|c| !choices.contains(c))
        {
            return Err(fail(bad));
        }
        if t.also_right.contains(&t.answer) {
            return Err(DrillError::Duplicate(t.answer.clone()));
        }
        if given.iter().skip(i + 1).any(|o| o.situation == t.situation) {
            return Err(DrillError::Duplicate(t.situation.clone()));
        }
    }
    let mut asked: Vec<(String, String, Vec<String>)> = Vec::new();
    let mut waiting = Vec::new();
    for situation in situations {
        let row = set
            .rows
            .iter()
            .find(|r| r.situation == situation)
            .ok_or_else(|| fail(&situation))?;
        if let Some(t) = given.iter().find(|t| t.situation == situation) {
            let mut also_right = t.also_right.clone();
            // Öğretmen yazının cevabını onaylıyorsa yazının istisnası da sürer.
            if matches!(row.source, Source::Lesson { answer, .. } if answer == t.answer) {
                also_right.extend(row.also_right.iter().map(|c| (*c).to_owned()));
            }
            asked.push((situation, t.answer.clone(), also_right));
            continue;
        }
        match row.source {
            Source::Teacher => waiting.push(situation),
            Source::Lesson { answer, .. } => {
                if !choices.iter().any(|c| c == answer) {
                    return Err(fail(answer));
                }
                let also_right = row.also_right.iter().map(|c| (*c).to_owned()).collect();
                asked.push((situation, answer.to_owned(), also_right));
            }
        }
    }
    if asked.is_empty() {
        return Err(DrillError::EmptyParam("situations"));
    }
    let one_answer = asked
        .iter()
        .all(|a| asked.first().is_some_and(|f| f.1 == a.1));
    let pool = |also_right: &[String]| -> Vec<String> {
        let left = choices.iter().filter(|c| !also_right.contains(c));
        left.cloned().collect()
    };
    // Dağıtımdan önce: hata tohuma göre değişmez.
    if asked.iter().any(|a| pool(&a.2).len() < 2) {
        return Err(DrillError::TooFewOptions);
    }
    let mut questions = Vec::new();
    for (situation, answer, also_right) in deal(rng, &asked, count) {
        let pool = pool(&also_right);
        let (options, at) = some_options(rng, &answer, &pool);
        let spot = SPOTS.iter().find(|(name, _)| *name == situation);
        let mut shown = vec![set.name.to_owned(), situation];
        shown.extend(spot.map(|(_, line)| (*line).to_owned()));
        questions.push(VoiceQuestion::on_screen(
            "situation",
            shown,
            options,
            Reply::One(at),
        ));
    }
    Ok(Round {
        questions,
        waiting,
        one_answer,
    })
}
