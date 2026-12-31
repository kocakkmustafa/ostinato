//! Pratik nota yargısının köprü çevirisi (O2-145): Dart'tan gelen iş
//! `judge::note` türlerine, cevap geri çevrilir.

use crate::api::{NoteJudgeAnswer, NoteJudgeInput, NoteJudgeKind, NoteJudgeMark, NoteJudgeReason};
use crate::judge::note::{judge_note, JudgeConfig, NoteJudgeRequest};
use crate::practice::{EventKind, HearingReason, PracticeMark};

/// `api::judge_practice_note`.
///
/// # Errors
/// Yargının reddettiği girdi: açıklayıcı ileti.
pub fn judge(input: &NoteJudgeInput) -> Result<NoteJudgeAnswer, String> {
    let answer = judge_note(&NoteJudgeRequest {
        samples: &input.samples,
        sample_rate: input.sample_rate,
        kind: match input.kind {
            NoteJudgeKind::Pitch => EventKind::Pitch,
            NoteJudgeKind::Onset => EventKind::Onset,
            NoteJudgeKind::Degree => EventKind::Degree,
        },
        expected_midi: input.expected_midi,
        expected_index: input.expected_index,
        search_from: input.search_from,
        search_to: input.search_to,
        analysis_ms: input.analysis_ms,
        room_floor_db: input.room_floor_db,
        playback: input.playback,
        incomplete: input.incomplete,
        config: JudgeConfig {
            skip_after_onset_ms: input.skip_after_onset_ms,
            min_analysis_ms: input.min_analysis_ms,
            clip_peak: input.clip_peak,
            ..JudgeConfig::default()
        },
        note_starts: input.note_starts.as_deref(),
    })
    .map_err(|_| "bad note request")?;
    Ok(NoteJudgeAnswer {
        mark: match answer.mark {
            PracticeMark::Correct => NoteJudgeMark::Correct,
            PracticeMark::DifferentNote => NoteJudgeMark::DifferentNote,
            // Yargı "bekliyor" vermez; verse bile kuşku "duyulamadı"dır.
            PracticeMark::CouldNotHear | PracticeMark::Pending => NoteJudgeMark::CouldNotHear,
        },
        reason: answer.reason.map(|r| match r {
            HearingReason::NoAttack => NoteJudgeReason::NoAttack,
            HearingReason::TooQuiet => NoteJudgeReason::TooQuiet,
            HearingReason::TooLoud => NoteJudgeReason::TooLoud,
            // Yargı "atlandı" vermez.
            HearingReason::Unclear | HearingReason::Skipped => NoteJudgeReason::Unclear,
            HearingReason::AppPlayback => NoteJudgeReason::AppPlayback,
        }),
        attack_index: answer.attack_index,
        observed_midi: answer.observed_midi,
        cents_from_expected: answer.cents_from_expected,
    })
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;
    use crate::api::judge_practice_note;

    const RATE: i64 = 16_000;

    /// 0,3 s sessizlik, sonra `midi` notasında sönen altı kısmi ses.
    fn string(midi: i64, amp: f64) -> Vec<f64> {
        let hz = 440.0 * 2f64.powf((midi - 69) as f64 / 12.0);
        (0..14_400i64)
            .map(|i| {
                let t = (i - 4_800) as f64 / RATE as f64;
                if t < 0.0 {
                    return 0.0;
                }
                (1..=6)
                    .map(|k| {
                        let k = f64::from(k);
                        amp / k * (-1.5 * t).exp() * (std::f64::consts::TAU * hz * k * t).sin()
                    })
                    .sum()
            })
            .collect()
    }

    fn input(samples: Vec<f64>) -> NoteJudgeInput {
        NoteJudgeInput {
            samples,
            sample_rate: RATE,
            kind: NoteJudgeKind::Pitch,
            expected_midi: Some(52),
            expected_index: 4_800,
            search_from: 2_240,
            search_to: 8_960,
            analysis_ms: 320,
            room_floor_db: Some(-60.0),
            playback: false,
            incomplete: false,
            skip_after_onset_ms: 80,
            min_analysis_ms: 120,
            clip_peak: 0.98,
            note_starts: None,
        }
    }

    #[test]
    fn right_and_different_notes_cross_the_bridge() {
        let right = judge_practice_note(input(string(52, 0.25))).unwrap();
        assert_eq!(right.mark, NoteJudgeMark::Correct);
        assert_eq!((right.reason, right.observed_midi), (None, Some(52)));
        assert!(right.cents_from_expected.unwrap().abs() < 5.0);
        assert!((right.attack_index.unwrap() - 4_800).abs() < 800);
        let other = judge_practice_note(input(string(54, 0.25))).unwrap();
        assert_eq!(other.mark, NoteJudgeMark::DifferentNote);
        assert_eq!(other.observed_midi, Some(54));
    }

    #[test]
    fn every_reason_crosses_the_bridge() {
        let reason = |i: NoteJudgeInput| {
            let a = judge_practice_note(i).unwrap();
            assert_eq!(a.mark, NoteJudgeMark::CouldNotHear);
            a.reason.unwrap()
        };
        let ok = || input(string(52, 0.25));
        assert_eq!(reason(input(vec![0.0; 14_400])), NoteJudgeReason::NoAttack);
        assert_eq!(
            reason(NoteJudgeInput {
                playback: true,
                ..ok()
            }),
            NoteJudgeReason::AppPlayback
        );
        assert_eq!(
            reason(NoteJudgeInput {
                incomplete: true,
                ..ok()
            }),
            NoteJudgeReason::Unclear
        );
        assert_eq!(
            reason(NoteJudgeInput {
                kind: NoteJudgeKind::Degree,
                ..ok()
            }),
            NoteJudgeReason::Unclear
        );
        let quiet = NoteJudgeInput {
            room_floor_db: Some(0.0),
            ..ok()
        };
        assert_eq!(reason(quiet.clone()), NoteJudgeReason::TooQuiet);
        // Aynı ses, en küçük tepe sınırıyla: tepe denetimi önce gelir.
        assert_eq!(
            reason(NoteJudgeInput {
                clip_peak: 0.0,
                note_starts: None,
                ..quiet
            }),
            NoteJudgeReason::TooLoud
        );
    }

    #[test]
    fn a_rhythm_note_needs_only_an_attack() {
        let a = judge_practice_note(NoteJudgeInput {
            kind: NoteJudgeKind::Onset,
            expected_midi: None,
            ..input(string(54, 0.25))
        })
        .unwrap();
        assert_eq!((a.mark, a.observed_midi), (NoteJudgeMark::Correct, None));
    }

    #[test]
    fn the_config_values_are_read() {
        // 0,6 s'lik kayıtta 80 ms + 2000 ms inceleme yeri yoktur: saldırı sayılmaz.
        let a = judge_practice_note(NoteJudgeInput {
            min_analysis_ms: 2_000,
            analysis_ms: 2_000,
            ..input(string(52, 0.25))
        })
        .unwrap();
        assert_eq!(a.reason, Some(NoteJudgeReason::NoAttack));
        let b = judge_practice_note(NoteJudgeInput {
            skip_after_onset_ms: 2_000,
            ..input(string(52, 0.25))
        })
        .unwrap();
        assert_eq!(b.reason, Some(NoteJudgeReason::NoAttack));
    }

    #[test]
    fn a_refused_request_is_a_message() {
        let bad = NoteJudgeInput {
            sample_rate: 0,
            ..input(string(52, 0.25))
        };
        assert_eq!(judge_practice_note(bad).unwrap_err(), "bad note request");
    }
}
