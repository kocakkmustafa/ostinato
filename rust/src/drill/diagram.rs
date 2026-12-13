//! `diagram_match` `open_chord_names`: akor diyagramı → akor adı.

use super::{DrillError, Question};

/// `chords` açık akor adları (ör. Em, Am, D); soru başına biri sorulur,
/// seçenekler hepsidir (karışık sırada).
pub fn generate_open_chord_names(
    _chords: &[String],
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

    fn chords() -> Vec<String> {
        ["Em", "Am", "D"].iter().map(|c| (*c).to_string()).collect()
    }

    #[test]
    fn deterministic_and_shaped() {
        let a = generate_open_chord_names(&chords(), 4, 8).unwrap();
        assert_eq!(a, generate_open_chord_names(&chords(), 4, 8).unwrap());
        assert_eq!(a.len(), 8);
        for q in &a {
            check_shape(q);
            assert_eq!(q.options[q.answer], q.subject);
        }
    }

    #[test]
    fn statistics_do_not_reveal_answer() {
        let mut qs = Vec::new();
        for seed in 0..SEEDS {
            qs.extend(generate_open_chord_names(&chords(), seed, 1).unwrap());
        }
        check_stats(&qs);
    }

    #[test]
    fn bad_params() {
        assert!(generate_open_chord_names(&[], 1, 3).is_err());
        assert!(generate_open_chord_names(&["Em".to_string()], 1, 3).is_err());
        assert!(generate_open_chord_names(&["Em".to_string(), "Em".to_string()], 1, 3).is_err());
    }
}
