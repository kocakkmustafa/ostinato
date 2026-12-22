//! Kayıt başına tam sıralı "en büyük kazanır" birleştirme (LWW + silme nesli).
//!
//! Sıra anahtarı: `(nesil, silindi, updated_at, cihaz, yük)`. Bu tam bir
//! sıra olduğundan birleştirme = `max`: değişmeli, birleşmeli, idempotent.
//!
//! Silme kuralı (O2-084): aynı nesilde mezar taşı her canlı yazmayı yener; saat
//! ve cihaz kimliği bunu değiştiremez. Silinen kayıt yalnız AÇIK yeniden
//! başlamayla döner: çağıran, mezarın neslinin bir fazlasıyla canlı kayıt yazar.
//! Aynı nesille yazılan yeniden başlama kaybeder.
//!
//! Bilinen ödünler: (1) aynı nesildeki iki CANLI yazmadan ileri tarihli olan
//! kazanır; saat kayması burada hâlâ etkilidir. (2) Nesil gerçek zamanı değil
//! adım sayısını ölçer: birbirini görmeden silen ve yeniden başlatan iki
//! cihazdan nesli yüksek olan kazanır, sonra yapılan işlem kaybedebilir.

use std::collections::BTreeMap;

/// Kayda özgü ilerleme verisi (Dart `V1PracticeRecord` + `V1LessonCheck`).
/// Kesirli değerler tam sıra için sabit noktalıdır (binde).
#[derive(Clone, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub struct Payload {
    pub runs: u32,
    pub best_accuracy_permille: Option<u16>,
    pub best_heard_permille: Option<u16>,
    pub best_bpm: Option<u16>,
    pub last_run_at: Option<i64>,
    pub passed_at: Option<i64>,
    pub passed_bpm: Option<u16>,
    pub completed_at: Option<i64>,
    pub completed_bpm: Option<u16>,
    /// `V1LessonCheck`: (kanıt kodu, an).
    pub check: Option<(u8, i64)>,
}

/// Bir (kurs, ders) kaydı. Silme, `deleted = true` mezar taşıdır.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    pub course_id: String,
    pub lesson_id: String,
    /// Silme nesli. CANLI kaydı silmek ve MEZARDAN açık yeniden başlama bir
    /// artırır; sıradan yazma artırmaz, silinmişi yeniden silmek hiçbir şey
    /// yazmaz (yoksa eşzamanlı yeniden başlama kaybolur). Eski nesil kaybeder.
    pub generation: u64,
    /// Son değişiklik, UTC milisaniye.
    pub updated_at: i64,
    /// İkincil bağ bozma anahtarı.
    pub device_id: String,
    pub deleted: bool,
    pub payload: Payload,
}

impl Entry {
    fn rank(&self) -> (u64, bool, i64, &str, &Payload) {
        (
            self.generation,
            self.deleted,
            self.updated_at,
            self.device_id.as_str(),
            &self.payload,
        )
    }

    fn key(&self) -> (String, String) {
        (self.course_id.clone(), self.lesson_id.clone())
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum MergeError {
    /// Farklı hesap kimlikli defterler karıştırılmaz.
    AccountMismatch,
}

/// Tek hesabın tüm açık kurslardaki kayıtları.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Ledger {
    account_id: String,
    entries: BTreeMap<(String, String), Entry>,
}

impl Ledger {
    #[must_use]
    pub fn new(account_id: &str) -> Self {
        Self {
            account_id: account_id.to_owned(),
            entries: BTreeMap::new(),
        }
    }

    #[must_use]
    pub fn account_id(&self) -> &str {
        &self.account_id
    }

    /// Kaydı ekler; aynı anahtarda kazanan kalır. Mezarın üstüne yeni nesil
    /// açmadan yazılan ilerleme sessizce atılır.
    pub fn upsert(&mut self, entry: Entry) {
        let key = entry.key();
        match self.entries.get(&key) {
            Some(cur) if cur.rank() >= entry.rank() => {}
            _ => {
                self.entries.insert(key, entry);
            }
        }
    }

    #[must_use]
    pub fn get(&self, course_id: &str, lesson_id: &str) -> Option<&Entry> {
        self.entries
            .get(&(course_id.to_owned(), lesson_id.to_owned()))
    }

    /// Mezar taşları dâhil tüm kayıtlar (kararlı sırada).
    pub fn entries(&self) -> impl Iterator<Item = &Entry> {
        self.entries.values()
    }

