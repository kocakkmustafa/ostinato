//! `diagram_match` `open_chord_names`.
//!
//! Kaynak: `content/v1/gtr/gtr-s1-m04-12.json:56-66` (`diagram: chord`,
//! `chords: [Em, Am, D]`): şemada gösterilen akorun adı sorulur; cevap
//! gösterilen akorun kendisidir, seçenekler içeriğin akor listesidir.
//! Dart karşılığı yok (`_supportedSets`, `drill_generator.dart:314-325`).

use super::{generate_distinct, shuffled_options, DrillError, Question};

pub fn open_chord_names(
    seed: u64,
    count: usize,
    chords: &[&str],
) -> Result<Vec<Question>, DrillError> {
    if chords.is_empty() {
        return Err(DrillError::EmptyParam("chords"));
    }
    for (i, c) in chords.iter().enumerate() {
        if chords.iter().take(i).any(|p| p == c) {
            return Err(DrillError::Duplicate((*c).to_string()));
        }
    }
    if chords.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    generate_distinct(seed, count, |rng| {
        let chord = chords.get(rng.below(chords.len())).copied().unwrap_or("");
        let others: Vec<String> = chords.iter().map(|c| (*c).to_string()).collect();
        Ok(Question {
            kind: "open_chord_names",
            values: vec![chord.to_string()],
            options: shuffled_options(rng, chord, &others),
            answer: chord.to_string(),
        })
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    const C: [&str; 3] = ["Em", "Am", "D"];

    fn gen(seed: u64) -> Vec<Question> {
        open_chord_names(seed, 8, &C).unwrap_or_default()
    }

    #[test]
    fn deterministic_and_valid() {
        assert_eq!(gen(9), gen(9));
        assert_eq!(gen(9).len(), 8);
        for seed in 0..200 {
            for q in gen(seed) {
                assert!(q.is_valid(), "{q:?}");
                assert_eq!(q.values, vec![q.answer.clone()]);
                let mut opts = q.options.clone();
                opts.sort();
                assert_eq!(opts, vec!["Am", "D", "Em"]);
            }
        }
    }

    #[test]
    fn answer_position_and_chord_are_near_random() {
        let mut pos = [0usize; 3];
        let mut chord = [0usize; 3];
        for seed in 0..1500 {
            for q in gen(seed).into_iter().take(1) {
                if let Some(i) = q.options.iter().position(|o| *o == q.answer) {
                    if let Some(p) = pos.get_mut(i) {
                        *p += 1;
                    }
                }
                if let Some(i) = C.iter().position(|c| *c == q.answer) {
                    if let Some(p) = chord.get_mut(i) {
                        *p += 1;
                    }
                }
            }
        }
        for n in pos.into_iter().chain(chord) {
            assert!((400..600).contains(&n), "dağılım: {n}/1500");
        }
    }

    #[test]
    fn rejects_bad_input() {
        assert_eq!(
            open_chord_names(1, 4, &[]),
            Err(DrillError::EmptyParam("chords"))
        );
        assert_eq!(
            open_chord_names(1, 4, &["Em"]),
            Err(DrillError::TooFewOptions)
        );
        assert_eq!(
            open_chord_names(1, 4, &["Em", "Em"]),
            Err(DrillError::Duplicate("Em".to_string()))
        );
    }
}
