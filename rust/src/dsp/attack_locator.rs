//! `onset/attack_locator.dart`'ın BİREBİR portu (OST-065 R3-3).
//!
//! Spektral-akı algılayıcısıyla (`OnsetDetector`) ölçümün başlayacağı çalımı bulur: akı tepeleri
//! arasından seviyesi YÜKSELENLERİ (`min_rise_db`) ve en güçlünün `min_relative_strength` katı
//! kadar güçlü olanları tutar; gereken örnek sayısını bırakan SON saldırıyı seçer.
//!
//! Dart ile aynı işlem sırası: toplamlar sıralı (çarp-topla BİRLEŞTİRİLMEZ; `mul_add` yok),
//! `10 * ln(x) / ln10` (çarpma, sonra bölme), `math.max` NaN'ı yayar (`dart_max`), Dart `int`
//! 64 bit sarar (`wrapping_*`), `round` yarıyı sıfırdan uzağa yuvarlar (`f64::round`).
//!
//! Hata türü: yalnız algılayıcının hataları (`OnsetError`) yayılır (ses hızı ≤ 0, geçersiz
//! ayar…); `level_rise_db` her girdide tanımlıdır.

use super::onset::{Onset, OnsetConfig, OnsetDetector, OnsetError};
use super::onset_cache::OnsetFrameCache;

/// Dart `math.max` (`double`): iki taraftan biri NaN ise NaN; `max(-0.0, +0.0) = +0.0`.
///
/// Rust `f64::max` NaN'ı YUTAR (`max(NaN, 1) = 1`); Dart yaymaktadır. Fark yalnız NaN'lı
/// girdide (bozuk ses) görünür, ama `loudest`/`strongest` bundan türer.
#[must_use]
pub fn dart_max(a: f64, b: f64) -> f64 {
    if a.is_nan() || b.is_nan() {
        f64::NAN
    } else if a > b {
        a
    } else if a < b {
        b
    } else if a == 0.0 {
        // ±0: işaretli toplam (+0 herhangi birindeyse +0; ikisi de -0 ise -0).
        a + b
    } else {
        a
    }
}

/// `AttackLocator` ayarları (Dart kurucusu ve varsayılanları).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct AttackConfig {
    pub detector: OnsetConfig,
    /// Bir saldırı, en güçlünün bu katından az güçlüyse elenir.
    pub min_relative_strength: f64,
    /// Saldırı boyunca gereken seviye yükselişi (dB); `None` denetimi kapatır (E39).
    pub min_rise_db: Option<f64>,
    /// Tampon yüksek açılıyorsa 0 da adaydır (E41 A1; E42'den beri varsayılan).
    pub buffer_start_candidate: bool,
    pub start_loud_within_db: f64,
    /// `None` = kapalı: aday, en yüksek adayın seviyesinden en çok bu kadar dB altında kalabilir.
    pub max_below_loudest_db: Option<f64>,
}

impl Default for AttackConfig {
    fn default() -> Self {
        Self {
            detector: OnsetConfig::default(),
            min_relative_strength: 0.2,
            min_rise_db: Some(0.5),
            buffer_start_candidate: true,
            start_loud_within_db: 6.0,
            max_below_loudest_db: None,
        }
    }
}

/// Ölçümün başlayacağı çalımı bulur (Dart `AttackLocator`).
#[derive(Debug, Clone, Copy, Default)]
pub struct AttackLocator {
    config: AttackConfig,
    detector: OnsetDetector,
}

/// `(tUs * sampleRate / 1000000).round()` (Dart: tamsayı çarpımı sarar, sonra `double` bölme).
fn index_of(t_us: i64, sample_rate: i64) -> i64 {
    (t_us.wrapping_mul(sample_rate) as f64 / 1_000_000.0).round() as i64
}

/// `[from, to)` örneklerinin karesel ortalaması dB cinsinden; pencere tampon dışındaysa −160.
fn rms_db(x: &[f64], from: i64, to: i64) -> f64 {
    let a = from.max(0);
    let b = to.min(x.len() as i64);
    if b <= a {
        return -160.0;
    }
    level_db(x, a, b)
}

/// `10 * ln(max(Σx² / (b − a), 1e-16)) / ln10` (a < b, 0 ≤ a, b ≤ len).
fn level_db(x: &[f64], a: i64, b: i64) -> f64 {
    let mut e = 0.0_f64;
    for v in x.get(a as usize..b as usize).unwrap_or(&[]) {
        e += v * v;
    }
    10.0 * dart_max(e / (b - a) as f64, 1e-16).ln() / std::f64::consts::LN_10
}

/// Dart `_postLevelDb`: saldırıdan 10–110 ms sonrasının seviyesi.
fn post_level_db(x: &[f64], sample_rate: i64, index: i64) -> f64 {
    let sr = sample_rate as f64;
    // Saldırı indeksleri `attacks`/0'dan gelir (≥ 0): Dart'taki negatif başlangıç `RangeError`ı
    // buradan ulaşılamaz; yine de panik yerine tanımlı kalmak için 0'a kısılır.
    let a = index.wrapping_add((0.01 * sr).round() as i64).max(0);
    let b = (x.len() as i64).min(index.wrapping_add((0.11 * sr).round() as i64));
    if b <= a {
        return -160.0;
    }
    level_db(x, a, b)
}

