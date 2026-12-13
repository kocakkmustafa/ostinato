//! Dart'a açılan yüzey (R0 duman testi). Hepsi saf işlevdir: dosya, ağ,
//! saat ya da rastgelelik yok (Rust Planı §4.2: gizlilik manifestosu ve
//! "ham ses cihazdan çıkmaz" garantisi için Rust'ı saf hesapta tut).
#![forbid(unsafe_code)]

/// Saf toplama (yükleme duman testi). Taşmada sarar; panik üretmez.
#[flutter_rust_bridge::frb(sync)]
#[must_use]
pub fn add(a: i32, b: i32) -> i32 {
    a.wrapping_add(b)
}

/// `samples` dizisinin `bin`. ayrık Fourier katsayısının büyüklüğü
/// (|X[bin]|, sade O(n²) DFT; `Vec<f64>` ↔ `Float64List` geçişini doğrular).
///
/// # Errors
/// Boş girdi ya da `bin >= samples.len()` için açıklayıcı bir ileti döner.
pub fn dft_magnitude(samples: Vec<f64>, bin: u32) -> Result<f64, String> {
    let n = samples.len();
    if n == 0 {
        return Err("samples is empty".to_owned());
    }
    // `u32` → `usize` bu hedeflerde (32/64 bit) kayıpsızdır.
    let k = bin as usize;
    if k >= n {
        return Err(format!("bin {bin} is out of range for {n} samples"));
    }
    let step = -2.0 * std::f64::consts::PI * (k as f64) / (n as f64);
    let (mut re, mut im) = (0.0_f64, 0.0_f64);
    for (i, x) in samples.iter().enumerate() {
        let phase = step * (i as f64);
        re += x * phase.cos();
        im += x * phase.sin();
    }
    Ok(re.hypot(im))
}

/// Panik sınırı sondası (Rust Planı §7.4 md.4: `panic="unwind"` + sınırda
/// yakalama): bilerek panik eder. Dart tarafı bunu çökme değil HATA olarak
/// görmelidir. R1'de kaldırılır.
#[allow(clippy::panic)]
#[must_use]
pub fn panic_probe(message: String) -> i32 {
    panic!("{message}")
}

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
#[flutter_rust_bridge::frb(sync)]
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

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::indexing_slicing)]
mod tests {
    use super::*;

    #[test]
    fn add_wraps_instead_of_panicking() {
        assert_eq!(add(2, 3), 5);
        assert_eq!(add(i32::MAX, 1), i32::MIN);
    }

    #[test]
    fn dft_magnitude_of_pure_tone_peaks_at_its_bin() {
        // 8 örnekte tam 1 devirlik kosinüs: |X[1]| = N/2 = 4, |X[0]| = 0.
        let n = 8usize;
        let samples: Vec<f64> = (0..n)
            .map(|i| (2.0 * std::f64::consts::PI * (i as f64) / (n as f64)).cos())
            .collect();
        let at_one = dft_magnitude(samples.clone(), 1).unwrap_or(f64::NAN);
        let at_zero = dft_magnitude(samples, 0).unwrap_or(f64::NAN);
        assert!((at_one - 4.0).abs() < 1e-9, "|X[1]| = {at_one}");
        assert!(at_zero.abs() < 1e-9, "|X[0]| = {at_zero}");
    }

    #[test]
    fn dft_magnitude_rejects_empty_and_out_of_range() {
        assert!(dft_magnitude(Vec::new(), 0).is_err());
        assert!(dft_magnitude(vec![1.0, 2.0], 2).is_err());
    }

    #[test]
    fn panic_probe_panics_with_message() {
        let caught = std::panic::catch_unwind(|| panic_probe("boom".to_owned()));
        assert!(caught.is_err());
    }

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
}
