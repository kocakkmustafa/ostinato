//! Örnek ses üretimi (OST-067 R5, O2-138): metronom tıkı ve zaman çizgisi, çekilen tel, referans
//! nota, "önce dinle" pasajı, alıştırma sesi. Dart'a AÇILMAZ, ürün koduna bağlanmaz; kayıt, dosya,
//! ağ ve saat yok, aynı girdi her zaman aynı sesi verir.
//!
//! İşlem ve toplama sırası Dart ile aynıdır. Dart'ın istisna fırlattığı girdiler [`SoundError`]
//! olur; sonlu olmayan sayılar ve [`MAX_FRAMES`]'ten uzun sesler burada her zaman reddedilir (Dart
//! bunların bir kısmını sessizce işler ya da belleği bitirir). Oda düzeyi yardımcıları
//! (`medianLevelDb`, `chunkLevelDb`) burada değil, O2-139'dadır.
#![forbid(unsafe_code)]

pub mod click;
pub mod drill;
pub mod passage;
pub mod random;
pub mod string;
pub mod timeline;

/// Üretilen en uzun ses (48 kHz'te yaklaşık 350 s; uygulamanın en uzunu 40 s).
pub const MAX_FRAMES: usize = 1 << 24;

/// Üretilemeyen ses.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SoundError {
    /// Geçersiz değer (Dart `ArgumentError`, `RangeError`, `UnsupportedError`).
    BadArgument,
}

type Made<T> = Result<T, SoundError>;

pub(crate) fn check(ok: bool) -> Made<()> {
    if ok {
        Ok(())
    } else {
        Err(SoundError::BadArgument)
    }
}

pub(crate) fn finite(values: &[f64]) -> Made<()> {
    check(values.iter().all(|v| v.is_finite()))
}

/// Oynatıcıların aldığı iki hız.
pub(crate) fn player_rate(sample_rate: i64) -> Made<f64> {
    check(sample_rate == 44_100 || sample_rate == 48_000)?;
    Ok(sample_rate as f64)
}

/// Yuvarlanmış kare sayısı ya da yeri (Dart `.round()`/`.ceil()` sonrası); negatif ve aşırı büyük
/// değer hatadır.
pub(crate) fn frames(v: f64) -> Made<usize> {
    check(v >= 0.0 && v <= MAX_FRAMES as f64)?;
    Ok(v as usize)
}

/// MIDI perdesinin frekansı (A4 = 440 Hz).
pub(crate) fn note_hz(midi: f64) -> f64 {
    440.0 * 2.0_f64.powf((midi - 69.0) / 12.0)
}

/// Son `count` kareyi sıfıra indirir (Dart `x[n - 1 - i] *= i / count`).
pub(crate) fn fade_tail(x: &mut [f64], count: usize) {
    for (i, v) in x.iter_mut().rev().take(count).enumerate() {
        *v *= i as f64 / count as f64;
    }
}

/// `src`'yi `at`'ten başlayarak karışıma ekler; taşan kısım düşer.
pub(crate) fn add(mix: &mut [f64], src: &[f64], at: usize, gain: f64) {
    for (slot, v) in mix.iter_mut().skip(at).zip(src) {
        *slot += v * gain;
    }
}

/// En yüksek mutlak değer.
pub(crate) fn peak(x: &[f64]) -> f64 {
    x.iter().fold(0.0, |m, v| f64::max(m, v.abs()))
}

/// Tepe 0,8'i aşarsa küçültür ve oynatıcının 32 bitlik örneklerine çevirir.
pub(crate) fn to_output(mix: &[f64]) -> Vec<f32> {
    let top = peak(mix);
    let scale = if top > 0.8 { 0.8 / top } else { 1.0 };
    mix.iter().map(|v| (v * scale) as f32).collect()
}