impl AttackLocator {
    #[must_use]
    pub fn new(config: AttackConfig) -> Self {
        Self {
            config,
            detector: OnsetDetector::new(config.detector),
        }
    }

    #[must_use]
    pub fn config(&self) -> &AttackConfig {
        &self.config
    }

    /// Tutulan saldırıların örnek indeksleri (zaman sırasıyla). `absolute_start_sample` ve
    /// `cache` için bkz. `OnsetDetector::detect_with_cache`: önbellek YALNIZ `Some(abs)` ile
    /// kullanılır.
    ///
    /// # Errors
    /// Algılayıcı hatası (`OnsetError`) olduğu gibi yayılır.
    pub fn attacks(
        &self,
        samples: &[f64],
        sample_rate: i64,
        absolute_start_sample: Option<i64>,
        cache: Option<&mut OnsetFrameCache>,
    ) -> Result<Vec<i64>, OnsetError> {
        let onsets: Vec<Onset> = match cache {
            Some(c) => self.detector.detect_with_cache(
                samples,
                sample_rate,
                0,
                absolute_start_sample,
                c,
            )?,
            None => self
                .detector
                .detect(samples, sample_rate, 0, absolute_start_sample)?,
        };
        let rise = self.config.min_rise_db;
        let kept: Vec<Onset> = onsets
            .into_iter()
            .filter(|o| match rise {
                None => true,
                Some(r) => {
                    Self::level_rise_db(samples, sample_rate, index_of(o.t_us, sample_rate)) >= r
                }
            })
            .collect();
        let Some(strongest) = kept.iter().map(|o| o.strength).reduce(dart_max) else {
            return Ok(Vec::new());
        };
        Ok(kept
            .iter()
            .filter(|o| o.strength >= self.config.min_relative_strength * strongest)
            .map(|o| index_of(o.t_us, sample_rate))
            .collect())
    }

    /// `index`ten 10–110 ms sonrasının RMS'i eksi 60–10 ms öncesinin RMS'i (dB). Tampon dışına
    /// düşen pencere sessizlik (−160 dB) sayılır (en başta bir saldırı hiçlikten yükselir).
    #[must_use]
    pub fn level_rise_db(x: &[f64], sample_rate: i64, index: i64) -> f64 {
        let ms = |v: f64| (v * sample_rate as f64 / 1000.0).round() as i64;
        rms_db(
            x,
            index.wrapping_add(ms(10.0)),
            index.wrapping_add(ms(110.0)),
        ) - rms_db(
            x,
            index.wrapping_sub(ms(60.0)),
            index.wrapping_sub(ms(10.0)),
        )
    }

    /// Dart `_opensLoud`: ilk 50 ms, tamponun en yüksek 50 ms'sinin `start_loud_within_db` içinde mi?
    fn opens_loud(&self, x: &[f64], sample_rate: i64) -> bool {
        let frame = ((0.05 * sample_rate as f64).round() as i64).max(1);
        let len = x.len() as i64;
        if len < frame {
            return false;
        }
        let db = |s: i64| level_db(x, s, s + frame);
        let mut loudest = -160.0_f64;
        let mut s = 0_i64;
        while s + frame <= len {
            loudest = dart_max(loudest, db(s));
            s += frame;
        }
        db(0) >= loudest - self.config.start_loud_within_db
    }

    /// Ölçümün başlayacağı saldırı; saldırı var ama hiçbiri `required_samples` bırakmıyorsa `None`
    /// (çağıran "yeterli ses yok" der). Saldırı hiç yoksa ve tampon yeterliyse 0.
    ///
    /// # Errors
    /// Algılayıcı hatası (`OnsetError`) olduğu gibi yayılır.
    pub fn last_usable_attack(
        &self,
        samples: &[f64],
        sample_rate: i64,
        required_samples: i64,
        absolute_start_sample: Option<i64>,
        cache: Option<&mut OnsetFrameCache>,
    ) -> Result<Option<i64>, OnsetError> {
        let mut found = self.attacks(samples, sample_rate, absolute_start_sample, cache)?;
        let first_positive = found.first().is_none_or(|&f| f > 0);
        if self.config.buffer_start_candidate
            && first_positive
            && self.opens_loud(samples, sample_rate)
        {
            found.insert(0, 0);
        }
        if let Some(below) = self.config.max_below_loudest_db {
            if found.len() > 1 {
                let levels: Vec<f64> = found
                    .iter()
                    .map(|&i| post_level_db(samples, sample_rate, i))
                    .collect();
                let loudest = levels.iter().copied().reduce(dart_max).unwrap_or(-160.0);
                found = found
                    .iter()
                    .zip(&levels)
                    .filter(|(_, &l)| l >= loudest - below)
                    .map(|(&i, _)| i)
                    .collect();
            }
        }
        let len = samples.len() as i64;
        if found.is_empty() {
            return Ok((len >= required_samples).then_some(0));
        }
        Ok(found
            .iter()
            .rev()
            .copied()
            .find(|&index| len.wrapping_sub(index) >= required_samples))
    }
}
