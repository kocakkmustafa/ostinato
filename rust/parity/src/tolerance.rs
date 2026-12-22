//! Tek kaynaklı tolerans kütüphanesi (OST-063 R1; Rust Planı §5.2).
//!
//! Beş ölçüt: bağıl L2, mutlak, cent, ULP, tam eşit. Sessiz geçiş YOK: boş girdi,
//! uzunluk farkı, NaN/Inf ve geçersiz eşik her zaman hatadır (bir karşılaştırmanın
//! "geçti" demesi için iki tarafın da sonlu ve aynı uzunlukta olması şarttır).
//!
//! `tolerances.v1.json` §5.2'nin her satırını (ölçüt, eşik, plan kapısı) tutar;
//! [`PLAN_GATES`] aynı kapıları KODDA ayrıca gömer: dosyadaki eşiği ve dosyadaki
//! `plan_gate` alanını birlikte şişirmek de [`loosened_rows`] tarafından yakalanır.

use std::collections::HashSet;

use serde::Deserialize;

/// Karşılaştırma ölçütü.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Metric {
    /// ‖a−b‖₂ / ‖a‖₂ (a sıfır vektörse mutlak L2).
    RelL2,
    /// max |a−b|.
    Abs,
    /// max |1200·log2(b/a)| (yalnız pozitif değerler: Hz).
    Cents,
    /// max ULP uzaklığı (sıfırın iki işareti eşit sayılır).
    Ulp,
    /// Sayısal eşitlik; hata = uyuşmayan eleman sayısı, eşik 0.
    Exact,
}

impl Metric {
    /// `tolerances.v1.json` ölçüt adı.
    #[must_use]
    pub fn parse(name: &str) -> Option<Metric> {
        match name {
            "rel_l2" => Some(Metric::RelL2),
            "abs" => Some(Metric::Abs),
            "cents" => Some(Metric::Cents),
            "ulp" => Some(Metric::Ulp),
            "exact" => Some(Metric::Exact),
            _ => None,
        }
    }
}

/// Hatanın hangi tarafta olduğu.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Side {
    /// Dart altın değeri.
    Expected,
    /// Rust çıktısı.
    Actual,
}

/// Karşılaştırmanın yapılamadığı durumlar (hiçbiri "geçti" sayılmaz).
#[derive(Debug, Clone, PartialEq)]
pub enum ParityError {
    /// İki taraf da boş.
    Empty,
    /// Uzunluklar farklı.
    LengthMismatch {
        /// Beklenen (Dart) uzunluk.
        expected: usize,
        /// Gerçek (Rust) uzunluk.
        actual: usize,
    },
    /// NaN ya da ±Inf.
    NonFinite {
        /// Eleman indeksi.
        index: usize,
        /// Taraf.
        side: Side,
    },
    /// Cent ölçütü için pozitif olmayan değer.
    NonPositive {
        /// Eleman indeksi.
        index: usize,
        /// Taraf.
        side: Side,
    },
    /// Eşik negatif ya da sonlu değil.
    BadThreshold(f64),
}

/// Bir karşılaştırmanın sonucu.
#[derive(Debug, Clone, PartialEq)]
pub struct Comparison {
    /// Kullanılan ölçüt.
    pub metric: Metric,
    /// Ölçülen hata (ölçüte göre; `Exact` için uyuşmayan eleman sayısı).
    pub error: f64,
    /// En büyük sapmanın (ya da ilk uyuşmazlığın) indeksi.
    pub at: usize,
    /// Uygulanan eşik.
    pub threshold: f64,
    /// `error <= threshold` (`Exact` için `error == 0`).
    pub pass: bool,
}

/// İşaretli cent farkı: `1200·log2(b/a)`.
#[must_use]
pub fn cents(a_hz: f64, b_hz: f64) -> f64 {
    1200.0 * (b_hz / a_hz).log2()
}

/// Sıralı tamsayı eşlemesi: `f64` doğrusunda komşu değerler komşu tamsayıdır;
/// +0 ve −0 aynı noktaya düşer.
fn ordered(x: f64) -> u64 {
    const MID: u64 = 1 << 63;
    let magnitude = x.to_bits() & !MID;
    if x.is_sign_negative() {
        MID - magnitude
    } else {
        MID + magnitude
    }
}

/// İki `f64` arasındaki temsil edilebilir adım sayısı; NaN için `None`.
#[must_use]
pub fn ulp_distance(a: f64, b: f64) -> Option<u64> {
    if a.is_nan() || b.is_nan() {
        return None;
    }
    Some(ordered(a).abs_diff(ordered(b)))
}

fn check_finite(side: Side, v: &[f64]) -> Result<(), ParityError> {
    match v.iter().position(|x| !x.is_finite()) {
        Some(index) => Err(ParityError::NonFinite { index, side }),
        None => Ok(()),
    }
}

