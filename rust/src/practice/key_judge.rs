//! MIDI tuş basışlarının ders çizelgesine göre yargısı (O2-163): doğru tuş,
//! başlangıç zamanı, birlikte basılan notalar, tuşun basılı kalma süresi.
//!
//! Yargı bütün basışların listesinden her seferinde baştan hesaplanır; durum
//! tutmaz. Çalma sürerken `now_ms` verilir, süresi geçmemiş hedef "bekliyor"
//! kalır. Basışın hangi elle yapıldığı MIDI'de yoktur: el, hedefin elidir.
//!
//! Eşikler varsayılandır, öğretmen onayı bekler (mikrofon yargısındaki gibi).

use super::keys::{put_in_order, Hand, KeySchedule, KeyTarget, Release};
use super::rhythm::{median_of, RhythmTiming};

/// Mikrofon yargısıyla aynı eşleşme penceresi (`practice_judge.dart`).
const EARLY_MS: f64 = 160.0;
const LATE_MS: f64 = 260.0;
/// Birlikte basılan notaların ilki ile sonuncusu arasındaki en büyük fark.
const TOGETHER_MS: f64 = 80.0;
/// Yazılan sürenin bu kadarı eksik ya da fazla olabilir...
const LENGTH_SHARE: f64 = 0.30;
/// ...ama en az bu kadar ms, en çok yarım vuruş.
const LENGTH_MIN_MS: f64 = 100.0;
/// Aynı tuşa yeniden basılacaksa sürenin yarısı yeter: el kalkmak zorundadır.
/// Uzun notada bu da en çok yarım vuruş eksik olabilir.
const RESTRUCK_SHARE: f64 = 0.50;
/// Serbest tempoda hizalama tablosunun üst sınırı (vuruş × basış).
const MAX_FREE_CELLS: usize = 200_000;
/// Bir çalışta yargılanan en çok basış.
const MAX_PRESSES: usize = 20_000;

/// Bir tuş basışı. Anlar aynı tek yönlü saattendir (ms).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct KeyPress {
    pub midi: i64,
    pub down_ms: f64,
    /// Öğrencinin tuşu bıraktığı an. Tuş hâlâ basılıysa ya da bırakmayı uygulama
    /// kendisi yazdıysa (kablo koptu, ekran kapandı) `None`: süre yargılanmaz.
    pub up_ms: Option<f64>,
}

