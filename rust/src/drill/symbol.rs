//! `symbol_match` metin kümeleri: durum → seçenek eşlemesi.

use super::{DrillError, Question};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SymbolSet {
    PegTurnPitch,
    TabOrNoteName,
    TempoWords,
    StrumArrowsToNames,
    ChordSymbolSuffix,
}

impl SymbolSet {
    pub fn parse(_name: &str) -> Result<Self, DrillError> {
        Err(DrillError::NotImplemented)
    }
}

/// `count` soru üretir. `choices` seçenek havuzu, `situations` sorulacak durumlar.
pub fn generate_symbol_match(
    _set: SymbolSet,
    _choices: &[String],
    _situations: &[String],
    _seed: u64,
    _count: usize,
) -> Result<Vec<Question>, DrillError> {
    Err(DrillError::NotImplemented)
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::expect_used, clippy::indexing_slicing)]
mod tests {
    use super::super::testkit::*;
    use super::*;

    fn s(xs: &[&str]) -> Vec<String> {
        xs.iter().map(|x| (*x).to_string()).collect()
    }

    fn cases() -> Vec<(&'static str, Vec<String>, Vec<String>)> {
        vec![
            (
                "peg_turn_pitch",
                s(&["string_tighter_pitch_up", "string_looser_pitch_down"]),
                s(&[
                    "wind_string_onto_post",
                    "unwind_string_from_post",
                    "pitch_too_low",
                    "pitch_too_high",
                    "string_goes_slack",
                    "string_pulls_tight",
                ]),
            ),
            (
                "tab_or_note_name",
                s(&["tab_number", "note_name"]),
                s(&[
                    "three_on_the_lowest_line",
                    "e_in_the_staff",
                    "zero_on_a_string_line",
                    "g_named_in_a_song_sheet",
                    "two_on_the_fifth_line",
                    "a_in_the_chord_text",
                ]),
            ),
            (
                "tempo_words",
                s(&["largo", "adagio", "andante", "moderato", "allegro"]),
                s(&[
                    "very_slow",
                    "slow",
                    "walking_pace",
                    "medium",
                    "fast",
                    "slowest_of_the_five",
                    "fastest_of_the_five",
                ]),
            ),
            (
                "strum_arrows_to_names",
                s(&["all_down", "down_up_eighths", "d_du_udu"]),
                s(&[
                    "four_down_arrows",
                    "one_down_arrow_per_beat",
                    "eight_alternating_arrows",
                    "down_up_arrows_each_beat",
                    "arrows_with_two_gaps",
                    "d_du_udu_arrows",
                ]),
            ),
            (
                "chord_symbol_suffix",
                s(&["suspended", "dominant_seventh", "added_ninth"]),
                s(&["d_sus4", "a_sus2", "e7", "a7", "c_add9", "g_add9"]),
            ),
        ]
    }

    fn gen(set: &str, ch: &[String], si: &[String], seed: u64, n: usize) -> Vec<Question> {
        generate_symbol_match(SymbolSet::parse(set).unwrap(), ch, si, seed, n).unwrap()
    }

    #[test]
    fn same_seed_same_questions() {
        for (set, ch, si) in cases() {
            assert_eq!(gen(set, &ch, &si, 5, 8), gen(set, &ch, &si, 5, 8), "{set}");
        }
    }

    #[test]
    fn different_seeds_differ() {
        for (set, ch, si) in cases() {
            assert_ne!(gen(set, &ch, &si, 1, 8), gen(set, &ch, &si, 2, 8), "{set}");
        }
    }

    #[test]
    fn count_respected_and_shape_ok() {
        for (set, ch, si) in cases() {
            let qs = gen(set, &ch, &si, 3, 8);
            assert_eq!(qs.len(), 8);
            for q in &qs {
                check_shape(q);
                assert!(si.contains(&q.subject));
            }
        }
    }

    #[test]
    fn correct_answer_matches_table() {
        let ch = s(&["largo", "adagio", "andante", "moderato", "allegro"]);
        let si = s(&["very_slow", "walking_pace", "fastest_of_the_five"]);
        for q in gen("tempo_words", &ch, &si, 11, 30) {
            let want = match q.subject.as_str() {
                "very_slow" => "largo",
                "walking_pace" => "andante",
                _ => "allegro",
            };
            assert_eq!(q.options[q.answer], want);
        }
    }

    #[test]
    fn every_table_entry_is_valid_and_single() {
        // Her durum tek bir doğru seçeneğe bağlanır; seçenekler içinde bulunur.
        for (set, ch, si) in cases() {
            for q in gen(set, &ch, &si, 77, 200) {
                let hits = q
                    .options
                    .iter()
                    .filter(|o| **o == q.options[q.answer])
                    .count();
                assert_eq!(hits, 1, "{set}");
                assert!(ch.contains(&q.options[q.answer]), "{set}");
            }
        }
    }

    #[test]
    fn statistics_do_not_reveal_answer() {
        for (set, ch, si) in cases() {
            let mut qs = Vec::new();
            for seed in 0..SEEDS {
                qs.extend(gen(set, &ch, &si, seed, 1));
            }
            check_stats(&qs);
        }
    }

    #[test]
    fn bad_params_are_errors_not_panics() {
        assert!(SymbolSet::parse("nope").is_err());
        let ch = s(&["largo", "largo"]);
        let si = s(&["very_slow"]);
        assert!(generate_symbol_match(SymbolSet::TempoWords, &ch, &si, 1, 3).is_err());
        assert!(
            generate_symbol_match(SymbolSet::TempoWords, &s(&["largo", "adagio"]), &[], 1, 3)
                .is_err()
        );
        assert!(generate_symbol_match(
            SymbolSet::TempoWords,
            &s(&["largo", "adagio"]),
            &s(&["bilinmeyen"]),
            1,
            3
        )
        .is_err());
        // Doğru cevap havuzda yoksa hata.
        assert!(generate_symbol_match(
            SymbolSet::TempoWords,
            &s(&["largo", "adagio"]),
            &s(&["fast"]),
            1,
            3
        )
        .is_err());
    }
}
