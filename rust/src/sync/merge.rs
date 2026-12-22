//! Kayıt birleştirme: önce silme nesli, sonra alan birleşimi.
//!
//! `(nesil, silindi)` büyük olan kayıt bütün kazanır. İkisi de eşitse kayıtlar
//! alan alan birleşir; her alan grubu bir tam sıranın `max`'ıdır. Bu yüzden
//! birleştirme değişmeli, birleşmeli ve idempotenttir.
//!
//! Silme kuralı (O2-084): aynı nesilde mezar taşı her canlı yazmayı yener; saat
//! ve cihaz kimliği bunu değiştiremez. Silinen kayıt yalnız AÇIK yeniden
//! başlamayla döner: çağıran, mezarın neslinin bir fazlasıyla canlı kayıt yazar.
//! Aynı nesille yazılan yeniden başlama kaybeder.
//!
//! Alan kuralları (O2-085, O2-085-T1; yol haritası §5.2, gerekçeler:
//! `docs/sync/O2-086-D-record-fields.md`):
//! - Çalışma sayısı: `runs_base` (cihazı bilinmeyen eski toplam) büyük olan,
//!   `runs_by_device` cihaz başına büyük olan; gösterilen sayı ikisinin
//!   toplamı. Ayrı çalışmalar toplanır, kopyalar toplanmaz. Toplam hiçbir
//!   zaman taban olarak okunmaz.
//! - `bests`: ölçüt sürümü başına TEK gerçek deneme, bütün gelir. Geçen
//!   geçmeyeni yener; sıra `Attempt::better_key` başlığında.
//! - `best_*`: eski üç ayrı en yüksek değer. Üçü ayrı denemelerden
//!   gelebilir; tek sonuç gibi gösterilmez, `bests` ile karşılaştırılmaz.
//!   Her biri kendi içinde büyük olan, birleşmeyle hiçbiri düşmez.
//! - `passed` ve `completed`: bütün gelir, en erken geçiş kalır; sonra yüksek
//!   tempo, sonra yüksek ölçüt sürümü. Yeni sürüm eski geçişi geri almaz.
//! - `check`: güçlü kanıt kalır, eşit güçte ilki, sonra yüksek sürüm.
//! - `parts`: sınav bölümü sırası başına; geçen geçmeyeni yener, iki geçişin
//!   erkeni, iki kalışın geçi. Hangi bölümlerin gerekli olduğunu Dart bilir;
//!   sınav geçişini birleştirmeden sonra o türetir.
//! - `last_run_at`: en yeni. `updated_at` ile `device_id`: en yeni yazmanınki.
//!
//! Ödünler ve eksikler:
//! 1. Yedekten ikinci telefona dönen dosya aynı cihaz kimliğini taşır: iki
//!    telefonun ayrı çalışmalarından yalnız çoğu sayılır (alt sınır, fazla
//!    değil). Yeni kimliği almak çağıranın işidir (O2-088).
//! 2. Bilinmeyen kanıt kodu bilinenlere yenilir; daha yeni sürümün kaydı buraya
//!    gelmeden ayrılmalıdır. Notasız deneme de köprüde reddedilir (O2-086).
//! 3. Saati ileri cihazın `last_run_at` değeri kalıcıdır; "son açık ders" bu
//!    alandan değil sunucu sırasından seçilmelidir.
//! 4. Nesil gerçek zamanı değil adım sayısını ölçer: birbirini görmeden silen ve
//!    yeniden başlatan iki cihazdan nesli yüksek olan kazanır, sonra yapılan
//!    işlem kaybedebilir.

use std::cmp::{Ordering, Reverse};
use std::collections::BTreeMap;

/// Bütün hâlde çalınmış tek gerçek deneme (Dart `BestAttempt`). Yüzde değil nota
/// sayısı taşır: Dart ile Rust yuvarlamadan aynı tam sayıları karşılaştırır.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Attempt {
    pub passed: bool,
    pub bpm: u16,
    pub correct: u32,
    pub different: u32,
    pub unheard: u32,
    /// UTC milisaniye.
    pub at: i64,
}

/// `pay / payda`, bölmeden karşılaştırılır; payda 0 ise oran 0'dır.
#[derive(Clone, Copy)]
struct Ratio(u64, u64);

impl Ratio {
    fn cmp(self, other: Self) -> Ordering {
        let fix = |r: Self| if r.1 == 0 { (0, 1) } else { (r.0, r.1) };
        let ((an, ad), (bn, bd)) = (fix(self), fix(other));
        (u128::from(an) * u128::from(bd)).cmp(&(u128::from(bn) * u128::from(ad)))
    }
}

impl Attempt {
    fn decided(&self) -> u64 {
        u64::from(self.correct) + u64::from(self.different)
    }

