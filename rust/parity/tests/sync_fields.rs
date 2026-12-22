//! OST-012 / O2-085: aynı dersin iki kaydı alan alan birleşir.
//!
//! Kanıtlanan: varış sırası ve gruplama sonucu değiştirmez, aynı kaydı yeniden
//! göndermek hiçbir şey değiştirmez, hiçbir ders ya da geçiş kaybolmaz, iki
//! tarafta da olmayan başarı üretilmez, her çalışma bir kez sayılır ve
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
use std::collections::BTreeMap;
use sync::{Attempt, Check, Entry, Ledger, Part, Pass, Payload};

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

/// Eski üç ayrı en yüksek değer.
fn highs(accuracy: u32, heard: u32, bpm: Option<u16>) -> Payload {
    Payload {
        best_accuracy_millionths: Some(accuracy),
        best_heard_millionths: Some(heard),
        best_bpm: bpm,
        ..Payload::default()
    }
}

/// 20 notalık, hepsi duyulmuş deneme.
fn attempt(passed: bool, bpm: u16, correct: u32) -> Attempt {
    Attempt {
        passed,
        bpm,
        correct,
        different: 20 - correct,
        unheard: 0,
        at: NOW,
    }
}

fn bests<const N: usize>(entries: [(u32, Attempt); N]) -> Payload {
    Payload {
        bests: BTreeMap::from(entries),
        ..Payload::default()
    }
}

fn runs<const N: usize>(base: u32, by_device: [(&str, u32); N]) -> Payload {
    Payload {
        runs_base: base,
        runs_by_device: by_device
            .into_iter()
            .map(|(id, n)| (id.to_owned(), n))
            .collect(),
        ..Payload::default()
    }
}

fn check(evidence: u8, at: i64) -> Payload {
    versioned_check(evidence, at, None)
}

fn versioned_check(evidence: u8, at: i64, criteria: Option<u32>) -> Payload {
    Payload {
        check: Some(Check {
            evidence,
            at,
            criteria,
        }),
        ..Payload::default()
    }
}

fn pass(at: i64, bpm: u16) -> Option<Pass> {
    versioned_pass(at, bpm, None)
}

fn versioned_pass(at: i64, bpm: u16, criteria: Option<u32>) -> Option<Pass> {
    Some(Pass {
        at,
        bpm: Some(bpm),
        criteria,
    })
}

fn passed(at: i64, bpm: u16) -> Payload {
    Payload {
        passed: pass(at, bpm),
        ..Payload::default()
    }
}

fn completed(at: i64, bpm: u16) -> Payload {
    Payload {
        completed: pass(at, bpm),
        ..passed(at, bpm)
    }
}

fn part(passed: bool, at: i64) -> Part {
    Part {
        passed,
        at,
        criteria: Some(1),
    }
}

fn parts<const N: usize>(entries: [(u32, Part); N]) -> Payload {
    Payload {
        parts: BTreeMap::from(entries),
        ..Payload::default()
    }
}

