//! Tolerans kütüphanesi birim testleri (OST-063 K5). KIRMIZI önce: `ostinato_parity`
//! henüz bu API'yi sunmaz.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

use ostinato_parity::tolerance::{cents, compare, ulp_distance, Metric, ParityError, Side};

#[test]
fn abs_metric_reports_max_difference_and_index() {
    let c = compare(Metric::Abs, 0.5, &[1.0, 2.0, 3.0], &[1.0, 2.25, 3.0]).unwrap();
    assert!((c.error - 0.25).abs() < 1e-15);
    assert_eq!(c.at, 1);
    assert!(c.pass);
    let c = compare(Metric::Abs, 0.1, &[1.0, 2.0, 3.0], &[1.0, 2.25, 3.0]).unwrap();
    assert!(!c.pass);
}

#[test]
fn rel_l2_is_norm_of_difference_over_norm_of_expected() {
    let c = compare(Metric::RelL2, 1e-9, &[3.0, 4.0], &[3.0, 4.0]).unwrap();
    assert_eq!(c.error, 0.0);
    assert!(c.pass);
    // ||[0.3,0.4]|| / ||[3,4]|| = 0.5 / 5 = 0.1
    let c = compare(Metric::RelL2, 0.2, &[3.0, 4.0], &[3.3, 4.4]).unwrap();
    assert!((c.error - 0.1).abs() < 1e-12, "error = {}", c.error);
    assert!(c.pass);
    let c = compare(Metric::RelL2, 0.05, &[3.0, 4.0], &[3.3, 4.4]).unwrap();
    assert!(!c.pass);
}

#[test]
fn rel_l2_of_all_zero_expected_falls_back_to_absolute_l2() {
    let c = compare(Metric::RelL2, 1e-9, &[0.0, 0.0], &[0.0, 0.0]).unwrap();
    assert!(c.pass);
    let c = compare(Metric::RelL2, 1e-9, &[0.0, 0.0], &[3e-9, 4e-9]).unwrap();
    assert!((c.error - 5e-9).abs() < 1e-20);
    assert!(!c.pass);
}

#[test]
fn cents_metric_is_1200_log2_of_ratio() {
    assert!((cents(440.0, 440.0 * 2f64.powf(1.0 / 1200.0)) - 1.0).abs() < 1e-9);
    let c = compare(Metric::Cents, 0.01, &[440.0], &[440.0]).unwrap();
    assert_eq!(c.error, 0.0);
    let c = compare(
        Metric::Cents,
        0.01,
        &[440.0],
        &[440.0 * 2f64.powf(0.5 / 1200.0)],
    )
    .unwrap();
    assert!((c.error - 0.5).abs() < 1e-9);
    assert!(!c.pass);
    assert_eq!(
        compare(Metric::Cents, 0.01, &[440.0], &[0.0]),
        Err(ParityError::NonPositive {
            index: 0,
            side: Side::Actual
        })
    );
    assert_eq!(
        compare(Metric::Cents, 0.01, &[-1.0], &[440.0]),
        Err(ParityError::NonPositive {
            index: 0,
            side: Side::Expected
        })
    );
}

#[test]
fn ulp_distance_counts_representable_steps() {
    assert_eq!(ulp_distance(1.0, 1.0), Some(0));
    assert_eq!(
        ulp_distance(1.0, f64::from_bits(1.0f64.to_bits() + 3)),
        Some(3)
    );
    assert_eq!(ulp_distance(0.0, -0.0), Some(0));
    // Sıfırın iki yanı: en küçük normal-altı ± → 2 adım.
    assert_eq!(ulp_distance(f64::from_bits(1), -f64::from_bits(1)), Some(2));
    assert_eq!(ulp_distance(f64::NAN, 1.0), None);
    let c = compare(
        Metric::Ulp,
        4.0,
        &[1.0, 2.0],
        &[1.0, f64::from_bits(2.0f64.to_bits() + 4)],
    )
    .unwrap();
    assert_eq!(c.error, 4.0);
    assert!(c.pass);
    let c = compare(
        Metric::Ulp,
        3.0,
        &[1.0, 2.0],
        &[1.0, f64::from_bits(2.0f64.to_bits() + 4)],
    )
    .unwrap();
    assert!(!c.pass);
}