    /// Silinmemiş kayıtlar (dışa aktarım görünümü).
    pub fn live(&self) -> impl Iterator<Item = &Entry> {
        self.entries.values().filter(|e| !e.deleted)
    }

    /// Birleştirir; hesaplar farklıysa hata, hiçbir şey karışmaz.
    ///
    /// # Errors
    /// `AccountMismatch`: hesap kimlikleri farklı.
    pub fn merge(&self, other: &Self) -> Result<Self, MergeError> {
        if self.account_id != other.account_id {
            return Err(MergeError::AccountMismatch);
        }
        let mut out = self.clone();
        for e in other.entries.values() {
            out.upsert(e.clone());
        }
        Ok(out)
    }
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::expect_used, clippy::indexing_slicing)]
mod tests {
    use super::*;

    fn entry(course: &str, lesson: &str, generation: u64, at: i64, dev: &str, runs: u32) -> Entry {
        Entry {
            course_id: course.into(),
            lesson_id: lesson.into(),
            generation,
            updated_at: at,
            device_id: dev.into(),
            deleted: false,
            payload: Payload {
                runs,
                ..Payload::default()
            },
        }
    }

    fn tomb(course: &str, lesson: &str, generation: u64, at: i64, dev: &str) -> Entry {
        Entry {
            deleted: true,
            payload: Payload::default(),
            ..entry(course, lesson, generation, at, dev, 0)
        }
    }

    fn ledger(account: &str, entries: Vec<Entry>) -> Ledger {
        let mut l = Ledger::new(account);
        for e in entries {
            l.upsert(e);
        }
        l
    }

    fn samples() -> Vec<Ledger> {
        vec![
            ledger("a", vec![entry("gitar", "l1", 0, 10, "d1", 1)]),
            ledger(
                "a",
                vec![
                    entry("gitar", "l1", 0, 20, "d2", 2),
                    entry("gitar", "l2", 0, 5, "d2", 1),
                ],
            ),
            ledger(
                "a",
                vec![
                    tomb("gitar", "l1", 1, 15, "d3"),
                    entry("piyano", "l1", 0, 1, "d3", 7),
                ],
            ),
            ledger("a", vec![entry("gitar", "l1", 0, 20, "d1", 9)]),
        ]
    }

    fn m(a: &Ledger, b: &Ledger) -> Ledger {
        a.merge(b).unwrap()
    }

    #[test]
    fn yakinsama_degisme_ve_birlesme() {
        let s = samples();
        for a in &s {
            for b in &s {
                assert_eq!(m(a, b), m(b, a), "değişme");
                for c in &s {
                    assert_eq!(m(&m(a, b), c), m(a, &m(b, c)), "birleşme");
                }
            }
        }
    }

    #[test]
    fn yakinsama_tum_permutasyonlar_ayni_sonuc() {
        let s = samples();
        let idx = [0usize, 1, 2, 3];
        let mut results = Vec::new();
        for p in 0..24usize {
            let mut pool = idx.to_vec();
            let mut order = Vec::new();
            let mut n = p;
            for k in (1..=4usize).rev() {
                order.push(pool.remove(n % k));
                n /= k;
            }
            let mut acc = Ledger::new("a");
            for i in order {
                acc = m(&acc, &s[i]);
            }
            results.push(acc);
        }
        assert!(results.windows(2).all(|w| w[0] == w[1]));
    }

    #[test]
    fn tekrar_gonderim_idempotent() {
        for a in &samples() {
            assert_eq!(&m(a, a), a);
            for b in &samples() {
                let once = m(a, b);
                assert_eq!(m(&once, b), once);
            }
        }
    }

    #[test]
    fn yeni_updated_at_kazanir() {
        let old = ledger("a", vec![entry("k", "l", 0, 10, "z", 1)]);
        let new = ledger("a", vec![entry("k", "l", 0, 11, "a", 2)]);
        assert_eq!(m(&old, &new).get("k", "l").unwrap().payload.runs, 2);
        assert_eq!(m(&new, &old).get("k", "l").unwrap().payload.runs, 2);
    }

    #[test]
    fn esitlikte_cihaz_kimligi_belirler() {
        let a = ledger("a", vec![entry("k", "l", 0, 10, "dev-a", 2)]);
        let b = ledger("a", vec![entry("k", "l", 0, 10, "dev-b", 1)]);
        assert_eq!(m(&a, &b).get("k", "l").unwrap().device_id, "dev-b");
        assert_eq!(m(&b, &a).get("k", "l").unwrap().device_id, "dev-b");
    }

