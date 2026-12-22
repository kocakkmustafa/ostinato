//! `onset/onset_detector.dart`'ın BİREBİR portu (OST-065 R3-1): log aralıklı bantlar üzerinde
//! spektral akı + uyarlamalı medyan eşiği ile nota başlangıcı (onset) bulur.
//!
//! İşlem sırası, `<`/`<=` ve yuvarlama Dart ile aynıdır; Rust çarp-topla birleştirmez.
//! Dart'ın bilinçli yakalanan tuzakları:
//! * merkez örnek `frame/2` **double** bölmedir; zaman = çarpma SONRA bölme, `f64::round`
//!   (sıfırdan uzağa yarı; `round_ties_even` DEĞİL);
//! * pencere kaydırması `rem_euclid`, önbellek anahtarı (R3-2) düz `/`;
//! * `List<double>.sort()` NaN'ı en büyük, `-0.0`'ı `0.0`'dan küçük sayar ve NaN'ın işaret
//!   bitine bakmaz ([`dart_cmp`]; x86'da `0.0/0.0` işaret bitli NaN üretir).
//!
//! **Dart'ta istisna/sonsuz döngü veren girişler** (altın vaka YOKTUR — Dart oracle koşamaz;
//! Rust'ta açık hata, panik/asılma yok; Dart `[]` dönüyorsa Rust da `Ok(boş)` döner):
//! * `sampleRate ≤ 0` ve `frameSize ≤ 0`: Dart her girdide atar (`bandEdges`'te `NaN.round()`;
//!   ilk karede `DftPlan(n ≤ 0)` `ArgumentError`) → `Err`. SONSUZ DÖNGÜ DEĞİLDİR;
//! * `hopSize ≤ 0`: `absoluteStartSample` verilmişse `% 0` istisnası → `Err`; verilmemişse
//!   döngü yalnız `frameSize ≤ girdi` iken girer (hop = 0: SONSUZ DÖNGÜ, hop < 0: dizin hatası)
//!   → `Err`; girdi pencereden kısaysa Dart `[]` döner → `Ok(boş)`. (`hop < 0` ∧ `abs` verilmiş
//!   köşesi Dart'ta belgesizdir; Rust `Err` verir — bilinçli sapma);
//! * `medianWindow ≤ -2` (`sublist` aralık hatası; yalnız akı boş değilse), `bandCount = 0`
//!   (`NaN.round()`, her durumda), `bandCount < 0` (`List.filled(-1)`; yalnız kare varsa),
//!   sonlu olmayan bant sınırı (`.round()` hatası).
//!
//! Bu modül Dart'a AÇILMAZ ve ürün koduna bağlanmaz (R4'te, Ses koluyla).

use std::cmp::Ordering;
use std::f64::consts::PI;

use super::fft::{DftPlan, DspError};

pub use super::onset_cache::OnsetFrameCache;

/// Algılanan nota başlangıcı (paylaşılan monoton saatte).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Onset {
    /// Mikrosaniye.
    pub t_us: i64,
    /// Akının uyarlamalı eşiğe göre değeri. Müzikal dinamik DEĞİLDİR.
    pub strength: f64,
}

/// Onset algılayıcı hataları.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum OnsetError {
    /// Pencere ya da adım uzunluğu 0'dan küçük/eşit (ses hızı ≤ 0, `hop_ms` ≤ 0 ya da NaN…);
    /// Dart'ta `% 0` istisnası ya da sonsuz döngü.
    DegenerateFrame,
    /// Geçersiz yapılandırma (`band_count < 1`, `median_window ≤ -2`, sonlu olmayan bant sınırı).
    BadConfig,
    /// DFT planı kurulamadı (pencere çok büyük).
    Plan(DspError),
}

impl From<DspError> for OnsetError {
    fn from(e: DspError) -> Self {
        Self::Plan(e)
    }
}

