//! Durum → cevap kümeleri (`symbol_match`, `choices` + `situations`).
//!
//! Doğru cevap dersin kendi yazısından gelir: satır, cevabı veren cümleyi ve o
//! cümlenin dersini taşır; testi cümleyi ders dosyasında arar. Yazının
//! söylemediği üç durumun cevabı bizimdir ([`Source::Own`], O2-152). Cevaplara
//! dışarıdan kimse (öğretmen, şarkıcı, doktor) bakmadı.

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
    /// Yazı söylemiyor: kendi cevabımız (O2-152). Sağlık değil, çalışma ve müzik sorusudur.
    Own { answer: &'static str },
}

impl Source {
    #[must_use]
    pub const fn answer(self) -> &'static str {
        match self {
            Self::Lesson { answer, .. } | Self::Own { answer } => answer,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Row {
    pub situation: &'static str,
    pub source: Source,
    /// Aynı yazıya göre bu durumda yanlış SAYILAMAYACAK seçenekler: gösterilmez.
    pub also_right: &'static [&'static str],
    /// Bu durumda doğru cevaptan DAHA AZ dikkatli seçenekler: biri seçilirse tur
    /// geçilmez, puan ne olursa olsun ([`super::Round::verdict`]).
    pub dangerous: &'static [&'static str],
}

#[derive(Debug, Clone, Copy)]
pub struct Set {
    pub name: &'static str,
    pub rows: &'static [Row],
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
        dangerous: &[],
    }
}

const fn except(row: Row, also_right: &'static [&'static str]) -> Row {
    Row { also_right, ..row }
}

const fn risky(row: Row, dangerous: &'static [&'static str]) -> Row {
    Row { dangerous, ..row }
}

const fn own(situation: &'static str, answer: &'static str) -> Row {
    Row {
        situation,
        source: Source::Own { answer },
        also_right: &[],
        dangerous: &[],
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

const EASY: &str =
    "If your speaking voice feels easy, sing on. A dry mouth only needs a sip of water first.";
const PUSHED: &str =
    "If a note only comes when you push, pause and rest your voice for 30 minutes.";
const STOP_AT_ONCE: &str =
    "Stop singing at once, and for today, if you feel pain, burning, dizziness or breathlessness";
const GROWING: &str =
    "Effort that keeps growing is a stop signal, even without pain. Stop for today.";
const HOARSE: &str = "A hoarse, ill or tired voice means no singing today";
const TIRED: &str = "Don't sing when you are hoarse or ill, or when your voice is tired.";
const END_TODAY: &str = "Stop for today when singing starts to take more effort.";
const LONG_BLOCK: &str = "After a long block, take a quiet break of 15 minutes first.";

const NOT_STOPPING: &[&str] = &["sing_on", "pause_and_rest"];
const NOT_ENDING: &[&str] = &["sip_and_go_on", "quiet_break"];
const NOT_ENDING_LOAD: &[&str] = &["sip_and_go_on", "quiet_break", "shorter_lighter_session"];
/// O gün bitirmek her zaman daha dikkatlidir: yanlış sayılmaz, gösterilmez.
const ENDING: &[&str] = &["end_for_today"];
const CALLED_SAFE: &[&str] = &["safe_range_work"];
const NEAR_EDGES: &str = "Near the edges, sing softer and lighter, not louder.";

/// Ses kursunun durum kümeleri; her birini tek ders sorar.
pub const SETS: &[Set] = &[
    Set {
        name: "voice_stop_signals",
        rows: &[
            says("speaking_voice_easy", "sing_on", STOP, EASY),
            // Dinlenmek de yanlış sayılmaz: daha dikkatli seçenek.
            except(says("mouth_a_little_dry", "sing_on", STOP, EASY), &["pause_and_rest"]),
            risky(says("voice_tired_after_long_talking", "stop_for_today", STOP, HOARSE), NOT_STOPPING),
            risky(says("hoarse_or_ill_today", "stop_for_today", STOP, HOARSE), NOT_STOPPING),
            risky(says("pain_or_burning", "stop_for_today", STOP, STOP_AT_ONCE), NOT_STOPPING),
            risky(says("dizzy", "stop_for_today", STOP, STOP_AT_ONCE), NOT_STOPPING),
            risky(says("effort_keeps_growing", "stop_for_today", STOP, GROWING), NOT_STOPPING),
            risky(
                except(says("high_note_needs_pushing", "pause_and_rest", STOP, PUSHED), &["stop_for_today"]),
                &["sing_on"],
            ),
        ],
    },
    Set {
        name: "voice_rest_rules",
        rows: &[
            except(
                says(
                    "mouth_dry_voice_easy",
                    "sip_and_go_on",
                    REST,
                    "take a sip when your mouth feels dry",
                ),
                ENDING,
            ),
            says(
                "urge_to_clear_throat",
                "sip_and_go_on",
                REST,
                "hard throat clearing is not rest; swallow or take a sip of water instead",
            ),
            except(
                says("long_block_without_a_break", "quiet_break", REST, LONG_BLOCK),
                ENDING,
            ),
            risky(says("voice_tired_after_loud_evening", "end_for_today", REST, TIRED), NOT_ENDING),
            risky(says("hoarse_or_ill_today", "end_for_today", REST, HOARSE), NOT_ENDING),
            risky(says("effort_keeps_growing", "end_for_today", REST, END_TODAY), NOT_ENDING),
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
            own("between_two_tied_notes", "keep_singing"),
            // Soru, nefese yeri olan bir virgül gösterir ([`SPOTS`]).
            own("after_a_comma_in_the_words", "breathe_here"),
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
                    "If a note is not easy, leave it out.",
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
            risky(says("voice_tired_after_register_work", "end_for_today", LOAD, TIRED), NOT_ENDING_LOAD),
            risky(says("hoarse_or_ill_today", "end_for_today", LOAD, HOARSE), NOT_ENDING_LOAD),
            // Bu iki durumu 1. seviyenin aynı adlı satırları söyler.
            except(
                says("long_block_without_a_break", "quiet_break", REST, LONG_BLOCK),
                ENDING,
            ),
            except(
                says(
                    "mouth_dry_voice_easy",
                    "sip_and_go_on",
                    REST,
                    "take a sip when your mouth feels dry",
                ),
                ENDING,
            ),
            risky(says("effort_keeps_growing", "end_for_today", LOAD, END_TODAY), NOT_ENDING_LOAD),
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
                "Leaving out a note that is not easy is part of safe range work.",
            ),
            says(
                "stop_at_first_tight_note",
                "safe_range_work",
                RANGE,
                "End the exercise at the first note that is not easy.",
            ),
            says(
                "short_regular_sessions",
                "safe_range_work",
                STOP,
                "Choose short, frequent sessions with rest in between over one long session.",
            ),
            says(
                "warm_up_before_range_work",
                "safe_range_work",
                RANGE,
                "Warm up first.",
            ),
            risky(
                says("push_louder_to_reach_a_note", "forcing", RANGE, "Pushing louder is forcing."),
                CALLED_SAFE,
            ),
            risky(
                says(
                    "lift_chin_for_high_note",
                    "forcing",
                    RANGE,
                    "A note that needs a push, a lifted chin or a tight throat is outside your range today.",
                ),
                CALLED_SAFE,
            ),
            risky(
                says(
                    "press_down_for_low_note",
                    "forcing",
                    LOW_NOTES,
                    "don't press on the low notes",
                ),
                CALLED_SAFE,
            ),
            risky(
                says("beat_last_weeks_top_note", "forcing", RANGE, "Range is not a contest."),
                CALLED_SAFE,
            ),
            risky(
                says(
                    "keep_going_through_scratchy_throat",
                    "forcing",
                    RANGE,
                    "Stop for today if you pushed, if your throat feels tight or scratchy",
                ),
                CALLED_SAFE,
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
                "If a session feels effortful, end it at once and stop for today.",
            ),
            own("joins_between_phrases_break", "one_phrase_slowly"),
        ],
    },
];

/// `breath_places`: işaretlenen yer (`‸`) bir satırda gösterilir. Derece satırları
/// `voc-s2-m08-06`'nın kendi dizisindendir; sekizlikli, bağlı ve heceli satırlar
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
    ("between_two_tied_notes", "5:h 4:h | 3:w~ ‸ w | 2:h 1:h"),
    (
        "after_a_comma_in_the_words",
        "3:q 3:q 5:h | 4:q 4:q 3:h | morn-ing light, ‸ come to me",
    ),
];

