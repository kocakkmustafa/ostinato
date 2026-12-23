//! O2-143: kalan altı dersin soruları. Uygulama bunları köprüden
//! (`api::drill`) alır; Dart'ta ikinci bir üretici yoktur.
//!
//! | küme | ders | kaynak |
//! |---|---|---|
//! | `open_chord_names` | gtr-s1-m04-12 | `chord_diagram.rs` |
//! | `roman_triads` | gtr-s3-m14-13 | `triad.rs` |
//! | `guitar_parts_strings` | gtr-s1-m01-01 | `parts`, `strings` |
//! | `ordering` | gtr-s1-m01-09 | `items` doğru sıradadır |
//! | `open_string_by_ear` | gtr-s1-test, 5. bölüm | standart akort |
//! | `chart_symbols` | gtr-s2-m07-08 | `set` listesi |

use super::chord_diagram::open_chord_names;
use super::rng::SplitMix64;
use super::triad::triad_quality_roman;
use super::{checked, draw, shuffled_options, DrillError, Question, Row};

/// Açık tellerin MIDI numarası, 6. telden 1. tele (E2 A2 D3 G3 B3 E4).
const OPEN_STRINGS: [&str; 6] = ["40", "45", "50", "55", "59", "64"];

/// Bir oturumda istenebilecek en çok soru.
const MAX_COUNT: usize = 64;

/// `pool` sorulan öğelerdir; `keys` yalnız iki kümede dolar: `roman_triads`
/// (tonlar) ve `guitar_parts_strings` (açık teller, 6'dan 1'e).
///
/// # Errors
/// Tanınmayan küme ya da bu kümeyle soru kurulamayan parametre.
pub fn lesson_questions(
    set: &str,
    pool: &[&str],
    keys: &[&str],
    count: usize,
    seed: u64,
) -> Result<Vec<Question>, DrillError> {
    if count == 0 || count > MAX_COUNT {
        return Err(DrillError::BadRange);
    }
    match set {
        "open_chord_names" => open_chord_names(seed, count, pool),
        "roman_triads" => triad_quality_roman(seed, count, keys, pool),
        "guitar_parts_strings" => guitar_parts_strings(seed, count, pool, keys),
        "ordering" => ordering(seed, count, pool),
        "open_string_by_ear" => open_string_by_ear(seed, count),
        "chart_symbols" => chart_symbols(seed, count, pool),
        other => Err(DrillError::UnknownValue(other.to_string())),
    }
}

/// Yarısı "adı verilen bölüme dokun", yarısı "tel numarası → açık sesi".
/// Bölüm seçenekleri şemadaki yerlerdir: sıraları karışmaz.
fn guitar_parts_strings(
    seed: u64,
    count: usize,
    parts: &[&str],
    strings: &[&str],
) -> Result<Vec<Question>, DrillError> {
    let parts = checked("parts", parts)?;
    let strings = checked("strings", strings)?;
    let mut rng = SplitMix64::new(seed);
    let by_string = count / 2;
    let part_rows: Vec<Row> = parts.iter().map(|p| (vec![p.clone()], p.clone())).collect();
    let string_rows: Vec<Row> = strings
        .iter()
        .enumerate()
        .map(|(i, note)| (vec![(strings.len() - i).to_string()], note.clone()))
        .collect();
    let mut out: Vec<Question> = draw(&mut rng, count - by_string, &part_rows)?
        .into_iter()
        .map(|(values, answer)| Question {
            kind: "guitar_part",
            values,
            options: parts.clone(),
            answer,
        })
        .collect();
    for (values, answer) in draw(&mut rng, by_string, &string_rows)? {
        out.push(Question {
            kind: "string_note",
            values,
            options: shuffled_options(&mut rng, &answer, &strings),
            answer,
        });
    }
    rng.shuffle(&mut out);
    Ok(out)
}