/// Algılayıcı ayarları (Dart `OnsetDetector` alanları; varsayılanlar aynı).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct OnsetConfig {
    /// Analiz penceresi, **milisaniye** (örnek değil: aynı süre her ses hızında).
    pub frame_ms: f64,
    /// Pencereler arası adım (ms); zaman ayrıntısını bu belirler.
    pub hop_ms: f64,
    /// Kayan medyan için kare sayısı.
    pub median_window: i64,
    /// Eşik = medyan + bu değer.
    pub delta_above_median: f64,
    /// Refrakter süre (µs).
    pub min_interval_us: i64,
    /// Log aralıklı bant sayısı.
    pub band_count: i64,
    /// Analiz alt sınırı (Hz).
    pub min_analysis_hz: f64,
    /// Analiz üst sınırı (Hz).
    pub max_analysis_hz: f64,
}

impl Default for OnsetConfig {
    fn default() -> Self {
        Self {
            frame_ms: 46.0,
            hop_ms: 6.0,
            median_window: 11,
            delta_above_median: 0.08,
            min_interval_us: 50_000,
            band_count: 24,
            min_analysis_hz: 40.0,
            max_analysis_hz: 4000.0,
        }
    }
}

/// Dart `OnsetDetector`.
#[derive(Debug, Clone, Copy, Default)]
pub struct OnsetDetector {
    config: OnsetConfig,
}

/// Dart `lastTUs = -1 << 40`.
const FIRST_LAST_T_US: i64 = -(1_i64 << 40);

/// Dart `List<double>.sort()` karşılaştırması (`double.compareTo`): NaN (işaretinden bağımsız)
/// her sayıdan büyük, `-0.0 < 0.0`.
pub(crate) fn dart_cmp(a: &f64, b: &f64) -> Ordering {
    match (a.is_nan(), b.is_nan()) {
        (true, true) => Ordering::Equal,
        (true, false) => Ordering::Greater,
        (false, true) => Ordering::Less,
        (false, false) => a.total_cmp(b),
    }
}

impl OnsetDetector {
    /// Algılayıcı kurar (doğrulama `detect`/`band_edges` çağrısındadır; Dart gibi kurucu atmaz).
    #[must_use]
    pub fn new(config: OnsetConfig) -> Self {
        Self { config }
    }

    /// Ayarlar.
    #[must_use]
    pub fn config(&self) -> &OnsetConfig {
        &self.config
    }

    /// Verilen ses hızında pencere uzunluğu (örnek): `round(frameMs * sr / 1000)`.
    #[must_use]
    pub fn frame_size_for(&self, sample_rate: i64) -> i64 {
        (self.config.frame_ms * sample_rate as f64 / 1000.0).round() as i64
    }

    /// Verilen ses hızında adım uzunluğu (örnek): `round(hopMs * sr / 1000)`.
    #[must_use]
    pub fn hop_size_for(&self, sample_rate: i64) -> i64 {
        (self.config.hop_ms * sample_rate as f64 / 1000.0).round() as i64
    }

    /// Her bandı sınırlayan doğrusal bin indeksleri (aynı bine çöken bantlar birleştirilir).
    /// Geçersiz ses hızı/ayarda boş döner (Dart atar; `bandCount < 0`'da Dart da `[]` döner —
    /// ikisi ayırt edilemez; R4 çağırıcısı hata ayrımı gerektirirse `Result` sürümü eklenir).
    #[must_use]
    pub fn band_edges(&self, sample_rate: i64) -> Vec<usize> {
        self.try_band_edges(sample_rate).unwrap_or_default()
    }

