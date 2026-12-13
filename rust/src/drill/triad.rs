//! `triad_quality` (`display: roman_numeral`): romen rakamı → üçlü niteliği.

use super::{DrillError, Question};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TriadParams {
    /// `major` / `minor` / `diminished`.
    pub qualities: Vec<String>,
    /// Küçük harfli derece adları: `ii`, `iii`, `vii` …
    pub degrees: Vec<String>,
    pub keys: Vec<String>,
}

pub fn generate_triad_quality(
    _params: &TriadParams,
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

    fn params() -> TriadParams {
        TriadParams {
            qualities: s(&["minor", "diminished"]),
            degrees: s(&["ii", "iii", "vii"]),
            keys: s(&["C", "G", "D"]),
        }
    }

    #[test]
    fn deterministic_and_shaped() {
        let a = generate_triad_quality(&params(), 8, 8).unwrap();
        assert_eq!(a, generate_triad_quality(&params(), 8, 8).unwrap());
        assert_eq!(a.len(), 8);
        for q in &a {
            check_shape(q);
            assert!(q.context.is_some());
        }
    }

    #[test]
    fn diminished_only_on_seventh_degree() {
        for q in generate_triad_quality(&params(), 21, 300).unwrap() {
            let dim = q.options[q.answer] == "diminished";
            assert_eq!(dim, q.subject.starts_with("vii"), "{q:?}");
        }
    }

    #[test]
    fn roman_numeral_display_case() {
        // Niteliğe göre yazım: küçük harf (minor), küçük + ° (diminished).
        let subjects: Vec<String> = generate_triad_quality(&params(), 3, 300)
            .unwrap()
            .into_iter()
            .map(|q| q.subject)
            .collect();
        assert!(subjects.iter().any(|x| x == "ii"));
        assert!(subjects.iter().any(|x| x == "vii\u{b0}"));
    }

    #[test]
    fn statistics_do_not_reveal_answer() {
        let mut qs = Vec::new();
        for seed in 0..SEEDS {
            qs.extend(generate_triad_quality(&params(), seed, 1).unwrap());
        }
        check_stats(&qs);
    }

    #[test]
    fn bad_params() {
        let mut p = params();
        p.degrees = s(&["xx"]);
        assert!(generate_triad_quality(&p, 1, 3).is_err());
        let mut p = params();
        p.qualities = s(&["minor"]);
        assert!(generate_triad_quality(&p, 1, 3).is_err());
        let mut p = params();
        p.keys = vec![];
        assert!(generate_triad_quality(&p, 1, 3).is_err());
        // Cevap niteliği seçeneklerde yoksa hata (vii → diminished).
        let mut p = params();
        p.qualities = s(&["major", "minor"]);
        assert!(generate_triad_quality(&p, 1, 3).is_err());
    }
}
