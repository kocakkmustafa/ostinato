//! `packages/ostinato_audio/lib/src/dsp/fft.dart`'ın BİREBİR portu (OST-064 R2).
//!
//! Dart `ArgumentError` fırlatan her yerde burada [`DspError`] döner; hiçbir
//! girdide panik yoktur (NaN/Inf dahil: sonuç NaN olabilir, panik olmaz).
//! İşlem sırası Dart ile aynıdır (iteratif radix-2, dönüş çarpanı yinelemesi,
//! Bluestein): birleştirme/optimizasyon YOK, aksi hâlde 1e-12 hedefi bozulur.

use std::f64::consts::PI;

/// Tahsis üst sınırı (örnek sayısı): `DftPlan::new` ve `magnitude_spectrum` bundan
/// büyük istekleri bellek çökmesi yerine hata ile reddeder. Dart'ta sınır yoktur;
/// gerçek kullanım ≤ 131072 (Rust Planı §1.1), sınır 128× pay bırakır.
pub const MAX_LEN: usize = 1 << 24;

/// Girdi sözleşmesi ihlali (Dart `ArgumentError` karşılığı).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DspError {
    /// FFT uzunluğu 2'nin kuvveti değil, sıfır ya da `re`/`im` uzunlukları farklı.
    BadFftLength,
    /// Pencere ve örnek uzunlukları farklı ya da `fft_size` örnekten küçük.
    WindowMismatch,
    /// DFT uzunluğu pozitif değil ya da plan için çok büyük.
    BadDftLength,
    /// `transform_real` girdisi plan uzunluğunda değil.
    WrongInputLength {
        /// Planın uzunluğu.
        expected: usize,
    },
    /// Geçersiz kestirici yapılandırması (Dart `assert`).
    BadConfig,
    /// Örnekleme hızı 0 (Dart `UnsupportedError`).
    BadSampleRate,
    /// Sonlu olmayan ara değer (Dart `.round()` `UnsupportedError`).
    NotFinite,
}

impl std::fmt::Display for DspError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::BadFftLength => f.write_str("FFT length must be a power of two"),
            Self::WindowMismatch => f.write_str("Window/sample length mismatch"),
            Self::BadDftLength => f.write_str("DFT length must be positive"),
            Self::WrongInputLength { expected } => write!(f, "Expected {expected} samples"),
            Self::BadConfig => f.write_str("Invalid estimator configuration"),
            Self::BadSampleRate => f.write_str("Sample rate must not be zero"),
            Self::NotFinite => f.write_str("Non-finite intermediate value"),
        }
    }
}

impl std::error::Error for DspError {}

