//! OST-012 / O2-085: aynı dersin iki kaydı alan alan birleşir.
//!
//! Kanıtlanan: varış sırası ve gruplama sonucu değiştirmez, aynı kaydı yeniden
//! göndermek hiçbir şey değiştirmez, hiçbir ders ya da geçiş kaybolmaz, iki
//! tarafta da olmayan başarı üretilmez, çalışma sayısı iki kez sayılmaz ve
//! O2-084 silme kuralları sürer. Beklenti girdilerden hesaplanır.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code, unused_imports)]
#[path = "../../src/sync/mod.rs"]
mod sync;

use proptest::prelude::*;
use sync::{Entry, Ledger, Payload};

const YEAR: i64 = 365 * 24 * 3600 * 1000;
const NOW: i64 = 1_800_000_000_000;

// Kanıt kodları (Dart `V1CheckEvidence` bildirim sırası).
const SELF_REPORT: u8 = 0;
const TUNER: u8 = 1;
const DRILL: u8 = 2;
const TEST: u8 = 3;

fn entry(lesson: &str, generation: u64, at: i64, dev: &str, payload: Payload) -> Entry {
    Entry {
        course_id: "k".into(),
        lesson_id: lesson.into(),
        generation,
        updated_at: at,
        device_id: dev.into(),
        deleted: false,
        payload,
    }
}

fn tomb(lesson: &str, generation: u64, at: i64, dev: &str) -> Entry {
    Entry {
        deleted: true,
        ..entry(lesson, generation, at, dev, Payload::default())
    }
}

fn single(e: Entry) -> Ledger {
    let mut l = Ledger::new("a");
    l.upsert(e);
    l
}

fn m(a: &Ledger, b: &Ledger) -> Ledger {
    a.merge(b).unwrap()
}

/// Tüm varış sıraları.
fn permutations(n: usize) -> Vec<Vec<usize>> {
    if n == 0 {
        return vec![vec![]];
    }
    let mut out = Vec::new();
    for p in permutations(n - 1) {
        for i in 0..n {
            let mut q = p.clone();
            q.insert(i, n - 1);
            out.push(q);
        }
    }
    out
}

/// Ölçülmüş tek denemenin sonucu.
fn best(accuracy: u16, heard: u16, bpm: Option<u16>) -> Payload {
    Payload {
        best_accuracy_permille: Some(accuracy),
        best_heard_permille: Some(heard),
        best_bpm: bpm,
        ..Payload::default()
    }
}

fn runs(runs: u32) -> Payload {
    Payload {
        runs,
        ..Payload::default()
    }
}

fn check(code: u8, at: i64) -> Payload {
    Payload {
        check: Some((code, at)),
        ..Payload::default()
    }
}

