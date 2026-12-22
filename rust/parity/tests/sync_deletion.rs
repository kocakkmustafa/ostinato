//! OST-012 / O2-084: silinen kayıt kendiliğinden geri gelmez (proptest).
//!
//! Saatleri rastgele kaymış cihazlar yazar, siler, yeniden başlatır ve rastgele
//! sırada eşitlenir. Beklenti `Ledger`'ın sıralamasından DEĞİL, olay geçmişinden
//! hesaplanır: silme ve açık yeniden başlama nesli bir artırır, sıradan yazma
//! artırmaz; bu yüzden en yüksek nesli silme mi yeniden başlama mı açtı,
//! sonucu tek başına belirler.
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
use std::collections::BTreeSet;
use sync::{Entry, Ledger, Payload};

const DEVICES: usize = 4;

#[derive(Clone, Debug)]
enum Op {
    /// Sıradan ilerleme yazması; cihaz silinmiş kaydın üstüne de yazabilir.
    Write(usize),
    Delete(usize),
    /// Öğrencinin açık isteği; yalnız silinmiş kayıtta anlamlıdır.
    Restart(usize),
    /// İlk cihaz ikincinin defterini alır (tek yön).
    Pull(usize, usize),
}

fn op() -> impl Strategy<Value = Op> {
    let d = 0..DEVICES;
    prop_oneof![
        4 => d.clone().prop_map(Op::Write),
        2 => d.clone().prop_map(Op::Delete),
        2 => d.clone().prop_map(Op::Restart),
        4 => (d.clone(), d).prop_map(|(a, b)| Op::Pull(a, b)),
    ]
}

fn is_deleted(l: &Ledger) -> bool {
    l.get("k", "l").is_some_and(|e| e.deleted)
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(512))]

    #[test]
    fn deleted_record_returns_only_by_explicit_restart(
        skew in prop::array::uniform4(-1_000_000_i64..1_000_000),
        ops in prop::collection::vec(op(), 0..60),
    ) {
        let mut devices: Vec<Ledger> = (0..DEVICES).map(|_| Ledger::new("a")).collect();
        // Olay geçmişi: hangi nesli silme, hangisini yeniden başlama açtı.
        let mut deleted_generations = BTreeSet::new();
        let mut restarted_generations = BTreeSet::new();
        let mut written = false;

        for (step, op) in ops.iter().enumerate() {
            let step = i64::try_from(step).unwrap();
            let current = |d: usize, devices: &[Ledger]| {
                devices[d].get("k", "l").map_or((0, false), |e| (e.generation, e.deleted))
            };
            let mut put = |d: usize, devices: &mut [Ledger], generation: u64, deleted: bool| {
                devices[d].upsert(Entry {
                    course_id: "k".into(),
                    lesson_id: "l".into(),
                    generation,
                    updated_at: 2_000_000 + step + skew[d],
                    device_id: format!("d{d}"),
                    deleted,
                    payload: Payload {
                        runs_base: if deleted { 0 } else { u32::try_from(step).unwrap() + 1 },
                        ..Payload::default()
                    },
                });
                written = true;
            };
            match *op {
                Op::Write(d) => {
                    let (generation, was_deleted) = current(d, &devices);
                    put(d, &mut devices, generation, false);
                    prop_assert_eq!(is_deleted(&devices[d]), was_deleted, "yazma silmeyi geri aldı");
                }
                Op::Delete(d) => {
                    let (generation, was_deleted) = current(d, &devices);
                    if !was_deleted {
                        put(d, &mut devices, generation + 1, true);
                        deleted_generations.insert(generation + 1);
                        prop_assert!(is_deleted(&devices[d]), "silme uygulanmadı");
                    }
                }
                Op::Restart(d) => {
                    let (generation, was_deleted) = current(d, &devices);
                    if was_deleted {
                        put(d, &mut devices, generation + 1, false);
                        restarted_generations.insert(generation + 1);
                        prop_assert!(!is_deleted(&devices[d]), "yeniden başlama geçmedi");
                    }
                }
                Op::Pull(a, b) => {
                    let was_deleted = is_deleted(&devices[a]);
                    devices[a] = devices[a].merge(&devices[b]).unwrap();
                    if was_deleted && !is_deleted(&devices[a]) {
                        let (generation, _) = current(a, &devices);
                        prop_assert!(
                            restarted_generations.contains(&generation),
                            "eşitleme silineni yeniden başlama olmadan getirdi"
                        );
                    }
                }
            }
        }

        // Herkes herkesle eşitlenir: tek sonuç, geçmişin dediği sonuç.
        let forward = devices.iter().fold(Ledger::new("a"), |acc, l| acc.merge(l).unwrap());
        let backward = devices.iter().rev().fold(Ledger::new("a"), |acc, l| acc.merge(l).unwrap());
        prop_assert_eq!(&forward, &backward);

        let last_deleted = deleted_generations.last().copied();
        let last_restarted = restarted_generations.last().copied();
        prop_assert_eq!(is_deleted(&forward), last_deleted > last_restarted);
        // Kazanan en yüksek nesildendir: eski ilerleme yenisinin yerine geçmez.
        if let Some(e) = forward.get("k", "l") {
            prop_assert_eq!(e.generation, last_deleted.max(last_restarted).unwrap_or(0));
        }
        prop_assert_eq!(forward.live().count() == 1, written && last_deleted <= last_restarted);
    }
}
