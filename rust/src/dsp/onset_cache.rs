//! `OnsetFrameCache`'in BİREBİR portu (OST-065 R3-2): akışın hop ızgarasına (`absoluteStartSample`
//! ile sabitlenen kare anahtarı) bağlı, daha önce çözümlenmiş karelerin bant büyüklükleri.
//!
//! Bir önbellek TEK sürekli akışa (bir yakalama oturumuna) aittir; akış yeniden başlarsa
//! [`OnsetFrameCache::clear`]. Sınırlıdır: yalnız en son `max_frames` kare tutulur.
//! Davranış (Dart ile aynı):
//! * kare anahtarı `(absoluteStartSample + start) ~/ hop` (düz `/`, sıfıra doğru keser; ızgara
//!   hop katı olduğundan tam bölünür); `div_euclid` KULLANILMAZ;
//! * ses hızı, pencere, adım ya da bant sayısı değişirse önbellek TEMİZLENİR (kare değerleri
//!   bunlara bağlıdır; eşik/medyan ayarları bağlı DEĞİLDİR → temizlenmez); sayaçlar korunur;
//! * çıkarma yalnız yeni kare eklenirken: `len > max_frames` ise anahtarı `key - max_frames`
//!   ve altı olanlar silinir (`k <= cut`); `max_frames ≤ 0` kendi eklediği kareyi de siler;
//! * `hits`/`misses` yalnız önbellek KULLANILIRKEN sayılır (önbellek yalnız
//!   `absoluteStartSample` verilmişse kullanılır).

use std::collections::HashMap;

/// Çözümlenmiş karelerin sınırlı önbelleği (Dart `OnsetFrameCache`).
#[derive(Debug, Clone)]
pub struct OnsetFrameCache {
    max_frames: i64,
    frames: HashMap<i64, Vec<f64>>,
    /// `(sampleRate, frameSize, hopSize, bands)` — Dart `_check` alanları.
    params: Option<(i64, i64, i64, i64)>,
    hits: u64,
    misses: u64,
}

impl Default for OnsetFrameCache {
    /// Dart varsayılanı: `maxFrames = 1024`.
    fn default() -> Self {
        Self::new(1024)
    }
}

impl OnsetFrameCache {
    /// En çok `max_frames` kare tutan boş önbellek.
    #[must_use]
    pub fn new(max_frames: i64) -> Self {
        Self {
            max_frames,
            frames: HashMap::new(),
            params: None,
            hits: 0,
            misses: 0,
        }
    }

    /// Tutulan en fazla kare sayısı.
    #[must_use]
    pub fn max_frames(&self) -> i64 {
        self.max_frames
    }

    /// Önbellekten okunan kare sayısı.
    #[must_use]
    pub fn hits(&self) -> u64 {
        self.hits
    }

    /// Yeni çözümlenip önbelleğe konan kare sayısı.
    #[must_use]
    pub fn misses(&self) -> u64 {
        self.misses
    }

    /// Şu an tutulan kare sayısı.
    #[must_use]
    pub fn len(&self) -> usize {
        self.frames.len()
    }

    /// Önbellek boş mu?
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.frames.is_empty()
    }

    /// Kareleri ve sayaçları sıfırlar (akış yeniden başladı). Parametre izi korunur (Dart gibi).
    pub fn clear(&mut self) {
        self.frames.clear();
        self.hits = 0;
        self.misses = 0;
    }

    /// Dart `_check`: kare değerlerini belirleyen parametreler değiştiyse kareleri siler.
    pub(super) fn check(&mut self, sample_rate: i64, frame_size: i64, hop_size: i64, bands: i64) {
        let now = Some((sample_rate, frame_size, hop_size, bands));
        if self.params != now {
            self.frames.clear();
            self.params = now;
        }
    }

    /// Anahtardaki kareyi okur (varsa isabet sayılır).
    pub(super) fn lookup(&mut self, key: i64) -> Option<Vec<f64>> {
        let found = self.frames.get(&key).cloned();
        if found.is_some() {
            self.hits += 1;
        }
        found
    }

    /// Yeni çözümlenen kareyi koyar (ıskalama sayılır) ve sınırı uygular (Dart `_put`).
    pub(super) fn put(&mut self, key: i64, magnitudes: Vec<f64>) {
        self.misses += 1;
        self.frames.insert(key, magnitudes);
        if (self.frames.len() as i64) > self.max_frames {
            let cut = key.wrapping_sub(self.max_frames);
            self.frames.retain(|k, _| *k > cut);
        }
    }
}