/// Her satır: aynı nesilde canlı kayıtlar ve birleşmiş yük. İlk kaydın saati
/// en yeni, sonrakiler giderek eskidir; her varış sırası ve saatlerin tersi
/// denenir, yük hiçbirine bağlı olmamalı.
#[test]
fn field_rules_table() {
    let table: Vec<(&str, Vec<Payload>, Payload)> = vec![
        (
            "eski toplamlar toplanmaz: ayırt edilemeyen kopyalarda alt sınır",
            vec![runs(3, []), runs(4, [])],
            runs(4, []),
        ),
        (
            "4'te eşitlenmiş iki telefon birer kez daha çalışır: 6",
            vec![runs(4, [("a", 1)]), runs(4, [("b", 1)])],
            runs(4, [("a", 1), ("b", 1)]),
        ),
        (
            "aynı kayıt üç kez gelir: sayı artmaz",
            vec![
                runs(4, [("a", 1)]),
                runs(4, [("a", 1)]),
                runs(4, [("a", 1)]),
            ],
            runs(4, [("a", 1)]),
        ),
        (
            "aynı cihazın eski ve yeni kopyası: büyüğü",
            vec![runs(0, [("a", 5), ("b", 1)]), runs(0, [("a", 3), ("b", 2)])],
            runs(0, [("a", 5), ("b", 2)]),
        ),
        (
            "iki geçer deneme: 120'de %85, hiçbir zaman 120'de %100 değil",
            vec![
                bests([(1, attempt(true, 60, 20))]),
                bests([(1, attempt(true, 120, 17))]),
            ],
            bests([(1, attempt(true, 120, 17))]),
        ),
        (
            "bütün ama geçmeyen hızlı deneme geçeni yenmez",
            vec![
                bests([(1, attempt(false, 140, 8))]),
                bests([(1, attempt(true, 120, 17))]),
            ],
            bests([(1, attempt(true, 120, 17))]),
        ),
        (
            "ölçüt sürümleri karşılaştırılmaz: ikisi de kalır",
            vec![
                bests([(1, attempt(true, 120, 17))]),
                bests([(2, attempt(true, 80, 20))]),
            ],
            bests([(1, attempt(true, 120, 17)), (2, attempt(true, 80, 20))]),
        ),
        (
            "eski üç en yüksek ayrı ayrı kalır, deneme sayılmaz",
            vec![
                highs(1_000_000, 990_000, Some(60)),
                highs(850_000, 1_000_000, Some(120)),
                bests([(1, attempt(true, 100, 18))]),
            ],
            Payload {
                bests: BTreeMap::from([(1, attempt(true, 100, 18))]),
                ..highs(1_000_000, 1_000_000, Some(120))
            },
        ),
        (
            "yeni sürüm eski geçişi geri almaz",
            vec![
                Payload {
                    passed: versioned_pass(NOW + 5, 80, Some(2)),
                    ..Payload::default()
                },
                passed(NOW, 120),
            ],
            passed(NOW, 120),
        ),
        (
            "geçişte her şey eşit: yüksek sürüm, sürümsüz en düşük",
            vec![
                passed(NOW, 60),
                Payload {
                    passed: versioned_pass(NOW, 60, Some(1)),
                    ..Payload::default()
                },
            ],
            Payload {
                passed: versioned_pass(NOW, 60, Some(1)),
                ..Payload::default()
            },
        ),
        (
            "kontrolde sürüm yalnız tam eşitlikte seçer",
            vec![
                versioned_check(TEST, NOW, None),
                versioned_check(TEST, NOW, Some(1)),
                versioned_check(TEST, NOW + 1, Some(9)),
                versioned_check(DRILL, NOW - 1, Some(9)),
            ],
            versioned_check(TEST, NOW, Some(1)),
        ),
        (
            "iki telefonda geçilen bölümler birleşir, bilinmeyen sıra korunur",
            vec![
                parts([
                    (0, part(true, NOW)),
                    (1, part(true, NOW + 1)),
                    (2, part(false, NOW + 9)),
                ]),
                parts([
                    (2, part(true, NOW + 2)),
                    (3, part(true, NOW + 3)),
                    (99, part(true, NOW)),
                ]),
            ],
            parts([
                (0, part(true, NOW)),
                (1, part(true, NOW + 1)),
                (2, part(true, NOW + 2)),
                (3, part(true, NOW + 3)),
                (99, part(true, NOW)),
            ]),
        ),
        (
            "bölümde iki geçişin erkeni, iki kalışın geçi",
            vec![
                parts([(0, part(true, NOW + 5)), (1, part(false, NOW))]),
                parts([(0, part(true, NOW)), (1, part(false, NOW + 5))]),
            ],
            parts([(0, part(true, NOW)), (1, part(false, NOW + 5))]),
        ),
        (
            "bir telefonda geçilen ders öbürünün yeni denemesiyle kaybolmaz",
            vec![
                Payload {
                    runs_base: 1,
                    ..highs(400_000, 900_000, None)
                },
                Payload {
                    runs_base: 5,
                    passed: pass(NOW, 80),
                    ..highs(900_000, 950_000, Some(80))
                },
            ],
            Payload {
                runs_base: 5,
                passed: pass(NOW, 80),
                ..highs(900_000, 950_000, Some(80))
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
                completed: pass(NOW + 9, 100),
                ..passed(NOW, 60)
            },
        ),
        (
            "aynı an, temposu bilinmeyen: bilinen tempo kalır",
            vec![
                Payload {
                    passed: Some(Pass {
                        at: NOW,
                        bpm: None,
                        criteria: None,
                    }),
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
            vec![
                completed(NOW + YEAR, 100),
                passed(NOW - YEAR, 60),
                runs(2, []),
            ],
            Payload {
                runs_base: 2,
                completed: pass(NOW + YEAR, 100),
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
            vec![check(SELF_REPORT, NOW), highs(700_000, 700_000, None)],
            Payload {
                check: check(SELF_REPORT, NOW).check,
                ..highs(700_000, 700_000, None)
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
        passed: pass(1, 90),
        check: check(TEST, 1).check,
        bests: bests([(1, attempt(true, 90, 20))]).bests,
        parts: parts([(0, part(true, 1))]).parts,
        ..runs(9, [("d3", 9)])
    };
    let events = [
        entry("l", 0, NOW + YEAR, "d3", old.clone()),
        tomb("l", 1, NOW, "d1"),
        entry("l", 1, NOW + YEAR, "d2", old),
        entry("l", 2, NOW - YEAR, "d1", runs(0, [("d1", 1)])),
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

/// Ortak düzen: Dart `BestAttempt` aynı dosyayı okur.
#[test]
fn best_attempt_order_is_the_shared_one() {
    let doc: serde_json::Value =
        serde_json::from_str(include_str!("../fixtures/best_attempt.v1.json")).unwrap();
    let count = |v: &serde_json::Value| u32::try_from(v.as_u64().unwrap()).unwrap();
    let read = |v: &serde_json::Value| Attempt {
        passed: v["passed"].as_bool().unwrap(),
        bpm: u16::try_from(count(&v["bpm"])).unwrap(),
        correct: count(&v["correct"]),
        different: count(&v["different"]),
        unheard: count(&v["unheard"]),
        at: v["at"].as_i64().unwrap(),
    };
    let cases = doc["cases"].as_array().unwrap();
    assert!(cases.len() >= 12);
    for case in cases {
        let (better, other) = (read(&case["better"]), read(&case["other"]));
        assert_eq!(better.better(other), better, "{}", case["name"]);
        assert_eq!(other.better(better), better, "{}", case["name"]);
    }
}

/// Dar değer aralığı: eşitlikler ve çakışmalar sık çıkar.
fn payload() -> impl Strategy<Value = Payload> {
    let small = || prop::option::of(0..3_u16);
    let wide = || prop::option::of(0..3_u32);
    let version = || prop::option::of(1..3_u32);
    let a_pass = move || {
        prop::option::of(
            (0..3_i64, small(), version()).prop_map(|(at, bpm, criteria)| Pass {
                at,
                bpm,
                criteria,
            }),
        )
    };
    // Notasız deneme de olabilir: yasalar bozuk girdide de geçerli.
    let counts = (0..3_u32, 0..3_u32, 0..3_u32);
    let an_attempt = (any::<bool>(), 0..3_u16, counts, 0..3_i64).prop_map(
        |(passed, bpm, (correct, different, unheard), at)| Attempt {
            passed,
            bpm,
            correct,
            different,
            unheard,
            at,
        },
    );
    let a_part = (any::<bool>(), 0..3_i64, version()).prop_map(|(passed, at, criteria)| Part {
        passed,
        at,
        criteria,
    });
    let a_check = (0..5_u8, 0..3_i64, version()).prop_map(|(evidence, at, criteria)| Check {
        evidence,
        at,
        criteria,
    });
    (
        (
            0..4_u32,
            prop::collection::btree_map("[a-c]", 0..4_u32, 0..3),
            wide(),
            wide(),
            small(),
            prop::collection::btree_map(1..3_u32, an_attempt, 0..3),
        ),
        (prop::option::of(0..3_i64), a_pass(), a_pass()),
        (
            prop::option::of(a_check),
            prop::collection::btree_map(0..3_u32, a_part, 0..3),
        ),
    )
        .prop_map(
            |(
                (runs_base, runs_by_device, accuracy, heard, best_bpm, bests),
                (last_run_at, passed, completed),
                (check, parts),
            )| Payload {
                runs_base,
                runs_by_device,
                best_accuracy_millionths: accuracy,
                best_heard_millionths: heard,
                best_bpm,
                bests,
                last_run_at,
                passed,
                completed,
                check,
                parts,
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
            for (version, best) in &p.bests {
                prop_assert!(
                    ps.iter().any(|q| q.bests.get(version) == Some(best)),
                    "hayalî rekor"
                );
            }
            prop_assert!(ps.iter().any(|q| q.passed == p.passed));
            prop_assert!(ps.iter().any(|q| q.completed == p.completed));
            prop_assert!(ps.iter().any(|q| q.check == p.check));
            for (index, part) in &p.parts {
                prop_assert!(ps.iter().any(|q| q.parts.get(index) == Some(part)));
            }

            // Kayıp yok: bir tarafta olan her başarı kalır, yüksekler düşmez.
            prop_assert_eq!(p.passed.is_some(), ps.iter().any(|q| q.passed.is_some()));
            prop_assert_eq!(p.completed.is_some(), ps.iter().any(|q| q.completed.is_some()));
            prop_assert_eq!(p.check.is_some(), ps.iter().any(|q| q.check.is_some()));
            prop_assert_eq!(p.best_bpm, ps.iter().filter_map(|q| q.best_bpm).max());
            prop_assert_eq!(
                p.best_accuracy_millionths,
                ps.iter().filter_map(|q| q.best_accuracy_millionths).max()
            );
            prop_assert_eq!(
                p.best_heard_millionths,
                ps.iter().filter_map(|q| q.best_heard_millionths).max()
            );
            prop_assert_eq!(p.last_run_at, ps.iter().filter_map(|q| q.last_run_at).max());
            for q in &ps {
                for (version, theirs) in &q.bests {
                    let mine = p.bests.get(version);
                    prop_assert!(mine.is_some(), "sürüm kayboldu");
                    prop_assert!(mine.unwrap().passed || !theirs.passed, "geçen deneme kayboldu");
                }
                for (index, theirs) in &q.parts {
                    let mine = p.parts.get(index);
                    prop_assert!(mine.is_some(), "bölüm kayboldu");
                    prop_assert!(mine.unwrap().passed || !theirs.passed, "geçilen bölüm kayboldu");
                }
            }

            // Çift sayım yok, geri düşme de yok.
            prop_assert_eq!(Some(p.runs_base), ps.iter().map(|q| q.runs_base).max());
            for id in ["a", "b", "c"] {
                prop_assert_eq!(
                    p.runs_by_device.get(id),
                    ps.iter().filter_map(|q| q.runs_by_device.get(id)).max()
                );
            }
        }
    }
}

const DEVICES: usize = 3;

#[derive(Clone, Debug)]
enum Op {
    /// (cihaz, doğru nota / 20, tempo): geçme 16, hedef tempo 100.
    Run(usize, u32, u16),
    /// (cihaz, kanıt kodu).
    Check(usize, u8),
    /// (cihaz, bölüm, geçti).
    Part(usize, u32, bool),
    Pull(usize, usize),
}

fn op() -> impl Strategy<Value = Op> {
    let d = 0..DEVICES;
    prop_oneof![
        4 => (d.clone(), 10..=20_u32, 50..=120_u16).prop_map(|(d, c, b)| Op::Run(d, c, b)),
        1 => (d.clone(), 0..4_u8).prop_map(|(d, c)| Op::Check(d, c)),
        2 => (d.clone(), 0..4_u32, any::<bool>()).prop_map(|(d, i, p)| Op::Part(d, i, p)),
        4 => (d.clone(), d).prop_map(|(a, b)| Op::Pull(a, b)),
    ]
}

/// Dart `V1PracticeRecord.withRun` ile aynı katlama.
fn with_run(old: &Payload, device: &str, run: Attempt) -> Payload {
    let mut p = old.clone();
    *p.runs_by_device.entry(device.to_owned()).or_insert(0) += 1;
    p.best_accuracy_millionths = p.best_accuracy_millionths.max(Some(run.correct * 50_000));
    p.best_heard_millionths = Some(1_000_000);
    p.last_run_at = Some(run.at);
    let best = p.bests.get(&1).map_or(run, |old| old.better(run));
    p.bests.insert(1, best);
    if run.passed {
        p.best_bpm = p.best_bpm.max(Some(run.bpm));
        p.passed = p.passed.or(pass(run.at, run.bpm));
        if run.bpm >= 100 {
            p.completed = p.completed.or(pass(run.at, run.bpm));
        }
    }
    p
}

/// Dart `mergeSectionResult`: geçen bölüm geçmiş kalır, yoksa sonuncusu.
fn with_part(old: &Payload, index: u32, result: Part) -> Payload {
    let mut p = old.clone();
    let slot = p.parts.entry(index).or_insert(result);
    if !slot.passed {
        *slot = result;
    }
    p
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(512))]

    /// Saatleri kaymış telefonlar aynı eski kopyadan (`base`) başlar, çalışır ve
    /// rastgele, tekrar tekrar eşitlenir; sonuç gerçekten yapılmış denemelerle
    /// karşılaştırılır.
    #[test]
    fn device_histories_keep_every_success_and_count_every_run_once(
        skew in prop::array::uniform3(-YEAR..YEAR),
        base in 0..5_u32,
        ops in prop::collection::vec(op(), 0..50),
    ) {
        let mut devices: Vec<Ledger> = (0..DEVICES)
            .map(|d| single(entry("l", 0, NOW - 1, &format!("d{d}"), runs(base, []))))
            .collect();
        let mut attempts: Vec<Attempt> = Vec::new();
        let mut checks = Vec::new();
        let mut results: Vec<(u32, Part)> = Vec::new();
        for (step, op) in ops.iter().enumerate() {
            let now = NOW + i64::try_from(step).unwrap() * 1000;
            let current = |d: usize, devices: &[Ledger]| {
                devices[d].get("k", "l").unwrap().payload.clone()
            };
            let write = |d: usize, devices: &mut [Ledger], next: Payload| {
                devices[d].upsert(entry("l", 0, now + skew[d], &format!("d{d}"), next));
            };
            match *op {
                Op::Run(d, correct, bpm) => {
                    let run = Attempt {
                        at: now + skew[d],
                        ..attempt(correct >= 16, bpm, correct)
                    };
                    let next = with_run(&current(d, &devices), &format!("d{d}"), run);
                    write(d, &mut devices, next);
                    attempts.push(run);
                }
                Op::Check(d, code) => {
                    let done = check(code, now + skew[d]).check;
                    let next = Payload { check: done, ..current(d, &devices) };
                    write(d, &mut devices, next);
                    checks.push(done.unwrap());
                }
                Op::Part(d, index, passed) => {
                    let result = part(passed, now + skew[d]);
                    let next = with_part(&current(d, &devices), index, result);
                    write(d, &mut devices, next);
                    results.push((index, result));
                }
                Op::Pull(a, b) => {
                    let before = current(a, &devices).runs();
                    devices[a] = m(&devices[a], &devices[b]);
                    prop_assert!(current(a, &devices).runs() >= before);
                }
            }
        }
        let all = devices.iter().fold(Ledger::new("a"), |acc, l| m(&acc, l));
        let back = devices.iter().rev().fold(Ledger::new("a"), |acc, l| m(&acc, l));
        prop_assert_eq!(&all, &back);
        for l in &devices {
            prop_assert_eq!(&m(&all, l), &all, "yeniden gönderim");
        }
        let p = &all.get("k", "l").unwrap().payload;

        // Her çalışma tam bir kez sayılır; eski toplam bir kez eklenir.
        prop_assert_eq!(p.runs(), u64::from(base) + u64::try_from(attempts.len()).unwrap());

        // En iyi deneme: gerçekten çalınmış, geçen varsa geçenlerin en hızlısı.
        prop_assert_eq!(p.bests.contains_key(&1), !attempts.is_empty());
        let passes: Vec<_> = attempts.iter().filter(|a| a.passed).collect();
        if let Some(best) = p.bests.get(&1) {
            prop_assert!(attempts.contains(best), "hayalî rekor");
            if let Some(fastest) = passes.iter().map(|a| a.bpm).max() {
                prop_assert_eq!((best.passed, best.bpm), (true, fastest));
            }
        }

        // Geçiş: ancak ve ancak gerçekten geçilmişse, gerçek bir denemenin anı ve temposuyla.
        let from = |pool: &[&Attempt], got: Option<Pass>| {
            got.is_none_or(|g| pool.iter().any(|a| (a.at, Some(a.bpm)) == (g.at, g.bpm)))
        };
        prop_assert_eq!(p.passed.is_some(), !passes.is_empty());
        prop_assert!(from(&passes, p.passed));
        let completions: Vec<_> = passes.iter().copied().filter(|a| a.bpm >= 100).collect();
        prop_assert_eq!(p.completed.is_some(), !completions.is_empty());
        prop_assert!(from(&completions, p.completed));
        prop_assert_eq!(p.best_bpm, passes.iter().map(|a| a.bpm).max());

        // Bölüm: hangi telefonda geçilirse geçilsin geçilmiş kalır.
        for index in 0..4 {
            let own: Vec<_> = results.iter().filter(|(i, _)| *i == index).collect();
            let got = p.parts.get(&index);
            prop_assert_eq!(got.is_some(), !own.is_empty());
            if let Some(got) = got {
                prop_assert!(own.iter().any(|(_, r)| r == got));
                prop_assert_eq!(got.passed, own.iter().any(|(_, r)| r.passed));
            }
        }

        // Ders kontrolü: gerçekten yapılmış, eldeki en güçlü kanıt.
        let strength = |c: u8| match c { SELF_REPORT => 0, DRILL => 1, TUNER | TEST => 2, _ => 9 };
        prop_assert_eq!(p.check.is_some(), !checks.is_empty());
        if let Some(c) = p.check {
            prop_assert!(checks.contains(&c));
            prop_assert_eq!(
                Some(strength(c.evidence)),
                checks.iter().map(|k| strength(k.evidence)).max()
            );
        }
    }
}
