//! `triad_quality` + `display: roman_numeral` (azalmış üçlü).
//!
//! Kaynak: `content/v1/gtr/gtr-s3-m14-13.json:55-77` (qualities minor/diminished,
//! degrees ii/iii/vii, keys C/G/D). Derece→nitelik kuralı majör dizinin
//! diyatonik üçlüleri: I IV V majör; ii iii vi minör; vii azalmış. Dart
//! `chordQuality` (`lib/app/drill/drill_generator.dart:999`) bu görünümü
//! henüz desteklemez (`supportsDrill`, `:339-345`).

use super::{DrillError, Question};

/// `roman_numeral` görünümü: anahtar + derece gösterilir, nitelik sorulur.
pub fn triad_quality_roman(
    seed: u64,
    count: usize,
    qualities: &[&str],
    keys: &[&str],
    degrees: &[&str],
) -> Result<Vec<Question>, DrillError> {
    let _ = (seed, count, qualities, keys, degrees);
    Ok(Vec::new())
}

#[cfg(test)]
mod tests {
    use super::*;

    const Q: [&str; 2] = ["minor", "diminished"];
    const K: [&str; 3] = ["C", "G", "D"];
    const D: [&str; 3] = ["ii", "iii", "vii"];

    fn gen(seed: u64) -> Vec<Question> {
        triad_quality_roman(seed, 8, &Q, &K, &D).unwrap_or_default()
    }

    #[test]
    fn same_seed_same_questions() {
        assert_eq!(gen(5), gen(5));
        assert_eq!(gen(5).len(), 8);
        assert_ne!(gen(5), gen(6));
    }

    #[test]
    fn answer_is_diatonic_quality_and_unique_in_options() {
        for seed in 0..200 {
            for q in gen(seed) {
                assert!(q.is_valid(), "{q:?}");
                let deg = q.values.get(1).map(String::as_str).unwrap_or("");
                let want = if deg == "vii" { "diminished" } else { "minor" };
                assert_eq!(q.answer, want, "{q:?}");
                assert_eq!(q.options.len(), 2);
            }
        }
    }

    #[test]
    fn diminished_actually_appears() {
        let any = (0..50).flat_map(gen).any(|q| q.answer == "diminished");
        assert!(any);
    }

    #[test]
    fn answer_position_is_near_random() {
        let mut first = 0usize;
        let mut total = 0usize;
        for seed in 0..1200 {
            for q in gen(seed).into_iter().take(1) {
                total += 1;
                if q.options.first() == Some(&q.answer) {
                    first += 1;
                }
            }
        }
        assert_eq!(total, 1200);
        assert!((480..720).contains(&first), "ilk konum: {first}/{total}");
    }

    #[test]
    fn no_back_to_back_repeat_when_pool_allows() {
        for seed in 0..100 {
            let qs = gen(seed);
            for w in qs.windows(2) {
                if let [a, b] = w {
                    assert_ne!(a.values, b.values);
                }
            }
        }
    }

    #[test]
    fn rejects_bad_input() {
        assert_eq!(
            triad_quality_roman(1, 4, &Q, &[], &D),
            Err(DrillError::EmptyParam("keys"))
        );
        assert_eq!(
            triad_quality_roman(1, 4, &Q, &K, &[]),
            Err(DrillError::EmptyParam("degrees"))
        );
        assert_eq!(
            triad_quality_roman(1, 4, &["minor"], &K, &D),
            Err(DrillError::TooFewOptions)
        );
        assert_eq!(
            triad_quality_roman(1, 4, &Q, &K, &["IX"]),
            Err(DrillError::UnknownValue("IX".to_string()))
        );
        // Cevap (vii → diminished) niteliklerde yoksa üretilemez.
        assert_eq!(
            triad_quality_roman(1, 4, &["minor", "major"], &K, &["vii"]),
            Err(DrillError::UnknownValue("diminished".to_string()))
        );
    }
}
