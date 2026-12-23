//! `diagram_match` `open_chord_names`.
//!
//! Kaynak: `content/v1/gtr/gtr-s1-m04-12.json` (`diagram: chord`,
//! `chords: [Em, Am, D]`): şemada gösterilen akorun adı sorulur; seçenekler
//! içeriğin akor listesidir. Basışlar dersin açıklamasındaki noktalardır.

use super::rng::SplitMix64;
use super::{checked, draw, shuffled_options, DrillError, Question, Row};

/// Basış, 6. telden 1. tele: `x` çalınmaz, `0` açık, rakam perde.
fn voicing(chord: &str) -> Result<&'static str, DrillError> {
    match chord {
        "Em" => Ok("022000"),
        "Am" => Ok("x02210"),
        "D" => Ok("xx0232"),
        other => Err(DrillError::UnknownValue(other.to_string())),
    }
}

/// `values` yalnız basışı taşır; akorun adı ekrana cevap olarak gider.
pub fn open_chord_names(
    seed: u64,
    count: usize,
    chords: &[&str],
) -> Result<Vec<Question>, DrillError> {
    let all = checked("chords", chords)?;
    let mut rows: Vec<Row> = Vec::new();
    for c in &all {
        rows.push((vec![voicing(c)?.to_string()], c.clone()));
    }
    let mut rng = SplitMix64::new(seed);
    Ok(draw(&mut rng, count, &rows)?
        .into_iter()
        .map(|(values, answer)| Question {
            kind: "open_chord_names",
            values,
            options: shuffled_options(&mut rng, &answer, &all),
            answer,
        })
        .collect())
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
                let shown = voicing(&q.answer).unwrap_or_default();
                assert_eq!(q.values, vec![shown.to_string()]);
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
        assert_eq!(
            open_chord_names(1, 4, &["Em", "H"]),
            Err(DrillError::UnknownValue("H".to_string()))
        );
    }
}
