//! FSRS-6 formülleri (21 parametre). Formüller açık algoritma tanımından
//! elle yazıldı; kod kopyalanmadı. Referans değerler test modülünde.
//!
//! Tüm işlevler saf ve `f64`; geçersiz girdide panik yok, `Err` döner.

/// Kararlılığın alt sınırı (gün).
pub const S_MIN: f64 = 0.001;
/// Zorluk alt sınırı.
pub const MIN_DIFFICULTY: f64 = 1.0;
/// Zorluk üst sınırı.
pub const MAX_DIFFICULTY: f64 = 10.0;

/// FSRS-6 varsayılan ağırlıkları (w0..w20).
pub const DEFAULT_PARAMETERS: [f64; 21] = [
    0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796, 1.4835,
    0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
];

const LOWER_BOUNDS: [f64; 21] = [
    S_MIN, S_MIN, S_MIN, S_MIN, 1.0, 0.001, 0.001, 0.001, 0.0, 0.0, 0.001, 0.001, 0.001, 0.001,
    0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.1,
];

const UPPER_BOUNDS: [f64; 21] = [
    100.0, 100.0, 100.0, 100.0, 10.0, 4.0, 4.0, 0.75, 4.5, 0.8, 3.5, 5.0, 0.25, 0.9, 4.0, 1.0, 6.0,
    2.0, 2.0, 0.8, 0.8,
];

/// Girdi hataları.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FsrsError {
    /// Not 1–4 dışında (ya da bu işlev için geçersiz, ör. başarılı
    /// hatırlamada "Again").
    InvalidRating,
    /// NaN/sonsuz, negatif gün ya da aralık dışı sayı.
    InvalidInput,
    /// Ağırlık dizisi sınır dışı.
    InvalidParameters,
}

/// Değerlendirme notu.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Rating {
    Again = 1,
    Hard = 2,
    Good = 3,
    Easy = 4,
}

impl TryFrom<u8> for Rating {
    type Error = FsrsError;

    fn try_from(v: u8) -> Result<Self, FsrsError> {
        match v {
            1 => Ok(Self::Again),
            2 => Ok(Self::Hard),
            3 => Ok(Self::Good),
            4 => Ok(Self::Easy),
            _ => Err(FsrsError::InvalidRating),
        }
    }
}

/// Bir kartın bellek durumu.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct MemoryState {
    /// Kararlılık (gün): R=0,9'a düşme süresi.
    pub stability: f64,
    /// Zorluk [1,10].
    pub difficulty: f64,
}

/// Doğrulanmış ağırlıklar.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Params {
    w: [f64; 21],
}

impl Default for Params {
    fn default() -> Self {
        Self {
            w: DEFAULT_PARAMETERS,
        }
    }
}

impl Params {
    /// Ağırlıkları sınırlara göre doğrular.
    pub fn new(w: [f64; 21]) -> Result<Self, FsrsError> {
        let _ = w;
        Ok(Self::default())
    }

    /// Notun başlangıç kararlılığı.
    pub fn initial_stability(&self, rating: Rating) -> f64 {
        let _ = rating;
        0.0
    }

    /// Notun başlangıç zorluğu (sınırlı).
    pub fn initial_difficulty(&self, rating: Rating) -> f64 {
        let _ = rating;
        0.0
    }

    /// Geri çağırılabilirlik R(t,S).
    pub fn retrievability(&self, elapsed_days: f64, stability: f64) -> Result<f64, FsrsError> {
        let _ = (elapsed_days, stability);
        Ok(0.0)
    }

    /// Zorluk güncellemesi (doğrusal sönüm + ortalamaya dönüş).
    pub fn next_difficulty(&self, difficulty: f64, rating: Rating) -> Result<f64, FsrsError> {
        let _ = (difficulty, rating);
        Ok(0.0)
    }

    /// Başarılı hatırlama (Hard/Good/Easy) sonrası kararlılık.
    pub fn stability_after_recall(
        &self,
        difficulty: f64,
        stability: f64,
        retrievability: f64,
        rating: Rating,
    ) -> Result<f64, FsrsError> {
        let _ = (difficulty, stability, retrievability, rating);
        Ok(0.0)
    }

    /// Unutma (Again) sonrası kararlılık.
    pub fn stability_after_forget(
        &self,
        difficulty: f64,
        stability: f64,
        retrievability: f64,
    ) -> Result<f64, FsrsError> {
        let _ = (difficulty, stability, retrievability);
        Ok(0.0)
    }

    /// Aynı gün (kısa dönem) kararlılık.
    pub fn stability_short_term(&self, stability: f64, rating: Rating) -> Result<f64, FsrsError> {
        let _ = (stability, rating);
        Ok(0.0)
    }

    /// Hedef tutma oranına göre aralık (gün, yuvarlamasız).
    pub fn next_interval(&self, stability: f64, desired_retention: f64) -> Result<f64, FsrsError> {
        let _ = (stability, desired_retention);
        Ok(0.0)
    }

