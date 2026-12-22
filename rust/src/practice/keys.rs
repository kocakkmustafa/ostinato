//! Piyano tuş çizelgesi (O2-163): dersin `practice.hands` satırlarından her
//! tuşun hangi elle, hangi vuruşta basılacağı ve ne kadar basılı kalacağı.
//!
//! Satır yazımı `practice.sequence` ile aynıdır, üç ek dışında:
//! - `C3/E3/G3:w`: birlikte basılan notalar, tek adım.
//! - `C3_h.:q`: adım bir vuruş, tuş üç vuruş basılı kalır (`_` perdeden sonra,
//!   `:`dan önce). Yazılmazsa tuş adım süresince basılıdır.
//! - `C3_:q`: ders tuşun ne kadar basılı kalacağını söylemiyor (pedal taşıyor
//!   ya da yalnız başlangıç öğretiliyor); süre yargılanmaz.
//!
//! `PracticeScore::parse` bu ekleri bilerek REDDEDER ve öyle kalmalıdır: gitar
//! derslerinin çift sesli satırları mikrofonla puanlanan derslere girmez.

use super::score::{
    duration, err, is_js_ws, is_rhythm, is_trim_ws, match_pitch, midi_of, repeat_count,
    split_meter, ScoreError,
};

/// Eşit sayılan iki vuruş arasındaki en büyük fark: üçlemeler (1/3) toplanınca
/// kayan nokta artığı kalır; en kısa nota 1/4 vuruştur.
pub(super) const SAME_BEAT: f64 = 1e-6;

/// Tekrarlarla bir satırdaki en çok nota (çizelge girdiyle sınırsız büyümesin).
const MAX_TARGETS: usize = 4096;
/// Bir elin birlikte basabileceği en çok tuş (başparmak iki tuşa basabilir).
const MAX_GROUP: usize = 6;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Hand {
    Right,
    Left,
}

/// Dersin tuşun bırakılışı için söylediği.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Release {
    /// `hold_beats` sonunda.
    Written,
    /// Adım bitmeden; `hold_beats` en fazlası (staccato).
    Early,
    /// Süre biterken aynı tuşa yeniden basılır: el önce kalkmak zorundadır.
    BeforeRestrike,
    /// Ders söylemiyor.
    Free,
}

/// Bir kez basılacak tek tuş.
#[derive(Clone, Debug, PartialEq)]
pub struct KeyTarget {
    /// Aynı vuruşta basılanların ortak sırası (iki el birlikte), 0'dan.
    pub strike: usize,
    pub midi: i64,
    pub hand: Hand,
    /// Dersin başından çeyrek vuruş.
    pub start_beat: f64,
    /// Tuşun basılı kalacağı süre; aynı tuşa yeniden basılıyorsa oraya kadar.
    pub hold_beats: f64,
    pub release: Release,
}

#[derive(Clone, Debug, PartialEq)]
pub struct KeySchedule {
    /// Vuruşa, sonra perdeye göre sıralı.
    pub targets: Vec<KeyTarget>,
    pub strike_count: usize,
    pub beats_per_bar: i64,
    pub total_beats: f64,
}

struct HandLine {
    targets: Vec<KeyTarget>,
    beats_per_bar: i64,
    total_beats: f64,
}

/// Bir adımın notası → (perde, basılı kalma süresi, bırakılış).
fn note(text: &str, step: f64) -> Result<(i64, f64, Release), ScoreError> {
    let (name, hold, release) = match text.split_once('_') {
        None => (text, step, Release::Written),
        Some((name, "")) => (name, step, Release::Free),
        Some((name, written)) => {
            let hold = duration(written)?;
            let early = hold <= step / 2.0 + SAME_BEAT;
            let release = if early {
                Release::Early
            } else {
                Release::Written
            };
            (name, hold, release)
        }
    };
    let Some(p) = match_pitch(&name.chars().collect::<Vec<_>>()) else {
        return err("Unknown hand token");
    };
    Ok((midi_of(p.letter, p.accidental, &p.octave)?, hold, release))
}

/// `q.r`, `wr` → esin süresi.
fn rest(token: &str) -> Option<&str> {
    let body = token.strip_suffix('r')?;
    is_rhythm(&token.chars().collect::<Vec<_>>()).then_some(body)
}

