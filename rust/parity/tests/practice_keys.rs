//! O2-163: iki elin tuş çizelgesi ve MIDI basışlarının yargısı. Dart ikizi yok;
//! beklenenler elle yazılmıştır. Son bölüm bütün piyano derslerinin
//! `practice.hands` satırlarını okur: çizelge ekrandaki diziyle aynı notaları
//! aynı vuruşta taşımalı ve kusursuz çalma kusursuz sayılmalıdır.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code, unused_imports)]
#[path = "../../src/practice/mod.rs"]
mod practice;

use practice::{
    judge_keys, EventKind, Hand, KeyClock, KeyJudgeError, KeyLength, KeyPress, KeyReport, KeyRun,
    KeySchedule, KeyStatus, PracticeScore, Release,
};
use serde_json::Value;

const EPS: f64 = 1e-6;

fn right(line: &str) -> KeySchedule {
    KeySchedule::parse(Some(line), None).unwrap()
}

fn error(r: Option<&str>, l: Option<&str>) -> String {
    KeySchedule::parse(r, l).unwrap_err().0
}

/// (perde, başlangıç, süre, bırakılış)
fn facts(s: &KeySchedule) -> Vec<(i64, f64, f64, Release)> {
    s.targets
        .iter()
        .map(|t| (t.midi, t.start_beat, t.hold_beats, t.release))
        .collect()
}

fn press(midi: i64, down: f64, up: f64) -> KeyPress {
    KeyPress {
        midi,
        down_ms: down,
        up_ms: Some(up),
    }
}

/// ♩=60: bir vuruş 1000 ms; ders 0'da başlar; bitmiş, kalibrasyonlu, 1. düzey.
const DONE: KeyRun = KeyRun {
    clock: Some(KeyClock {
        bpm: 60.0,
        start_ms: 0.0,
    }),
    now_ms: None,
    level: 1,
    calibrated: true,
};
const FREE: KeyRun = KeyRun {
    clock: None,
    ..DONE
};

fn judge(s: &KeySchedule, presses: &[KeyPress], run: KeyRun) -> KeyReport {
    judge_keys(s, presses, &run).unwrap()
}

fn statuses(r: &KeyReport) -> Vec<KeyStatus> {
    r.targets.iter().map(|t| t.status).collect()
}

use KeyStatus::{Hit, Missing, Pending};

// ---- Çizelge ----

#[test]
fn a_line_becomes_keys_with_start_and_length() {
    let s = right("3/4: C4 E4:e. F4:s qr | C♯4/G4:h.");
    assert_eq!(s.beats_per_bar, 3);
    assert_eq!(s.total_beats, 6.0);
    assert_eq!(s.strike_count, 4);
    assert_eq!(
        facts(&s),
        [
            (60, 0.0, 1.0, Release::Written),
            (64, 1.0, 0.75, Release::Written),
            (65, 1.75, 0.25, Release::Written),
            (61, 3.0, 3.0, Release::Written),
            (67, 3.0, 3.0, Release::Written),
        ]
    );
    let strikes: Vec<_> = s.targets.iter().map(|t| t.strike).collect();
    assert_eq!(strikes, [0, 1, 2, 3, 3]);
}

#[test]
fn hold_marks_change_the_length_not_the_step() {
    let s = right("C3_h.:q E4_e F4_:q G4 | C4/E4_h:q");
    assert_eq!(
        facts(&s),
        [
            (48, 0.0, 3.0, Release::Written),
            (64, 1.0, 0.5, Release::Early),
            (65, 2.0, 1.0, Release::Free),
            (67, 3.0, 1.0, Release::Written),
            (60, 4.0, 1.0, Release::Written),
            (64, 4.0, 2.0, Release::Written),
        ]
    );
}