    fn try_band_edges(&self, sample_rate: i64) -> Result<Vec<usize>, OnsetError> {
        let cfg = &self.config;
        let frame_size = self.frame_size_for(sample_rate);
        if frame_size <= 0 {
            return Err(OnsetError::DegenerateFrame);
        }
        // Dart: `bandCount < 0` döngüye girmez → `edges = []` (atış ilk karede, bkz.
        // `band_magnitudes`); `bandCount = 0`: `0/0 = NaN` → aşağıda sonlu değil → hata.
        if cfg.band_count < 0 {
            return Ok(Vec::new());
        }
        let bin_hz = sample_rate as f64 / frame_size as f64;
        let nyquist_bin = frame_size / 2;
        let mut edges: Vec<usize> = Vec::new();
        for b in 0..=cfg.band_count {
            let hz = cfg.min_analysis_hz
                * (cfg.max_analysis_hz / cfg.min_analysis_hz)
                    .powf(b as f64 / cfg.band_count as f64);
            let ratio = hz / bin_hz;
            if !ratio.is_finite() {
                return Err(OnsetError::BadConfig);
            }
            let bin = nyquist_bin.min((ratio.round() as i64).max(1));
            let bin = usize::try_from(bin).unwrap_or(0);
            if edges.last().is_none_or(|&last| bin > last) {
                edges.push(bin);
            }
        }
        Ok(edges)
    }

    /// `samples` içindeki nota başlangıçlarını bulur.
    ///
    /// `absolute_start_sample` (E43): `samples[0]`'ın sürekli akıştaki konumu; verilirse kareler
    /// arabellek başına değil akışa sabit (hop katları) ızgaraya oturur.
    ///
    /// # Errors
    /// Dart'ın atacağı ya da sonsuz döneceği her durumda (modül belgesindeki liste):
    /// ses hızı/pencere/adım geçersizse [`OnsetError::DegenerateFrame`]; geçersiz ayarda [`OnsetError::BadConfig`]; çok büyük pencerede
    /// [`OnsetError::Plan`].
    pub fn detect(
        &self,
        samples: &[f64],
        sample_rate: i64,
        t_start_us: i64,
        absolute_start_sample: Option<i64>,
    ) -> Result<Vec<Onset>, OnsetError> {
        self.detect_inner(
            samples,
            sample_rate,
            t_start_us,
            absolute_start_sample,
            None,
        )
    }

    /// [`detect`](Self::detect) + kare önbelleği (Dart `cache:`). Önbellek YALNIZ
    /// `absolute_start_sample` verilmişse kullanılır (Dart `absoluteStartSample == null ? null :
    /// cache`); verilmezse sonuç `detect` ile aynıdır ve önbelleğe dokunulmaz. Aynı
    /// `absolute_start_sample` ile önbellekli sonuç önbelleksizle BİT eşittir.
    ///
    /// # Errors
    /// [`detect`](Self::detect) ile aynı.
    pub fn detect_with_cache(
        &self,
        samples: &[f64],
        sample_rate: i64,
        t_start_us: i64,
        absolute_start_sample: Option<i64>,
        cache: &mut OnsetFrameCache,
    ) -> Result<Vec<Onset>, OnsetError> {
        self.detect_inner(
            samples,
            sample_rate,
            t_start_us,
            absolute_start_sample,
            Some(cache),
        )
    }

