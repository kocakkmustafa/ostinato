//! Örnek ve hata deneyi işlevleri (OST-062 R0; YENİ-40 ile yayından çıktı).
//! `rust/parity` testleri bu dosyayı `#[path]` ile derler.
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
/// görmelidir.
#[allow(clippy::panic)]
#[must_use]
pub fn panic_probe(message: String) -> i32 {
    panic!("{message}")
}

/// Aynı panik, eşzamanlı çağrıda: köprü onu ayrı bir yoldan yakalar ve yayına
/// giden bütün işlevler eşzamanlıdır.
#[flutter_rust_bridge::frb(sync)]
#[must_use]
pub fn panic_probe_sync(message: String) -> i32 {
    panic_probe(message)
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
}