/// Her satır: aynı nesilde canlı kayıtlar ve birleşmiş yük. İlk kaydın saati
/// en yeni, sonrakiler giderek eskidir; her varış sırası ve saatlerin tersi
/// denenir, yük hiçbirine bağlı olmamalı.
#[test]
fn field_rules_table() {
    let passed = |at, bpm| Payload {
        passed_at: Some(at),
        passed_bpm: Some(bpm),
        ..Payload::default()
    };
    let completed = |at, bpm| Payload {
        completed_at: Some(at),
        completed_bpm: Some(bpm),
        ..passed(at, bpm)
    };
    let table: Vec<(&str, Vec<Payload>, Payload)> = vec![
        (
            "çalışma sayısı toplanmaz: ayırt edilemeyen kopyalarda alt sınır",
            vec![runs(3), runs(4)],
            runs(4),
        ),
        (
            "aynı kayıt üç kez gelir: sayı artmaz",
            vec![runs(3), runs(3), runs(3)],
            runs(3),
        ),
        (
            "tek denemelik kayıtlar, hızlı ama eksik + yavaş ve doğru: hayalî rekor yok",
            vec![best(500, 990, None), best(950, 900, Some(60))],
            best(950, 900, Some(60)),
        ),
        (
            "iki geçer deneme: tempo ile doğruluk aynı taraftan gelir",
            vec![best(1000, 1000, Some(60)), best(850, 900, Some(120))],
            best(850, 900, Some(120)),
        ),
        (
            "aynı tempo: doğruluğu yüksek taraf bütün gelir",
            vec![best(850, 1000, Some(80)), best(900, 820, Some(80))],
            best(900, 820, Some(80)),
        ),
        (
            "geçmemiş iki deneme: doğruluk ile duyulma karışmaz",
            vec![best(700, 300, None), best(400, 900, None)],
            best(700, 300, None),
        ),
        (
            "bir telefonda geçilen ders öbürünün yeni denemesiyle kaybolmaz",
            vec![
                Payload {
                    runs: 1,
                    ..best(400, 900, None)
                },
                Payload {
                    runs: 5,
                    best_accuracy_permille: Some(900),
                    best_heard_permille: Some(950),
                    best_bpm: Some(80),
                    ..passed(NOW, 80)
                },
            ],
            Payload {
                runs: 5,
                best_accuracy_permille: Some(900),
                best_heard_permille: Some(950),
                best_bpm: Some(80),
                ..passed(NOW, 80)
            },
        ),
        (
            "ilk geçiş kalır, temposu onunla gelir",
            vec![passed(NOW + 5, 120), passed(NOW, 60)],
            passed(NOW, 60),
        ),
        (
            "bir taraf geçti, öbürü hedef tempoda bitirdi: ikisi de kalır",
            vec![passed(NOW, 60), completed(NOW + 9, 100)],
            Payload {
                completed_at: Some(NOW + 9),
                completed_bpm: Some(100),
                ..passed(NOW, 60)
            },
        ),
        (
            "aynı an, temposu bilinmeyen: bilinen tempo kalır",
            vec![
                Payload {
                    passed_at: Some(NOW),
                    ..Payload::default()
                },
                passed(NOW, 60),
            ],
            passed(NOW, 60),
        ),
        (
            "aynı an, iki tempo: yüksek olan",
            vec![passed(NOW, 60), passed(NOW, 120)],
            passed(NOW, 120),
        ),
        (
            "saat bir yıl ileri ya da geri: geçiş de bitirme de kaybolmaz",
            vec![completed(NOW + YEAR, 100), passed(NOW - YEAR, 60), runs(2)],
            Payload {
                runs: 2,
                completed_at: Some(NOW + YEAR),
                completed_bpm: Some(100),
                ..passed(NOW - YEAR, 60)
            },
        ),
        (
            "son çalışma anı: en yenisi",
            vec![
                Payload {
                    last_run_at: Some(NOW),
                    ..Payload::default()
                },
                Payload {
                    last_run_at: Some(NOW + 1),
                    ..Payload::default()
                },
                Payload::default(),
            ],
            Payload {
                last_run_at: Some(NOW + 1),
                ..Payload::default()
            },
        ),
        (
            "ölçülen sınav geçişi daha eski öz bildirime yenilmez",
            vec![check(SELF_REPORT, NOW - 5), check(TEST, NOW)],
            check(TEST, NOW),
        ),
        (
            "akort ölçümü alıştırma geçişinden güçlüdür",
            vec![check(DRILL, NOW - 5), check(TUNER, NOW)],
            check(TUNER, NOW),
        ),
        (
            "alıştırma geçişi öz bildirimin yerini alır",
            vec![check(SELF_REPORT, NOW - 5), check(DRILL, NOW)],
            check(DRILL, NOW),
        ),
        (
            "aynı güçte ilk kontrol kalır",
            vec![check(SELF_REPORT, NOW), check(SELF_REPORT, NOW - 5)],
            check(SELF_REPORT, NOW - 5),
        ),
        (
            "bilinmeyen kod ölçülmüş sayılmaz, bilineni düşürmez",
            vec![check(200, NOW - 5), check(SELF_REPORT, NOW)],
            check(SELF_REPORT, NOW),
        ),
        (
            "öz bildirim ölçülmüş geçiş üretmez",
            vec![check(SELF_REPORT, NOW), best(700, 700, None)],
            Payload {
                check: Some((SELF_REPORT, NOW)),
                ..best(700, 700, None)
            },
        ),
    ];
    for (name, payloads, expected) in table {
        let n = payloads.len();
        for clocks_reversed in [false, true] {
            let entries: Vec<Entry> = payloads
                .iter()
                .enumerate()
                .map(|(i, p)| {
                    let age = if clocks_reversed { i } else { n - i };
                    let at = NOW + YEAR * i64::try_from(age).unwrap();
                    entry("l", 0, at, &format!("d{i}"), p.clone())
                })
                .collect();
            for order in permutations(n) {
                let merged = order.iter().fold(Ledger::new("a"), |acc, &i| {
                    m(&acc, &single(entries[i].clone()))
                });
                assert_eq!(
                    merged.get("k", "l").unwrap().payload,
                    expected,
                    "{name} (sıra {order:?}, saatler ters {clocks_reversed})"
                );
            }
        }
    }
}