/// Tek soru: `values` doğru sıra, `options` ekrandaki karışık sıra. Karışık
/// sıra doğru sıranın kendisi olamaz: yukarıdan aşağıya dokunmak geçirmez.
fn ordering(seed: u64, count: usize, items: &[&str]) -> Result<Vec<Question>, DrillError> {
    let values = checked("items", items)?;
    if count != values.len() {
        return Err(DrillError::BadRange);
    }
    let mut rng = SplitMix64::new(seed);
    let mut options = values.clone();
    for _ in 0..8 {
        rng.shuffle(&mut options);
        if options != values {
            break;
        }
    }
    if options == values {
        options.rotate_left(1);
    }
    let answer = values.first().cloned().unwrap_or_default();
    Ok(vec![Question {
        kind: "ordering",
        values,
        options,
        answer,
    }])
}

/// `values` çalınan sesin MIDI numarası; seçenekler 6. telden 1. tele.
fn open_string_by_ear(seed: u64, count: usize) -> Result<Vec<Question>, DrillError> {
    let options: Vec<String> = (1..=OPEN_STRINGS.len())
        .rev()
        .map(|n| n.to_string())
        .collect();
    let rows: Vec<Row> = OPEN_STRINGS
        .iter()
        .zip(&options)
        .map(|(midi, number)| (vec![(*midi).to_string()], number.clone()))
        .collect();
    Ok(draw(&mut SplitMix64::new(seed), count, &rows)?
        .into_iter()
        .map(|(values, answer)| Question {
            kind: "open_string",
            values,
            options: options.clone(),
            answer,
        })
        .collect())
}

