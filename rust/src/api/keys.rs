//! Piyano tuş yargısının köprüsü (O2-163). Mantık: `crate::practice::keys` ve
//! `crate::practice::key_judge`; burada yalnız türler çevrilir.

use crate::practice;

/// Bir çalışın bütün girdisi. Anlar aynı tek yönlü saattendir (ms).
#[derive(Debug, Clone, PartialEq)]
pub struct KeyRunInput {
    /// Dersin `practice.hands` satırları; en az biri dolu.
    pub right: Option<String>,
    pub left: Option<String>,
    pub presses: Vec<KeyRunPress>,
    /// Boşsa serbest tempo: yalnız sıra ve birliktelik yargılanır.
    pub bpm: Option<f64>,
    /// 0. vuruşun anı.
    pub start_ms: f64,
    /// Çalma sürüyorsa şimdiki an; bittiyse boş.
    pub now_ms: Option<f64>,
    /// 1–4.
    pub level: i64,
    /// Ses gecikmesi ölçülmüş mü; ölçülmemişse sabit kayma düşülür.
    pub calibrated: bool,
}

/// Bir tuş basışı.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct KeyRunPress {
    pub midi: i64,
    pub down_ms: f64,
    /// Öğrencinin bırakışı. Bırakmayı uygulama yazdıysa BOŞ: süre yargılanmaz.
    pub up_ms: Option<f64>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KeyNoteStatus {
    Pending,
    Hit,
    Missing,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KeyNoteLength {
    Right,
    Short,
    Long,
}

/// Dersin bir tuşu ve yargısı.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct KeyRunNote {
    /// `KeyRunReport::strikes` içindeki sırası.
    pub strike: i64,
    pub midi: i64,
    pub left_hand: bool,
    pub start_beat: f64,
    pub hold_beats: f64,
    pub status: KeyNoteStatus,
    /// `KeyRunInput::presses` içindeki sırası.
    pub press: Option<i64>,
    /// Negatif = erken.
    pub timing_ms: Option<f64>,
    pub on_time: Option<bool>,
    pub held_ms: Option<f64>,
    pub length: Option<KeyNoteLength>,
}

/// Birlikte basılacak notalar.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct KeyRunStrike {
    pub notes: i64,
    pub hits: i64,
    pub spread_ms: Option<f64>,
    pub together: Option<bool>,
    /// Sol elin sağ elden gecikmesi; negatif = sol önde.
    pub left_lag_ms: Option<f64>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct KeyRunReport {
    pub notes: Vec<KeyRunNote>,
    pub strikes: Vec<KeyRunStrike>,
    /// Hiçbir hedefe uymayan basışların sıraları.
    pub extra: Vec<i32>,
    pub beats_per_bar: i64,
    pub total_beats: f64,
}