    fn total(&self) -> u64 {
        self.decided() + u64::from(self.unheard)
    }

    /// Daha iyi deneme büyüktür. Geçen > geçmeyen. Geçenlerde: tempo, doğruluk
    /// (doğru / karar verilen), duyulma. Geçmeyenlerde: doğru / tümü, duyulma,
    /// tempo. Sonra çok nota, sonra erken an. Dart `BestAttempt.compareTo` ile aynı
    /// (`rust/parity/fixtures/best_attempt.v1.json`).
    fn better_key(&self, other: &Self) -> Ordering {
        let heard = |a: &Self| Ratio(a.decided(), a.total());
        self.passed
            .cmp(&other.passed)
            .then_with(|| {
                let correct = u64::from(self.correct);
                let other_correct = u64::from(other.correct);
                if self.passed {
                    self.bpm
                        .cmp(&other.bpm)
                        .then_with(|| {
                            Ratio(correct, self.decided())
                                .cmp(Ratio(other_correct, other.decided()))
                        })
                        .then_with(|| heard(self).cmp(heard(other)))
                } else {
                    Ratio(correct, self.total())
                        .cmp(Ratio(other_correct, other.total()))
                        .then_with(|| heard(self).cmp(heard(other)))
                        .then_with(|| self.bpm.cmp(&other.bpm))
                }
            })
            .then_with(|| self.total().cmp(&other.total()))
            .then_with(|| other.at.cmp(&self.at))
    }

    /// İkisinden iyi olanı.
    #[must_use]
    pub fn better(self, other: Self) -> Self {
        if self.better_key(&other) == Ordering::Less {
            other
        } else {
            self
        }
    }
}

/// Bir geçiş: an, tempo ve ölçüt sürümü birlikte. `criteria: None` = sürümler
/// başlamadan önce (1 ile aynı şey değildir).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Pass {
    pub at: i64,
    pub bpm: Option<u16>,
    pub criteria: Option<u32>,
}

/// `V1LessonCheck`. `evidence`, Dart `V1CheckEvidence` bildirim sırasıdır: 0 öz
/// bildirim, 1 akort, 2 alıştırma, 3 sınav. Köprü, Dart sıra numarasını değil
/// JSON adını bu koda çevirmelidir. `criteria: None` = öz bildirim ya da sürüm
/// öncesi.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Check {
    pub evidence: u8,
    pub at: i64,
    pub criteria: Option<u32>,
}

/// Bir sınav bölümünün son sonucu (Dart `TestSectionResult`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Part {
    pub passed: bool,
    pub at: i64,
    pub criteria: Option<u32>,
}

/// Kayda özgü ilerleme verisi (Dart `V1PracticeRecord` + `V1LessonCheck` + sınav
/// bölümleri).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Payload {
    /// Cihazı bilinmeyen eski toplam; yalnız eski biçimden ya da birleştirmeden.
    pub runs_base: u32,
    /// Cihaz kimliği → o cihazın kendi büyüyen sayacı.
    pub runs_by_device: BTreeMap<String, u32>,
    /// Eski ayrı en yüksekler. Kesirler milyonda bir, yuvarlanmış: binde bir,
    /// %84,49'u %85 gösterirdi.
    pub best_accuracy_millionths: Option<u32>,
    pub best_heard_millionths: Option<u32>,
    pub best_bpm: Option<u16>,
    /// Ölçüt sürümü → o sürümün en iyi denemesi.
    pub bests: BTreeMap<u32, Attempt>,
    pub last_run_at: Option<i64>,
    pub passed: Option<Pass>,
    pub completed: Option<Pass>,
    pub check: Option<Check>,
    /// Bölüm sırası → sonuç. Bilinmeyen sıra da korunur.
    pub parts: BTreeMap<u32, Part>,
}

/// Kanıt gücü (Dart `mergeLessonCheck`): öz bildirim < alıştırma geçişi <
/// ölçülen (akort, sınav). Bilinmeyen kod bilinenlerin hiçbirini yenmez.
fn check_strength(code: u8) -> u8 {
    match code {
        0 => 1,
        2 => 2,
        1 | 3 => 3,
        _ => 0,
    }
}

/// Olan geçiş olmayanı, erken olan geç olanı yener; aynı anda yüksek tempo,
/// sonra yüksek ölçüt sürümü.
fn first_pass(a: Option<Pass>, b: Option<Pass>) -> Option<Pass> {
    max_by_key(a, b, |p| p.map(|p| (Reverse(p.at), p.bpm, p.criteria)))
}

/// Geçen bölüm geçmeyeni yener; iki geçişin erkeni, iki kalışın geçi kalır.
fn join_part(a: Part, b: Part) -> Part {
    max_by_key(a, b, |p| {
        let (first, last) = if p.passed {
            (Some(Reverse(p.at)), None)
        } else {
            (None, Some(p.at))
        };
        (p.passed, first, last, p.criteria)
    })
}

