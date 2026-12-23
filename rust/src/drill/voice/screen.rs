//! Ekrandan okunan sorular. Kaynak: her işlevin yazdığı dersin açıklaması.

use super::{
    balanced, between, deal, expect_text, fail, flag, ints, melody, pick, place, range,
    some_options, strings, Reply, Timbre, Tone, VoiceQuestion,
};
use crate::drill::rng::SplitMix64;
use crate::drill::DrillError;
use crate::lesson::json::Json;

type Asked = Result<Vec<VoiceQuestion>, DrillError>;

/// C4: ekranda derecelerle verilen örneklerin "do"su.
const DO: i32 = 60;
/// Aralık sorularının "do"su (F3): iki yöne bir oktavlık karşılaştırma çok pes ya da
/// çok tiz olmaz.
const LOW_DO: i32 = 53;
const NOTE_MS: u32 = 800;

/// Majör dizide derecenin do'ya uzaklığı (1 = 0, 8 = 12).
fn major(degree: i64) -> i32 {
    match degree {
        1 => 0,
        2 => 2,
        3 => 4,
        4 => 5,
        5 => 7,
        6 => 9,
        7 => 11,
        _ => 12,
    }
}

/// `voc-s2-m06-01`: aralığın sayısı ya da adım/atlama. "Count the degrees with
/// both ends included"; "A second is a step … a third or larger is a skip";
/// "An interval can go up or down". Dörtlü ve beşlide yalnız tam olanlar sorulur
/// ("fourths, fifths and octaves are called perfect").
pub(super) fn interval_numbers(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    let set = strings(p, "set")?;
    let show = strings(p, "show")?;
    if let Some(bad) = show.iter().find(|s| *s != "degrees" && *s != "audio") {
        return Err(fail(bad));
    }
    let sizes = |name: &str| -> Result<Vec<i64>, DrillError> {
        match name {
            "interval_number_2" | "step" => Ok(vec![1]),
            "interval_number_3" => Ok(vec![2]),
            "interval_number_4" => Ok(vec![3]),
            "interval_number_5" => Ok(vec![4]),
            "interval_number_8" => Ok(vec![7]),
            "skip" => Ok(vec![2, 3, 4, 7]),
            other => Err(fail(other)),
        }
    };
    for name in &set {
        sizes(name)?;
    }
    let is_number = |n: &String| n.starts_with("interval_number_");
    let shows = balanced(rng, &show, count);
    let mut out = Vec::new();
    for (name, shown_as) in deal(rng, &set, count).into_iter().zip(shows) {
        let pairs: Vec<(i64, i64)> = sizes(&name)?
            .into_iter()
            .flat_map(|size| (1..=8 - size).map(move |low| (low, low + size)))
            .filter(|(low, high)| {
                let semitones = major(*high) - major(*low);
                match high - low {
                    3 => semitones == 5,
                    4 => semitones == 7,
                    _ => true,
                }
            })
            .collect();
        let (low, high) = pick(rng, &pairs).ok_or(DrillError::BadRange)?;
        let (from, to) = if rng.below(2) == 0 {
            (low, high)
        } else {
            (high, low)
        };
        let options: Vec<String> = set
            .iter()
            .filter(|o| is_number(o) == is_number(&name))
            .cloned()
            .collect();
        if options.len() < 2 {
            return Err(DrillError::TooFewOptions);
        }
        let mut option_sounds = Vec::new();
        for option in &options {
            // "Listen to both": doğru seçenek sorulan iki notadır; ötekiler aynı notadan
            // aynı yöne, o sayının dersteki örneği kadar gider (do-re, do-mi, do-sol…;
            // do-fa `voc-s2-m06-05`'ten).
            let size = sizes(option)?.first().copied().unwrap_or(1);
            let start = LOW_DO + major(from);
            let end = if *option == name {
                LOW_DO + major(to)
            } else if to > from {
                start + major(1 + size)
            } else {
                start - major(1 + size)
            };
            option_sounds.push(melody(&[start, end], NOTE_MS));
        }
        let heard = shown_as == "audio";
        out.push(VoiceQuestion {
            kind: "interval_number",
            shown: if heard {
                Vec::new()
            } else {
                vec![from.to_string(), to.to_string()]
            },
            reply: Reply::One(place(&options, &name)),
            options,
            sound: if heard {
                melody(&[LOW_DO + major(from), LOW_DO + major(to)], NOTE_MS)
            } else {
                Vec::new()
            },
            option_sounds,
            dangerous: Vec::new(),
        });
    }
    Ok(out)
}

