//! `packages/ostinato_audio/lib/src/pitch/yin.dart`'ın BİREBİR portu (OST-064 R2).
//!
//! YIN (de Cheveigné & Kawahara, 2002). İşlem sırası Dart ile aynıdır: O(n·τmax)
//! fark fonksiyonu, kümülatif ortalama normalize fark, ilk eşik altı çukur,
//! parabolik enterpolasyon, isteğe bağlı oktav yakalama. Hiçbir girdide panik yok;
//! Dart'ın `UnsupportedError` fırlattığı yerlerde [`DspError`] döner.
//!
//! Dart'tan bilinçli sapma: kurucu doğrulaması `assert` değil `Result` (Dart release'te
//! `assert` çalışmaz; burada geçersiz yapılandırma her zaman reddedilir).

use std::f64::consts::{LN_10, LN_2};

use super::fft::DspError;
use super::pitch_source::{PitchReading, PitchSource};

/// Bir tam oktavdan en çok bu kadar sapan tahmin "oktav hatası" sayılır (bir yarım ton).
const OCTAVE_SNAP_TOLERANCE_CENTS: f64 = 100.0;

/// Bu kadar derin bir ilk çukur periyodun kendisidir (Dart `_sureDip`).
const SURE_DIP: f64 = 0.02;

/// Kat, ilk çukurun bu payından derin olmalıdır (Dart `_deeperShare`).
const DEEPER_SHARE: f64 = 0.25;

/// Gecikmenin bir bölümündeki çukur, derinliğin bu katına kadar eşdeğerdir (Dart `_equalShare`).
const EQUAL_SHARE: f64 = 1.5;

/// İlk çukurun bu payı kadar ardındaki daha derin çukur aynı periyottur (Dart `_besideReach`).
const BESIDE_REACH: f64 = 0.1;

/// Katın çukuru tam katın bu kadar çevresinde aranır (Dart `_multipleReach`).
const MULTIPLE_REACH: f64 = 0.03;

/// YIN yapılandırması (Dart kurucu parametreleri).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct YinConfig {
    /// Aranan en düşük temel frekans (Hz).
    pub min_hz: f64,
    /// Aranan en yüksek temel frekans (Hz).
    pub max_hz: f64,
    /// Kümülatif ortalama normalize farka mutlak eşik; düşük = katı.
    pub threshold: f64,
    /// Bu alıştırmanın beklenen temel frekansı (oktav hatası savunması).
    pub expected_hz_prior: Option<f64>,
    /// Önselden bu kadar centten fazla uzak adaylar reddedilir.
    pub prior_tolerance_cents: f64,
    /// İlk çukur derin değilse 2 ve 3 katındaki çok daha derin çukur seçilir (O2-157).
    /// Önce ilk çukurun hemen ardındaki en derin çukur alınır (parlak ünlülerin dalgacıkları).
    /// Sayılar iki lisanslı kümenin bir kısım şarkıcısında seçildi, öteki kısmında gösterildi.
    /// Varsayılan kapalı; Dart'ta yalnız şan çizgisi açar, burada açan yoktur.
    pub deeper_multiple: bool,
}

impl Default for YinConfig {
    fn default() -> Self {
        Self {
            min_hz: 55.0,
            max_hz: 1200.0,
            threshold: 0.15,
            expected_hz_prior: None,
            prior_tolerance_cents: 700.0,
            deeper_multiple: false,
        }
    }
}

/// YIN perde kestiricisi (Dart `YinPitchSource`).
#[derive(Debug, Clone, Copy)]
pub struct YinPitchSource {
    config: YinConfig,
}

impl YinPitchSource {
    /// Kestirici kurar.
    ///
    /// # Errors
    /// `min_hz > 0 && max_hz > min_hz` ya da `0 < threshold < 1` sağlanmıyorsa
    /// (NaN dahil) [`DspError::BadConfig`].
    pub fn new(config: YinConfig) -> Result<Self, DspError> {
        let range_ok = config.min_hz > 0.0 && config.max_hz > config.min_hz;
        let threshold_ok = config.threshold > 0.0 && config.threshold < 1.0;
        if range_ok && threshold_ok {
            Ok(Self { config })
        } else {
            Err(DspError::BadConfig)
        }
    }
}