fn check_positive(side: Side, v: &[f64]) -> Result<(), ParityError> {
    match v.iter().position(|x| *x <= 0.0) {
        Some(index) => Err(ParityError::NonPositive { index, side }),
        None => Ok(()),
    }
}

/// `expected` (Dart altın değeri) ile `actual` (Rust çıktısı) arasındaki hatayı
/// `metric` ile ölçer ve `threshold` ile kıyaslar.
///
/// # Errors
/// Geçersiz eşik, boş girdi, uzunluk farkı, NaN/Inf ya da (cent için)
/// pozitif olmayan değerde [`ParityError`].
pub fn compare(
    metric: Metric,
    threshold: f64,
    expected: &[f64],
    actual: &[f64],
) -> Result<Comparison, ParityError> {
    if !threshold.is_finite() || threshold < 0.0 {
        return Err(ParityError::BadThreshold(threshold));
    }
    if expected.is_empty() && actual.is_empty() {
        return Err(ParityError::Empty);
    }
    if expected.len() != actual.len() {
        return Err(ParityError::LengthMismatch {
            expected: expected.len(),
            actual: actual.len(),
        });
    }
    check_finite(Side::Expected, expected)?;
    check_finite(Side::Actual, actual)?;

    let pairs = || expected.iter().zip(actual.iter()).enumerate();
    let (error, at) = match metric {
        Metric::Abs => argmax(pairs().map(|(i, (e, a))| (i, (e - a).abs()))),
        Metric::Cents => {
            check_positive(Side::Expected, expected)?;
            check_positive(Side::Actual, actual)?;
            argmax(pairs().map(|(i, (e, a))| (i, cents(*e, *a).abs())))
        }
        Metric::Ulp => argmax(
            pairs()
                .map(|(i, (e, a))| (i, ulp_distance(*e, *a).map_or(f64::INFINITY, |d| d as f64))),
        ),
        Metric::Exact => {
            let mut mismatches = 0u64;
            let mut first = 0usize;
            for (i, (e, a)) in pairs() {
                if e != a {
                    if mismatches == 0 {
                        first = i;
                    }
                    mismatches += 1;
                }
            }
            (mismatches as f64, first)
        }
        Metric::RelL2 => {
            let diff: f64 = pairs()
                .map(|(_, (e, a))| (e - a) * (e - a))
                .sum::<f64>()
                .sqrt();
            let norm: f64 = expected.iter().map(|e| e * e).sum::<f64>().sqrt();
            let (_, at) = argmax(pairs().map(|(i, (e, a))| (i, (e - a).abs())));
            (if norm > 0.0 { diff / norm } else { diff }, at)
        }
    };
    let pass = if metric == Metric::Exact {
        error == 0.0
    } else {
        error <= threshold
    };
    Ok(Comparison {
        metric,
        error,
        at,
        threshold,
        pass,
    })
}

/// (değer, indeks) çiftlerinden en büyük değeri ve indeksini döner (eşitlikte İLK).
fn argmax(items: impl Iterator<Item = (usize, f64)>) -> (f64, usize) {
    let mut best = (0.0_f64, 0usize);
    for (i, v) in items {
        if v > best.0 {
            best = (v, i);
        }
    }
    best
}

/// Rust Planı §5.2 kapıları (KODDA gömülü ikinci kaynak). Eşik bunları aşamaz.
/// `Exact` satırları için kapı 0; "örnek" ölçütlü olanlar kendi birimindedir.
pub const PLAN_GATES: &[(&str, f64)] = &[
    ("fft.rel_l2", 1e-9),
    ("yin.f0_cents", 0.01),
    ("yin.periodicity", 1e-9),
    ("yin.rms_db", 1e-6),
    ("onset.frame_index", 0.0),
    ("onset.time_samples", 1.0),
    ("onset.strength", 1e-9),
    ("onset.rise_db", 1e-9),
    ("tuner.f0_cents", 0.01),
    ("tuner.spread_cents", 0.01),
    ("tuner.bfit_rel", 1e-6),
    ("tuner.exact_fields", 0.0),
    ("note.verdict", 0.0),
    ("note.attack_index", 0.0),
    ("latency.samples", 1.0),
    ("latency.median_iqr_ms", 1e-6),
    ("sound.sample", 1e-9),
    ("chord.label", 0.0),
    ("lesson.parse_set", 0.0),
    ("drill.pure", 0.0),
];

