//! Ses alıştırmalarının Dart kapısı (O2-158): `api` türleri ile
//! [`crate::drill::voice`] arasında çeviri. Kural burada yazılmaz.
use crate::api::{VoiceDrillQuestion, VoiceDrillReply, VoiceDrillTone, VoiceDrillVerdict};
use crate::drill::voice::{self, Reply, Round, Timbre, Tone};

fn build(drill_json: &str, seed: i64) -> Result<Round, String> {
    let json = crate::lesson::json::decode(drill_json.as_bytes()).map_err(|e| format!("{e:?}"))?;
    let drill = crate::lesson::v1::drill(Some(&json)).map_err(|e| format!("{e:?}"))?;
    let round = voice::round(&drill, seed.unsigned_abs()).map_err(|e| format!("{e:?}"))?;
    if round.questions.iter().all(voice::VoiceQuestion::is_valid) {
        Ok(round)
    } else {
        Err("a question of this round has no clear answer".to_owned())
    }
}

fn number(n: usize) -> i64 {
    i64::try_from(n).unwrap_or(i64::MAX)
}

fn tones(list: &[Tone]) -> Vec<VoiceDrillTone> {
    list.iter()
        .map(|t| VoiceDrillTone {
            at_ms: t.at_ms.into(),
            length_ms: t.length_ms.into(),
            cents: t.cents.into(),
            gain: t.gain.into(),
            voice_like: t.timbre == Timbre::VoiceLike,
        })
        .collect()
}

fn places(reply: &Reply) -> Vec<i64> {
    match reply {
        Reply::One(i) => vec![number(*i)],
        Reply::Every(v) | Reply::InOrder(v) => v.iter().map(|i| number(*i)).collect(),
    }
}

pub fn round(drill_json: &str, seed: i64) -> Result<Vec<VoiceDrillQuestion>, String> {
    let made = build(drill_json, seed)?;
    Ok(made
        .questions
        .into_iter()
        .map(|q| VoiceDrillQuestion {
            kind: q.kind.to_owned(),
            shown: q.shown,
            options: q.options,
            reply: match q.reply {
                Reply::One(_) => VoiceDrillReply::One,
                Reply::Every(_) => VoiceDrillReply::Every,
                Reply::InOrder(_) => VoiceDrillReply::InOrder,
            },
            sound: tones(&q.sound),
            option_sounds: q.option_sounds.iter().map(|s| tones(s)).collect(),
        })
        .collect())
}

pub fn verdict(
    drill_json: &str,
    seed: i64,
    min_correct: i64,
    given: &[Vec<i64>],
) -> Result<VoiceDrillVerdict, String> {
    let made = build(drill_json, seed)?;
    let min = usize::try_from(min_correct)
        .ok()
        .filter(|n| (1..=made.questions.len()).contains(n))
        .ok_or("min_correct must be between 1 and the number of questions")?;
    let replies: Vec<Reply> = made
        .questions
        .iter()
        .zip(given)
        .map(|(q, g)| {
            // Olmayan bir sıra numarası hiçbir seçeneğe denk gelmez: yanlıştır.
            let at: Vec<usize> = g
                .iter()
                .map(|i| usize::try_from(*i).unwrap_or(usize::MAX))
                .collect();
            match &q.reply {
                Reply::One(_) => match at.as_slice() {
                    [one] => Reply::One(*one),
                    _ => Reply::One(usize::MAX),
                },
                Reply::Every(_) => Reply::Every(at),
                Reply::InOrder(_) => Reply::InOrder(at),
            }
        })
        .collect();
    let v = made.verdict(&replies, min);
    Ok(VoiceDrillVerdict {
        correct: number(v.correct),
        passed: v.passed && given.len() == made.questions.len(),
        ask_again: v.ask_again.iter().map(|i| number(*i)).collect(),
        right: made.questions.iter().map(|q| places(&q.reply)).collect(),
    })
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;

    const DRILL: &str = include_str!("../../content/v1/voc/voc-s1-m01-01.json");

    fn block() -> String {
        // Bloğu ders dosyasından keser: `"drill": { ... }`.
        let from = DRILL.find("\"drill\":").unwrap() + 8;
        let text = &DRILL[from..];
        let mut depth = 0;
        for (i, c) in text.char_indices() {
            match c {
                '{' => depth += 1,
                '}' => {
                    depth -= 1;
                    if depth == 0 {
                        return text[..=i].trim().to_owned();
                    }
                }
                _ => {}
            }
        }
        String::new()
    }

    #[test]
    fn the_first_drill_can_be_passed_but_not_with_a_careless_answer() {
        for seed in 0..200 {
            let asked = round(&block(), seed).unwrap();
            assert_eq!(asked.len(), 8);
            let none = verdict(&block(), seed, 7, &[]).unwrap();
            assert!(!none.passed);
            let right = verdict(&block(), seed, 7, &none.right).unwrap();
            assert!(right.passed && right.correct == 8 && right.ask_again.is_empty());
            for option in ["sing_on", "pause_and_rest", "stop_for_today"] {
                let same: Vec<Vec<i64>> = asked
                    .iter()
                    .map(|q| {
                        let at = q.options.iter().position(|o| o == option);
                        vec![at.map_or(-1, number)]
                    })
                    .collect();
                assert!(!verdict(&block(), seed, 7, &same).unwrap().passed);
            }
        }
    }

    #[test]
    fn bad_input_is_an_error_not_a_pass() {
        assert!(round("{", 1).is_err());
        assert!(round(
            "{\"type\":\"symbol_match\",\"count\":3,\"params\":{\"set\":\"x\"}}",
            1
        )
        .is_err());
        assert!(verdict(&block(), 1, 0, &[]).is_err());
        assert!(verdict(&block(), 1, 9, &[]).is_err());
    }
}
