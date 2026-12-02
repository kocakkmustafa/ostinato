//! Dart ↔ Rust harness (OST-063 R1): altın vakaları bir [`Subject`] üzerinde koşar
//! ve her vakayı `tolerances.v1.json` satırıyla karşılaştırır.

use crate::golden::{Golden, GoldenError};
use crate::tolerance::{compare, Comparison, Row};

/// Karşılaştırılan Rust tarafı. R1'de iki yetenek: libm ve ayrık Fourier büyüklüğü.
pub trait Subject {
    /// `func` işlevini `x` üzerinde uygular (bilinmeyen işlev için `None`).
    fn libm(&self, func: &str, x: &[f64]) -> Option<Vec<f64>>;
    /// `x`'in DFT büyüklükleri, bin 0..=N/2 (boş girdi için `Err`).
    ///
    /// # Errors
    /// Konunun kendi hata iletisi.
    fn dft_magnitudes(&self, x: &[f64]) -> Result<Vec<f64>, String>;
    /// M6: sıralı toplamla RMS dB (Dart `_rmsDb` ile aynı işlem sırası). Varsayılan:
    /// [`std_rms_db`].
    fn rms_db(&self, x: &[f64]) -> f64 {
        std_rms_db(x)
    }
}

/// Dart `20 * log(sqrt(Σx²/n) + 1e-12) / ln10`'un birebir işlem sırası: sıralı
/// toplama (SIMD/paralel azaltma YOK; Rust Planı §5.1 md.3).
#[must_use]
pub fn std_rms_db(x: &[f64]) -> f64 {
    let mut sum = 0.0_f64;
    for v in x {
        sum += v * v;
    }
    20.0 * ((sum / x.len() as f64).sqrt() + 1e-12).ln() / std::f64::consts::LN_10
}

/// Rust `std` libm'i (Dart `dart:math` ile aynı adlar).
#[must_use]
pub fn std_libm(func: &str, x: &[f64]) -> Option<Vec<f64>> {
    let f: fn(f64) -> f64 = match func {
        "sin" => f64::sin,
        "cos" => f64::cos,
        "exp" => f64::exp,
        "ln" => f64::ln,
        "sqrt" => f64::sqrt,
        "pow2" => |y| 2.0_f64.powf(y),
        "pow10" => |y| 10.0_f64.powf(y),
        _ => return None,
    };
    Some(x.iter().map(|v| f(*v)).collect())
}

/// Bir vakanın sonucu.
#[derive(Debug, Clone)]
pub struct Outcome {
    /// Vaka kimliği.
    pub case: String,
    /// Vaka türü.
    pub kind: String,
    /// Kullanılan tolerans satırı.
    pub tolerance: String,
    /// Sayısal karşılaştırma (varsa).
    pub comparison: Option<Comparison>,
    /// Açıklama (hata iletisi dahil).
    pub detail: String,
    passed: bool,
}

impl Outcome {
    /// Vaka geçti mi?
    #[must_use]
    pub fn pass(&self) -> bool {
        self.passed
    }
}

/// Tüm vakaları koşar.
///
/// # Errors
/// Altın küme dosyası okunamaz ya da SHA-256 doğrulaması geçmezse (bozuk küme
/// sessizce "geçti" sayılmaz).
pub fn run_all(
    golden: &Golden,
    rows: &[Row],
    subject: &dyn Subject,
) -> Result<Vec<Outcome>, GoldenError> {
    let mut out = Vec::new();
    for case in golden.cases() {
        let mut o = Outcome {
            case: case.id.clone(),
            kind: case.kind.clone(),
            tolerance: case.tolerance.clone(),
            comparison: None,
            detail: String::new(),
            passed: false,
        };
        let Some(row) = rows.iter().find(|r| r.id == case.tolerance) else {
            o.detail = format!("tolerans satırı yok: {}", case.tolerance);
            out.push(o);
            continue;
        };
        let input = match &case.input {
            Some(id) => golden.read(id)?,
            None => Vec::new(),
        };
        match case.kind.as_str() {
            "dft-error" => match subject.dft_magnitudes(&input) {
                Err(e) => {
                    o.passed = true;
                    o.detail = format!("Rust reddetti: {e}");
                }
                Ok(_) => o.detail = "Rust boş/geçersiz girdiyi KABUL etti".to_owned(),
            },
            "libm" | "dft" | "rms_db" => {
                let expected = match &case.expected {
                    Some(id) => golden.read(id)?,
                    None => Vec::new(),
                };
                let actual = match case.kind.as_str() {
                    "libm" => case
                        .func
                        .as_deref()
                        .and_then(|f| subject.libm(f, &input))
                        .ok_or_else(|| format!("libm işlevi desteklenmiyor: {:?}", case.func)),
                    "rms_db" => Ok(vec![subject.rms_db(&input)]),
                    _ => subject.dft_magnitudes(&input),
                };
                match actual {
                    Err(e) => o.detail = e,
                    Ok(actual) => match compare(row.metric, row.threshold, &expected, &actual) {
                        Ok(c) => {
                            o.passed = c.pass;
                            o.detail = format!(
                                "{:?} hata {:e} (eşik {:e}) @{}",
                                c.metric, c.error, c.threshold, c.at
                            );
                            o.comparison = Some(c);
                        }
                        Err(e) => o.detail = format!("karşılaştırılamadı: {e:?}"),
                    },
                }
            }
            other => o.detail = format!("bilinmeyen vaka türü {other:?}"),
        }
        out.push(o);
    }
    Ok(out)
}