#[test]
fn a_key_struck_again_must_come_up_first() {
    // Aynı elde, öteki elde ve tekrarın başında.
    let s = KeySchedule::parse(Some("C4 C4 D4:h | ×2"), Some("hr. C4_h:e er | ×2"));
    assert!(s.is_err(), "`hr.` es değildir");
    let s = KeySchedule::parse(Some("C4 C4_w D4:h | ×2"), Some("qr hr C4_h:q | ×2")).unwrap();
    let c: Vec<_> = facts(&s).into_iter().filter(|f| f.0 == 60).collect();
    assert_eq!(
        c,
        [
            (60, 0.0, 1.0, Release::BeforeRestrike),
            (60, 1.0, 2.0, Release::BeforeRestrike),
            (60, 3.0, 1.0, Release::BeforeRestrike),
            (60, 4.0, 1.0, Release::BeforeRestrike),
            (60, 5.0, 2.0, Release::BeforeRestrike),
            (60, 7.0, 2.0, Release::Written),
        ]
    );
    assert_eq!(s.total_beats, 8.0);
    // Süresi söylenmeyen nota yargısız kalır.
    assert_eq!(right("C4_ C4").targets[0].release, Release::Free);
}

#[test]
fn both_hands_share_one_strike() {
    let s = KeySchedule::parse(Some("E4 F4"), Some("C3:h")).unwrap();
    let t: Vec<_> = s
        .targets
        .iter()
        .map(|t| (t.strike, t.midi, t.hand))
        .collect();
    assert_eq!(
        t,
        [
            (0, 48, Hand::Left),
            (0, 64, Hand::Right),
            (1, 65, Hand::Right)
        ]
    );
    let left = KeySchedule::parse(None, Some("C3")).unwrap();
    assert_eq!(left.targets[0].hand, Hand::Left);
}

#[test]
fn triplets_meet_the_other_hand_on_the_beat() {
    let s = KeySchedule::parse(Some("C4:t D4:t E4:t F4:h."), Some("C3 D3 hr")).unwrap();
    assert_eq!(s.strike_count, 4);
    assert_eq!(s.targets[4].strike, s.targets[5].strike);
    // Üçlemelerden sonraki ölçü çizgisi kaymaz.
    let s = right(&format!("{}| C5", "C4:t D4:t E4:t ".repeat(4)));
    assert_eq!(s.targets[12].start_beat, 4.0);
}

#[test]
fn lines_that_cannot_be_judged_are_refused() {
    for (r, l, why) in [
        (None, None, "No hands"),
        (Some("  "), None, "Empty sequence"),
        (Some("qr | wr"), None, "No notes for this hand"),
        (Some("C4 X"), None, "Unknown hand token"),
        // Ritim, derece ve akor etiketi bir tuş söylemez.
        (Some("C4 q"), None, "Unknown hand token"),
        (Some("Am C4"), None, "Unknown hand token"),
        (Some("1-2-3"), None, "Unknown hand token"),
        (Some("C4/:q"), None, "Unknown hand token"),
        (Some("C4:q:q"), None, "Bad duration"),
        (Some("C4_x:q"), None, "Bad duration"),
        (Some("C4_h_h:q"), None, "Bad duration"),
        (Some("C4:"), None, "Bad tie"),
        (Some("G9 A9"), None, "Pitch out of range"),
        (Some("C4/C4"), None, "Same key twice in one group"),
        (Some("C4/B♯3"), None, "Same key twice in one group"),
        (
            Some("C4/D4/E4/F4/G4/A4/B4"),
            None,
            "Too many keys for one hand",
        ),
        (Some("C4 | ×0"), None, "Bad repeat"),
        (Some("5/8: C4"), None, "Meter must fill whole beats"),
        (Some("C4"), Some("C4"), "Both hands on the same key"),
        (Some("C4"), Some("3/4: C3"), "Hands disagree on the meter"),
        (
            Some("C4:w | C4"),
            Some("C3"),
            "Hands disagree on the length",
        ),
    ] {
        assert_eq!(error(r, l), why, "{r:?} {l:?}");
    }
    let long = format!("{}| ×99", "C4 ".repeat(50));
    assert_eq!(error(Some(&long), None), "Too many notes");
}