impl PitchSource for YinPitchSource {
    fn range(&self) -> (f64, f64) {
        (self.config.min_hz, self.config.max_hz)
    }

    fn analyze(
        &self,
        samples: &[f64],
        sample_rate: i64,
        t_start_us: i64,
    ) -> Result<PitchReading, DspError> {
        // Dart: `(n * 1000000 / 0).round()` → Infinity.round() UnsupportedError.
        if sample_rate == 0 {
            return Err(DspError::BadSampleRate);
        }
        let cfg = &self.config;
        let n = samples.len();
        let sr = sample_rate as f64;
        let span = (n as i64).saturating_mul(1_000_000) as f64 / sr;
        let t_end_us = t_start_us.wrapping_add(span.round() as i64);
        let rms_db = rms_db(samples);
        let reading = |f0_hz: Option<f64>, periodicity: f64| PitchReading {
            t_start_us,
            t_end_us,
            f0_hz,
            periodicity,
            rms_db,
        };

        // Dart: `(sr / hz).floor()/ceil()` sonsuzda UnsupportedError (denormal min/max Hz).
        let (hi_lag, lo_lag) = (sr / cfg.max_hz, sr / cfg.min_hz);
        if !hi_lag.is_finite() || !lo_lag.is_finite() {
            return Err(DspError::NotFinite);
        }
        let tau_min = (hi_lag.floor() as i64).max(2);
        let tau_max = ((n / 2) as i64).min(lo_lag.ceil() as i64);
        if tau_max <= tau_min {
            // Pencere, kabul ettiğimiz en düşük notanın iki periyodunu tutmaya yetmiyor.
            return Ok(reading(None, 0.0));
        }
        let (tau_min, tau_max) = (tau_min as usize, tau_max as usize);

        let d = difference_function(samples, tau_max);
        let cmnd = cumulative_mean_normalized(&d);
        let Some(first) = absolute_threshold(&cmnd, cfg.threshold, tau_min, tau_max) else {
            return Ok(reading(None, 0.0));
        };
        let tau = if cfg.deeper_multiple {
            let tau = at_deeper_dip(&cmnd, first, tau_min, tau_max);
            if tau == tau_max {
                // Son gecikmede çukur olduğu görülemez; çoğunlukla ses `min_hz`den alçaktır.
                return Ok(reading(None, 0.0));
            }
            tau
        } else {
            first
        };
        let Some(&cmnd_tau) = cmnd.get(tau) else {
            return Ok(reading(None, 0.0));
        };

        let refined = parabolic_interpolation(&cmnd, tau);
        let mut f0 = sr / refined;
        let periodicity = (1.0 - cmnd_tau).clamp(0.0, 1.0);

        if let Some(prior) = cfg.expected_hz_prior {
            f0 = snap_to_prior_octave(f0, prior)?;
            if abs_cents(f0, prior) > cfg.prior_tolerance_cents {
                // Aralık içinde ama bu alıştırmanın istediğinden çok uzak: sessiz kal.
                return Ok(reading(None, periodicity));
            }
        }

        if f0 < cfg.min_hz || f0 > cfg.max_hz {
            return Ok(reading(None, periodicity));
        }
        Ok(reading(Some(f0), periodicity))
    }
}

/// Kare farklar fonksiyonu, YIN adım 1 (`d[0] = 0`).
fn difference_function(x: &[f64], tau_max: usize) -> Vec<f64> {
    let mut d = vec![0.0_f64; tau_max + 1];
    for (tau, slot) in d.iter_mut().enumerate().skip(1) {
        let mut sum = 0.0_f64;
        // `zip` en kısa tarafta durur: i < n - tau (Dart `limit`).
        for (a, b) in x.iter().zip(x.iter().skip(tau)) {
            let delta = a - b;
            sum += delta * delta;
        }
        *slot = sum;
    }
    d
}