/// Dersin temposu ve başı.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct KeyClock {
    pub bpm: f64,
    /// 0. vuruşun anı.
    pub start_ms: f64,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct KeyRun {
    /// `None`: serbest tempo; yalnız sıra ve birliktelik yargılanır.
    pub clock: Option<KeyClock>,
    /// Çalma sürüyorsa şimdiki an; bittiyse `None`.
    pub now_ms: Option<f64>,
    /// Ders düzeyi (1–4): "zamanında" penceresi.
    pub level: i64,
    /// Ses gecikmesi ölçülmüş mü. Ölçülmemişse sabit kayma (ortanca) düşülür.
    pub calibrated: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyStatus {
    Pending,
    Hit,
    Missing,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyLength {
    Right,
    Short,
    Long,
}

/// `KeySchedule::targets` ile aynı sırada.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct KeyOutcome {
    pub status: KeyStatus,
    /// Eşleşen basışın girdideki sırası.
    pub press: Option<usize>,
    /// Negatif = erken. Serbest tempoda ve vurulmamışsa `None`.
    pub timing_ms: Option<f64>,
    pub on_time: Option<bool>,
    pub held_ms: Option<f64>,
    pub length: Option<KeyLength>,
}

/// Aynı vuruşta basılması gerekenler.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct StrikeOutcome {
    pub notes: usize,
    pub hits: usize,
    /// Tam vurulan, birden çok notalı vuruşta ilk ile son basış arası.
    pub spread_ms: Option<f64>,
    pub together: Option<bool>,
    /// Sol elin sağ elden gecikmesi (ilk basışlar); negatif = sol önde.
    pub left_lag_ms: Option<f64>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct KeyReport {
    pub targets: Vec<KeyOutcome>,
    pub strikes: Vec<StrikeOutcome>,
    /// Hiçbir hedefe uymayan basışlar (girdideki sıraları, artan).
    pub extra: Vec<usize>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum KeyJudgeError {
    /// Sonsuz, NaN ya da basıştan önceki bırakma; 0–127 dışı tuş.
    BadPress,
    BadTempo,
    BadLevel,
    /// Bu kadar basış yargılanmaz (serbest tempoda sınır vuruş × basıştır).
    TooLong,
}

fn check(presses: &[KeyPress], run: &KeyRun) -> Result<f64, KeyJudgeError> {
    if presses.len() > MAX_PRESSES {
        return Err(KeyJudgeError::TooLong);
    }
    let sound = |p: &KeyPress| {
        (0..=127).contains(&p.midi)
            && p.down_ms.is_finite()
            && p.up_ms.is_none_or(|u| u.is_finite() && u >= p.down_ms)
    };
    if !presses.iter().all(sound) {
        return Err(KeyJudgeError::BadPress);
    }
    let clock_ok = run
        .clock
        .is_none_or(|c| c.start_ms.is_finite() && (1.0..=1000.0).contains(&c.bpm));
    if !clock_ok || run.now_ms.is_some_and(|n| !n.is_finite()) {
        return Err(KeyJudgeError::BadTempo);
    }
    RhythmTiming::on_time_window_ms(run.level)
        .map(|w| w as f64)
        .ok_or(KeyJudgeError::BadLevel)
}

/// Her hedefin eşleşme penceresi (ms). Aynı tuşun ardışık hedefleri arayı yarı
/// yarıya bölüşür: bir basış en çok bir hedefe düşer.
fn windows(targets: &[KeyTarget], beat_ms: f64) -> Vec<(f64, f64)> {
    let mut out: Vec<(f64, f64)> = vec![(EARLY_MS, LATE_MS); targets.len()];
    let mut last: [Option<(usize, f64)>; 128] = [None; 128];
    for (i, t) in targets.iter().enumerate() {
        let Some(slot) = last.get_mut(t.midi as usize) else {
            continue;
        };
        if let Some((p, beat)) = slot.replace((i, t.start_beat)) {
            let half = (t.start_beat - beat) * beat_ms / 2.0;
            if let Some(w) = out.get_mut(p) {
                w.1 = w.1.min(half);
            }
            if let Some(w) = out.get_mut(i) {
                w.0 = w.0.min(half);
            }
        }
    }
    out
}

/// Tempolu eşleşme: hedefin penceresine düşen İLK basış onundur (sonraki bir
/// basış bu eşleşmeyi değiştirmez), aynı penceredeki ötekiler fazladır.
///
/// Ölçülmemiş gecikme eşleşmeden SONRA çıkarılır. Pencereden (tekrarlanan tuşta
/// iki basış arasının yarısından) uzun bir gecikme bu yüzden düzeltilemez.
fn match_timed(
    targets: &[KeyTarget],
    presses: &[KeyPress],
    order: &[usize],
    clock: KeyClock,
    now_ms: Option<f64>,
) -> Vec<(KeyStatus, Option<usize>)> {
    let beat_ms = 60_000.0 / clock.bpm;
    let mut taken = vec![false; presses.len()];
    targets
        .iter()
        .zip(windows(targets, beat_ms))
        .map(|(t, (early, late))| {
            let due = clock.start_ms + t.start_beat * beat_ms;
            for &i in order {
                let (Some(p), Some(used)) = (presses.get(i), taken.get_mut(i)) else {
                    continue;
                };
                // Sınırdaki basış önceki hedefindir (`taken`).
                if !*used && p.midi == t.midi && p.down_ms >= due - early && p.down_ms <= due + late
                {
                    *used = true;
                    return (KeyStatus::Hit, Some(i));
                }
            }
            let open = now_ms.is_some_and(|n| n <= due + late);
            let status = if open {
                KeyStatus::Pending
            } else {
                KeyStatus::Missing
            };
            (status, None)
        })
        .collect()
}

/// Notanın `window` içindeki ilk basışı (basışın girdideki sırası). Bir vuruşta
/// aynı tuş iki kez yazılamaz; iki nota aynı basışı paylaşmaz.
fn partner(t: &KeyTarget, window: &[usize], presses: &[KeyPress]) -> Option<usize> {
    window
        .iter()
        .copied()
        .find(|&i| presses.get(i).is_some_and(|p| p.midi == t.midi))
}

/// Serbest tempo: zaman yok, yalnız sıra. Basış dizisi vuruş dizisine en az
/// eksik ve fazlayla hizalanır (doğru +2, eksik −1, fazla −1). Bir vuruşun kendi
/// içindeki sırası önemsizdir.
fn match_free(
    targets: &[KeyTarget],
    strike_count: usize,
    presses: &[KeyPress],
    order: &[usize],
    playing: bool,
) -> Result<Vec<(KeyStatus, Option<usize>)>, KeyJudgeError> {
    let width = order.len() + 1;
    let cells = width.saturating_mul(strike_count + 1);
    if cells > MAX_FREE_CELLS {
        return Err(KeyJudgeError::TooLong);
    }
    let mut groups: Vec<&[KeyTarget]> = Vec::with_capacity(strike_count);
    let mut rest = targets;
    while let Some(first) = rest.first() {
        let n = rest.iter().take_while(|t| t.strike == first.strike).count();
        let (group, tail) = rest.split_at(n);
        groups.push(group);
        rest = tail;
    }
    // best[s][p]: kalan vuruşlar s.. ile kalan basışlar p.. en iyi puan ve bu
    // vuruşun aldığı basış sayısı (0: vuruş eksik; `SKIP`: basış fazla).
    const SKIP: usize = usize::MAX;
    let mut best: Vec<(i64, usize)> = vec![(0, 0); cells];
    let cell = |s: usize, p: usize| s * width + p;
    for s in (0..=groups.len()).rev() {
        for p in (0..width).rev() {
            let at = |s: usize, p: usize| best.get(cell(s, p)).map_or(i64::MIN / 2, |b| b.0);
            let mut choice = (0, SKIP);
            if p + 1 < width {
                choice = (at(s, p + 1) - 1, SKIP);
            }
            if let Some(notes) = groups.get(s) {
                let size = notes.len();
                let mut held = 0;
                // Çalma sürerken geride kalan vuruşlar eksik değil, henüz gelmemiştir.
                let missed = if playing && p + 1 == width {
                    0
                } else {
                    size as i64
                };
                if p + 1 == width || at(s + 1, p) - missed > choice.0 {
                    choice = (at(s + 1, p) - missed, 0);
                }
                for take in 1..=(2 * size).min(width - 1 - p) {
                    let window = order.get(p..p + take).unwrap_or(&[]);
                    let hits = notes
                        .iter()
                        .filter(|t| partner(t, window, presses).is_some())
                        .count();
                    let score = at(s + 1, p + take) + 2 * hits as i64
                        - (size - hits) as i64
                        - (take - hits) as i64;
                    // Eşitlikte bu vuruşta daha çok doğru nota yeğdir (eksik ya da atlanmış
                    // vuruşta sıfırdır): tekrarlı satırda erken duran öğrencinin çaldığı
                    // baştır, bir akor da aynı akorun iki tekrarına bölünmez.
                    if hits > 0 && (score > choice.0 || score == choice.0 && hits > held) {
                        held = hits;
                        choice = (score, take);
                    }
                }
            }
            if let Some(b) = best.get_mut(cell(s, p)) {
                *b = choice;
            }
        }
    }

    let mut found: Vec<(KeyStatus, Option<usize>)> = Vec::with_capacity(targets.len());
    let mut p = 0;
    let mut reached = 0;
    for (s, notes) in groups.iter().enumerate() {
        while best.get(cell(s, p)).is_some_and(|b| b.1 == SKIP) && p + 1 < width {
            p += 1;
        }
        let take = best.get(cell(s, p)).map_or(0, |b| b.1);
        let window = order.get(p..p + take).unwrap_or(&[]);
        let before = found.len();
        for t in *notes {
            let press = partner(t, window, presses);
            let status = if press.is_some() {
                KeyStatus::Hit
            } else {
                KeyStatus::Missing
            };
            found.push((status, press));
        }
        if take > 0 {
            // Süren çalmada son vuruşun akoru tamamlanıyor olabilir.
            let last = playing && p + take + 1 == width;
            reached = if last { before } else { found.len() };
        }
        p += take;
    }
    if playing {
        for f in found.iter_mut().skip(reached) {
            if f.0 == KeyStatus::Missing {
                f.0 = KeyStatus::Pending;
            }
        }
    }
    Ok(found)
}

/// Ders süreyi söylemiyorsa `None`.
fn length_of(t: &KeyTarget, held_ms: f64, beat_ms: f64) -> Option<KeyLength> {
    let written = t.hold_beats * beat_ms;
    let slack = (written * LENGTH_SHARE)
        .min(beat_ms / 2.0)
        .max(LENGTH_MIN_MS);
    let least = match t.release {
        Release::Free => return None,
        // Kısa çalınması istenen nota daha da kısa olabilir.
        Release::Early => 0.0,
        Release::BeforeRestrike => (written * RESTRUCK_SHARE).max(written - beat_ms / 2.0),
        Release::Written => written - slack,
    };
    Some(if held_ms > written + slack {
        KeyLength::Long
    } else if held_ms < least {
        KeyLength::Short
    } else {
        KeyLength::Right
    })
}

fn strike_of(notes: &[(&KeyTarget, Option<f64>)]) -> StrikeOutcome {
    let span = |hand: Option<Hand>| {
        let downs = notes
            .iter()
            .filter(|n| hand.is_none_or(|h| n.0.hand == h))
            .filter_map(|n| n.1);
        downs.fold(None, |a: Option<(f64, f64)>, d| {
            Some(a.map_or((d, d), |(lo, hi)| (lo.min(d), hi.max(d))))
        })
    };
    let hits = notes.iter().filter(|n| n.1.is_some()).count();
    let spread_ms = span(None)
        .filter(|_| notes.len() > 1 && hits == notes.len())
        .map(|(lo, hi)| hi - lo);
    let left_lag_ms = match (span(Some(Hand::Right)), span(Some(Hand::Left))) {
        (Some(r), Some(l)) => Some(l.0 - r.0),
        _ => None,
    };
    StrikeOutcome {
        notes: notes.len(),
        hits,
        spread_ms,
        together: spread_ms.map(|s| s <= TOGETHER_MS),
        left_lag_ms,
    }
}

/// `presses` herhangi bir sırada gelebilir; rapor girdideki sıraları kullanır.
///
/// # Errors
/// Bozuk basış, tempo ya da düzey; serbest tempoda çok uzun girdi. Hiçbir şey
/// yargılanmaz.
pub fn judge_keys(
    schedule: &KeySchedule,
    presses: &[KeyPress],
    run: &KeyRun,
) -> Result<KeyReport, KeyJudgeError> {
    let on_time_ms = check(presses, run)?;
    let mut order: Vec<usize> = (0..presses.len()).collect();
    let down = |i: usize| presses.get(i).map_or(0.0, |p| p.down_ms);
    put_in_order(&mut order, |a, b| down(*a) < down(*b));

    let targets = &schedule.targets;
    let found = match run.clock {
        Some(clock) => match_timed(targets, presses, &order, clock, run.now_ms),
        None => match_free(
            targets,
            schedule.strike_count,
            presses,
            &order,
            run.now_ms.is_some(),
        )?,
    };

    let offset = |t: &KeyTarget, i: usize| {
        run.clock
            .map(|c| down(i) - c.start_ms - t.start_beat * 60_000.0 / c.bpm)
    };
    let offsets: Vec<f64> = targets
        .iter()
        .zip(&found)
        .filter_map(|(t, f)| offset(t, f.1?))
        .collect();
    let reference = if run.calibrated {
        0.0
    } else {
        median_of(&offsets).unwrap_or(0.0)
    };

    let mut used = vec![false; presses.len()];
    let mut outcomes = Vec::with_capacity(targets.len());
    let mut strikes = Vec::with_capacity(schedule.strike_count);
    let mut notes: Vec<(&KeyTarget, Option<f64>)> = Vec::new();
    for (t, &(status, press)) in targets.iter().zip(&found) {
        if notes.first().is_some_and(|n| n.0.strike != t.strike) {
            strikes.push(strike_of(&notes));
            notes.clear();
        }
        notes.push((t, press.map(down)));
        if let Some(u) = press.and_then(|i| used.get_mut(i)) {
            *u = true;
        }
        let timing_ms = press.and_then(|i| offset(t, i)).map(|o| o - reference);
        let held_ms = press
            .and_then(|i| presses.get(i))
            .and_then(|p| Some(p.up_ms? - p.down_ms));
        outcomes.push(KeyOutcome {
            status,
            press,
            timing_ms,
            on_time: timing_ms.map(|o| o.abs() <= on_time_ms),
            held_ms,
            length: run
                .clock
                .and_then(|c| length_of(t, held_ms?, 60_000.0 / c.bpm)),
        });
    }
    strikes.push(strike_of(&notes));
    Ok(KeyReport {
        targets: outcomes,
        strikes,
        extra: (0..presses.len())
            .filter(|i| used.get(*i) == Some(&false))
            .collect(),
    })
}
