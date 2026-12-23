//! Dart'a açılan yüzey. Hepsi saf işlevdir: dosya, ağ, saat ya da
//! rastgelelik yok (Rust Planı §4.2: gizlilik manifestosu ve "ham ses
//! cihazdan çıkmaz" garantisi için Rust'ı saf hesapta tut). Örnek ve hata
//! deneyi işlevleri `rust/probe` içindedir, uygulamaya girmez (YENİ-40).
//!
//! Bütün işlevler Dart'ta eşzamanlıdır (`default_dart_async: false`). `#[frb(sync)]`
//! YAZMA: o işaretli işlevin satırları kapsama ölçümünde görünmez.
#![forbid(unsafe_code)]

/// Bir kartın değerlendirme geçmişinden bir adım (OST-080 dilim 2).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SrsReview {
    /// 1 = Again, 2 = Hard, 3 = Good, 4 = Easy.
    pub rating: u8,
    /// Bir önceki değerlendirmeden bu yana gün; ilk değerlendirmede yok sayılır.
    pub elapsed_days: f64,
}

/// FSRS-6 yeniden oynatma sonucu.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SrsSchedule {
    pub stability: f64,
    pub difficulty: f64,
    pub interval_days: u32,
    pub retrievability_now: f64,
}

/// Değerlendirme geçmişini FSRS-6 ile baştan oynatır ve bugünkü durumu verir
/// (OST-080 dilim 2). Saf: saat ve rastgelelik yok; "şimdi" girdidir.
///
/// `reviews` eskiden yeniye sıralıdır; `days_since_last` son değerlendirmeden
/// bu yana geçen gün (`retrievability_now` için); `desired_retention` (0,1)
/// aralığında hedef tutma oranıdır (aralık için).
///
/// # Errors
/// Boş liste, geçersiz not (1–4 dışı), NaN/negatif gün ya da geçersiz hedef
/// oranı için açıklayıcı bir ileti döner.
pub fn srs_schedule(
    reviews: Vec<SrsReview>,
    days_since_last: f64,
    desired_retention: f64,
) -> Result<SrsSchedule, String> {
    use crate::srs::{Params, Rating};

    /// Aralık üst sınırı (gün; yaklaşık 100 yıl).
    const MAX_INTERVAL_DAYS: u32 = 36_500;

    if reviews.is_empty() {
        return Err("reviews is empty".to_owned());
    }
    let params = Params::default();
    let mut state = None;
    for (i, review) in reviews.iter().enumerate() {
        let at = |e: crate::srs::FsrsError| format!("review {i}: {e}");
        let rating = Rating::try_from(review.rating).map_err(at)?;
        // İlk değerlendirmede geçen gün yok sayılır.
        let elapsed = if state.is_none() {
            0.0
        } else {
            review.elapsed_days
        };
        state = Some(params.review(state, rating, elapsed).map_err(at)?);
    }
    let Some(last) = state else {
        return Err("reviews is empty".to_owned());
    };
    let retrievability_now = params
        .retrievability(days_since_last, last.stability)
        .map_err(|e| format!("days_since_last: {e}"))?;
    let interval_days = params
        .next_interval_days(last.stability, desired_retention, MAX_INTERVAL_DAYS)
        .map_err(|e| format!("desired_retention: {e}"))?;
    Ok(SrsSchedule {
        stability: last.stability,
        difficulty: last.difficulty,
        interval_days,
        retrievability_now,
    })
}

/// Tek hesabın kayıtları (O2-086). Ders başına en çok bir kayıt.
#[derive(Debug, Clone, PartialEq)]
pub struct ProgressLedger {
    pub account_id: String,
    pub records: Vec<ProgressRecord>,
}