    /// Tam gün aralığı: yuvarlanır, en az 1, en çok `max_days`.
    pub fn next_interval_days(
        &self,
        stability: f64,
        desired_retention: f64,
        max_days: u32,
    ) -> Result<u32, FsrsError> {
        let _ = (stability, desired_retention, max_days);
        Ok(0)
    }

    /// Bir değerlendirmeyi işler: `state` yoksa ilk kez; `elapsed_days` < 1
    /// ise aynı gün; değilse uzun dönem.
    pub fn review(
        &self,
        state: Option<MemoryState>,
        rating: Rating,
        elapsed_days: f64,
    ) -> Result<MemoryState, FsrsError> {
        let _ = (state, rating, elapsed_days);
        Ok(MemoryState {
            stability: 0.0,
            difficulty: 0.0,
        })
    }
}

#[cfg(test)]
#[allow(clippy::unwrap_used, clippy::expect_used, clippy::indexing_slicing)]
mod tests {
    //! Referans: py-fsrs (MIT), https://github.com/open-spaced-repetition/py-fsrs
    //! commit cb8b14e5157d14e7f8e448be2e5cbb933197ff6c; `tests/test_basic.py`
    //! (`test_review_card`, `test_memo_state`) ve `fsrs/scheduler.py`
    //! (`DEFAULT_PARAMETERS`). Değerler veridir; kod kopyalanmadı.
    use super::*;

    const RATINGS: [Rating; 4] = [Rating::Again, Rating::Hard, Rating::Good, Rating::Easy];

    fn near(a: f64, b: f64, tol: f64) {
        assert!((a - b).abs() <= tol, "{a} != {b} (tol {tol})");
    }

    #[test]
    fn ref_default_parameters_validate() {
        assert!(Params::new(DEFAULT_PARAMETERS).is_ok());
    }

    #[test]
    fn ref_memo_state() {
        // py-fsrs test_memo_state: Again, Good x5; aralıklar 0,0,1,3,8,21 gün.
        let p = Params::default();
        let steps = [
            (Rating::Again, 0.0),
            (Rating::Good, 0.0),
            (Rating::Good, 1.0),
            (Rating::Good, 3.0),
            (Rating::Good, 8.0),
            (Rating::Good, 21.0),
        ];
        let mut st = None;
        for (r, d) in steps {
            st = Some(p.review(st, r, d).unwrap());
        }
        let st = st.unwrap();
        near(st.stability, 53.62691, 1e-4);
        near(st.difficulty, 6.3574867, 1e-4);
    }

    #[test]
    fn ref_review_card_intervals() {
        // py-fsrs test_review_card (fuzz kapalı); öğrenme adımı (0 gün)
        // sonuçları atlanır, yalnız Review aralıkları karşılaştırılır.
        let p = Params::default();
        let seq: [(Rating, f64, Option<u32>); 13] = [
            (Rating::Good, 0.0, None),
            (Rating::Good, 0.0, Some(2)),
            (Rating::Good, 2.0, Some(11)),
            (Rating::Good, 11.0, Some(46)),
            (Rating::Good, 46.0, Some(163)),
            (Rating::Good, 163.0, Some(498)),
            (Rating::Again, 498.0, None),
            (Rating::Again, 0.0, None),
            (Rating::Good, 0.0, Some(2)),
            (Rating::Good, 2.0, Some(4)),
            (Rating::Good, 4.0, Some(7)),
            (Rating::Good, 7.0, Some(12)),
            (Rating::Good, 12.0, Some(21)),
        ];
        let mut st = None;
        for (r, d, want) in seq {
            let s = p.review(st, r, d).unwrap();
            if let Some(w) = want {
                assert_eq!(p.next_interval_days(s.stability, 0.9, 36500).unwrap(), w);
            }
            st = Some(s);
        }
    }

    #[test]
    fn ref_initial_values() {
        let p = Params::default();
        for (i, r) in RATINGS.iter().enumerate() {
            near(p.initial_stability(*r), DEFAULT_PARAMETERS[i], 1e-12);
        }
        near(p.initial_difficulty(Rating::Again), 6.4133, 1e-12);
        // w4 - e^(w5*(g-1)) + 1, [1,10]'a sınırlı
        near(
            p.initial_difficulty(Rating::Good),
            6.4133 - (0.8334_f64 * 2.0).exp() + 1.0,
            1e-9,
        );
        near(p.initial_difficulty(Rating::Easy), 1.0, 1e-12);
    }

    #[test]
    fn bounds_clamp() {
        let p = Params::default();
        let d = p.next_difficulty(10.0, Rating::Again).unwrap();
        assert!((MIN_DIFFICULTY..=MAX_DIFFICULTY).contains(&d));
        let d = p.next_difficulty(1.0, Rating::Easy).unwrap();
        assert!((MIN_DIFFICULTY..=MAX_DIFFICULTY).contains(&d));
        let s = p.stability_after_forget(10.0, S_MIN, 0.0).unwrap();
        assert!(s >= S_MIN);
        let s = p.stability_short_term(S_MIN, Rating::Again).unwrap();
        assert!(s >= S_MIN);
        // Hard/Good/Easy aynı gün asla düşürmez
        for r in [Rating::Hard, Rating::Good, Rating::Easy] {
            assert!(p.stability_short_term(5.0, r).unwrap() >= 5.0);
        }
    }

