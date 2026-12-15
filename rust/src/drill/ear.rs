//! Kulak dersleri.
//!
//! - `ear-s1-m02-08` (`content/v1/ear/ear-s1-m02-08.json`, drill
//!   `pitch_direction`, `notes: 2`, `minSemitones: 1`, aralık C3-C5): iki nota,
//!   hangisi yüksek. Dart: `drill_generator.dart:885-929`. Seçenekler sabit
//!   `higher`/`lower`: iki kısa sözcük, uzunluk cevabı belli etmez.
//!   (Emirdeki "4 nota" içerikte yok; içerik `notes: 2`.)
//! - `ear-s1-m03-07` (`content/v1/ear/ear-s1-m03-07.json`, `symbol_match`
//!   `bar_line`/`double_bar_line`/`time_signature_4_4`): Dart `barSymbol`,
//!   `drill_generator.dart:1372-1409`, adlar `:512-514`.
//!   Ritim karşılaştırması (`tempo_compare`) bu derste yok; yapılmadı.

use super::{DrillError, Question};

/// Nota adı (`C3`, `F#4`, `Bb2`) → MIDI (C4 = 60).
pub fn note_to_midi(name: &str) -> Result<i32, DrillError> {
    let _ = name;
    Err(DrillError::UnknownValue(String::new()))
}

pub fn pitch_direction_pair(
    seed: u64,
    count: usize,
    low: &str,
    high: &str,
    min_semitones: u32,
) -> Result<Vec<Question>, DrillError> {
    let _ = (seed, count, low, high, min_semitones);
    Ok(Vec::new())
}

pub fn bar_symbols(seed: u64, count: usize, set: &[&str]) -> Result<Vec<Question>, DrillError> {
    let _ = (seed, count, set);
    Ok(Vec::new())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn note_parsing() {
        assert_eq!(note_to_midi("C4"), Ok(60));
        assert_eq!(note_to_midi("C3"), Ok(48));
        assert_eq!(note_to_midi("C5"), Ok(72));
        assert_eq!(note_to_midi("F#4"), Ok(66));
        assert_eq!(note_to_midi("Bb2"), Ok(46));
        assert!(note_to_midi("H4").is_err());
        assert!(note_to_midi("C").is_err());
        assert!(note_to_midi("").is_err());
    }

    fn pairs(seed: u64) -> Vec<Question> {
        pitch_direction_pair(seed, 12, "C3", "C5", 1).unwrap_or_default()
    }

    #[test]
    fn pitch_pair_is_deterministic_and_correct() {
        assert_eq!(pairs(3), pairs(3));
        assert_eq!(pairs(3).len(), 12);
        for seed in 0..300 {
            for q in pairs(seed) {
                assert!(q.is_valid(), "{q:?}");
                assert_eq!(q.options, vec!["higher", "lower"]);
                let m: Vec<i32> = q.values.iter().filter_map(|v| v.parse().ok()).collect();
                assert_eq!(m.len(), 2);
                if let [a, b] = m[..] {
                    assert!((48..=72).contains(&a) && (48..=72).contains(&b));
                    assert!((a - b).abs() >= 1);
                    let want = if b > a { "higher" } else { "lower" };
                    assert_eq!(q.answer, want);
                }
            }
        }
    }

    #[test]
    fn pitch_pair_answer_is_balanced() {
        let mut higher = 0usize;
        let mut total = 0usize;
        for seed in 0..1200 {
            for q in pairs(seed).into_iter().take(1) {
                total += 1;
                if q.answer == "higher" {
                    higher += 1;
                }
            }
        }
        assert_eq!(total, 1200);
        assert!((480..720).contains(&higher), "higher: {higher}/{total}");
    }

    #[test]
    fn pitch_pair_respects_min_semitones_and_rejects_bad() {
        for seed in 0..100 {
            for q in pitch_direction_pair(seed, 6, "C4", "G4", 5).unwrap_or_default() {
                let m: Vec<i32> = q.values.iter().filter_map(|v| v.parse().ok()).collect();
                if let [a, b] = m[..] {
                    assert!((a - b).abs() >= 5);
                }
            }
        }
        assert_eq!(
            pitch_direction_pair(1, 2, "C5", "C3", 1),
            Err(DrillError::BadRange)
        );
        assert_eq!(
            pitch_direction_pair(1, 2, "C4", "D4", 5),
            Err(DrillError::BadRange)
        );
        assert!(pitch_direction_pair(1, 2, "X4", "C5", 1).is_err());
    }

    const BARS: [&str; 3] = ["bar_line", "double_bar_line", "time_signature_4_4"];

    fn bars(seed: u64) -> Vec<Question> {
        bar_symbols(seed, 8, &BARS).unwrap_or_default()
    }

    #[test]
    fn bar_symbols_deterministic_valid() {
        assert_eq!(bars(4), bars(4));
        assert_eq!(bars(4).len(), 8);
        for seed in 0..200 {
            for q in bars(seed) {
                assert!(q.is_valid(), "{q:?}");
                assert_eq!(q.values, vec![q.answer.clone()]);
                let mut o = q.options.clone();
                o.sort();
                assert_eq!(o, vec!["bar_line", "double_bar_line", "time_signature_4_4"]);
            }
        }
    }

    #[test]
    fn bar_symbols_do_not_leak_answer_by_position_or_length() {
        let mut pos = [0usize; 3];
        let mut longest = 0usize;
        let mut total = 0usize;
        for seed in 0..1500 {
            for q in bars(seed).into_iter().take(1) {
                total += 1;
                if let Some(i) = q.options.iter().position(|o| *o == q.answer) {
                    if let Some(p) = pos.get_mut(i) {
                        *p += 1;
                    }
                }
                let max = q.options.iter().map(String::len).max().unwrap_or(0);
                if q.answer.len() == max {
                    longest += 1;
                }
            }
        }
        assert_eq!(total, 1500);
        for n in pos {
            assert!((400..600).contains(&n), "konum: {n}/1500");
        }
        // En uzun seçenek cevap olma sıklığı ~1/3 (rastgeleye yakın).
        assert!((400..600).contains(&longest), "en uzun: {longest}/1500");
    }

    #[test]
    fn beats_in_bar_uses_fixed_pool_with_answer_4() {
        let qs = bar_symbols(2, 6, &["beats_in_bar_4_4"]).unwrap_or_default();
        assert_eq!(qs.len(), 6);
        for q in qs {
            assert!(q.is_valid());
            assert_eq!(q.answer, "4");
            let mut o = q.options.clone();
            o.sort();
            assert_eq!(o, vec!["2", "3", "4", "6"]);
        }
    }

    #[test]
    fn bar_symbols_reject_bad_input() {
        assert_eq!(bar_symbols(1, 4, &[]), Err(DrillError::EmptyParam("set")));
        assert_eq!(
            bar_symbols(1, 4, &["bar_line", "nope"]),
            Err(DrillError::UnknownValue("nope".to_string()))
        );
        assert_eq!(
            bar_symbols(1, 4, &["bar_line"]),
            Err(DrillError::TooFewOptions)
        );
    }
}