#[test]
fn the_microphone_parser_still_refuses_groups_and_holds() {
    for line in ["C3/E4", "C3/E3/G3:w", "C3_h:q"] {
        assert!(PracticeScore::parse(line, false).is_err(), "{line}");
        assert!(PracticeScore::parse(line, true).is_err(), "{line}");
    }
}

// ---- Tempolu yargı ----

#[test]
fn right_keys_on_time_with_full_length() {
    let s = right("C4 D4 E4:h");
    let r = judge(
        &s,
        &[
            press(60, 20.0, 990.0),
            press(62, 910.0, 2000.0),
            press(64, 2100.0, 4100.0),
        ],
        DONE,
    );
    assert_eq!(statuses(&r), [Hit; 3]);
    let timing: Vec<_> = r.targets.iter().map(|t| t.timing_ms.unwrap()).collect();
    assert_eq!(timing, [20.0, -90.0, 100.0]);
    let on: Vec<_> = r.targets.iter().map(|t| t.on_time.unwrap()).collect();
    assert_eq!(on, [true, true, false]);
    assert!(r.targets.iter().all(|t| t.length == Some(KeyLength::Right)));
    assert_eq!(r.targets[2].held_ms, Some(2000.0));
    assert!(r.extra.is_empty());
}

#[test]
fn a_wrong_key_is_one_missing_and_one_extra() {
    let r = judge(
        &right("C4 D4 E4"),
        // Sıra karışık gelebilir; dizinler girdinindir.
        &[
            press(64, 2000.0, 2900.0),
            press(61, 1000.0, 1900.0),
            press(60, 0.0, 900.0),
        ],
        DONE,
    );
    assert_eq!(statuses(&r), [Hit, Missing, Hit]);
    assert_eq!(r.targets[0].press, Some(2));
    assert_eq!(r.targets[1].press, None);
    assert_eq!(r.targets[1].timing_ms, None);
    assert_eq!(r.targets[1].length, None);
    assert_eq!(r.extra, [1]);
}

#[test]
fn the_window_is_wider_after_the_beat() {
    let s = right("qr C4 hr");
    for (down, hit) in [
        (839.0, false),
        (840.0, true),
        (1260.0, true),
        (1261.0, false),
    ] {
        let r = judge(&s, &[press(60, down, down + 900.0)], DONE);
        assert_eq!(r.targets[0].status == Hit, hit, "{down}");
        assert_eq!(r.extra.is_empty(), hit, "{down}");
    }
}

#[test]
fn repeated_keys_share_the_gap_between_them() {
    // ♩=60 sekizlik: 500 ms; onaltılık: 250 ms, pencere en çok 125 ms.
    let s = right("C4:s C4:s C4:s C4:s qr hr");
    let on = |ds: [f64; 4]| ds.map(|d| press(60, d, d + 100.0));
    let r = judge(&s, &on([0.0, 250.0, 500.0, 750.0]), DONE);
    assert_eq!(statuses(&r), [Hit; 4]);
    // İkincisi hiç çalınmamış: üçüncü onun yerine sayılmaz.
    let r = judge(
        &s,
        &[
            press(60, 0.0, 90.0),
            press(60, 510.0, 600.0),
            press(60, 760.0, 860.0),
        ],
        DONE,
    );
    assert_eq!(statuses(&r), [Hit, Missing, Hit, Hit]);
    // Tam ortadaki basış öncekinindir, iki hedefe sayılmaz.
    let r = judge(&right("C4:s C4:s"), &[press(60, 125.0, 200.0)], DONE);
    assert_eq!(statuses(&r), [Hit, Missing]);
}

#[test]
fn a_second_press_of_a_judged_key_is_extra() {
    let r = judge(
        &right("C4"),
        &[press(60, -50.0, 0.0), press(60, 5.0, 900.0)],
        DONE,
    );
    assert_eq!(r.targets[0].press, Some(0));
    assert_eq!(r.extra, [1]);
}