/// Bir dersin kaydı; alanlar: `docs/sync/O2-086-D-record-fields.md`.
///
/// Bütün tam sayılar `i64`'tür: köprü, dar bir türe sığmayan Dart sayısını
/// sessizce kırpar; burada aralık denetlenir ve hata döner. Anlar UTC
/// milisaniyedir.
#[derive(Debug, Clone, PartialEq)]
pub struct ProgressRecord {
    /// Kaydı yazan biçim (Dart `progressFileFormat`).
    pub format: i64,
    /// Ders kimliğinin öneki (`gtr`, `ear`, ...); uygulama adı yoktur.
    pub course_id: String,
    pub lesson_id: String,
    /// Silme nesli.
    pub generation: i64,
    /// Silme kaydı; ilerleme taşımaz.
    pub deleted: bool,
    pub updated_at: i64,
    /// Son yazan cihaz (küçük harfli UUID).
    pub device_id: String,
    /// Cihazı bilinmeyen eski toplam. Gösterilen toplam buraya YAZILMAZ.
    pub runs_base: i64,
    pub runs_by_device: Vec<ProgressDeviceRuns>,
    /// Eski üç ayrı en yüksek; oranlar 0 ile 1 arası.
    pub best_accuracy: Option<f64>,
    pub best_heard: Option<f64>,
    pub best_bpm: Option<i64>,
    /// Ölçüt sürümü başına en çok bir deneme.
    pub bests: Vec<ProgressAttempt>,
    pub last_run_at: Option<i64>,
    pub passed: Option<ProgressPass>,
    pub completed: Option<ProgressPass>,
    pub check: Option<ProgressCheck>,
    /// Sınav bölümleri; sıra başına en çok bir sonuç.
    pub parts: Vec<ProgressTestSection>,
}

/// Bir cihazın kendi sayacı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressDeviceRuns {
    pub device_id: String,
    pub runs: i64,
}

/// Dart `BestAttempt`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressAttempt {
    pub criteria: i64,
    pub passed: bool,
    pub bpm: i64,
    pub correct: i64,
    pub different: i64,
    pub unheard: i64,
    pub at: i64,
}

/// Bir geçiş; `criteria` yoksa sürümlerden önce.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressPass {
    pub at: i64,
    pub bpm: Option<i64>,
    pub criteria: Option<i64>,
}

/// Dart `V1LessonCheck`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressCheck {
    /// Dart `V1CheckEvidence.json` adı; enum sırası DEĞİL.
    pub evidence: String,
    pub at: i64,
    pub criteria: Option<i64>,
}

/// Dart `TestSectionResult`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressTestSection {
    pub index: i64,
    pub passed: bool,
    pub at: i64,
    pub criteria: Option<i64>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProgressErrorKind {
    /// Kaydı daha yeni bir uygulama yazmış: olduğu gibi bırakılmalı.
    NewerFormat,
    /// İki defter ayrı hesapların.
    AccountMismatch,
    /// Kayıt bozuk; `field` yerini söyler.
    InvalidRecord,
}

/// Hiçbir şey birleşmedi. Kaydın değerlerini taşımaz.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressError {
    pub kind: ProgressErrorKind,
    /// Sorunlu kaydın dersi; hata deftere aitse boş.
    pub lesson_id: String,
    pub field: String,
}

/// İki defteri birleştirir (kurallar: `rust/src/sync/merge.rs`). Sonuç silme
/// kayıtlarını da taşır. Eşzamanlıdır: hesap kısadır ve tek bir eşzamansız işlev
/// iş parçacığı havuzunu yayın kütüphanesine geri getirir (yaklaşık 6 KB).
///
/// # Errors
/// Tek bir kayıt bile yeni biçimdeyse ya da bozuksa hiçbir şey birleşmez.
pub fn merge_progress(
    mine: ProgressLedger,
    theirs: ProgressLedger,
) -> Result<ProgressLedger, ProgressError> {
    crate::progress::merge(mine, theirs)
}

/// Dersi siler: nesli bir artan, ilerlemesiz silme kaydı. Kayıt zaten silinmişse
/// `None`: hiçbir şey yazılmaz, yoksa eşzamanlı bir yeniden başlama kaybolur.
///
/// # Errors
/// Bozuk ya da daha yeni biçimli kayıt.
pub fn delete_progress(
    record: ProgressRecord,
    at: i64,
    device_id: String,
) -> Result<Option<ProgressRecord>, ProgressError> {
    crate::progress::next_generation(record, true, at, device_id)
}