    #[test]
    fn silme_nesli_eski_yazmayi_geri_getirmez() {
        // Silme nesil 1; eski nesil (0) yazması daha yeni saatle gelse de kaybeder.
        let deleted = ledger("a", vec![tomb("k", "l", 1, 10, "d1")]);
        let stale = ledger("a", vec![entry("k", "l", 0, 999, "d2", 5)]);
        for r in [m(&deleted, &stale), m(&stale, &deleted)] {
            assert!(r.get("k", "l").unwrap().deleted);
            assert_eq!(r.live().count(), 0);
        }
        // Yeni nesil yazma (yeniden başlama) mezarı aşar.
        let fresh = ledger("a", vec![entry("k", "l", 2, 20, "d2", 1)]);
        assert!(!m(&deleted, &fresh).get("k", "l").unwrap().deleted);
    }

    #[test]
    fn hesaplar_karismaz() {
        let a = ledger("hesap-1", vec![entry("k", "l", 0, 1, "d", 1)]);
        let b = ledger("hesap-2", vec![entry("k", "l", 0, 2, "d", 2)]);
        assert_eq!(a.merge(&b), Err(MergeError::AccountMismatch));
        assert_eq!(b.merge(&a), Err(MergeError::AccountMismatch));
        assert_eq!(a.get("k", "l").unwrap().payload.runs, 1);
    }

    #[test]
    fn silinmemis_kayit_dusmez_ve_kurslar_ayri() {
        let a = ledger(
            "a",
            vec![
                entry("gitar", "l1", 0, 1, "d1", 1),
                entry("piyano", "l1", 0, 1, "d1", 1),
            ],
        );
        let b = ledger(
            "a",
            vec![
                entry("gitar", "l2", 0, 1, "d2", 1),
                tomb("bas", "l1", 1, 1, "d2"),
            ],
        );
        let r = m(&a, &b);
        let live: Vec<_> = r
            .live()
            .map(|e| (e.course_id.as_str(), e.lesson_id.as_str()))
            .collect();
        assert_eq!(
            live,
            vec![("gitar", "l1"), ("gitar", "l2"), ("piyano", "l1")]
        );
        // Mezar taşı da korunur (sonradan gelen eski yazmayı engellemek için).
        assert!(r.get("bas", "l1").unwrap().deleted);
    }

    #[test]
    fn ayni_nesilde_daha_yeni_canli_yazma_mezari_yenemez() {
        let t = ledger("a", vec![tomb("k", "l", 1, 10, "d1")]);
        let w = ledger("a", vec![entry("k", "l", 1, 11, "d2", 3)]);
        for r in [m(&t, &w), m(&w, &t)] {
            assert!(r.get("k", "l").unwrap().deleted);
            assert_eq!(r.live().count(), 0);
        }
    }

    #[test]
    fn entries_keeps_tombstones_and_live_hides_them() {
        let l = ledger(
            "acc",
            vec![tomb("k", "l1", 1, 10, "d"), entry("k", "l2", 0, 5, "d", 1)],
        );
        assert_eq!(l.account_id(), "acc");
        let all: Vec<_> = l
            .entries()
            .map(|e| (e.lesson_id.as_str(), e.deleted))
            .collect();
        assert_eq!(all, [("l1", true), ("l2", false)]);
        let live: Vec<_> = l.live().map(|e| e.lesson_id.as_str()).collect();
        assert_eq!(live, ["l2"]);
    }

    #[test]
    fn tam_esitlikte_silindi_ve_yuk_bag_bozmasi_sirasiz() {
        let t = tomb("k", "l", 1, 10, "d");
        let w = entry("k", "l", 1, 10, "d", 4);
        let (a, b) = (ledger("a", vec![t.clone()]), ledger("a", vec![w.clone()]));
        assert_eq!(m(&a, &b), m(&b, &a));
        assert!(m(&a, &b).get("k", "l").unwrap().deleted);
        let (x, y) = (
            ledger("a", vec![entry("k", "l", 1, 10, "d", 1)]),
            ledger("a", vec![entry("k", "l", 1, 10, "d", 2)]),
        );
        assert_eq!(m(&x, &y), m(&y, &x));
        assert_eq!(m(&x, &y).get("k", "l").unwrap().payload.runs, 2);
    }