#[test]
fn how_long_a_key_stays_down() {
    use KeyLength::{Long, Right, Short};
    let length = |line: &str, held: f64| {
        judge(&right(line), &[press(60, 0.0, held)], DONE).targets[0].length
    };
    // Bir vuruş 1000 ms, pay 300 ms.
    for (held, want) in [
        (699.0, Short),
        (700.0, Right),
        (1300.0, Right),
        (1301.0, Long),
    ] {
        assert_eq!(length("C4", held), Some(want), "{held}");
    }
    // Uzun notada pay yarım vuruşla sınırlı: üç vuruş dörtlük değildir.
    assert_eq!(length("C4:w", 3000.0), Some(Short));
    assert_eq!(length("C4:w", 3500.0), Some(Right));
    // Kısa notada en az 100 ms.
    assert_eq!(length("C4:s", 150.0), Some(Right));
    assert_eq!(length("C4:s", 351.0), Some(Long));
    // Staccato: kısalık hata değil, uzunluk hata.
    assert_eq!(length("C4_e", 60.0), Some(Right));
    assert_eq!(length("C4_e", 1000.0), Some(Long));
    // Aynı tuşa yeniden basılacak: yarısı yeter.
    assert_eq!(length("C4 C4", 500.0), Some(Right));
    assert_eq!(length("C4 C4", 499.0), Some(Short));
    // Uzun notada yine en çok yarım vuruş eksik olabilir.
    assert_eq!(length("C4:w | C4:w", 3499.0), Some(Short));
    assert_eq!(length("C4:w | C4:w", 3500.0), Some(Right));
    // Yarısından uzun, adımından kısa süre staccato değildir.
    assert_eq!(length("C4_h.:w", 2000.0), Some(Short));
    assert_eq!(length("C4_h.:w", 3000.0), Some(Right));
    // Basılı tutulan bas ve süresi söylenmeyen nota.
    assert_eq!(length("C4_w:q D4 E4 F4", 1000.0), Some(Short));
    assert_eq!(length("C4_", 5.0), None);
}

#[test]
fn a_key_the_learner_did_not_release_has_no_length() {
    let still = KeyPress {
        midi: 60,
        down_ms: 0.0,
        up_ms: None,
    };
    let r = judge(&right("C4"), &[still], DONE);
    assert_eq!(statuses(&r), [Hit]);
    assert_eq!((r.targets[0].held_ms, r.targets[0].length), (None, None));
}

#[test]
fn notes_written_together_are_judged_together() {
    let s = KeySchedule::parse(Some("E4/G4 qr hr"), Some("C3 D3 hr")).unwrap();
    let play = |e: f64, g: f64, c: f64| {
        judge(
            &s,
            &[
                press(64, e, e + 900.0),
                press(67, g, g + 900.0),
                press(48, c, c + 900.0),
                press(50, 1000.0, 1900.0),
            ],
            DONE,
        )
    };
    let first = play(0.0, 30.0, 80.0).strikes[0];
    assert_eq!((first.notes, first.hits), (3, 3));
    assert_eq!(first.spread_ms, Some(80.0));
    assert_eq!(first.together, Some(true));
    assert_eq!(first.left_lag_ms, Some(80.0));
    let apart = play(100.0, 30.0, -10.0).strikes[0];
    assert_eq!(apart.together, Some(false));
    assert_eq!(apart.left_lag_ms, Some(-40.0));
    // Tek nota birlikte sayılmaz; tek elde el farkı yoktur.
    let single = play(0.0, 0.0, 0.0).strikes[1];
    assert_eq!(
        (single.spread_ms, single.together, single.left_lag_ms),
        (None, None, None)
    );
    // Akorun bir notası eksikse birliktelik hükmü yok, ama vurulanlar durur.
    let r = judge(&s, &[press(64, 0.0, 900.0), press(48, 10.0, 900.0)], DONE);
    assert_eq!((r.strikes[0].hits, r.strikes[0].together), (2, None));
    assert_eq!(r.strikes[0].left_lag_ms, Some(10.0));
}