#[test]
fn exact_metric_counts_mismatches_and_ignores_threshold() {
    let c = compare(Metric::Exact, 0.0, &[1.0, 2.0, 3.0], &[1.0, 2.0, 3.0]).unwrap();
    assert!(c.pass);
    assert_eq!(c.error, 0.0);
    let c = compare(
        Metric::Exact,
        0.0,
        &[1.0, 2.0, 3.0],
        &[1.0, 2.0 + 1e-15, 4.0],
    )
    .unwrap();
    assert!(!c.pass);
    assert_eq!(c.error, 2.0);
    assert_eq!(c.at, 1);
    // +0 ve -0 eşit sayılır (sayısal eşitlik).
    assert!(compare(Metric::Exact, 0.0, &[0.0], &[-0.0]).unwrap().pass);
}

#[test]
fn nan_inf_empty_and_length_mismatch_never_pass_silently() {
    for m in [
        Metric::Abs,
        Metric::RelL2,
        Metric::Cents,
        Metric::Ulp,
        Metric::Exact,
    ] {
        assert_eq!(
            compare(m, 1.0, &[], &[]),
            Err(ParityError::Empty),
            "{m:?} boş"
        );
        assert_eq!(
            compare(m, 1.0, &[1.0, 2.0], &[1.0]),
            Err(ParityError::LengthMismatch {
                expected: 2,
                actual: 1
            }),
            "{m:?} uzunluk"
        );
        assert_eq!(
            compare(m, 1.0, &[1.0, f64::NAN], &[1.0, 2.0]),
            Err(ParityError::NonFinite {
                index: 1,
                side: Side::Expected
            }),
            "{m:?} NaN beklenen"
        );
        assert_eq!(
            compare(m, 1.0, &[1.0, 2.0], &[f64::INFINITY, 2.0]),
            Err(ParityError::NonFinite {
                index: 0,
                side: Side::Actual
            }),
            "{m:?} Inf gerçek"
        );
    }
}

#[test]
fn bad_thresholds_are_rejected() {
    for t in [-1.0, f64::NAN, f64::INFINITY] {
        assert!(matches!(
            compare(Metric::Abs, t, &[1.0], &[1.0]),
            Err(ParityError::BadThreshold(_))
        ));
    }
}

#[test]
fn metric_names_round_trip() {
    for (s, m) in [
        ("rel_l2", Metric::RelL2),
        ("abs", Metric::Abs),
        ("cents", Metric::Cents),
        ("ulp", Metric::Ulp),
        ("exact", Metric::Exact),
    ] {
        assert_eq!(Metric::parse(s), Some(m));
    }
    assert_eq!(Metric::parse("bilinmeyen"), None);
}

mod properties {
    use super::*;
    use proptest::prelude::*;

    proptest! {
        /// Bir dizi kendisiyle her ölçütte 0 hata verir (yansıma).
        #[test]
        fn identity_has_zero_error(v in proptest::collection::vec(1e-6f64..1e6, 1..64)) {
            for m in [Metric::Abs, Metric::RelL2, Metric::Cents, Metric::Ulp, Metric::Exact] {
                let c = compare(m, 0.0, &v, &v).unwrap();
                prop_assert_eq!(c.error, 0.0);
                prop_assert!(c.pass);
            }
        }

        /// Mutlak hata simetriktir ve üçgen eşitsizliğine uyar: |a-b| = |b-a|.
        #[test]
        fn abs_error_is_symmetric(
            a in proptest::collection::vec(-1e3f64..1e3, 8),
            b in proptest::collection::vec(-1e3f64..1e3, 8),
        ) {
            let ab = compare(Metric::Abs, 1e9, &a, &b).unwrap().error;
            let ba = compare(Metric::Abs, 1e9, &b, &a).unwrap().error;
            prop_assert_eq!(ab, ba);
        }

        /// Hiçbir girdide panik yok: NaN/Inf içeren rastgele bit desenleri `Err` döner.
        #[test]
        fn arbitrary_bit_patterns_never_panic(
            a in proptest::collection::vec(any::<u64>(), 0..16),
            b in proptest::collection::vec(any::<u64>(), 0..16),
        ) {
            let a: Vec<f64> = a.into_iter().map(f64::from_bits).collect();
            let b: Vec<f64> = b.into_iter().map(f64::from_bits).collect();
            for m in [Metric::Abs, Metric::RelL2, Metric::Cents, Metric::Ulp, Metric::Exact] {
                let _ = compare(m, 1.0, &a, &b);
            }
        }
    }
}