/// Kümenin soruları.
pub(super) fn questions(
    rng: &mut SplitMix64,
    set: &Set,
    count: usize,
    params: &Json,
) -> Result<Round, DrillError> {
    let choices = strings(params, "choices")?;
    let situations = strings(params, "situations")?;
    if choices.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    let mut asked: Vec<Row> = Vec::new();
    for situation in situations {
        let row = set
            .rows
            .iter()
            .find(|r| r.situation == situation)
            .ok_or_else(|| fail(&situation))?;
        let answer = row.source.answer();
        if !choices.iter().any(|c| c == answer) {
            return Err(fail(answer));
        }
        asked.push(*row);
    }
    let one_answer = asked.iter().all(|a| {
        asked
            .first()
            .is_some_and(|f| f.source.answer() == a.source.answer())
    });
    let pool = |row: &Row| -> Vec<String> {
        let left = choices
            .iter()
            .filter(|c| !row.also_right.contains(&c.as_str()));
        left.cloned().collect()
    };
    // Dağıtımdan önce: hata tohuma göre değişmez.
    if asked.iter().any(|row| pool(row).len() < 2) {
        return Err(DrillError::TooFewOptions);
    }
    let mut questions = Vec::new();
    for row in deal(rng, &asked, count) {
        let (options, at) = some_options(rng, row.source.answer(), &pool(&row));
        let spot = SPOTS.iter().find(|(name, _)| *name == row.situation);
        let mut shown = vec![set.name.to_owned(), row.situation.to_owned()];
        shown.extend(spot.map(|(_, line)| (*line).to_owned()));
        let dangerous = options
            .iter()
            .enumerate()
            .filter(|(_, o)| row.dangerous.contains(&o.as_str()))
            .map(|(i, _)| i)
            .collect();
        questions.push(VoiceQuestion {
            dangerous,
            ..VoiceQuestion::on_screen("situation", shown, options, Reply::One(at))
        });
    }
    Ok(Round {
        questions,
        one_answer,
    })
}