    fn detect_inner(
        &self,
        samples: &[f64],
        sample_rate: i64,
        t_start_us: i64,
        absolute_start_sample: Option<i64>,
        cache: Option<&mut OnsetFrameCache>,
    ) -> Result<Vec<Onset>, OnsetError> {
        let cfg = &self.config;
        let frame_size = self.frame_size_for(sample_rate);
        let hop_size = self.hop_size_for(sample_rate);
        // Dart: `sampleRate ≤ 0` ya da `frameSize ≤ 0` her durumda istisna (`NaN.round()` /
        // `DftPlan(n ≤ 0)` `ArgumentError`).
        if sample_rate <= 0 || frame_size <= 0 {
            return Err(OnsetError::DegenerateFrame);
        }
        if hop_size <= 0 {
            // `absoluteStartSample` verilmişse Dart `% 0` istisnası atar.
            if absolute_start_sample.is_some() {
                return Err(OnsetError::DegenerateFrame);
            }
            // Dart `bandEdges`'i döngüden ÖNCE hesaplar; döngü yalnız `frame ≤ girdi` iken girer:
            // girmezse `[]`, girerse hop=0 sonsuz döngü / hop<0 dizin hatası → açık hata.
            self.try_band_edges(sample_rate)?;
            return if (samples.len() as i64) < frame_size {
                Ok(Vec::new())
            } else {
                Err(OnsetError::DegenerateFrame)
            };
        }
        // Dart `((-abs) % hop + hop) % hop` ≡ `(-abs).rem_euclid(hop)` (hop > 0); `-abs` sarar.
        let offset = absolute_start_sample.map_or(0, |a| a.wrapping_neg().rem_euclid(hop_size));
        // Dart: önbellek yalnız `absoluteStartSample` verilmişse kullanılır.
        let cache = if absolute_start_sample.is_some() {
            cache
        } else {
            None
        };
        let flux = self.spectral_flux(
            samples,
            sample_rate,
            offset,
            cache,
            absolute_start_sample.unwrap_or(0),
        )?;
        if flux.is_empty() {
            return Ok(Vec::new());
        }
        let half = cfg.median_window / 2;
        if half < 0 {
            return Err(OnsetError::BadConfig);
        }

        let mut onsets = Vec::new();
        let mut last_t_us = FIRST_LAST_T_US;
        for (i, &value) in flux.iter().enumerate() {
            let median = local_median(&flux, i, half).ok_or(OnsetError::BadConfig)?;
            let threshold = median + cfg.delta_above_median;
            let prev_ok = i == 0 || flux.get(i - 1).is_some_and(|&p| value >= p);
            let next_ok = flux.get(i + 1).is_none_or(|&n| value >= n);
            let is_peak = value > threshold && prev_ok && next_ok;
            if !is_peak {
                continue;
            }
            // Kare, ilk örneği değil pencerenin ORTASINI temsil eder (`frame/2` double bölme).
            let centre_sample = offset.wrapping_add((i as i64).wrapping_mul(hop_size)) as f64
                + frame_size as f64 / 2.0;
            let t_us = t_start_us
                .wrapping_add((centre_sample * 1_000_000.0 / sample_rate as f64).round() as i64);
            if t_us.wrapping_sub(last_t_us) < cfg.min_interval_us {
                continue;
            }
            onsets.push(Onset {
                t_us,
                strength: value - threshold,
            });
            last_t_us = t_us;
        }
        Ok(onsets)
    }

    /// Kareler arası bant büyüklüklerinin yarım dalga doğrultulmuş farkı.
    fn spectral_flux(
        &self,
        x: &[f64],
        sample_rate: i64,
        offset: i64,
        mut cache: Option<&mut OnsetFrameCache>,
        absolute_start: i64,
    ) -> Result<Vec<f64>, OnsetError> {
        let edges = self.try_band_edges(sample_rate)?;
        let frame_size = self.frame_size_for(sample_rate);
        let hop_size = self.hop_size_for(sample_rate);
        let len = x.len() as i64;
        let mut frames: Vec<Vec<f64>> = Vec::new();
        let mut dft: Option<FrameDft> = None;
        if let Some(c) = cache.as_deref_mut() {
            c.check(sample_rate, frame_size, hop_size, self.config.band_count);
        }
        let mut start = offset;
        while start.saturating_add(frame_size) <= len {
            // Akışa sabit anahtar: `(abs + start) ~/ hop` (ızgara hop katı; düz `/` sıfıra keser).
            let key = absolute_start.wrapping_add(start) / hop_size;
            if let Some(hit) = cache.as_deref_mut().and_then(|c| c.lookup(key)) {
                frames.push(hit);
                start = start.saturating_add(hop_size);
                continue;
            }
            if dft.is_none() {
                dft = Some(FrameDft::new(usize::try_from(frame_size).unwrap_or(0))?);
            }
            if let Some(plan) = &dft {
                let magnitudes = band_magnitudes(
                    x,
                    usize::try_from(start).unwrap_or(0),
                    &edges,
                    frame_size,
                    plan,
                )?;
                if let Some(c) = cache.as_deref_mut() {
                    c.put(key, magnitudes.clone());
                }
                frames.push(magnitudes);
            }
            start = start.saturating_add(hop_size);
        }
        if frames.len() < 2 {
            return Ok(Vec::new());
        }

        let mut flux = vec![0.0_f64; frames.len()];
        for (f, slot) in flux.iter_mut().enumerate().skip(1) {
            let (Some(cur), Some(prev)) = (frames.get(f), frames.get(f - 1)) else {
                continue;
            };
            let mut sum = 0.0_f64;
            for (c, p) in cur.iter().zip(prev) {
                let diff = c - p;
                if diff > 0.0 {
                    sum += diff;
                }
            }
            *slot = sum / cur.len() as f64;
        }
        Ok(flux)
    }
}