#[test]
fn while_playing_the_future_is_pending() {
    let s = right("C4 D4 E4");
    let run = KeyRun {
        now_ms: Some(1260.0),
        ..DONE
    };
    let r = judge(&s, &[press(60, 0.0, 900.0)], run);
    assert_eq!(statuses(&r), [Hit, Pending, Pending]);
    let run = KeyRun {
        now_ms: Some(1261.0),
        ..DONE
    };
    assert_eq!(statuses(&judge(&s, &[], run)), [Missing, Missing, Pending]);
}

#[test]
fn an_unmeasured_delay_is_taken_out() {
    let s = right("C4 D4 E4 F4");
    let late: Vec<_> = [60, 62, 64, 65]
        .iter()
        .zip([120.0, 1120.0, 2130.0, 3250.0])
        .map(|(m, d)| press(*m, d, d + 900.0))
        .collect();
    let on = |calibrated| -> Vec<bool> {
        judge(&s, &late, KeyRun { calibrated, ..DONE })
            .targets
            .iter()
            .map(|t| t.on_time.unwrap())
            .collect()
    };
    assert_eq!(on(true), [false; 4]);
    assert_eq!(on(false), [true, true, true, false]);
    // Ders başka bir anda başlar; pencere düzeyle daralır.
    let run = |level| KeyRun {
        level,
        clock: Some(KeyClock {
            bpm: 60.0,
            start_ms: 50.0,
        }),
        ..DONE
    };
    assert_eq!(judge(&s, &late, run(1)).targets[0].on_time, Some(true));
    assert_eq!(judge(&s, &late, run(3)).targets[0].on_time, Some(false));
}

// ---- Serbest tempo ----

fn free(line: &str, keys: &[i64]) -> KeyReport {
    judge(&right(line), &slowly(keys), FREE)
}

fn slowly(keys: &[i64]) -> Vec<KeyPress> {
    let at = |i: usize| i as f64 * 1700.0;
    keys.iter()
        .enumerate()
        .map(|(i, m)| press(*m, at(i), at(i) + 100.0))
        .collect()
}

#[test]
fn without_a_tempo_only_the_order_counts() {
    let r = free("C4 E4 G4", &[60, 64, 67]);
    assert_eq!(statuses(&r), [Hit; 3]);
    for t in &r.targets {
        assert_eq!((t.timing_ms, t.on_time, t.length), (None, None, None));
        assert_eq!(t.held_ms, Some(100.0));
    }
    // Atlanan nota, fazla nota, yanlış nota, tekrar edilen nota.
    let r = free("C4 E4 G4", &[60, 67]);
    assert_eq!(statuses(&r), [Hit, Missing, Hit]);
    let r = free("C4 E4 G4", &[60, 62, 64, 67]);
    assert_eq!((statuses(&r), r.extra), (vec![Hit; 3], vec![1]));
    let r = free("C4 E4 G4", &[60, 65, 67]);
    assert_eq!((statuses(&r), r.extra), (vec![Hit, Missing, Hit], vec![1]));
    let r = free("C4 E4 G4", &[60, 60, 64, 67]);
    assert_eq!((statuses(&r), r.extra), (vec![Hit; 3], vec![1]));
    let r = free("C4 E4", &[]);
    assert_eq!(statuses(&r), [Missing; 2]);
    let r = free("C4 E4", &[70, 71]);
    assert_eq!((statuses(&r), r.extra), (vec![Missing; 2], vec![0, 1]));
}