/// Eski nesil ile mezar taşı alan birleştirmeye girmez.
#[test]
fn fields_never_cross_a_generation_or_a_tombstone() {
    let old = Payload {
        runs: 9,
        passed_at: Some(1),
        passed_bpm: Some(90),
        check: Some((TEST, 1)),
        ..best(990, 990, Some(90))
    };
    let events = [
        entry("l", 0, NOW + YEAR, "d3", old.clone()),
        tomb("l", 1, NOW, "d1"),
        entry("l", 1, NOW + YEAR, "d2", old),
        entry("l", 2, NOW - YEAR, "d1", runs(1)),
    ];
    for order in permutations(events.len()) {
        let all = order.iter().fold(Ledger::new("a"), |acc, &i| {
            m(&acc, &single(events[i].clone()))
        });
        assert_eq!(all.get("k", "l"), Some(&events[3]), "sıra {order:?}");
        let no_restart = order
            .iter()
            .filter(|&&i| i != 3)
            .fold(Ledger::new("a"), |acc, &i| {
                m(&acc, &single(events[i].clone()))
            });
        assert_eq!(no_restart.get("k", "l"), Some(&events[1]), "sıra {order:?}");
    }
}

/// Dar değer aralığı: eşitlikler ve çakışmalar sık çıkar.
fn payload() -> impl Strategy<Value = Payload> {
    let small = || prop::option::of(0..3_u16);
    let at = || prop::option::of(0..3_i64);
    (
        (0..4_u32, small(), small(), small(), at()),
        (at(), small(), at(), small()),
        prop::option::of((0..5_u8, 0..3_i64)),
    )
        .prop_map(
            |(
                (runs, best_accuracy_permille, best_heard_permille, best_bpm, last_run_at),
                (passed_at, passed_bpm, completed_at, completed_bpm),
                check,
            )| Payload {
                runs,
                best_accuracy_permille,
                best_heard_permille,
                best_bpm,
                last_run_at,
                passed_at,
                passed_bpm,
                completed_at,
                completed_bpm,
                check,
            },
        )
}

fn any_entry() -> impl Strategy<Value = Entry> {
    (
        0..3_u8,
        0..3_u64,
        0..3_i64,
        0..3_u8,
        prop::bool::weighted(0.2),
        payload(),
    )
        .prop_map(|(lesson, generation, at, dev, deleted, payload)| Entry {
            deleted,
            // Mezar taşı bozuk biçimde yük de taşıyabilir; yasalar yine geçerli.
            payload,
            ..entry(
                &format!("l{lesson}"),
                generation,
                at,
                &format!("d{dev}"),
                Payload::default(),
            )
        })
}