/// Kümülatif ortalama normalize fark, YIN adım 2 (`cmnd[0] = 1`).
fn cumulative_mean_normalized(d: &[f64]) -> Vec<f64> {
    let mut cmnd = vec![1.0_f64; d.len()];
    let mut running = 0.0_f64;
    for (tau, (slot, dv)) in cmnd.iter_mut().zip(d).enumerate().skip(1) {
        running += dv;
        *slot = if running == 0.0 {
            1.0
        } else {
            dv * tau as f64 / running
        };
    }
    cmnd
}

/// YIN adım 3: eşiğin altındaki İLK yerel minimum (genel minimum değil).
fn absolute_threshold(
    cmnd: &[f64],
    threshold: f64,
    tau_min: usize,
    tau_max: usize,
) -> Option<usize> {
    for tau in tau_min..=tau_max {
        let c = *cmnd.get(tau)?;
        if c < threshold {
            let mut t = tau;
            while t < tau_max {
                match (cmnd.get(t + 1), cmnd.get(t)) {
                    (Some(next), Some(cur)) if next < cur => t += 1,
                    _ => break,
                }
            }
            return Some(t);
        }
    }
    None
}

/// `tau` çukurunun parabolün en alt noktasındaki derinliği (Dart `_depthBetweenLags`):
/// tiz notada çukur iki örneğin arasına düşer ve örnekteki değer fazla sığ kalır.
/// Neredeyse hepsini onarır, hepsini değil: 4. ve 5. kısmi sesler çok güçlüyse 1000 Hz
/// dolayında birkaç nota yine bir oktav aşağı okunur.
fn depth_between_lags(cmnd: &[f64], tau: usize) -> f64 {
    let at = |t: usize| cmnd.get(t).copied().unwrap_or(f64::NAN);
    if tau == 0 || tau + 1 >= cmnd.len() {
        return at(tau);
    }
    let (s0, s1, s2) = (at(tau - 1), at(tau), at(tau + 1));
    let bend = s0 - 2.0 * s1 + s2;
    if bend > 0.0 {
        (s1 - (s0 - s2) * (s0 - s2) / (8.0 * bend)).max(0.0)
    } else {
        s1
    }
}

/// `lag` çukurunun hemen ardındaki en derin çukur, sonra eşdeğer en kısa bölümü, sonra katları
/// (Dart `_atDeeperDip`).
fn at_deeper_dip(cmnd: &[f64], lag: usize, tau_min: usize, tau_max: usize) -> usize {
    let at = |t: usize| cmnd.get(t).copied().unwrap_or(f64::NAN);
    let reach = (lag as f64 * (1.0 + BESIDE_REACH)).round() as usize;
    let last = reach.min(tau_max.saturating_sub(1));
    let mut first = lag;
    for t in lag + 1..=last {
        if at(t) < at(first) && at(t) <= at(t - 1) && at(t) <= at(t + 1) {
            first = t;
        }
    }
    at_deeper_multiple(cmnd, at_equal_part(cmnd, first, tau_min), tau_max)
}

/// Gecikmenin beşte biri ile yarısı arasında eşdeğer derinlikteki en kısa çukur; yoksa `first`
/// (Dart `_atEqualPart`).
fn at_equal_part(cmnd: &[f64], first: usize, tau_min: usize) -> usize {
    let at = |t: usize| cmnd.get(t).copied().unwrap_or(f64::NAN);
    let lag = parabolic_interpolation(cmnd, first);
    // NaN da buradan geçmez (Dart'ta yuvarlanamazdı).
    if !(lag > 0.0 && lag < cmnd.len() as f64) {
        return first;
    }
    for part in [5.0_f64, 4.0, 3.0, 2.0] {
        let middle = (lag / part).round() as usize;
        let reach = ((middle as f64 * MULTIPLE_REACH).round() as usize).max(1);
        let end = (middle + reach).min(cmnd.len().saturating_sub(2));
        let mut best = middle.saturating_sub(reach).max(tau_min);
        if best > end {
            continue;
        }
        for t in best + 1..=end {
            if at(t) < at(best) {
                best = t;
            }
        }
        let depth = at(best);
        if depth < at(first) * EQUAL_SHARE && depth <= at(best - 1) && depth <= at(best + 1) {
            return best;
        }
    }
    first
}