/// Çizelgede vurgulanan işaretin adı.
fn chart_symbols(seed: u64, count: usize, signs: &[&str]) -> Result<Vec<Question>, DrillError> {
    let signs = checked("set", signs)?;
    let mut rng = SplitMix64::new(seed);
    let rows: Vec<Row> = signs.iter().map(|s| (vec![s.clone()], s.clone())).collect();
    Ok(draw(&mut rng, count, &rows)?
        .into_iter()
        .map(|(values, answer)| Question {
            kind: "chart_symbol",
            values,
            options: shuffled_options(&mut rng, &answer, &signs),
            answer,
        })
        .collect())
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;
    use std::collections::{HashMap, HashSet};

    const PARTS: [&str; 7] = [
        "headstock",
        "tuning_peg",
        "nut",
        "neck",
        "fret_wire",
        "body",
        "bridge",
    ];
    const STRINGS: [&str; 6] = ["E2", "A2", "D3", "G3", "B3", "E4"];
    const CARE: [&str; 5] = [
        "wipe_strings",
        "loosen_strings_for_travel",
        "case",
        "humidity",
        "check_tuning",
    ];
    const SIGNS: [&str; 5] = [
        "repeat_start",
        "repeat_end",
        "first_ending",
        "second_ending",
        "double_bar_line",
    ];

    /// Altı dersin kümesi, havuzu, tonu, soru sayısı ve geçme sayısı.
    type Lesson = (
        &'static str,
        &'static [&'static str],
        &'static [&'static str],
        usize,
        usize,
    );
    const LESSONS: [Lesson; 6] = [
        ("open_chord_names", &["Em", "Am", "D"], &[], 8, 7),
        (
            "roman_triads",
            &["ii", "iii", "vii"],
            &["C", "G", "D"],
            8,
            7,
        ),
        ("guitar_parts_strings", &PARTS, &STRINGS, 8, 7),
        ("ordering", &CARE, &[], 5, 4),
        ("open_string_by_ear", &[], &[], 6, 5),
        ("chart_symbols", &SIGNS, &[], 4, 4),
    ];

    fn ask(l: &Lesson, seed: u64) -> Vec<Question> {
        lesson_questions(l.0, l.1, l.2, l.3, seed).unwrap()
    }

    #[test]
    fn every_lesson_gives_valid_questions_and_replays_its_seed() {
        for l in &LESSONS {
            let mut different = false;
            for seed in 0..300 {
                let qs = ask(l, seed);
                assert_eq!(qs.len(), if l.0 == "ordering" { 1 } else { l.3 });
                assert!(qs.iter().all(|q| q.is_valid() && q.options.len() >= 3));
                assert_eq!(qs, ask(l, seed));
                different |= qs != ask(l, seed + 1);
            }
            assert!(different, "{}", l.0);
        }
    }

    #[test]
    fn no_question_twice_in_a_row() {
        for l in &LESSONS {
            for seed in 0..300 {
                for w in ask(l, seed).windows(2) {
                    assert!((w[0].kind, &w[0].values) != (w[1].kind, &w[1].values));
                }
            }
        }
    }

    /// Sorulara bakmadan, hep aynı cevabı ya da iki ya da üç cevabı sırayla
    /// vermek geçirmez. Kalıplar burada tek tek denenir, `best_pattern` değil.
    #[test]
    fn answers_in_a_fixed_pattern_never_pass() {
        for l in LESSONS.iter().filter(|l| l.0 != "ordering") {
            for seed in 0..500 {
                let answers: Vec<String> = ask(l, seed).into_iter().map(|q| q.answer).collect();
                let known: HashSet<&String> = answers.iter().collect();
                for a in &known {
                    for b in &known {
                        for c in &known {
                            for pattern in [vec![a, b], vec![a, b, c]] {
                                let hit = answers
                                    .iter()
                                    .zip(pattern.iter().cycle())
                                    .filter(|(x, y)| x == **y)
                                    .count();
                                assert!(hit < l.4, "{} {seed}: {answers:?}", l.0);
                            }
                        }
                    }
                }
            }
        }
    }

    /// İki cevaplı üçlülerde önceden yazılmış 256 cevap dizisinin en iyisi de
    /// kümelerin onda birinden azını geçer (yazı tura %3,5).
    #[test]
    fn no_blind_answer_sheet_passes_the_triads_often() {
        let sets: Vec<Vec<bool>> = (0..2000)
            .map(|seed| {
                ask(&LESSONS[1], seed)
                    .iter()
                    .map(|q| q.answer == "minor")
                    .collect()
            })
            .collect();
        let best = (0..256_u32)
            .map(|sheet| {
                sets.iter()
                    .filter(|s| (0..8).filter(|i| s[*i] == (sheet >> i & 1 == 1)).count() >= 7)
                    .count()
            })
            .max()
            .unwrap();
        assert!(best < 200, "{best} / 2000");
        println!("best blind sheet: {best} / 2000");
        let split: HashSet<usize> = sets
            .iter()
            .map(|s| s.iter().filter(|m| **m).count())
            .collect();
        assert_eq!(split, HashSet::from([2, 3, 4, 5, 6]));
    }

    /// Her cevap sorulur; hiçbiri ötekilerin iki katından sık değildir
    /// (üçlülerde minörün iki derecesi, eksiğin bir derecesi vardır).
    #[test]
    fn every_answer_gets_its_turn() {
        for (l, kinds) in LESSONS.iter().zip([3, 2, 13, 0, 6, 5]) {
            if l.0 == "ordering" {
                continue;
            }
            let mut seen: HashMap<(&str, String), usize> = HashMap::new();
            for seed in 0..2000 {
                for q in ask(l, seed) {
                    *seen.entry((q.kind, q.answer)).or_default() += 1;
                }
            }
            assert_eq!(seen.len(), kinds, "{}", l.0);
            let (least, most) = (seen.values().min(), seen.values().max());
            assert!(most.unwrap() <= &(least.unwrap() * 2), "{seen:?}");
        }
    }

    #[test]
    fn parts_and_strings_are_half_and_half() {
        for seed in 0..200 {
            let qs = ask(&LESSONS[2], seed);
            let (parts, strings): (Vec<_>, Vec<_>) =
                qs.iter().partition(|q| q.kind == "guitar_part");
            assert_eq!((parts.len(), strings.len()), (4, 4));
            for q in &parts {
                assert_eq!(q.options, PARTS);
                assert_eq!(q.values.concat(), q.answer);
            }
            for q in &strings {
                let number: usize = q.values[0].parse().unwrap();
                assert_eq!(q.answer, STRINGS[6 - number]);
                assert_eq!(q.options.iter().collect::<HashSet<_>>().len(), 6);
            }
            let asked: HashSet<_> = qs.iter().map(|q| &q.values).collect();
            assert_eq!(asked.len(), 8, "her biri bir kez");
        }
    }

    #[test]
    fn ordering_never_starts_solved() {
        let mut first = HashSet::new();
        for seed in 0..2000 {
            let q = ask(&LESSONS[3], seed).remove(0);
            assert_eq!(q.values, CARE);
            let kept = q.options.iter().zip(CARE).filter(|(a, b)| *a == b).count();
            assert!(kept < 4, "{seed}: {kept}");
            first.insert(q.options[0].clone());
        }
        assert_eq!(first.len(), 5);
        // İki adımda karışık sıra doğru sırayla aynı çıkınca döndürülür.
        for seed in 0..20 {
            let q = lesson_questions("ordering", &["a", "b"], &[], 2, seed).unwrap();
            assert_eq!(q[0].options, ["b", "a"]);
        }
    }

    #[test]
    fn a_heard_string_is_the_open_string_of_the_answer() {
        let mut heard = HashSet::new();
        for seed in 0..200 {
            for q in ask(&LESSONS[4], seed) {
                let number: usize = q.answer.parse().unwrap();
                let midi = ["64", "59", "55", "50", "45", "40"][number - 1];
                assert_eq!(q.values, [midi]);
                assert_eq!(q.options, ["6", "5", "4", "3", "2", "1"]);
                heard.insert(number);
            }
        }
        assert_eq!(heard.len(), 6);
    }

    #[test]
    fn chart_asks_four_different_signs() {
        let mut asked = HashSet::new();
        for seed in 0..200 {
            let qs = ask(&LESSONS[5], seed);
            let signs: HashSet<_> = qs.into_iter().map(|q| q.answer).collect();
            assert_eq!(signs.len(), 4);
            asked.extend(signs);
        }
        assert_eq!(asked.len(), 5);
    }

    #[test]
    fn rejects_what_it_cannot_ask() {
        let e = |set, pool: &[&str], keys: &[&str], n| lesson_questions(set, pool, keys, n, 1);
        assert_eq!(e("ordering", &CARE, &[], 0), Err(DrillError::BadRange));
        assert_eq!(e("ordering", &CARE, &[], 65), Err(DrillError::BadRange));
        assert_eq!(e("ordering", &CARE, &[], 4), Err(DrillError::BadRange));
        assert_eq!(
            e("ordering", &[], &[], 5),
            Err(DrillError::EmptyParam("items"))
        );
        assert_eq!(
            e("guitar_parts_strings", &[], &STRINGS, 8),
            Err(DrillError::EmptyParam("parts"))
        );
        assert_eq!(
            e("guitar_parts_strings", &PARTS, &[], 8),
            Err(DrillError::EmptyParam("strings"))
        );
        assert_eq!(
            e("chart_symbols", &["repeat_end"], &[], 4),
            Err(DrillError::TooFewOptions)
        );
        // Hep aynı ya da hep dönüşümlü cevap isteyen havuz sorulmaz.
        assert_eq!(
            e("roman_triads", &["ii", "iii"], &["C", "G"], 8),
            Err(DrillError::TooFewOptions)
        );
        assert_eq!(
            e("open_chord_names", &["Em", "D"], &[], 8),
            Err(DrillError::TooFewOptions)
        );
        assert_eq!(
            e("nope", &CARE, &[], 5),
            Err(DrillError::UnknownValue("nope".to_string()))
        );
    }
}