/// `voc-s3-m13-09`: derece sayısı → hece.
pub(super) fn degree_syllables(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    let degrees = ints(p, "degrees")?;
    let syllables = strings(p, "syllables")?;
    if degrees.len() != syllables.len() {
        return Err(DrillError::EmptyParam("syllables"));
    }
    if syllables.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    const NAMES: [&str; 7] = ["do", "re", "mi", "fa", "sol", "la", "ti"];
    for (degree, syllable) in degrees.iter().zip(&syllables) {
        let at = degree.checked_sub(1).and_then(|d| usize::try_from(d).ok());
        if at.and_then(|i| NAMES.get(i)) != Some(&syllable.as_str()) {
            return Err(fail(syllable));
        }
    }
    let pairs: Vec<(i64, String)> = degrees.into_iter().zip(syllables.clone()).collect();
    Ok(deal(rng, &pairs, count)
        .into_iter()
        .map(|(degree, syllable)| {
            let (options, at) = some_options(rng, &syllable, &syllables);
            VoiceQuestion::on_screen(
                "degree_syllable",
                vec![degree.to_string()],
                options,
                Reply::One(at),
            )
        })
        .collect())
}

/// Au clair de la lune, 16 ölçü, derece yazısı. 1. cümle `voc-s2-m09-10`'un
/// kendi dizisidir; 2 ve 4 onun aynısı, 3 aynı dersin açıklamasından yazıldı
/// ("repeats re four times, drops to the la below do, then walks down
/// re-do-ti-la to the sol below do"). Kayıt değil, nota bilgisi.
pub const AU_CLAIR: [&str; 16] = [
    "1-1-1-2",
    "3:h 2:h",
    "1-3-2-2",
    "1:w", //
    "1-1-1-2",
    "3:h 2:h",
    "1-3-2-2",
    "1:w", //
    "2-2-2-2",
    "6,:h 6,:h",
    "2-1-7,-6,",
    "5,:w", //
    "1-1-1-2",
    "3:h 2:h",
    "1-3-2-2",
    "1:w",
];
/// Aynı dersin temposu (♩=80): dörtlük 750 ms.
const QUARTER_MS: u32 = 750;

/// Derece yazısındaki ölçü → (do'ya uzaklık, dörtlük sayısı).
fn bar_notes(bar: &str) -> Result<Vec<(i32, u32)>, DrillError> {
    bar.split([' ', '-'])
        .map(|token| {
            let (name, value) = token.split_once(':').unwrap_or((token, "q"));
            let quarters = match value {
                "q" => 1,
                "h" => 2,
                "w" => 4,
                _ => return Err(fail(token)),
            };
            let (digit, drop) = match name.strip_suffix(',') {
                Some(low) => (low, 12),
                None => (name, 0),
            };
            let degree = digit.parse::<i64>().map_err(|_| fail(token))?;
            Ok((major(degree) - drop, quarters))
        })
        .collect()
}