/// İki tablonun birleşimi; ortak anahtarda `pick` seçer, hiçbir anahtar düşmez.
fn join_maps<K: Ord + Clone, V: Copy>(
    a: &BTreeMap<K, V>,
    b: &BTreeMap<K, V>,
    pick: impl Fn(V, V) -> V,
) -> BTreeMap<K, V> {
    let mut out = a.clone();
    for (key, &value) in b {
        out.entry(key.clone())
            .and_modify(|mine| *mine = pick(*mine, value))
            .or_insert(value);
    }
    out
}

impl Payload {
    /// Gösterilen çalışma sayısı.
    #[must_use]
    pub fn runs(&self) -> u64 {
        self.runs_by_device
            .values()
            .fold(u64::from(self.runs_base), |sum, &n| {
                sum.saturating_add(u64::from(n))
            })
    }

    /// Aynı nesildeki iki kaydın alan birleşimi (kurallar: modül başlığı).
    fn join(&self, other: &Self) -> Self {
        Self {
            runs_base: self.runs_base.max(other.runs_base),
            runs_by_device: join_maps(&self.runs_by_device, &other.runs_by_device, u32::max),
            best_accuracy_millionths: self
                .best_accuracy_millionths
                .max(other.best_accuracy_millionths),
            best_heard_millionths: self.best_heard_millionths.max(other.best_heard_millionths),
            best_bpm: self.best_bpm.max(other.best_bpm),
            bests: join_maps(&self.bests, &other.bests, Attempt::better),
            last_run_at: self.last_run_at.max(other.last_run_at),
            passed: first_pass(self.passed, other.passed),
            completed: first_pass(self.completed, other.completed),
            check: max_by_key(self.check, other.check, |c| {
                c.map(|c| {
                    let strength = check_strength(c.evidence);
                    (strength, Reverse(c.at), c.evidence, c.criteria)
                })
            }),
            parts: join_maps(&self.parts, &other.parts, join_part),
        }
    }
}

/// Anahtarı büyük olan.
fn max_by_key<T, K: Ord>(a: T, b: T, key: impl Fn(&T) -> K) -> T {
    if key(&a) >= key(&b) {
        a
    } else {
        b
    }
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
    /// Son yazan cihaz (`updated_at` eşitse kimliği büyük olan).
    pub device_id: String,
    pub deleted: bool,
    pub payload: Payload,
}

impl Entry {
    /// Aynı anahtarlı `other` kaydını içine alır.
    fn absorb(&mut self, other: Self) {
        match (other.generation, other.deleted).cmp(&(self.generation, self.deleted)) {
            Ordering::Less => {}
            Ordering::Greater => *self = other,
            Ordering::Equal => {
                self.payload = self.payload.join(&other.payload);
                if (other.updated_at, &other.device_id) > (self.updated_at, &self.device_id) {
                    self.updated_at = other.updated_at;
                    self.device_id = other.device_id;
                }
            }
        }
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

    /// Kaydı ekler; aynı anahtardaki kayıtla birleşir. Mezarın üstüne yeni
    /// nesil açmadan yazılan ilerleme sessizce atılır.
    pub fn upsert(&mut self, entry: Entry) {
        let key = entry.key();
        if let Some(cur) = self.entries.get_mut(&key) {
            cur.absorb(entry);
        } else {
            self.entries.insert(key, entry);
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
                runs_base: runs,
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
    fn yeni_yazma_ani_kalir_ama_eski_ilerlemeyi_dusurmez() {
        let old = ledger("a", vec![entry("k", "l", 0, 10, "z", 2)]);
        let new = ledger("a", vec![entry("k", "l", 0, 11, "a", 1)]);
        for r in [m(&old, &new), m(&new, &old)] {
            let e = r.get("k", "l").unwrap();
            assert_eq!((e.updated_at, e.device_id.as_str()), (11, "a"));
            assert_eq!(e.payload.runs_base, 2);
        }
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
        assert_eq!(a.get("k", "l").unwrap().payload.runs_base, 1);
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
        assert_eq!(m(&x, &y).get("k", "l").unwrap().payload.runs_base, 2);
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
                "silme yoksa aynı nesildeki iki yazma birleşir",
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
                    let got = merged.live().next().map(|e| e.payload.runs_base);
                    assert_eq!(got, expected, "{name} (sıra {start}, ters {reverse})");
                    // Mezar taşı kaybolmaz: silinen ders kayıtsız kalmaz.
                    assert!(merged.get("k", "l").is_some(), "{name}");
                }
            }
        }
    }
}
