//! `diagram_match` + `set: open_string_by_ear` (O2-146): duyulan açık tel.
//!
//! Kaynak: `content/v1/gtr/gtr-s1-m01-13.json` (altı tel, ilk 5 soruda önce 6. tel) ve
//! `content/v1/gtr/gtr-s1-test.json` 5. bölüm (karşılaştırma teli yok). Dart
//! karşılığı `drill_generator.dart` `openString`; seçenek sırası `strings` sırasıdır.

use super::rng::SplitMix64;
use super::{DrillError, Question};

/// Standart akortta açık tellerin MIDI perdesi, 1. telden 6. tele.
const OPEN_MIDI: [i32; 6] = [64, 59, 55, 50, 45, 40];

/// Açık telin MIDI perdesi; tel 1–6 değilse yok.
pub fn open_string_midi(string: u8) -> Option<i32> {
    let index = usize::from(string).checked_sub(1)?;
    OPEN_MIDI.get(index).copied()
}

/// `reference` verilirse önce o tel duyulur ve `values` onu taşır; `aided`
/// verilirse yalnız ilk o kadar soruda.
pub fn open_string_by_ear(
    seed: u64,
    count: usize,
    strings: &[u8],
    reference: Option<u8>,
    aided: Option<usize>,
) -> Result<Vec<Question>, DrillError> {
    if strings.is_empty() {
        return Err(DrillError::EmptyParam("strings"));
    }
    if strings.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    if aided.is_some_and(|n| n == 0 || reference.is_none()) {
        return Err(DrillError::UnknownValue("aided".to_string()));
    }
    let mut seen: Vec<u8> = Vec::new();
    for &string in strings.iter().chain(reference.iter()) {
        if open_string_midi(string).is_none() {
            return Err(DrillError::UnknownValue(string.to_string()));
        }
    }
    for &string in strings {
        if seen.contains(&string) {
            return Err(DrillError::Duplicate(string.to_string()));
        }
        seen.push(string);
    }
    let options: Vec<String> = strings.iter().map(u8::to_string).collect();
    let mut rng = SplitMix64::new(seed);
    let mut out: Vec<Question> = Vec::new();
    while out.len() < count {
        // Aynı tel art arda sorulmaz.
        let last = out.last().map(|q| q.answer.as_str());
        let pool: Vec<&String> = options
            .iter()
            .filter(|o| Some(o.as_str()) != last)
            .collect();
        let answer = pool
            .get(rng.below(pool.len()))
            .map_or_else(String::new, |s| (*s).clone());
        let before = reference.filter(|_| aided.map_or(true, |n| out.len() < n));
        out.push(Question {
            kind: match before {
                Some(_) => "open_string_after",
                None => "open_string",
            },
            values: before.iter().map(u8::to_string).collect(),
            options: options.clone(),
            answer,
        });
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    const ALL: [u8; 6] = [6, 5, 4, 3, 2, 1];

    fn gen(seed: u64) -> Vec<Question> {
        open_string_by_ear(seed, 8, &ALL, Some(6), None).unwrap_or_default()
    }

    #[test]
    fn open_strings_are_standard_tuning() {
        let midis: Vec<Option<i32>> = ALL.iter().map(|&s| open_string_midi(s)).collect();
        assert_eq!(midis, [40, 45, 50, 55, 59, 64].map(Some));
        assert_eq!(open_string_midi(0), None);
        assert_eq!(open_string_midi(7), None);
    }

    #[test]
    fn same_seed_same_questions() {
        assert_eq!(gen(5), gen(5));
        assert_eq!(gen(5).len(), 8);
        assert_ne!(gen(5), gen(6));
    }

    #[test]
    fn options_keep_the_string_order_and_hold_the_answer() {
        for seed in 0..200 {
            for q in gen(seed) {
                assert!(q.is_valid(), "{q:?}");
                assert_eq!(q.kind, "open_string_after");
                assert_eq!(q.values, ["6"]);
                assert_eq!(q.options, ["6", "5", "4", "3", "2", "1"]);
            }
        }
    }

    #[test]
    fn every_string_is_asked_and_none_twice_in_a_row() {
        let mut asked: Vec<String> = Vec::new();
        for seed in 0..100 {
            let qs = gen(seed);
            for w in qs.windows(2) {
                if let [a, b] = w {
                    assert_ne!(a.answer, b.answer);
                }
            }
            asked.extend(qs.into_iter().map(|q| q.answer));
        }
        asked.sort();
        asked.dedup();
        assert_eq!(asked, ["1", "2", "3", "4", "5", "6"]);
    }

    #[test]
    fn without_a_reference_the_question_names_no_string() {
        let qs = open_string_by_ear(1, 6, &ALL, None, None).unwrap_or_default();
        assert_eq!(qs.len(), 6);
        assert!(qs
            .iter()
            .all(|q| q.kind == "open_string" && q.values.is_empty()));
    }

    #[test]
    fn the_reference_ends_after_the_aided_questions() {
        for seed in 0..100 {
            let qs = open_string_by_ear(seed, 8, &ALL, Some(6), Some(5)).unwrap_or_default();
            let kinds: Vec<&str> = qs.iter().map(|q| q.kind).collect();
            let expected = [vec!["open_string_after"; 5], vec!["open_string"; 3]].concat();
            assert_eq!(kinds, expected);
            assert!(qs
                .iter()
                .all(|q| q.values.is_empty() == (q.kind == "open_string")));
            assert!(qs.windows(2).all(|w| match w {
                [a, b] => a.answer != b.answer,
                _ => true,
            }));
        }
        for (reference, aided) in [(None, 5), (Some(6), 0)] {
            assert_eq!(
                open_string_by_ear(1, 8, &ALL, reference, Some(aided)),
                Err(DrillError::UnknownValue("aided".to_string()))
            );
        }
    }

    #[test]
    fn rejects_bad_input() {
        assert_eq!(
            open_string_by_ear(1, 4, &[], None, None),
            Err(DrillError::EmptyParam("strings"))
        );
        assert_eq!(
            open_string_by_ear(1, 4, &[6], None, None),
            Err(DrillError::TooFewOptions)
        );
        assert_eq!(
            open_string_by_ear(1, 4, &[6, 7], None, None),
            Err(DrillError::UnknownValue("7".to_string()))
        );
        assert_eq!(
            open_string_by_ear(1, 4, &[6, 5], Some(0), None),
            Err(DrillError::UnknownValue("0".to_string()))
        );
        assert_eq!(
            open_string_by_ear(1, 4, &[6, 5, 6], None, None),
            Err(DrillError::Duplicate("6".to_string()))
        );
    }
}