/// `voc-s2-m09-10`: ezginin haritası. Cevaplar notalardan HESAPLANIR: cümle
/// uzun notada biter ("A phrase usually ends on a long note. That long note is
/// your breath point"), tekrar ve en pes yer notaların kendisidir.
pub(super) fn melody_map(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    expect_text(p, "melody", "au_clair_de_la_lune")?;
    let mut bars = Vec::new();
    for bar in AU_CLAIR {
        bars.push(bar_notes(bar)?);
    }
    if p.get("bars").and_then(Json::as_int) != i64::try_from(bars.len()).ok() {
        return Err(DrillError::EmptyParam("bars"));
    }
    let numbers = |v: Vec<usize>| -> Vec<String> { v.iter().map(usize::to_string).collect() };
    // Tam nota taşıyan ölçü cümlenin sonudur.
    let ends: Vec<usize> = bars
        .iter()
        .zip(1..)
        .filter(|(notes, _)| notes.iter().any(|n| n.1 == 4))
        .map(|(_, number)| number)
        .collect();
    let mut phrases: Vec<&[Vec<(i32, u32)>]> = Vec::new();
    let mut start = 0;
    for end in &ends {
        phrases.push(bars.get(start..*end).ok_or(DrillError::BadRange)?);
        start = *end;
    }
    let lowest = |phrase: &[Vec<(i32, u32)>]| phrase.iter().flatten().map(|n| n.0).min();
    let same: Vec<usize> = (1..)
        .zip(&phrases)
        .filter(|(_, phrase)| Some(*phrase) == phrases.first())
        .map(|(number, _)| number)
        .collect();
    let new = (1..=phrases.len())
        .find(|n| !same.contains(n))
        .ok_or(DrillError::BadRange)?;
    let low = (1..)
        .zip(&phrases)
        .min_by_key(|(_, phrase)| lowest(phrase))
        .map_or(0, |(number, _)| number);
    let join = |v: Vec<usize>| numbers(v).join(", ");

    let sound = {
        let mut at_ms = 0;
        let mut tones = Vec::new();
        for (semitones, quarters) in bars.iter().flatten() {
            let length_ms = quarters * QUARTER_MS;
            tones.push(Tone {
                at_ms,
                length_ms,
                cents: (DO + semitones) * 100,
                gain: 100,
                timbre: Timbre::Plain,
            });
            at_ms += length_ms;
        }
        tones
    };
    let mut out = Vec::new();
    for question in deal(rng, &strings(p, "questions")?, count) {
        let asked = 1 + rng.below(phrases.len());
        let end = ends.get(asked - 1).copied().unwrap_or(0);
        let whole: Vec<usize> = (1..=phrases.len()).collect();
        let (kind, about, options, answer) = match question.as_str() {
            "phrase_end" => (
                "map_phrase_end",
                Some(asked),
                numbers(ends.clone()),
                end.to_string(),
            ),
            "breath_point" => {
                // Cümlenin içinden iki ölçü ve başka bir cümlenin sonu.
                let first = end + 1 - phrases.get(asked - 1).map_or(1, |b| b.len());
                let mut inside: Vec<usize> = (first..end).collect();
                rng.shuffle(&mut inside);
                inside.truncate(2);
                let elsewhere: Vec<usize> = ends.iter().copied().filter(|e| *e != end).collect();
                inside.extend(pick(rng, &elsewhere));
                inside.push(end);
                (
                    "map_breath_point",
                    Some(asked),
                    numbers(inside),
                    end.to_string(),
                )
            }
            "repeated_phrases" => (
                "map_repeated_phrases",
                None,
                // Her seçenek bir cümleyi dışarıda bırakır.
                whole
                    .iter()
                    .rev()
                    .map(|out| join(whole.iter().copied().filter(|n| n != out).collect()))
                    .collect(),
                join(same.clone()),
            ),
            "new_phrase" => ("map_new_phrase", None, numbers(whole), new.to_string()),
            "lowest_phrase" => ("map_lowest_phrase", None, numbers(whole), low.to_string()),
            other => return Err(fail(other)),
        };
        let (options, at) = some_options(rng, &answer, &options);
        let mut shown = vec!["au_clair_de_la_lune".to_owned()];
        shown.extend(about.map(|n| n.to_string()));
        out.push(VoiceQuestion {
            kind,
            shown,
            reply: Reply::One(at),
            options,
            sound: sound.clone(),
            option_sounds: Vec::new(),
            dangerous: Vec::new(),
        });
    }
    Ok(out)
}