/// Öğrencinin AÇIK isteğiyle silinmiş dersi yeniden başlatır: nesli bir artan
/// boş kayıt; ilk çalışma buna yazılır. Kayıt silinmemişse `None`.
///
/// # Errors
/// Bozuk ya da daha yeni biçimli kayıt.
pub fn restart_progress(
    record: ProgressRecord,
    at: i64,
    device_id: String,
) -> Result<Option<ProgressRecord>, ProgressError> {
    crate::progress::next_generation(record, false, at, device_id)
}

/// Bir beklenen notanın yargı işi (O2-145; Dart `NoteJudgeRequest`). Yerler örnek sırasıdır.
#[derive(Debug, Clone, PartialEq)]
pub struct NoteJudgeInput {
    /// Süzülmüş mikrofon sesi, -1 ile 1 arası. Bellekte kalır, yazılmaz.
    pub samples: Vec<f64>,
    pub sample_rate: i64,
    pub kind: NoteJudgeKind,
    pub expected_midi: Option<i64>,
    /// Beklenen saldırı ve arama aralığı.
    pub expected_index: i64,
    pub search_from: i64,
    pub search_to: i64,
    pub analysis_ms: i64,
    pub room_floor_db: Option<f64>,
    /// Uygulamanın sesi duyuluyordu: yargı verilmez.
    pub playback: bool,
    /// Aralığın bir kısmı kaydedilmedi: yargı verilmez.
    pub incomplete: bool,
    /// Dart `JudgeConfig`: yargının okuduğu üç değer.
    pub skip_after_onset_ms: i64,
    pub min_analysis_ms: i64,
    pub clip_peak: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NoteJudgeKind {
    Pitch,
    Onset,
    Degree,
}

/// Dart `PracticeMark`; bekleyen nota burada yoktur, yargı onu vermez.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NoteJudgeMark {
    Correct,
    DifferentNote,
    CouldNotHear,
}

/// Dart `HearingReason`; atlanan nota burada yoktur, yargı onu vermez.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NoteJudgeReason {
    NoAttack,
    TooQuiet,
    TooLoud,
    Unclear,
    AppPlayback,
}

/// Dart `NoteJudgement`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteJudgeAnswer {
    pub mark: NoteJudgeMark,
    pub reason: Option<NoteJudgeReason>,
    pub attack_index: Option<i64>,
    pub observed_midi: Option<i64>,
    pub cents_from_expected: Option<f64>,
}

/// Pratik ekranının nota yargısı (Dart `judgeNote`). Uzun sürebilir: arayüz iş
/// parçacığından çağrılmaz.
///
/// # Errors
/// Geçersiz hız, nota ya da sonlu olmayan ses.
pub fn judge_practice_note(input: NoteJudgeInput) -> Result<NoteJudgeAnswer, String> {
    crate::note_run::judge(&input)
}

/// Kalan altı dersin ekran sorusu (O2-143). Türe göre `values`: basış (`022000`), ton + derece, bölüm, tel
/// numarası, doğru sıra, MIDI numarası ya da işaret.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LessonDrillQuestion {
    pub kind: String,
    pub values: Vec<String>,
    pub options: Vec<String>,
    /// `options` içindeki yeri.
    pub answer: i64,
}

