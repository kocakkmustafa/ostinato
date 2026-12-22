//! "Önce dinle": ders satırının sesi (Dart `lib/app/practice/loop/reference_passage.dart`).

use std::collections::btree_map::{BTreeMap, Entry};

use super::click::{MetronomeClicks, MAX_BPM, MIN_BPM};
use super::string::Pluck;
use super::{add, check, fade_tail, frames, note_hz, player_rate, to_output, SoundError};
use crate::practice::{EventKind, PracticeEvent, PracticeScore};

/// En uzun referans (s); sığmayan satır ölçü çizgisinde kesilir.
pub const MAX_REFERENCE_SECONDS: i64 = 40;

const TAIL_SECONDS: f64 = 1.2;
const MAX_RING_SECONDS: f64 = 2.5;
/// Yalnız ritim olan satırda susturulmuş tel vuruşunun perdesi (A2).
const TAP_MIDI: i64 = 45;

/// Üretilen satır.
#[derive(Debug, Clone, PartialEq)]
pub struct ReferencePassage {
    pub samples: Vec<f32>,
    /// Seste kaç ölçü var (ön sayım hariç).
    pub bars_played: i64,
    pub bar_count: i64,
}

impl ReferencePassage {
    #[must_use]
    pub fn truncated(&self) -> bool {
        self.bars_played < self.bar_count
    }
}

fn midi_of(e: &PracticeEvent) -> Option<i64> {
    match e.kind {
        EventKind::Pitch => e.midi,
        EventKind::Onset => Some(TAP_MIDI),
        EventKind::Degree => None,
    }
}

fn pluck(midi: i64, seconds: f64, sample_rate: i64, tap: bool) -> Result<Vec<f64>, SoundError> {
    let string = Pluck::new(note_hz(midi as f64), sample_rate, seconds);
    let string = if tap {
        Pluck {
            pick_noise_level: 0.3,
            fundamental_decay_seconds: 0.05,
            peak: 0.35,
            ..string
        }
    } else {
        Pluck {
            pick_noise_level: 0.0,
            ..string
        }
    };
    let mut tone = string.render()?;
    let fade = frames((sample_rate as f64 * 0.04).round())?.min(tone.len());
    fade_tail(&mut tone, fade);
    Ok(tone)
}

/// Satırı `bpm` hızında üretir: bir ölçü ön sayım, sonra notalar; `click` tıkı satır boyunca da
/// sürdürür.
///
/// # Errors
/// Oynatıcının almadığı hız, metronom aralığı dışında tempo ya da seslenecek olayı olmayan satır.
pub fn render_reference_passage(
    score: &PracticeScore,
    bpm: i64,
    sample_rate: i64,
    click: bool,
    max_seconds: i64,
) -> Result<ReferencePassage, SoundError> {
    let rate = player_rate(sample_rate)?;
    let tempo = bpm as f64;
    check((MIN_BPM..=MAX_BPM).contains(&tempo))?;
    let sounding: Vec<(&PracticeEvent, i64)> = score
        .events
        .iter()
        .filter_map(|e| midi_of(e).map(|midi| (e, midi)))
        .collect();
    check(!sounding.is_empty() && score.beats_per_bar > 0)?;

    let bar = score.beats_per_bar as f64;
    let seconds_per_beat = 60.0 / tempo;
    // Ön sayım ve kuyrukla sığan tam ölçüler; en az bir.
    let budget_beats = (max_seconds as f64 - TAIL_SECONDS) / seconds_per_beat;
    let fit_bars = ((budget_beats - bar) / bar).floor() as i64;
    let bars_played = score.bar_count().min(fit_bars).max(1);
    let line_beats = score
        .total_beats
        .min((bars_played * score.beats_per_bar) as f64);

    let frames_per_beat = rate * 60.0 / tempo;
    let total = frames(((bar + line_beats) * frames_per_beat + TAIL_SECONDS * rate).ceil())?;
    let mut mix = vec![0.0; total];

    let clicks = MetronomeClicks::for_sample_rate(sample_rate)?;
    let count_in = score.beats_per_bar;
    let clicked = if click {
        count_in + line_beats.ceil() as i64
    } else {
        count_in
    };
    for b in 0..clicked {
        let shape = if b % count_in == 0 {
            &clicks.accent
        } else {
            &clicks.beat
        };
        let gain = if b < count_in { 0.6 } else { 0.3 };
        add(
            &mut mix,
            shape,
            frames((b as f64 * frames_per_beat).round())?,
            gain,
        );
    }

    let mut tones: BTreeMap<(i64, i64), Vec<f64>> = BTreeMap::new();
    for (e, midi) in sounding {
        if e.start_beat >= line_beats {
            break;
        }
        let tap = e.kind == EventKind::Onset;
        // 50 ms'lik tam adımlar: yinelenen notalar tek üretimi paylaşır.
        let ring = if tap {
            0.12
        } else {
            MAX_RING_SECONDS.min(e.duration_beats * seconds_per_beat + 0.15)
        };
        let steps = ((ring * 20.0).round() as i64).max(1);
        // Dart anahtarı da vuruş ile notayı ayırmaz: aynı perde ve uzunlukta ilk üretilen kalır.
        let tone = match tones.entry((midi, steps)) {
            Entry::Occupied(made) => made.into_mut(),
            Entry::Vacant(new) => new.insert(pluck(midi, steps as f64 / 20.0, sample_rate, tap)?),
        };
        let at = frames(((bar + e.start_beat) * frames_per_beat).round())?;
        add(&mut mix, tone, at, 1.0);
    }
    Ok(ReferencePassage {
        samples: to_output(&mix),
        bars_played,
        bar_count: score.bar_count(),
    })
}
