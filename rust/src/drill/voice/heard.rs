//! Duyulan sorular. Sınırlar dersin `params` alanından, adım üst sınırı (oktav)
//! ve en kısık ses (55) Dart üretecinden (`drill_generator.dart`, `pitchDirection`,
//! `volume`) gelir. Kısık notanın üst sınırı (80) burada seçildi: fark duyulsun diye.

use super::{
    balanced, between, deal, fail, flag, int, melody, pick, place, range, strings, Reply, Timbre,
    Tone, VoiceQuestion,
};
use crate::drill::ear::note_to_midi;
use crate::drill::rng::SplitMix64;
use crate::drill::DrillError;
use crate::lesson::json::Json;

type Asked = Result<Vec<VoiceQuestion>, DrillError>;

const NOTE_MS: u32 = 800;
const OCTAVE: i32 = 12;

/// "the first rounds use wider gaps" (`voc-s1-m02-01`, `voc-s1-m02-05`): ilk
/// üçte birde fark, izin verilen aralığın üst yarısından gelir.
fn gap(
    rng: &mut SplitMix64,
    question: usize,
    count: usize,
    min: i32,
    max: i32,
) -> Result<i32, DrillError> {
    let low = if question * 3 < count {
        min + (max - min + 1) / 2
    } else {
        min
    };
    between(rng, low, max)
}

/// `voc-s1-m02-01` (iki nota: "choose the higher one", birinci mi ikinci mi) ve `voc-s2-m09-05` (üç nota: biçim).
pub(super) fn pitch_direction(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    let (lo, hi) = range(p)?;
    let min = int(p, "minSemitones")?;
    let max = OCTAVE.min(hi - lo);
    if min < 1 || min > max {
        return Err(DrillError::BadRange);
    }
    let vary = flag(p, "varyVolume")?;
    let mut moves = vec![1, -1];
    if flag(p, "allowSame")? {
        moves.push(0);
    }
    match int(p, "notes")? {
        2 => {
            // Yüksek sesli nota kimi zaman pestir, kimi zaman tizdir, kimi zaman eşittir.
            let louder: &[i32] = if vary { &[1, -1, 0] } else { &[0] };
            let cases: Vec<(i32, i32)> = moves
                .iter()
                .flat_map(|m| louder.iter().map(move |l| (*m, *l)))
                .collect();
            let options: Vec<String> = [(-1, "first_note"), (1, "second_note"), (0, "same")]
                .iter()
                .filter(|(m, _)| moves.contains(m))
                .map(|(_, name)| (*name).to_owned())
                .collect();
            let mut out = Vec::new();
            for (i, (direction, louder)) in balanced(rng, &cases, count).into_iter().enumerate() {
                let step = direction * gap(rng, i, count, min, max)?;
                let first = between(rng, lo - step.min(0), hi - step.max(0))?;
                let mut sound = melody(&[first, first + step], NOTE_MS);
                let quiet = u32::try_from(between(rng, 55, 80)?).unwrap_or(55);
                for (tone, is) in sound.iter_mut().zip([-1, 1]) {
                    if louder != 0 && louder != is {
                        tone.gain = quiet;
                    }
                }
                let answer = match direction {
                    1 => "second_note",
                    -1 => "first_note",
                    _ => "same",
                };
                out.push(VoiceQuestion {
                    kind: "higher_note",
                    shown: Vec::new(),
                    reply: Reply::One(place(&options, answer)),
                    options: options.clone(),
                    sound,
                    option_sounds: Vec::new(),
                    dangerous: Vec::new(),
                });
            }
            Ok(out)
        }
        3 => {
            let word = |m: i32| match m {
                1 => "up",
                -1 => "down",
                _ => "same",
            };
            let name = |(a, b): (i32, i32)| format!("{}-{}", word(a), word(b));
            let shapes: Vec<(i32, i32)> = moves
                .iter()
                .flat_map(|a| moves.iter().map(move |b| (*a, *b)))
                .collect();
            // İki adım aynı yöne gidince de aralıkta kalınır.
            let max = max.min((hi - lo) / 2);
            if min > max {
                return Err(DrillError::BadRange);
            }
            let mut out = Vec::new();
            for shape in deal(rng, &shapes, count) {
                let first_step = shape.0 * between(rng, min, max)?;
                let second_step = shape.1 * between(rng, min, max)?;
                let total = first_step + second_step;
                let first = between(
                    rng,
                    lo - first_step.min(total).min(0),
                    hi - first_step.max(total).max(0),
                )?;
                let pool: Vec<String> = shapes.iter().copied().map(name).collect();
                let (options, at) = super::some_options(rng, &name(shape), &pool);
                out.push(VoiceQuestion {
                    kind: "pitch_contour",
                    shown: Vec::new(),
                    options,
                    reply: Reply::One(at),
                    sound: melody(&[first, first + first_step, first + total], NOTE_MS),
                    option_sounds: Vec::new(),
                    dangerous: Vec::new(),
                });
            }
            Ok(out)
        }
        _ => Err(DrillError::EmptyParam("notes")),
    }
}