    /// OST-012 silme kuralları. Her satır: olaylar bir cihaz havuzunda; sonuç
    /// denenen varış sıralarında (döndürme ve ters) aynı olmalı. Beklenen: `None` = silinmiş kalır,
    /// `Some(runs)` = canlı ve bu yükü taşır.
    #[test]
    fn silme_kurallari_tablosu() {
        const NOW: i64 = 1_800_000_000_000;
        const YEAR: i64 = 365 * 24 * 3600 * 1000;
        let live = |generation, at, dev, runs| entry("k", "l", generation, at, dev, runs);
        let dead = |generation, at, dev| tomb("k", "l", generation, at, dev);
        let table: Vec<(&str, Vec<Entry>, Option<u32>)> = vec![
            (
                "ileri saat: eski nesil yazması silmeyi geri almaz",
                vec![dead(1, NOW, "d1"), live(0, NOW + YEAR, "d2", 5)],
                None,
            ),
            (
                "ileri saat: aynı nesil yazması silmeyi geri almaz",
                vec![dead(1, NOW, "d1"), live(1, NOW + YEAR, "d2", 5)],
                None,
            ),
            (
                "geri saat: silen cihazın saati geride, silme yine kazanır",
                vec![live(0, NOW, "d2", 5), dead(1, NOW - YEAR, "d1")],
                None,
            ),
            (
                "geri saat: aynı nesilde de silme kazanır",
                vec![live(1, NOW, "d2", 5), dead(1, NOW - YEAR, "d1")],
                None,
            ),
            (
                "aynı nesil, aynı an: cihaz kimliği silmeyi yenemez",
                vec![dead(1, NOW, "d1"), live(1, NOW, "d2", 5)],
                None,
            ),
            (
                "iki cihaz aynı nesilde siler, üçüncüsü yazar",
                vec![
                    dead(1, NOW, "d1"),
                    dead(1, NOW + 1, "d2"),
                    live(1, NOW + 2, "d3", 5),
                ],
                None,
            ),
            (
                "aylarca kapalı kalan eski cihaz: tüm eski kayıtları kaybeder",
                vec![
                    dead(3, NOW, "d1"),
                    live(0, NOW + 1, "d2", 5),
                    live(2, NOW + YEAR, "d2", 9),
                ],
                None,
            ),
            (
                "açık yeniden başlama: yeni nesil canlıdır",
                vec![dead(1, NOW, "d1"), live(2, NOW + 1, "d1", 1)],
                Some(1),
            ),
            (
                "açık yeniden başlama saati geri cihazda da geçer",
                vec![dead(1, NOW, "d1"), live(2, NOW - YEAR, "d2", 1)],
                Some(1),
            ),
            (
                "yeniden başlamadan sonra eski cihaz eski ilerlemeyi getirmez",
                vec![
                    dead(1, NOW, "d1"),
                    live(2, NOW + 1, "d1", 1),
                    live(0, NOW + YEAR, "d2", 9),
                    live(1, NOW + YEAR, "d2", 9),
                ],
                Some(1),
            ),
            (
                "geç gelen eski silme yeniden başlamayı düşürmez",
                vec![live(2, NOW, "d1", 1), dead(1, NOW + YEAR, "d2")],
                Some(1),
            ),
            (
                "yeniden başlamadan sonra ikinci silme yine kalıcıdır",
                vec![
                    dead(1, NOW, "d1"),
                    live(2, NOW + YEAR, "d1", 1),
                    dead(3, NOW - YEAR, "d2"),
                ],
                None,
            ),
            (
                "silme yoksa aynı nesilde yeni yazma kazanır",
                vec![live(0, NOW, "d2", 1), live(0, NOW + 1, "d1", 2)],
                Some(2),
            ),
        ];
        for (name, events, expected) in table {
            for start in 0..events.len() {
                for reverse in [false, true] {
                    let mut order = events.clone();
                    order.rotate_left(start);
                    if reverse {
                        order.reverse();
                    }
                    let merged = order
                        .into_iter()
                        .fold(Ledger::new("a"), |acc, e| m(&acc, &ledger("a", vec![e])));
                    let got = merged.live().next().map(|e| e.payload.runs);
                    assert_eq!(got, expected, "{name} (sıra {start}, ters {reverse})");
                    // Mezar taşı kaybolmaz: silinen ders kayıtsız kalmaz.
                    assert!(merged.get("k", "l").is_some(), "{name}");
                }
            }
        }
    }
}