/// Yerinde yinelemeli radix-2 karmaşık FFT (Dart `fftInPlace`).
///
/// # Errors
/// `re.len() != im.len()`, uzunluk 0 ya da 2'nin kuvveti değilse.
pub fn fft_in_place(re: &mut [f64], im: &mut [f64]) -> Result<(), DspError> {
    let n = re.len();
    if n != im.len() || n == 0 || !n.is_power_of_two() {
        return Err(DspError::BadFftLength);
    }
    let mut j = 0_usize;
    for i in 1..n {
        let mut bit = n >> 1;
        while j & bit != 0 {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if i < j {
            re.swap(i, j);
            im.swap(i, j);
        }
    }
    let mut size = 2_usize;
    while size <= n {
        let half = size >> 1;
        let angle = -2.0 * PI / size as f64;
        let (step_re, step_im) = (angle.cos(), angle.sin());
        for (re_blk, im_blk) in re.chunks_exact_mut(size).zip(im.chunks_exact_mut(size)) {
            let (re_lo, re_hi) = re_blk.split_at_mut(half);
            let (im_lo, im_hi) = im_blk.split_at_mut(half);
            let (mut wr, mut wi) = (1.0_f64, 0.0_f64);
            let lanes = re_lo
                .iter_mut()
                .zip(re_hi.iter_mut())
                .zip(im_lo.iter_mut().zip(im_hi.iter_mut()));
            for ((a_re, b_re), (a_im, b_im)) in lanes {
                let br = *b_re * wr - *b_im * wi;
                let bi = *b_re * wi + *b_im * wr;
                *b_re = *a_re - br;
                *b_im = *a_im - bi;
                *a_re += br;
                *a_im += bi;
                let next = wr * step_re - wi * step_im;
                wi = wr * step_im + wi * step_re;
                wr = next;
            }
        }
        size <<= 1;
    }
    Ok(())
}

/// `n` ve üstü en küçük 2'nin kuvveti (Dart `nextPowerOfTwo`; `n <= 1` → 1).
///
/// Taşma durumunda (n > 2⁶³) `usize::MAX`'a doyar; sonraki tahsis zaten başarısız olur,
/// çağıranlar önce boyutu `checked` ile sınar.
#[must_use]
pub fn next_power_of_two(n: usize) -> usize {
    n.checked_next_power_of_two().unwrap_or(usize::MAX)
}

/// 4 terimli Blackman-Harris penceresi (Dart `blackmanHarris`).
#[must_use]
pub fn blackman_harris(n: usize) -> Vec<f64> {
    if n == 1 {
        return vec![1.0];
    }
    (0..n)
        .map(|i| {
            let x = 2.0 * PI * i as f64 / (n - 1) as f64;
            0.35875 - 0.48829 * x.cos() + 0.14128 * (2.0 * x).cos() - 0.01168 * (3.0 * x).cos()
        })
        .collect()
}

/// `samples`'ın pencerelenmiş, `fft_size`'a sıfır doldurulmuş büyüklük spektrumu
/// (bin 0..=fft_size/2) (Dart `magnitudeSpectrum`).
///
/// # Errors
/// Uzunluk uyuşmazlığı, `fft_size < samples.len()`, `fft_size > MAX_LEN` ya da 2'nin
/// kuvveti olmayan `fft_size`.
pub fn magnitude_spectrum(
    samples: &[f64],
    window: &[f64],
    fft_size: usize,
) -> Result<Vec<f64>, DspError> {
    if samples.len() != window.len() || fft_size < samples.len() || fft_size > MAX_LEN {
        return Err(DspError::WindowMismatch);
    }
    let mut re = vec![0.0_f64; fft_size];
    let mut im = vec![0.0_f64; fft_size];
    for (slot, (s, w)) in re.iter_mut().zip(samples.iter().zip(window)) {
        *slot = s * w;
    }
    fft_in_place(&mut re, &mut im)?;
    Ok(re
        .iter()
        .zip(&im)
        .take(fft_size / 2 + 1)
        .map(|(r, i)| (r * r + i * i).sqrt())
        .collect())
}

/// FFT ile doğrusal evrişim (Dart `fftConvolve`). Boş girdi → boş çıktı.
#[must_use]
pub fn fft_convolve(a: &[f64], b: &[f64]) -> Vec<f64> {
    if a.is_empty() || b.is_empty() {
        return Vec::new();
    }
    let out_len = a.len() + b.len() - 1;
    let n = next_power_of_two(out_len);
    let mut ar = vec![0.0_f64; n];
    let mut ai = vec![0.0_f64; n];
    let mut br = vec![0.0_f64; n];
    let mut bi = vec![0.0_f64; n];
    for (slot, v) in ar.iter_mut().zip(a) {
        *slot = *v;
    }
    for (slot, v) in br.iter_mut().zip(b) {
        *slot = *v;
    }
    // `n` 2'nin kuvveti ve > 0 olduğundan iki çağrı da Ok döner.
    let _ = fft_in_place(&mut ar, &mut ai);
    let _ = fft_in_place(&mut br, &mut bi);
    // Çarp, sonra eşlenikle ters dönüşüm.
    for ((a_re, a_im), (b_re, b_im)) in ar.iter_mut().zip(ai.iter_mut()).zip(br.iter().zip(&bi)) {
        let r = *a_re * b_re - *a_im * b_im;
        let i = *a_re * b_im + *a_im * b_re;
        *a_re = r;
        *a_im = -i;
    }
    let _ = fft_in_place(&mut ar, &mut ai);
    ar.iter().take(out_len).map(|v| v / n as f64).collect()
}

/// Herhangi bir N için tam DFT (Bluestein / chirp-z, Dart `DftPlan`).
#[derive(Debug, Clone)]
pub struct DftPlan {
    n: usize,
    m: usize,
    chirp_re: Vec<f64>,
    chirp_im: Vec<f64>,
    kernel_re: Vec<f64>,
    kernel_im: Vec<f64>,
}

impl DftPlan {
    /// `n` uzunluğunda plan kurar.
    ///
    /// # Errors
    /// `n == 0` ya da `n > MAX_LEN` ise [`DspError::BadDftLength`].
    pub fn new(n: usize) -> Result<Self, DspError> {
        if n == 0 || n > MAX_LEN {
            return Err(DspError::BadDftLength);
        }
        let two_n = n * 2;
        let m = next_power_of_two(two_n - 1);
        let mut chirp_re = Vec::with_capacity(n);
        let mut chirp_im = Vec::with_capacity(n);
        for k in 0..n {
            // k² mod 2N açıyı küçük tutar, büyük k hassasiyet kaybetmez.
            // u64: 32 bit hedefte (armv7) `k * k` k ≥ 65536 için taşar; Dart tamsayısı 64 bittir.
            let sq = (k as u64 * k as u64) % two_n as u64;
            let angle = PI * sq as f64 / n as f64;
            chirp_re.push(angle.cos());
            chirp_im.push(angle.sin());
        }
        let mut kernel_re = vec![0.0_f64; m];
        let mut kernel_im = vec![0.0_f64; m];
        for (k, (cr, ci)) in chirp_re.iter().zip(&chirp_im).enumerate() {
            if let Some(slot) = kernel_re.get_mut(k) {
                *slot = *cr;
            }
            if let Some(slot) = kernel_im.get_mut(k) {
                *slot = *ci;
            }
            if k > 0 {
                if let Some(slot) = kernel_re.get_mut(m - k) {
                    *slot = *cr;
                }
                if let Some(slot) = kernel_im.get_mut(m - k) {
                    *slot = *ci;
                }
            }
        }
        fft_in_place(&mut kernel_re, &mut kernel_im)?;
        Ok(Self {
            n,
            m,
            chirp_re,
            chirp_im,
            kernel_re,
            kernel_im,
        })
    }

    /// Planın DFT uzunluğu.
    #[must_use]
    pub fn len(&self) -> usize {
        self.n
    }

    /// Plan uzunluğu hiçbir zaman 0 değildir (yapıcı reddeder).
    #[must_use]
    pub fn is_empty(&self) -> bool {
        false
    }

    /// Gerçek dizi `x`'in DFT'si; `bins` verilirse ilk `min(bins, n)` bin
    /// (`None` → n). Dönüş `(re, im)`.
    ///
    /// # Errors
    /// `x.len() != n` ise [`DspError::WrongInputLength`].
    pub fn transform_real(
        &self,
        x: &[f64],
        bins: Option<usize>,
    ) -> Result<(Vec<f64>, Vec<f64>), DspError> {
        if x.len() != self.n {
            return Err(DspError::WrongInputLength { expected: self.n });
        }
        let count = bins.unwrap_or(self.n).min(self.n);
        let mut ar = vec![0.0_f64; self.m];
        let mut ai = vec![0.0_f64; self.m];
        // a_k = x_k · conj(chirp_k)
        for ((slot_re, slot_im), (xv, (cr, ci))) in ar
            .iter_mut()
            .zip(ai.iter_mut())
            .zip(x.iter().zip(self.chirp_re.iter().zip(&self.chirp_im)))
        {
            *slot_re = xv * cr;
            *slot_im = -xv * ci;
        }
        fft_in_place(&mut ar, &mut ai)?;
        for ((a_re, a_im), (k_re, k_im)) in ar
            .iter_mut()
            .zip(ai.iter_mut())
            .zip(self.kernel_re.iter().zip(&self.kernel_im))
        {
            let r = *a_re * k_re - *a_im * k_im;
            let i = *a_re * k_im + *a_im * k_re;
            // Eşlenik: aşağıdaki ileri FFT ters dönüşüm gibi çalışsın.
            *a_re = r;
            *a_im = -i;
        }
        fft_in_place(&mut ar, &mut ai)?;
        let m = self.m as f64;
        let mut re = Vec::with_capacity(count);
        let mut im = Vec::with_capacity(count);
        for ((a_re, a_im), (cr, ci)) in ar
            .iter()
            .zip(&ai)
            .zip(self.chirp_re.iter().zip(&self.chirp_im))
            .take(count)
        {
            let conv_re = a_re / m;
            let conv_im = -a_im / m;
            // X_k = conj(chirp_k) · conv_k
            re.push(conv_re * cr + conv_im * ci);
            im.push(conv_im * cr - conv_re * ci);
        }
        Ok((re, im))
    }
}