/// `voc-s4-m16-10`: "put the three lines in order, or name the chord in a given bar".
/// İlk soru sıralama, kalanlar ölçünün akoru.
pub(super) fn blues(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    expect_text(p, "form", "twelve_bar_blues")?;
    let lines = strings(p, "items")?;
    let chords: Vec<String> = lines
        .iter()
        .flat_map(|l| l.split_whitespace())
        .map(str::to_owned)
        .collect();
    if let Some(bad) = chords
        .iter()
        .find(|c| !["I", "IV", "V"].contains(&c.as_str()))
    {
        return Err(fail(bad));
    }
    if lines.len() != 3 || chords.len() != 12 {
        return Err(DrillError::EmptyParam("items"));
    }
    let names: Vec<String> = ["I", "IV", "V"].map(String::from).to_vec();
    let mut options = lines.clone();
    rng.shuffle(&mut options);
    if options == lines {
        options.rotate_left(1);
    }
    let order = Reply::InOrder(lines.iter().map(|l| place(&options, l)).collect());
    let mut out = vec![VoiceQuestion::on_screen(
        "blues_order",
        vec!["twelve_bar_blues".to_owned()],
        options,
        order,
    )];
    if flag(p, "askChordInBar")? {
        let bars: Vec<(usize, String)> = (1..).zip(chords).collect();
        for (bar, chord) in deal(rng, &bars, count - 1) {
            out.push(VoiceQuestion::on_screen(
                "blues_bar",
                vec![bar.to_string()],
                names.clone(),
                Reply::One(place(&names, &chord)),
            ));
        }
    }
    // Yalnız sıralama istenirse tek soru vardır.
    if out.len() == count {
        Ok(out)
    } else {
        Err(DrillError::EmptyParam("askChordInBar"))
    }
}

/// `voc-s3-m13-01`: "A short line in C major appears on the treble staff; tap
/// every do." Seçenekler notaların satırdaki yeridir. "Do appears twice in this
/// range": satırlarda alttaki, üstteki ve ikisi birden eşit sıklıkta bulunur.
pub(super) fn tap_degree(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    expect_text(p, "clef", "treble")?;
    expect_text(p, "key", "C")?;
    expect_text(p, "answerAs", "degree")?;
    if ints(p, "targets")? != [1] {
        return Err(DrillError::EmptyParam("targets"));
    }
    let (lo, hi) = range(p)?;
    const LETTERS: [(i32, &str); 7] = [
        (0, "C"),
        (2, "D"),
        (4, "E"),
        (5, "F"),
        (7, "G"),
        (9, "A"),
        (11, "B"),
    ];
    let (mut home, mut others) = (Vec::new(), Vec::new());
    for midi in lo..=hi {
        if let Some((pc, letter)) = LETTERS.iter().find(|l| l.0 == midi.rem_euclid(12)) {
            let name = format!("{letter}{}", midi.div_euclid(12) - 1);
            if *pc == 0 { &mut home } else { &mut others }.push(name);
        }
    }
    let (Some(first), Some(last)) = (home.first().cloned(), home.last().cloned()) else {
        return Err(DrillError::BadRange);
    };
    if others.len() < 4 {
        return Err(DrillError::BadRange);
    }
    let mut kinds = vec![vec![first.clone()]];
    if first != last {
        kinds.extend([vec![last.clone()], vec![first, last]]);
    }
    let mut out = Vec::new();
    for dos in balanced(rng, &kinds, count) {
        // Dört ile altı nota arası kısa bir satır; do'dan başka nota tekrarlanmaz.
        let length = usize::try_from(between(rng, 4, 6)?).map_err(|_| DrillError::BadRange)?;
        let mut line = deal(rng, &others, others.len());
        line.truncate(length - dos.len());
        for name in dos {
            let at = rng.below(line.len() + 1);
            line.insert(at.min(line.len()), name);
        }
        let targets = (0..)
            .zip(&line)
            .filter(|(_, name)| home.contains(name))
            .map(|(at, _)| at)
            .collect();
        out.push(VoiceQuestion::on_screen(
            "tap_every_do",
            line.clone(),
            (1..=line.len()).map(|n| n.to_string()).collect(),
            Reply::Every(targets),
        ));
    }
    Ok(out)
}