/// Tekrarlı satırda erken duran öğrenci başını çalmıştır: bitirince de çalarken
/// de aynı notalar doğrudur.
#[test]
fn stopping_early_keeps_the_notes_already_played() {
    let run = KeyRun {
        now_ms: Some(99_999.0),
        ..FREE
    };
    for (line, keys, hits) in [
        ("C4 D4 E4 C4 D4 E4", vec![60, 62, 64], 3),
        ("C4 C4", vec![60], 1),
        ("C4 D4 E4 F4 | ×2", vec![60, 62, 64, 65], 4),
        ("C4 C4 C4 F4", vec![60, 60], 2),
    ] {
        let s = right(line);
        for (run, rest) in [(FREE, Missing), (run, Pending)] {
            let got = statuses(&judge(&s, &slowly(&keys), run));
            let want: Vec<_> = (0..got.len())
                .map(|i| if i < hits { Hit } else { rest })
                .collect();
            assert_eq!(got, want, "{line}");
        }
    }
    // Dört akorun üçü çalındı, sonra devam edildi: eksik olan sonuncusudur.
    let r = free("C4 C4 C4 C4 F4", &[60, 60, 60, 65]);
    assert_eq!(statuses(&r), [Hit, Hit, Hit, Missing, Hit]);
    // Bir akor aynı akorun iki tekrarına bölünmez (yukarıdan aşağı açılsa da).
    let s = right("C4/E4/G4 C4/E4/G4 C4/E4/G4 C4/E4/G4 | F4/A4/C5:w");
    let chords = |all: &[[i64; 3]]| {
        let at = |c: usize, n: usize| c as f64 * 2000.0 + n as f64 * 10.0;
        let mut out = Vec::new();
        for (c, keys) in all.iter().enumerate() {
            for (n, m) in keys.iter().enumerate() {
                out.push(press(*m, at(c, n), at(c, n) + 500.0));
            }
        }
        out
    };
    for c in [[60, 64, 67], [67, 64, 60]] {
        let f = [65, 69, 72];
        for (played, hit) in [
            (vec![c], vec![0]),
            (vec![c, c], vec![0, 1]),
            (vec![c, c, c, f], vec![0, 1, 2, 4]),
        ] {
            for run in [FREE, run] {
                let r = judge(&s, &chords(&played), run);
                for (i, strike) in r.strikes.iter().enumerate() {
                    let want = if hit.contains(&i) { 3 } else { 0 };
                    assert_eq!(strike.hits, want, "{played:?} strike {i}");
                }
            }
        }
    }
}

#[test]
fn a_chord_may_be_struck_in_any_order_but_not_apart() {
    let s = right("C4/E4/G4:w | F4/A4/C5:w");
    let chord = |downs: [f64; 3], keys: [i64; 3]| {
        keys.iter()
            .zip(downs)
            .map(|(m, d)| press(*m, d, d + 500.0))
            .collect::<Vec<_>>()
    };
    let mut p = chord([20.0, 0.0, 10.0], [60, 64, 67]);
    p.extend(chord([3000.0, 3200.0, 3400.0], [65, 69, 72]));
    let r = judge(&s, &p, FREE);
    assert_eq!(statuses(&r), [Hit; 6]);
    assert_eq!(r.strikes[0].together, Some(true));
    assert_eq!(r.strikes[1].together, Some(false));
    // Bir notası yanlış akor.
    p[1].midi = 63;
    let r = judge(&s, &p, FREE);
    assert_eq!(statuses(&r), [Hit, Missing, Hit, Hit, Hit, Hit]);
    assert_eq!(r.extra, [1]);
}

#[test]
fn a_free_run_in_progress_waits_for_the_rest() {
    let run = KeyRun {
        now_ms: Some(9999.0),
        ..FREE
    };
    let s = right("C4 E4/G4 C5");
    let at = |keys: &[i64]| statuses(&judge(&s, &slowly(keys), run));
    assert_eq!(at(&[]), [Pending; 4]);
    assert_eq!(at(&[60]), [Hit, Pending, Pending, Pending]);
    // Akor tamamlanıyor olabilir; sonraki nota gelince eksik kesinleşir.
    assert_eq!(at(&[60, 67]), [Hit, Pending, Hit, Pending]);
    assert_eq!(at(&[60, 67, 72]), [Hit, Missing, Hit, Hit]);
    assert_eq!(at(&[61]), [Pending; 4]);
}

// ---- Bozuk girdi ----