/// 2 ya da 3 kat gecikmedeki çok daha derin çukur; yoksa `first`
/// (Dart `_atDeeperMultiple`).
fn at_deeper_multiple(cmnd: &[f64], first: usize, tau_max: usize) -> usize {
    let at = |t: usize| cmnd.get(t).copied().unwrap_or(f64::NAN);
    let depth = depth_between_lags(cmnd, first);
    if depth <= SURE_DIP {
        return first;
    }
    let lag = parabolic_interpolation(cmnd, first);
    let mut pick = first;
    for times in [2.0_f64, 3.0] {
        let centre = lag * times;
        // NaN da buradan geçmez (Dart'ta yuvarlanamazdı).
        if !(centre > 0.0 && centre < 2.0 * tau_max as f64) {
            continue;
        }
        let middle = centre.round() as usize;
        let reach = ((middle as f64 * MULTIPLE_REACH).round() as usize).max(2);
        // Son gecikmenin arkasında değer yoktur; çukur olduğu söylenemez.
        let end = (middle + reach).min(tau_max.saturating_sub(1));
        let mut best = middle.saturating_sub(reach).max(first + 1);
        if best > end {
            continue;
        }
        for t in best + 1..=end {
            if at(t) < at(best) {
                best = t;
            }
        }
        let depth_here = at(best);
        let is_dip = depth_here <= at(best - 1) && depth_here <= at(best + 1);
        if is_dip && depth_here < depth * DEEPER_SHARE && depth_here < at(pick) {
            pick = best;
        }
    }
    pick
}

/// YIN adım 4: seçilen gecikme etrafında parabolik enterpolasyon.
fn parabolic_interpolation(cmnd: &[f64], tau: usize) -> f64 {
    if tau == 0 || tau + 1 >= cmnd.len() {
        return tau as f64;
    }
    let (Some(&s0), Some(&s1), Some(&s2)) = (cmnd.get(tau - 1), cmnd.get(tau), cmnd.get(tau + 1))
    else {
        return tau as f64;
    };
    let denom = 2.0 * (2.0 * s1 - s2 - s0);
    if denom == 0.0 {
        return tau as f64;
    }
    tau as f64 + (s2 - s0) / denom
}

/// Beklenen notaya göre tam oktav uzaktaki bir tahmini beklenen oktava çeker.
/// Artık denetimi önemli yarısıdır: oktav ilişkisi olmayan frekansa dokunulmaz.
fn snap_to_prior_octave(f0: f64, prior: f64) -> Result<f64, DspError> {
    let octaves_exact = (f0 / prior).ln() / LN_2;
    // Dart: NaN/±Infinity `.round()` UnsupportedError.
    if !octaves_exact.is_finite() {
        return Err(DspError::NotFinite);
    }
    let octaves = octaves_exact.round();
    if octaves == 0.0 {
        return Ok(f0);
    }
    if (octaves_exact - octaves).abs() * 1200.0 > OCTAVE_SNAP_TOLERANCE_CENTS {
        return Ok(f0);
    }
    let exp = octaves.clamp(f64::from(i32::MIN), f64::from(i32::MAX)) as i32;
    let snapped = f0 / 2.0_f64.powi(exp);
    Ok(if abs_cents(snapped, prior) < abs_cents(f0, prior) {
        snapped
    } else {
        f0
    })
}

fn abs_cents(a: f64, b: f64) -> f64 {
    (1200.0 * (a / b).ln() / LN_2).abs()
}

/// Pencere seviyesi dBFS (Dart `_rmsDb`): boş ya da ≈ sessiz → −160.
fn rms_db(x: &[f64]) -> f64 {
    if x.is_empty() {
        return -160.0;
    }
    let mut sum = 0.0_f64;
    for v in x {
        sum += v * v;
    }
    let rms = (sum / x.len() as f64).sqrt();
    if rms <= 1e-9 {
        return -160.0;
    }
    20.0 * rms.ln() / LN_10
}