fn ledger(entries: &[Entry]) -> Ledger {
    let mut l = Ledger::new("a");
    for e in entries {
        l.upsert(e.clone());
    }
    l
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(1024))]

    /// Rastgele defterler: cebir yasaları ve her sonucun kaynağı.
    #[test]
    fn merge_laws_and_provenance(
        a in prop::collection::vec(any_entry(), 0..6),
        b in prop::collection::vec(any_entry(), 0..6),
        c in prop::collection::vec(any_entry(), 0..6),
    ) {
        let (x, y, z) = (ledger(&a), ledger(&b), ledger(&c));
        let xy = m(&x, &y);
        prop_assert_eq!(&xy, &m(&y, &x), "değişme");
        prop_assert_eq!(m(&xy, &z), m(&x, &m(&y, &z)), "birleşme");
        prop_assert_eq!(&m(&x, &x), &x, "kendisiyle");
        prop_assert_eq!(&m(&xy, &y), &xy, "tekrar gönderim");
        prop_assert_eq!(&m(&xy, &x), &xy, "tekrar gönderim");

        let inputs: Vec<&Entry> = a.iter().chain(&b).chain(&c).collect();
        let all = m(&xy, &z);
        for lesson in ["l0", "l1", "l2"] {
            let same: Vec<&Entry> =
                inputs.iter().copied().filter(|e| e.lesson_id == lesson).collect();
            let Some(top) = same.iter().map(|e| (e.generation, e.deleted)).max() else {
                prop_assert!(all.get("k", lesson).is_none(), "hiç olmayan ders");
                continue;
            };
            let got = all.get("k", lesson);
            prop_assert!(got.is_some(), "ders kayboldu");
            let got = got.unwrap();
            prop_assert_eq!((got.generation, got.deleted), top, "silme kuralı");
            let src: Vec<&Entry> = same
                .into_iter()
                .filter(|e| (e.generation, e.deleted) == top)
                .collect();
            let (p, ps) = (&got.payload, src.iter().map(|e| &e.payload).collect::<Vec<_>>());

            // Kaynak: birbirine bağlı alanlar tek bir girdiden bütün gelir.
            prop_assert!(src.iter().any(|e| (e.updated_at, &e.device_id)
                == (got.updated_at, &got.device_id)));
            prop_assert!(ps.iter().any(|q|
                (q.best_accuracy_permille, q.best_heard_permille, q.best_bpm)
                    == (p.best_accuracy_permille, p.best_heard_permille, p.best_bpm)),
                "hayalî rekor");
            prop_assert!(ps.iter().any(|q|
                (q.passed_at, q.passed_bpm) == (p.passed_at, p.passed_bpm)));
            prop_assert!(ps.iter().any(|q|
                (q.completed_at, q.completed_bpm) == (p.completed_at, p.completed_bpm)));
            prop_assert!(ps.iter().any(|q| q.check == p.check));

            // Kayıp yok: bir tarafta olan geçiş, kontrol ve en iyi tempo kalır.
            prop_assert_eq!(p.passed_at.is_some(), ps.iter().any(|q| q.passed_at.is_some()));
            prop_assert_eq!(
                p.completed_at.is_some(),
                ps.iter().any(|q| q.completed_at.is_some())
            );
            prop_assert_eq!(p.check.is_some(), ps.iter().any(|q| q.check.is_some()));
            prop_assert_eq!(p.best_bpm, ps.iter().filter_map(|q| q.best_bpm).max());
            prop_assert_eq!(p.last_run_at, ps.iter().filter_map(|q| q.last_run_at).max());

            // Çift sayım yok, geri düşme de yok.
            prop_assert_eq!(Some(p.runs), ps.iter().map(|q| q.runs).max());
        }
    }
}

const DEVICES: usize = 3;

#[derive(Clone, Debug)]
enum Op {
    /// (cihaz, doğruluk, tempo): geçme 800, hedef tempo 100.
    Run(usize, u16, u16),
    /// (cihaz, kanıt kodu).
    Check(usize, u8),
    Pull(usize, usize),
}

fn op() -> impl Strategy<Value = Op> {
    let d = 0..DEVICES;
    prop_oneof![
        4 => (d.clone(), 600..=1000_u16, 50..=120_u16).prop_map(|(d, a, b)| Op::Run(d, a, b)),
        1 => (d.clone(), 0..4_u8).prop_map(|(d, c)| Op::Check(d, c)),
        4 => (d.clone(), d).prop_map(|(a, b)| Op::Pull(a, b)),
    ]
}