/// Basışları dersin iki el çizelgesine göre yargılar. Basış listesi boşsa rapor
/// çizelgenin kendisidir (ekran için).
///
/// # Errors
/// Okunmayan el satırı, bozuk basış, tempo ya da düzey: açıklayıcı ileti.
pub fn judge_key_run(input: KeyRunInput) -> Result<KeyRunReport, String> {
    let schedule = practice::KeySchedule::parse(input.right.as_deref(), input.left.as_deref())
        .map_err(|e| e.0)?;
    let presses: Vec<practice::KeyPress> = input
        .presses
        .iter()
        .map(|p| practice::KeyPress {
            midi: p.midi,
            down_ms: p.down_ms,
            up_ms: p.up_ms,
        })
        .collect();
    let run = practice::KeyRun {
        clock: input.bpm.map(|bpm| practice::KeyClock {
            bpm,
            start_ms: input.start_ms,
        }),
        now_ms: input.now_ms,
        level: input.level,
        calibrated: input.calibrated,
    };
    let report = practice::judge_keys(&schedule, &presses, &run).map_err(|e| {
        match e {
            practice::KeyJudgeError::BadPress => "bad press",
            practice::KeyJudgeError::BadTempo => "bad tempo",
            practice::KeyJudgeError::BadLevel => "bad level",
            practice::KeyJudgeError::TooLong => "too long",
        }
        .to_owned()
    })?;
    let notes = schedule
        .targets
        .iter()
        .zip(&report.targets)
        .map(|(t, o)| KeyRunNote {
            strike: t.strike as i64,
            midi: t.midi,
            left_hand: t.hand == practice::Hand::Left,
            start_beat: t.start_beat,
            hold_beats: t.hold_beats,
            status: match o.status {
                practice::KeyStatus::Pending => KeyNoteStatus::Pending,
                practice::KeyStatus::Hit => KeyNoteStatus::Hit,
                practice::KeyStatus::Missing => KeyNoteStatus::Missing,
            },
            press: o.press.map(|i| i as i64),
            timing_ms: o.timing_ms,
            on_time: o.on_time,
            held_ms: o.held_ms,
            length: o.length.map(|l| match l {
                practice::KeyLength::Right => KeyNoteLength::Right,
                practice::KeyLength::Short => KeyNoteLength::Short,
                practice::KeyLength::Long => KeyNoteLength::Long,
            }),
        })
        .collect();
    let strikes = report
        .strikes
        .iter()
        .map(|s| KeyRunStrike {
            notes: s.notes as i64,
            hits: s.hits as i64,
            spread_ms: s.spread_ms,
            together: s.together,
            left_lag_ms: s.left_lag_ms,
        })
        .collect();
    Ok(KeyRunReport {
        notes,
        strikes,
        extra: report.extra.iter().map(|i| *i as i32).collect(),
        beats_per_bar: schedule.beats_per_bar,
        total_beats: schedule.total_beats,
    })
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;

    fn press(midi: i64, down_ms: f64, up_ms: Option<f64>) -> KeyRunPress {
        KeyRunPress {
            midi,
            down_ms,
            up_ms,
        }
    }

    /// ♩=60, ders 1000. ms'de başlar.
    fn input(presses: Vec<KeyRunPress>) -> KeyRunInput {
        KeyRunInput {
            right: Some("E4 F4 G4:h".to_owned()),
            left: Some("C3_e:w".to_owned()),
            presses,
            bpm: Some(60.0),
            start_ms: 1000.0,
            now_ms: Some(3100.0),
            level: 1,
            calibrated: true,
        }
    }

    #[test]
    fn every_field_crosses_the_bridge() {
        let r = judge_key_run(input(vec![
            press(64, 1010.0, Some(1200.0)),
            press(48, 1050.0, Some(2900.0)),
            press(61, 1900.0, None),
            press(67, 3050.0, Some(5050.0)),
        ]))
        .unwrap();
        assert_eq!((r.beats_per_bar, r.total_beats), (4, 4.0));
        assert_eq!(r.extra, [2]);
        assert_eq!(
            r.notes[0],
            KeyRunNote {
                strike: 0,
                midi: 48,
                left_hand: true,
                start_beat: 0.0,
                hold_beats: 0.5,
                status: KeyNoteStatus::Hit,
                press: Some(1),
                timing_ms: Some(50.0),
                on_time: Some(true),
                held_ms: Some(1850.0),
                length: Some(KeyNoteLength::Long),
            }
        );
        assert_eq!(r.notes[1].length, Some(KeyNoteLength::Short));
        assert_eq!(r.notes[2].status, KeyNoteStatus::Missing);
        assert_eq!(r.notes[2].press, None);
        assert_eq!(r.notes[3].length, Some(KeyNoteLength::Right));
        assert!(!r.notes[3].left_hand);
        assert_eq!(
            r.strikes[0],
            KeyRunStrike {
                notes: 2,
                hits: 2,
                spread_ms: Some(40.0),
                together: Some(true),
                left_lag_ms: Some(40.0),
            }
        );
    }

    #[test]
    fn without_presses_the_report_is_the_schedule() {
        let r = judge_key_run(KeyRunInput {
            now_ms: Some(0.0),
            ..input(Vec::new())
        })
        .unwrap();
        assert_eq!(r.notes.len(), 4);
        assert_eq!(r.strikes.len(), 3);
        assert!(r.notes.iter().all(|n| n.status == KeyNoteStatus::Pending));
    }

    #[test]
    fn errors_are_messages() {
        let fails = |i: KeyRunInput| judge_key_run(i).unwrap_err();
        let ok = || input(Vec::new());
        let line = KeyRunInput {
            right: Some("X".to_owned()),
            ..ok()
        };
        assert_eq!(fails(line), "Unknown hand token");
        let bad = input(vec![press(200, 0.0, None)]);
        assert_eq!(fails(bad), "bad press");
        let tempo = KeyRunInput {
            bpm: Some(0.0),
            ..ok()
        };
        assert_eq!(fails(tempo), "bad tempo");
        assert_eq!(fails(KeyRunInput { level: 0, ..ok() }), "bad level");
        let long = KeyRunInput {
            bpm: None,
            ..input(vec![press(60, 0.0, None); 60_000])
        };
        assert_eq!(fails(long), "too long");
    }
}
