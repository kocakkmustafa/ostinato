//! Kalan altı dersin ekran soruları (O2-143). Saf: tohum girdidir.
#![forbid(unsafe_code)]

/// Tek soru. Türe göre `values`: basış (`022000`), ton + derece, bölüm, tel
/// numarası, doğru sıra, MIDI numarası ya da işaret.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LessonDrillQuestion {
    pub kind: String,
    pub values: Vec<String>,
    pub options: Vec<String>,
    /// `options` içindeki yeri.
    pub answer: i64,
}

/// `set` kümesinden `count` soru; parametreler `drill/lesson_sets.rs`.
///
/// # Errors
/// Bu parametrelerle soru kurulamıyor; ileti yalnız geliştirici içindir.
pub fn lesson_drill(
    set: String,
    pool: Vec<String>,
    keys: Vec<String>,
    count: i64,
    seed: i64,
) -> Result<Vec<LessonDrillQuestion>, String> {
    let pool: Vec<&str> = pool.iter().map(String::as_str).collect();
    let keys: Vec<&str> = keys.iter().map(String::as_str).collect();
    let count = usize::try_from(count).unwrap_or(0);
    // Tohum yalnız bit deseni: eksi sayı da geçerlidir.
    let seed = u64::from_ne_bytes(seed.to_ne_bytes());
    let questions = crate::drill::lesson_sets::lesson_questions(&set, &pool, &keys, count, seed)
        .map_err(|_| format!("{set}: no questions"))?;
    Ok(questions
        .into_iter()
        .map(|q| LessonDrillQuestion {
            answer: q
                .options
                .iter()
                .position(|o| *o == q.answer)
                .map_or(-1, |i| i as i64),
            kind: q.kind.to_owned(),
            values: q.values,
            options: q.options,
        })
        .collect())
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;

    fn chords(count: i64, seed: i64) -> Result<Vec<LessonDrillQuestion>, String> {
        let pool = ["Em", "Am", "D"].map(str::to_owned).to_vec();
        lesson_drill("open_chord_names".to_owned(), pool, vec![], count, seed)
    }

    #[test]
    fn the_answer_is_a_place_in_the_options() {
        for seed in [i64::MIN, -1, 0, 7, i64::MAX] {
            let qs = chords(8, seed).unwrap();
            assert_eq!(qs.len(), 8);
            for q in qs {
                let shown = match q.options[usize::try_from(q.answer).unwrap()].as_str() {
                    "Em" => "022000",
                    "Am" => "x02210",
                    _ => "xx0232",
                };
                assert_eq!(q.values, [shown]);
            }
        }
    }

    #[test]
    fn a_count_outside_the_range_is_an_error() {
        for count in [i64::MIN, -1, 0, 65, i64::MAX] {
            assert_eq!(
                chords(count, 1).unwrap_err(),
                "open_chord_names: no questions"
            );
        }
    }
}