/// Plan satırlarının ÖLÇÜTLERİ (KODDA gömülü). Eşik sayısı aynı kalsa bile ölçütü
/// değiştirmek (örn. `cents` → `abs`, `rel_l2` → `abs`) birimi ve dolayısıyla kapıyı
/// gevşetir; bu yüzden ölçüt de sabitlenir.
pub const PLAN_METRICS: &[(&str, Metric)] = &[
    ("fft.rel_l2", Metric::RelL2),
    ("yin.f0_cents", Metric::Cents),
    ("yin.periodicity", Metric::Abs),
    ("yin.rms_db", Metric::Abs),
    ("onset.frame_index", Metric::Exact),
    ("onset.time_samples", Metric::Abs),
    ("onset.strength", Metric::Abs),
    ("onset.rise_db", Metric::Abs),
    ("tuner.f0_cents", Metric::Cents),
    ("tuner.spread_cents", Metric::Abs),
    ("tuner.bfit_rel", Metric::RelL2),
    ("tuner.exact_fields", Metric::Exact),
    ("note.verdict", Metric::Exact),
    ("note.attack_index", Metric::Exact),
    ("latency.samples", Metric::Abs),
    ("latency.median_iqr_ms", Metric::Abs),
    ("sound.sample", Metric::Abs),
    ("chord.label", Metric::Exact),
    ("lesson.parse_set", Metric::Exact),
    ("drill.pure", Metric::Exact),
];

/// `libm.*` satırları (plan satırı yok) için ULP TAVANI: ilk önerilen değer; aşılması
/// gevşetmedir. Sıkılaştırma serbest.
pub const LIBM_CEILING_ULP: f64 = 4.0;

/// `id` için gömülü plan kapısı (yoksa `None`: örn. `libm.*` ölçümden türetilir).
#[must_use]
pub fn plan_gate(id: &str) -> Option<f64> {
    PLAN_GATES.iter().find(|(k, _)| *k == id).map(|(_, g)| *g)
}

/// `tolerances.v1.json` satırı.
#[derive(Debug, Clone, PartialEq)]
pub struct Row {
    /// Tek kaynak kimliği (örn. `fft.rel_l2`).
    pub id: String,
    /// Ölçüt.
    pub metric: Metric,
    /// Uygulanan eşik.
    pub threshold: f64,
    /// Dosyanın kendi beyan ettiği plan kapısı (plan satırı yoksa `None`).
    pub plan_gate: Option<f64>,
}

#[derive(Deserialize)]
struct FileRaw {
    schema: String,
    rows: Vec<RowRaw>,
}

#[derive(Deserialize)]
struct RowRaw {
    id: String,
    metric: String,
    threshold: f64,
    #[serde(default)]
    plan_gate: Option<f64>,
}

/// Dosya şeması adı.
pub const SCHEMA: &str = "ostinato-parity-tolerances-1";

/// `tolerances.v1.json` metnini satırlara çevirir.
///
/// # Errors
/// Bozuk JSON, yanlış şema, bilinmeyen ölçüt, yinelenen kimlik ya da geçersiz eşikte
/// açıklayıcı ileti.
pub fn load_rows(text: &str) -> Result<Vec<Row>, String> {
    let raw: FileRaw = serde_json::from_str(text).map_err(|e| format!("tolerans dosyası: {e}"))?;
    if raw.schema != SCHEMA {
        return Err(format!("şema {:?}, beklenen {SCHEMA:?}", raw.schema));
    }
    let mut seen = HashSet::new();
    let mut rows = Vec::with_capacity(raw.rows.len());
    for r in raw.rows {
        let metric = Metric::parse(&r.metric)
            .ok_or_else(|| format!("{}: bilinmeyen ölçüt {:?}", r.id, r.metric))?;
        if !r.threshold.is_finite() || r.threshold < 0.0 {
            return Err(format!("{}: geçersiz eşik {}", r.id, r.threshold));
        }
        if !seen.insert(r.id.clone()) {
            return Err(format!("{}: yinelenen satır", r.id));
        }
        rows.push(Row {
            id: r.id,
            metric,
            threshold: r.threshold,
            plan_gate: r.plan_gate,
        });
    }
    Ok(rows)
}

/// Plan kapısından GEVŞEK ya da plandan EKSİK satırların kimlikleri (boşsa temiz).
///
/// Üç hile yolu da kırmızıdır: eşiği şişirmek, dosyadaki `plan_gate` alanını
/// şişirmek, plan satırını silmek.
#[must_use]
pub fn loosened_rows(rows: &[Row]) -> Vec<String> {
    let mut bad: Vec<String> = Vec::new();
    let mut flag = |id: &str| {
        if !bad.iter().any(|b| b == id) {
            bad.push(id.to_owned());
        }
    };
    for (id, gate) in PLAN_GATES {
        match rows.iter().find(|r| r.id == *id) {
            None => flag(id),
            Some(r) => {
                let pinned = PLAN_METRICS
                    .iter()
                    .find(|(k, _)| *k == *id)
                    .map(|(_, m)| *m);
                if r.threshold > *gate || r.plan_gate != Some(*gate) || pinned != Some(r.metric) {
                    flag(id);
                }
            }
        }
    }
    for r in rows {
        if r.id.starts_with("libm.") && (r.metric != Metric::Ulp || r.threshold > LIBM_CEILING_ULP)
        {
            flag(&r.id);
        }
        if let Some(g) = r.plan_gate {
            if r.threshold > g {
                flag(&r.id);
            }
        }
    }
    bad
}