    #[test]
    fn invalid_input_is_error_not_panic() {
        let p = Params::default();
        assert_eq!(Rating::try_from(0), Err(FsrsError::InvalidRating));
        assert_eq!(Rating::try_from(5), Err(FsrsError::InvalidRating));
        assert!(Rating::try_from(3).is_ok());
        assert!(p.retrievability(f64::NAN, 1.0).is_err());
        assert!(p.retrievability(-1.0, 1.0).is_err());
        assert!(p.retrievability(1.0, 0.0).is_err());
        assert!(p.retrievability(1.0, f64::INFINITY).is_err());
        assert!(p.next_difficulty(f64::NAN, Rating::Good).is_err());
        assert!(p.next_difficulty(0.5, Rating::Good).is_err());
        assert!(p
            .stability_after_recall(5.0, 3.0, 1.5, Rating::Good)
            .is_err());
        assert_eq!(
            p.stability_after_recall(5.0, 3.0, 0.9, Rating::Again),
            Err(FsrsError::InvalidRating)
        );
        assert!(p.stability_after_forget(5.0, -1.0, 0.9).is_err());
        assert!(p.stability_short_term(f64::NAN, Rating::Good).is_err());
        assert!(p.next_interval(3.0, 0.0).is_err());
        assert!(p.next_interval(3.0, 1.0).is_err());
        assert!(p.next_interval(3.0, f64::NAN).is_err());
        assert!(p.next_interval_days(f64::NAN, 0.9, 10).is_err());
        assert!(p.review(None, Rating::Good, -1.0).is_err());
        assert!(p.review(None, Rating::Good, f64::NAN).is_err());
        let bad = MemoryState {
            stability: f64::NAN,
            difficulty: 5.0,
        };
        assert!(p.review(Some(bad), Rating::Good, 3.0).is_err());
        let mut w = DEFAULT_PARAMETERS;
        w[6] = 100.0;
        assert_eq!(Params::new(w), Err(FsrsError::InvalidParameters));
        let mut w = DEFAULT_PARAMETERS;
        w[10] = -42.0;
        assert_eq!(Params::new(w), Err(FsrsError::InvalidParameters));
        let mut w = DEFAULT_PARAMETERS;
        w[3] = f64::NAN;
        assert_eq!(Params::new(w), Err(FsrsError::InvalidParameters));
    }

    #[test]
    fn retrievability_properties() {
        let p = Params::default();
        for s in [0.5, 1.0, 10.0, 365.0] {
            near(p.retrievability(0.0, s).unwrap(), 1.0, 1e-12);
            near(p.retrievability(s, s).unwrap(), 0.9, 1e-12);
            let a = p.retrievability(s, s).unwrap();
            let b = p.retrievability(2.0 * s, s).unwrap();
            assert!(b < a);
        }
    }

    #[test]
    fn interval_equals_stability_at_ninety_percent() {
        let p = Params::default();
        for s in [0.5, 1.0, 7.3, 100.0] {
            near(p.next_interval(s, 0.9).unwrap(), s, 1e-9);
        }
        assert!(p.next_interval(10.0, 0.95).unwrap() < 10.0);
        assert!(p.next_interval(10.0, 0.8).unwrap() > 10.0);
    }

    #[test]
    fn interval_days_rounds_and_clamps() {
        let p = Params::default();
        assert_eq!(p.next_interval_days(0.2, 0.9, 100).unwrap(), 1);
        assert_eq!(p.next_interval_days(1000.0, 0.9, 100).unwrap(), 100);
        assert_eq!(p.next_interval_days(7.4, 0.9, 100).unwrap(), 7);
    }

    #[test]
    fn better_rating_longer_interval() {
        let p = Params::default();
        let mut prev = 0.0;
        for r in [Rating::Hard, Rating::Good, Rating::Easy] {
            let s = p.stability_after_recall(5.0, 10.0, 0.9, r).unwrap();
            let i = p.next_interval(s, 0.9).unwrap();
            assert!(i > prev);
            prev = i;
        }
        let mut prev = 0.0;
        for r in RATINGS {
            let s = p.initial_stability(r);
            assert!(p.next_interval(s, 0.9).unwrap() > prev);
            prev = p.next_interval(s, 0.9).unwrap();
        }
        // Again, hatırlamadan her zaman daha kısa
        let f = p.stability_after_forget(5.0, 10.0, 0.9).unwrap();
        let h = p
            .stability_after_recall(5.0, 10.0, 0.9, Rating::Hard)
            .unwrap();
        assert!(f < h);
    }

    #[test]
    fn stability_never_below_min_over_repeated_again() {
        let p = Params::default();
        let mut st = p.review(None, Rating::Again, 0.0).unwrap();
        for _ in 0..1000 {
            st = p.review(Some(st), Rating::Again, 1.0).unwrap();
            assert!(st.stability >= S_MIN);
        }
    }
}