/// Dart `V1PracticeRecord.withRun` ile aynı katlama.
fn with_run(old: &Payload, accuracy: u16, bpm: u16, at: i64) -> Payload {
    let passes = accuracy >= 800;
    let completes = passes && bpm >= 100;
    let mut p = old.clone();
    p.runs += 1;
    p.best_accuracy_permille = p.best_accuracy_permille.max(Some(accuracy));
    p.best_heard_permille = p.best_heard_permille.max(Some(accuracy));
    p.last_run_at = Some(at);
    if passes {
        p.best_bpm = p.best_bpm.max(Some(bpm));
        if p.passed_at.is_none() {
            (p.passed_at, p.passed_bpm) = (Some(at), Some(bpm));
        }
    }
    if completes && p.completed_at.is_none() {
        (p.completed_at, p.completed_bpm) = (Some(at), Some(bpm));
    }
    p
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(512))]

    /// Saatleri kaymış telefonlar çalışır ve rastgele, tekrar tekrar eşitlenir;
    /// sonuç gerçekten yapılmış denemelerle karşılaştırılır.
    #[test]
    fn device_histories_keep_every_success_and_count_nothing_twice(
        skew in prop::array::uniform3(-YEAR..YEAR),
        ops in prop::collection::vec(op(), 0..50),
    ) {
        let mut devices: Vec<Ledger> = (0..DEVICES).map(|_| Ledger::new("a")).collect();
        let mut attempts = Vec::new();
        let mut checks = Vec::new();
        let mut own_runs = [0_u32; DEVICES];
        for (step, op) in ops.iter().enumerate() {
            let now = NOW + i64::try_from(step).unwrap() * 1000;
            let current = |d: usize, devices: &[Ledger]| {
                devices[d].get("k", "l").map(|e| e.payload.clone()).unwrap_or_default()
            };
            match *op {
                Op::Run(d, accuracy, bpm) => {
                    let at = now + skew[d];
                    let next = with_run(&current(d, &devices), accuracy, bpm, at);
                    devices[d].upsert(entry("l", 0, at, &format!("d{d}"), next));
                    attempts.push((at, accuracy, bpm));
                    own_runs[d] += 1;
                }
                Op::Check(d, code) => {
                    let at = now + skew[d];
                    let next = Payload { check: Some((code, at)), ..current(d, &devices) };
                    devices[d].upsert(entry("l", 0, at, &format!("d{d}"), next));
                    checks.push((code, at));
                }
                Op::Pull(a, b) => {
                    let before = current(a, &devices).runs;
                    devices[a] = m(&devices[a], &devices[b]);
                    prop_assert!(current(a, &devices).runs >= before);
                }
            }
        }
        let all = devices.iter().fold(Ledger::new("a"), |acc, l| m(&acc, l));
        let back = devices.iter().rev().fold(Ledger::new("a"), |acc, l| m(&acc, l));
        prop_assert_eq!(&all, &back);
        for l in &devices {
            prop_assert_eq!(&m(&all, l), &all, "yeniden gönderim");
        }
        let Some(e) = all.get("k", "l") else {
            prop_assert!(attempts.is_empty() && checks.is_empty(), "ders kayboldu");
            return Ok(());
        };
        let p = &e.payload;

        // Çift sayım 0: gerçek toplamı aşmaz, hiçbir telefonun kendi sayısının altına düşmez.
        prop_assert!(p.runs <= u32::try_from(attempts.len()).unwrap());
        prop_assert!(p.runs >= own_runs.iter().copied().max().unwrap());

        // Geçiş: ancak ve ancak gerçekten geçilmişse, gerçek bir denemenin anı ve temposuyla.
        let passes: Vec<_> = attempts.iter().filter(|(_, a, _)| *a >= 800).collect();
        prop_assert_eq!(p.passed_at.is_some(), !passes.is_empty());
        if let Some(at) = p.passed_at {
            prop_assert!(passes.iter().any(|(t, _, b)| (*t, Some(*b)) == (at, p.passed_bpm)));
        }
        let completions: Vec<_> = passes.iter().filter(|(_, _, b)| *b >= 100).collect();
        prop_assert_eq!(p.completed_at.is_some(), !completions.is_empty());
        if let Some(at) = p.completed_at {
            prop_assert!(completions.iter().any(|(t, _, b)| (*t, Some(*b)) == (at, p.completed_bpm)));
        }
        prop_assert_eq!(p.best_bpm, passes.iter().map(|(_, _, b)| *b).max());
        // Tempo varsa doğruluk da geçen bir taraftandır.
        prop_assert!(p.best_bpm.is_none() || p.best_accuracy_permille >= Some(800));

        // Ders kontrolü: gerçekten yapılmış, eldeki en güçlü kanıt.
        let strength = |c: u8| match c { SELF_REPORT => 0, DRILL => 1, TUNER | TEST => 2, _ => 9 };
        prop_assert_eq!(p.check.is_some(), !checks.is_empty());
        if let Some(c) = p.check {
            prop_assert!(checks.contains(&c));
            prop_assert_eq!(Some(strength(c.0)), checks.iter().map(|k| strength(k.0)).max());
        }
    }
}