/// Dart `_localMedian`: pencere `[max(0, i-half), min(len-1, i+half)]`, sıralı, orta eleman.
fn local_median(v: &[f64], i: usize, half: i64) -> Option<f64> {
    let half = usize::try_from(half).unwrap_or(0);
    let lo = i.saturating_sub(half);
    let hi = i.saturating_add(half).min(v.len().saturating_sub(1));
    let mut window: Vec<f64> = v.get(lo..=hi)?.to_vec();
    window.sort_by(dart_cmp);
    window.get(window.len() / 2).copied()
}

/// Bir karenin Hann pencereli log-sıkıştırılmış bant büyüklükleri (Dart `_bandMagnitudes`).
fn band_magnitudes(
    x: &[f64],
    start: usize,
    edges: &[usize],
    frame_size: i64,
    dft: &FrameDft,
) -> Result<Vec<f64>, OnsetError> {
    // Dart `List.filled(edges.length - 1 = -1)` `RangeError` (yalnız `bandCount < 0`).
    if edges.is_empty() {
        return Err(OnsetError::BadConfig);
    }
    let bands = edges.len().saturating_sub(1);
    let mut out = vec![0.0_f64; bands];
    let last = edges.last().copied().unwrap_or(0);
    let (re, im) = dft.transform(x, start, last)?;
    let denom = frame_size.wrapping_mul(frame_size) as f64;
    for (b, slot) in out.iter_mut().enumerate() {
        let (Some(&lo), Some(&hi)) = (edges.get(b), edges.get(b + 1)) else {
            continue;
        };
        let mut energy = 0.0_f64;
        for (r, i) in re.iter().zip(&im).skip(lo).take(hi.saturating_sub(lo)) {
            energy += (r * r + i * i) / denom;
        }
        *slot = (1.0 + 1000.0 * energy.sqrt()).ln();
    }
    Ok(out)
}

/// Bir karenin Hann pencereli DFT'si (Dart `_FrameDft`); `DftPlan` R2'de kanıtlı.
struct FrameDft {
    plan: DftPlan,
    window: Vec<f64>,
}

impl FrameDft {
    fn new(frame_size: usize) -> Result<Self, OnsetError> {
        let plan = DftPlan::new(frame_size)?;
        let denom = frame_size as f64 - 1.0;
        let window = (0..frame_size)
            .map(|n| 0.5 - 0.5 * (2.0 * PI * n as f64 / denom).cos())
            .collect();
        Ok(Self { plan, window })
    }

    fn transform(
        &self,
        x: &[f64],
        start: usize,
        bins: usize,
    ) -> Result<(Vec<f64>, Vec<f64>), OnsetError> {
        let n = self.plan.len();
        let slice = x
            .get(start..start.saturating_add(n))
            .ok_or(OnsetError::DegenerateFrame)?;
        let frame: Vec<f64> = slice.iter().zip(&self.window).map(|(a, w)| a * w).collect();
        Ok(self
            .plan
            .transform_real(&frame, Some(bins.saturating_add(1).min(n)))?)
    }
}