/// `set` kümesinden `count` soru; parametreler `drill/lesson_sets.rs`.
///
/// # Errors
/// Bu parametrelerle soru kurulamıyor; ileti yalnız geliştirici içindir.
pub fn lesson_drill(
    set: String,
    pool: Vec<String>,
    keys: Vec<String>,
    count: i64,
    seed: i64,
) -> Result<Vec<LessonDrillQuestion>, String> {
    let pool: Vec<&str> = pool.iter().map(String::as_str).collect();
    let keys: Vec<&str> = keys.iter().map(String::as_str).collect();
    let count = usize::try_from(count).unwrap_or(0);
    // Tohum yalnız bit deseni: eksi sayı da geçerlidir.
    let seed = u64::from_ne_bytes(seed.to_ne_bytes());
    let questions = crate::drill::lesson_sets::lesson_questions(&set, &pool, &keys, count, seed)
        .map_err(|_| format!("{set}: no questions"))?;
    Ok(questions
        .into_iter()
        .map(|q| LessonDrillQuestion {
            answer: q
                .options
                .iter()
                .position(|o| *o == q.answer)
                .map_or(-1, |i| i as i64),
            kind: q.kind.to_owned(),
            values: q.values,
            options: q.options,
        })
        .collect())
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;

    fn golden_reviews() -> Vec<SrsReview> {
        // py-fsrs test_memo_state: Again, Good x5; 0,0,1,3,8,21 gün.
        [
            (1u8, 0.0),
            (3, 0.0),
            (3, 1.0),
            (3, 3.0),
            (3, 8.0),
            (3, 21.0),
        ]
        .iter()
        .map(|&(rating, elapsed_days)| SrsReview {
            rating,
            elapsed_days,
        })
        .collect()
    }

    #[test]
    fn srs_schedule_matches_py_fsrs_memo_state() {
        let s = srs_schedule(golden_reviews(), 0.0, 0.9).unwrap();
        assert!((s.stability - 53.62691).abs() <= 1e-4, "{}", s.stability);
        assert!((s.difficulty - 6.3574867).abs() <= 1e-4, "{}", s.difficulty);
        assert!((s.retrievability_now - 1.0).abs() <= 1e-12);
        // 0,9 tutmada aralık ≈ kararlılık.
        assert_eq!(s.interval_days, 54);
    }

    #[test]
    fn srs_schedule_retrievability_falls_with_time() {
        let at0 = srs_schedule(golden_reviews(), 0.0, 0.9).unwrap();
        let at_s = srs_schedule(golden_reviews(), at0.stability, 0.9).unwrap();
        assert!((at_s.retrievability_now - 0.9).abs() <= 1e-9);
        let later = srs_schedule(golden_reviews(), 100.0, 0.9).unwrap();
        assert!(later.retrievability_now < at_s.retrievability_now);
    }

    #[test]
    fn srs_schedule_ignores_first_elapsed() {
        let mut a = golden_reviews();
        a[0].elapsed_days = 99.0;
        assert_eq!(
            srs_schedule(a, 0.0, 0.9),
            srs_schedule(golden_reviews(), 0.0, 0.9)
        );
    }

    #[test]
    fn srs_schedule_rejects_bad_input_with_message() {
        assert!(srs_schedule(Vec::new(), 0.0, 0.9)
            .unwrap_err()
            .contains("empty"));
        let mut bad_rating = golden_reviews();
        bad_rating[2].rating = 0;
        let e = srs_schedule(bad_rating, 0.0, 0.9).unwrap_err();
        assert!(e.contains("rating"), "{e}");
        let mut nan = golden_reviews();
        nan[3].elapsed_days = f64::NAN;
        assert!(srs_schedule(nan, 0.0, 0.9).is_err());
        let mut neg = golden_reviews();
        neg[3].elapsed_days = -1.0;
        assert!(srs_schedule(neg, 0.0, 0.9).is_err());
        assert!(srs_schedule(golden_reviews(), -1.0, 0.9).is_err());
        assert!(srs_schedule(golden_reviews(), f64::NAN, 0.9).is_err());
        assert!(srs_schedule(golden_reviews(), 0.0, 1.0).is_err());
        assert!(srs_schedule(golden_reviews(), 0.0, 0.0).is_err());
    }

    fn chords(count: i64, seed: i64) -> Result<Vec<LessonDrillQuestion>, String> {
        let pool = ["Em", "Am", "D"].map(str::to_owned).to_vec();
        lesson_drill("open_chord_names".to_owned(), pool, vec![], count, seed)
    }

    #[test]
    fn the_answer_is_a_place_in_the_options() {
        for seed in [i64::MIN, -1, 0, 7, i64::MAX] {
            let qs = chords(8, seed).unwrap();
            assert_eq!(qs.len(), 8);
            for q in qs {
                let shown = match q.options[usize::try_from(q.answer).unwrap()].as_str() {
                    "Em" => "022000",
                    "Am" => "x02210",
                    _ => "xx0232",
                };
                assert_eq!(q.values, [shown]);
            }
        }
    }

    #[test]
    fn a_count_outside_the_range_is_an_error() {
        for count in [i64::MIN, -1, 0, 65, i64::MAX] {
            assert_eq!(
                chords(count, 1).unwrap_err(),
                "open_chord_names: no questions"
            );
        }
    }
}