#[test]
fn bad_input_is_refused_whole() {
    let s = right("C4");
    let fails = |p: KeyPress, run: KeyRun| judge_keys(&s, &[p], &run).unwrap_err();
    let ok = press(60, 0.0, 10.0);
    for bad in [
        press(-1, 0.0, 1.0),
        press(128, 0.0, 1.0),
        press(60, f64::NAN, 1.0),
        press(60, 0.0, f64::INFINITY),
        press(60, 5.0, 4.0),
    ] {
        assert_eq!(fails(bad, DONE), KeyJudgeError::BadPress);
    }
    for (bpm, start_ms) in [
        (0.0, 0.0),
        (f64::NAN, 0.0),
        (1001.0, 0.0),
        (60.0, f64::INFINITY),
    ] {
        let run = KeyRun {
            clock: Some(KeyClock { bpm, start_ms }),
            ..DONE
        };
        assert_eq!(fails(ok, run), KeyJudgeError::BadTempo);
    }
    let run = KeyRun {
        now_ms: Some(f64::NAN),
        ..DONE
    };
    assert_eq!(fails(ok, run), KeyJudgeError::BadTempo);
    assert_eq!(
        fails(ok, KeyRun { level: 5, ..DONE }),
        KeyJudgeError::BadLevel
    );
    let long = right(&format!("{}| ×20", "C4 D4 ".repeat(25)));
    let many = slowly(&[60; 250]);
    assert_eq!(
        judge_keys(&long, &many, &FREE).unwrap_err(),
        KeyJudgeError::TooLong
    );
    assert!(judge_keys(&long, &many, &DONE).is_ok());
    let flood = vec![press(60, 0.0, 1.0); 20_001];
    assert_eq!(
        judge_keys(&right("C4"), &flood, &DONE).unwrap_err(),
        KeyJudgeError::TooLong
    );
}

// ---- Ders verisi ----

struct Lesson {
    id: String,
    sequence: Option<String>,
    bpm: Option<f64>,
    hands: Option<(Option<String>, Option<String>)>,
}

fn lessons() -> Vec<Lesson> {
    let root = concat!(env!("CARGO_MANIFEST_DIR"), "/../../content/v1");
    let mut out = Vec::new();
    for course in std::fs::read_dir(root).unwrap() {
        let course = course.unwrap().path();
        if !course.is_dir() {
            continue;
        }
        for file in std::fs::read_dir(course).unwrap() {
            let file = file.unwrap().path();
            if file.extension().is_none_or(|e| e != "json") {
                continue;
            }
            let doc: Value =
                serde_json::from_str(&std::fs::read_to_string(&file).unwrap()).unwrap();
            let practice = &doc["practice"];
            let text = |v: &Value| v.as_str().map(str::to_string);
            let hands = practice.get("hands").map(|h| {
                assert!(h.is_object(), "{file:?}");
                (text(&h["right"]), text(&h["left"]))
            });
            // O2-166: sınavın piyanoda çalınan yazılı bölümleri de birer satırdır.
            for (i, part) in practice["sections"]
                .as_array()
                .into_iter()
                .flatten()
                .enumerate()
            {
                if let Some(h) = part.get("hands") {
                    out.push(Lesson {
                        id: format!("{}/{i}", doc["id"].as_str().unwrap()),
                        sequence: text(&part["sequence"]),
                        bpm: part["tempo"]["target"].as_f64(),
                        hands: Some((text(&h["right"]), text(&h["left"]))),
                    });
                }
            }
            out.push(Lesson {
                id: doc["id"].as_str().unwrap_or_default().to_string(),
                sequence: text(&practice["sequence"]),
                bpm: practice["tempo"]["target"].as_f64(),
                hands,
            });
        }
    }
    out.sort_by(|a, b| a.id.cmp(&b.id));
    out
}

fn schedule(l: &Lesson) -> Option<KeySchedule> {
    let (r, left) = l.hands.as_ref()?;
    Some(
        KeySchedule::parse(r.as_deref(), left.as_deref())
            .unwrap_or_else(|e| panic!("{}: {}", l.id, e.0)),
    )
}

/// Ekrandaki dizide yazmayan, birlikte basılan notalar yalnız bu derslerde var:
/// mikrofon dizisi tek seslidir, görev metni ikinci sesi söyler.
const MORE_THAN_THE_SEQUENCE: [(&str, usize); 8] = [
    ("pno-s2-m08-01", 18),
    ("pno-s2-m08-05", 14),
    ("pno-s2-m08-11", 1),
    ("pno-s2-m08-12", 27),
    ("pno-s2-m08-13", 7),
    ("pno-s3-m10-10", 30),
    ("pno-s3-m14-03", 58),
    ("pno-s3-m14-11", 31),
];