fn hand_line(line: &str, hand: Hand) -> Result<HandLine, ScoreError> {
    let (beats_per_bar, text) = split_meter(line)?;
    let bpb = beats_per_bar as f64;
    let bar_up = |beat: f64| ((beat - SAME_BEAT) / bpb).ceil().max(0.0) * bpb;
    let mut targets: Vec<KeyTarget> = Vec::new();
    let mut position = 0.0_f64;
    let mut repeats = 1;
    for segment in text.split('|') {
        let mut tokens = segment
            .trim_matches(is_trim_ws)
            .split(is_js_ws)
            .filter(|t| !t.is_empty())
            .peekable();
        if tokens.peek().is_some() {
            // Her bölüm bir ölçü çizgisinde başlar.
            position = bar_up(position);
        }
        for token in tokens {
            if let Some(n) = repeat_count(&token.chars().collect::<Vec<_>>()) {
                if n < 1 {
                    return err("Bad repeat");
                }
                repeats = n;
                continue;
            }
            if let Some(body) = rest(token) {
                position += duration(body)?;
                continue;
            }
            let (notes, step) = match token.split_once(':') {
                None => (token, 1.0),
                Some((notes, step)) => (notes, duration(step)?),
            };
            let first = targets.len();
            if notes.split('/').count() > MAX_GROUP {
                return err("Too many keys for one hand");
            }
            for part in notes.split('/') {
                let (midi, hold_beats, release) = note(part, step)?;
                if targets.iter().skip(first).any(|t| t.midi == midi) {
                    return err("Same key twice in one group");
                }
                targets.push(KeyTarget {
                    strike: 0,
                    midi,
                    hand,
                    start_beat: position,
                    hold_beats,
                    release,
                });
            }
            position += step;
        }
    }
    if targets.is_empty() {
        return err("No notes for this hand");
    }
    let pass_beats = bar_up(position);
    let once = targets.len();
    if once.saturating_mul(repeats as usize) > MAX_TARGETS {
        return err("Too many notes");
    }
    for r in 1..repeats {
        for i in 0..once {
            if let Some(mut t) = targets.get(i).cloned() {
                t.start_beat += r as f64 * pass_beats;
                targets.push(t);
            }
        }
    }
    Ok(HandLine {
        targets,
        beats_per_bar,
        total_beats: pass_beats * repeats as f64,
    })
}

/// Kararlı araya sokma sıralaması. Girdi neredeyse sıralıdır (tek tek sıralı iki
/// satır, saat sırasıyla gelen basışlar); `sort_by`ın genel kodu kitaplığa bunun
/// yaklaşık on katını ekler.
pub(super) fn put_in_order<T>(items: &mut [T], before: impl Fn(&T, &T) -> bool) {
    for end in 1..items.len() {
        let mut i = end;
        while let Some([a, b]) = items.get_mut(i.wrapping_sub(1)..=i) {
            if !before(b, a) {
                break;
            }
            std::mem::swap(a, b);
            i -= 1;
        }
    }
}

impl KeySchedule {
    /// En az bir el gerekir. İki el varsa ölçüleri ve uzunlukları aynı olmalı.
    ///
    /// # Errors
    /// Okunmayan satır; iki elin aynı anda aynı tuşa basması; ölçü ya da uzunluk
    /// uyuşmazlığı.
    pub fn parse(right: Option<&str>, left: Option<&str>) -> Result<KeySchedule, ScoreError> {
        let mut lines = Vec::new();
        for (line, hand) in [(right, Hand::Right), (left, Hand::Left)] {
            if let Some(line) = line {
                lines.push(hand_line(line, hand)?);
            }
        }
        let mut lines = lines.into_iter();
        let Some(mut all) = lines.next() else {
            return err("No hands");
        };
        if let Some(other) = lines.next() {
            if other.beats_per_bar != all.beats_per_bar {
                return err("Hands disagree on the meter");
            }
            if (other.total_beats - all.total_beats).abs() > SAME_BEAT {
                return err("Hands disagree on the length");
            }
            all.targets.extend(other.targets);
        }
        let mut targets = all.targets;
        put_in_order(&mut targets, |a, b| {
            if (a.start_beat - b.start_beat).abs() <= SAME_BEAT {
                a.midi < b.midi
            } else {
                a.start_beat < b.start_beat
            }
        });

        let mut strike_count = 0;
        let mut strike_beat = f64::NEG_INFINITY;
        // Her tuşa son basan hedef; süresi aynı tuşun yeni basışını aşamaz.
        let mut last: [Option<usize>; 128] = [None; 128];
        for i in 0..targets.len() {
            let Some(t) = targets.get_mut(i) else { break };
            if t.start_beat > strike_beat + SAME_BEAT {
                strike_count += 1;
                strike_beat = t.start_beat;
            }
            t.strike = strike_count - 1;
            let (start, midi) = (t.start_beat, t.midi);
            let Some(slot) = last.get_mut(midi as usize) else {
                return err("Pitch out of range");
            };
            if let Some(p) = slot.replace(i).and_then(|p| targets.get_mut(p)) {
                let room = start - p.start_beat;
                if room <= SAME_BEAT {
                    return err("Both hands on the same key");
                }
                if p.hold_beats >= room - SAME_BEAT {
                    p.hold_beats = room;
                    if p.release != Release::Free {
                        p.release = Release::BeforeRestrike;
                    }
                }
            }
        }
        Ok(KeySchedule {
            targets,
            strike_count,
            beats_per_bar: all.beats_per_bar,
            total_beats: all.total_beats,
        })
    }
}