/// `voc-s1-m02-05`: "Some pairs use a voice-like tone, some a plain tone";
/// "Equal notes can still differ in tone; judge only the pitch."
pub(super) fn same_different(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    use Timbre::{Plain, VoiceLike};
    let (lo, hi) = range(p)?;
    let (min, max) = (int(p, "minCents")?, int(p, "maxCents")?);
    if min < 1 || min > max || max > (hi - lo) * 100 {
        return Err(DrillError::BadRange);
    }
    let timbres: &[(Timbre, Timbre)] = if flag(p, "varyTimbre")? {
        &[
            (Plain, Plain),
            (VoiceLike, VoiceLike),
            (Plain, VoiceLike),
            (VoiceLike, Plain),
        ]
    } else {
        &[(Plain, Plain)]
    };
    let cases: Vec<(bool, (Timbre, Timbre))> = [true, false]
        .iter()
        .flat_map(|same| timbres.iter().map(move |t| (*same, *t)))
        .collect();
    let options = vec!["same".to_owned(), "different".to_owned()];
    let mut out = Vec::new();
    for (i, (same, timbre)) in balanced(rng, &cases, count).into_iter().enumerate() {
        let cents = if same {
            0
        } else {
            let size = gap(rng, i, count, min, max)?;
            pick(rng, &[size, -size]).unwrap_or(size)
        };
        // Sınırlar sent olarak da aşılmaz; ilk nota tam perdededir.
        let room = |c: i32| (c + 99).div_euclid(100);
        let first = between(rng, lo + room((-cents).max(0)), hi - room(cents.max(0)))?;
        let mut sound = melody(&[first, first], NOTE_MS);
        if let [a, b] = sound.as_mut_slice() {
            (a.timbre, b.timbre) = timbre;
            b.cents += cents;
        }
        out.push(VoiceQuestion {
            kind: "same_different",
            shown: Vec::new(),
            reply: Reply::One(usize::from(!same)),
            options: options.clone(),
            sound,
            option_sounds: Vec::new(),
            dangerous: Vec::new(),
        });
    }
    Ok(out)
}

fn semitones(interval: &str) -> Option<i32> {
    Some(match interval {
        "m2" => 1,
        "M2" => 2,
        "m3" => 3,
        "M3" => 4,
        "P4" => 5,
        "P5" => 7,
        "m6" => 8,
        "M6" => 9,
        "m7" => 10,
        "M7" => 11,
        "P8" => 12,
        _ => return None,
    })
}

/// `voc-s2-m06-07`: "the two notes play one after the other, going up".
pub(super) fn interval_name(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    let names = strings(p, "intervals")?;
    if names.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    super::expect_text(p, "direction", "ascending")?;
    if flag(p, "cadence")? {
        return Err(fail("cadence"));
    }
    let (lo, hi) = range(p)?;
    let mut sizes = Vec::new();
    for name in &names {
        sizes.push(semitones(name).ok_or_else(|| fail(name))?);
    }
    let widest = sizes.iter().copied().max().unwrap_or(0);
    let mut out = Vec::new();
    for name in balanced(rng, &names, count) {
        // Kök, seçeneklerin hepsine yer bırakır: karşılaştırma aynı kökten çalınır.
        let root = between(rng, lo, hi - widest)?;
        let option_sounds: Vec<Vec<Tone>> = sizes
            .iter()
            .map(|s| melody(&[root, root + s], NOTE_MS))
            .collect();
        let at = place(&names, &name);
        out.push(VoiceQuestion {
            kind: "interval_name",
            shown: Vec::new(),
            options: names.clone(),
            reply: Reply::One(at),
            sound: option_sounds.get(at).cloned().unwrap_or_default(),
            option_sounds,
            dangerous: Vec::new(),
        });
    }
    Ok(out)
}

/// `voc-s3-m12-03`: "Some questions play a triad, others the first five notes
/// of a scale." Fark yalnız üçüncü derecededir.
pub(super) fn major_or_minor(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    let qualities = strings(p, "qualities")?;
    let materials = strings(p, "material")?;
    if qualities.len() < 2 {
        return Err(DrillError::TooFewOptions);
    }
    if flag(p, "inversions")? {
        return Err(fail("inversions"));
    }
    if !flag(p, "arpeggiate")? {
        return Err(DrillError::EmptyParam("arpeggiate"));
    }
    let (lo, hi) = range(p)?;
    let notes = |material: &str, quality: &str| -> Result<Vec<i32>, DrillError> {
        let third = match quality {
            "major" => 4,
            "minor" => 3,
            other => return Err(fail(other)),
        };
        match material {
            "triad" => Ok(vec![0, third, 7]),
            "five_note_scale" => Ok(vec![0, 2, third, 5, 7]),
            other => Err(fail(other)),
        }
    };
    let cases: Vec<(String, String)> = materials
        .iter()
        .flat_map(|m| qualities.iter().map(move |q| (m.clone(), q.clone())))
        .collect();
    let mut out = Vec::new();
    for (material, quality) in balanced(rng, &cases, count) {
        let root = between(rng, lo, hi - 7)?;
        let mut option_sounds = Vec::new();
        for option in &qualities {
            let midis: Vec<i32> = notes(&material, option)?.iter().map(|n| root + n).collect();
            option_sounds.push(melody(&midis, NOTE_MS));
        }
        let at = place(&qualities, &quality);
        out.push(VoiceQuestion {
            kind: "major_or_minor",
            shown: Vec::new(),
            options: qualities.clone(),
            reply: Reply::One(at),
            sound: option_sounds.get(at).cloned().unwrap_or_default(),
            option_sounds,
            dangerous: Vec::new(),
        });
    }
    Ok(out)
}