#[test]
fn hand_lines_play_what_the_lesson_shows() {
    let mut count = 0;
    let mut more = Vec::new();
    for l in lessons() {
        let Some(s) = schedule(&l) else { continue };
        count += 1;
        assert!(l.id.starts_with("pno-"), "{}", l.id);
        let sequence = l.sequence.as_deref().expect("hands bir dizi ister");
        // Akorlu diziyi mikrofon ayrıştırıcısı reddeder; tek el gibi okunur.
        let (shown, beats) = match PracticeScore::parse(sequence, false) {
            Ok(score) => (
                score
                    .events
                    .iter()
                    .filter(|e| e.kind == EventKind::Pitch)
                    .map(|e| (e.start_beat, e.midi.unwrap()))
                    .collect::<Vec<_>>(),
                score.total_beats,
            ),
            Err(_) => {
                let k = right(sequence);
                let notes = k.targets.iter().map(|t| (t.start_beat, t.midi)).collect();
                (notes, k.total_beats)
            }
        };
        assert_eq!(s.total_beats, beats, "{}", l.id);
        for (beat, midi) in &shown {
            assert!(
                s.targets
                    .iter()
                    .any(|t| t.midi == *midi && (t.start_beat - beat).abs() < EPS),
                "{}: {midi} @ {beat} hiçbir elde yok",
                l.id
            );
        }
        if s.targets.len() != shown.len() {
            more.push((l.id.clone(), s.targets.len() - shown.len()));
        }
    }
    // 136 ders ve sınavların 6 yazılı bölümü.
    assert_eq!(count, 142);
    let expected: Vec<_> = MORE_THAN_THE_SEQUENCE
        .iter()
        .map(|(id, n)| (id.to_string(), *n))
        .collect();
    assert_eq!(more, expected);
}

#[test]
fn a_faultless_run_of_every_lesson_is_faultless() {
    for l in lessons() {
        let Some(s) = schedule(&l) else { continue };
        let bpm = l.bpm.unwrap_or(60.0);
        let beat = 60_000.0 / bpm;
        let play = |only: Option<i64>| -> Vec<KeyPress> {
            s.targets
                .iter()
                .map(|t| {
                    let down = 5000.0 + t.start_beat * beat;
                    let up = down + t.hold_beats * beat * 0.95;
                    press(only.unwrap_or(t.midi), down, up)
                })
                .collect()
        };
        for clock in [
            Some(KeyClock {
                bpm,
                start_ms: 5000.0,
            }),
            None,
        ] {
            let run = KeyRun { clock, ..DONE };
            let r = judge(&s, &play(None), run);
            assert!(r.targets.iter().all(|t| t.status == Hit), "{}", l.id);
            assert!(r.extra.is_empty(), "{}", l.id);
            assert_eq!(r.strikes.len(), s.strike_count, "{}", l.id);
            assert!(
                r.strikes.iter().all(|x| x.together != Some(false)),
                "{}",
                l.id
            );
            for (t, o) in s.targets.iter().zip(&r.targets) {
                let want =
                    (clock.is_some() && t.release != Release::Free).then_some(KeyLength::Right);
                assert_eq!(o.length, want, "{} {t:?}", l.id);
                assert_ne!(o.on_time, Some(false), "{} {t:?}", l.id);
            }
        }
        // Aynı anlarda, hiçbir derste olmayan tek tuş (La0).
        let clock = Some(KeyClock {
            bpm,
            start_ms: 5000.0,
        });
        let r = judge(&s, &play(Some(21)), KeyRun { clock, ..DONE });
        assert!(r.targets.iter().all(|t| t.status == Missing), "{}", l.id);
        assert_eq!(r.extra.len(), s.targets.len(), "{}", l.id);
    }
}