/// Majör ton, ilgili minörü ve iki yönün yanlış seçenekleri. İlk yanlış, küçük
/// üçlünün ters yöne sayılmasıdır ("the minor home was placed above do");
/// ötekiler sorulan tonun 5. ve 2. derecesi (Si minörde 2. yerine 4.: yoksa tek
/// diyezsiz seçenek cevap olurdu).
struct Pair {
    major: &'static str,
    minor: &'static str,
    not_minor: [&'static str; 3],
    not_major: [&'static str; 3],
}

const PAIRS: [Pair; 4] = [
    Pair {
        major: "C",
        minor: "A",
        not_minor: ["Eb", "G", "D"],
        not_major: ["F#", "E", "B"],
    },
    Pair {
        major: "G",
        minor: "E",
        not_minor: ["Bb", "D", "A"],
        not_major: ["C#", "B", "F#"],
    },
    Pair {
        major: "F",
        minor: "D",
        not_minor: ["Ab", "C", "G"],
        not_major: ["B", "A", "E"],
    },
    Pair {
        major: "D",
        minor: "B",
        not_minor: ["F", "A", "E"],
        not_major: ["G#", "F#", "E"],
    },
];

/// `voc-s3-m12-07`: "A cadence sets a major or minor key; choose the home note
/// of the key that shares its notes."
pub(super) fn relative_home(rng: &mut SplitMix64, count: usize, p: &Json) -> Asked {
    super::expect_text(p, "question", "relative_home")?;
    if !flag(p, "cadenceEachQuestion")? {
        return Err(DrillError::EmptyParam("cadenceEachQuestion"));
    }
    let keys = strings(p, "key")?;
    let directions = strings(p, "directions")?;
    let ways = balanced(rng, &directions, count);
    let mut out = Vec::new();
    for (key, way) in deal(rng, &keys, count).into_iter().zip(ways) {
        let pair = PAIRS
            .iter()
            .find(|k| k.major == key)
            .ok_or_else(|| fail(&key))?;
        let (home, mode, answer, wrong) = match way.as_str() {
            "major_to_minor" => (pair.major, "major", pair.minor, pair.not_minor),
            "minor_to_major" => (pair.minor, "minor", pair.major, pair.not_major),
            other => return Err(fail(other)),
        };
        let pool: Vec<String> = wrong.map(String::from).to_vec();
        let (options, at) = super::some_options(rng, answer, &pool);
        let mut option_sounds = Vec::new();
        let tonic = note_to_midi(&format!("{home}3"))?;
        for option in &options {
            // "From do, go down a minor third"; majör ev ise minörün üstündedir.
            let up = (note_to_midi(&format!("{option}3"))? - tonic).rem_euclid(OCTAVE);
            // İnen örnek bir oktav yukarıdan başlar; yoksa ses aralığının altına düşerdi.
            let high = tonic + OCTAVE;
            let pair = if mode == "major" {
                [high, tonic + up]
            } else {
                [tonic, tonic + up]
            };
            option_sounds.push(melody(&pair, NOTE_MS));
        }
        out.push(VoiceQuestion {
            kind: "relative_home",
            shown: vec![home.to_owned(), mode.to_owned()],
            options,
            reply: Reply::One(at),
            sound: cadence(tonic, mode == "minor"),
            option_sounds,
            dangerous: Vec::new(),
        });
    }
    Ok(out)
}

/// I–IV–V–I (minörde i–iv–V–i), ses bağlantılı üç sesli akorlar.
fn cadence(tonic: i32, minor: bool) -> Vec<Tone> {
    let flat = i32::from(minor);
    let home = [0, 4 - flat, 7];
    let chords = [home, [0, 5, 9 - flat], [-1, 2, 7], home];
    let mut at_ms = 0;
    let mut out = Vec::new();
    for chord in chords {
        for semitone in chord {
            out.push(Tone {
                at_ms,
                length_ms: NOTE_MS,
                cents: (tonic + semitone) * 100,
                gain: 100,
                timbre: Timbre::Plain,
            });
        }
        at_ms += NOTE_MS;
    }
    out
}
