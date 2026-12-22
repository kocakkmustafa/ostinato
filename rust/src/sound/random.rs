//! Dart `Random(seed)`: aynı tohum aynı sayıları verir (Dart 3 VM, `math_patch.dart`: Wang 64 bit
//! karıştırma, dört ısınma adımı, 2³² tabanlı taşımalı çarpma). Tel modeli ses rengini bu
//! sayılardan alır; başka bir üreteç başka bir ses demektir. Güvenlik için KULLANILMAZ.

/// Dart VM üretecinin durumu.
#[derive(Debug, Clone)]
pub struct DartRandom(u64);

impl DartRandom {
    /// Dart `Random(seed)`.
    #[must_use]
    pub fn new(seed: i64) -> Self {
        let mut n = seed as u64;
        n = (!n).wrapping_add(n << 21);
        n ^= n >> 24;
        n = n.wrapping_mul(265);
        n ^= n >> 14;
        n = n.wrapping_mul(21);
        n ^= n >> 28;
        n = n.wrapping_add(n << 31);
        let mut random = Self(if n == 0 { 0x5a17 } else { n });
        for _ in 0..4 {
            random.next_u32();
        }
        random
    }

    fn next_u32(&mut self) -> u64 {
        // (2³² − 1) · A + (2³² − 1) < 2⁶⁴: taşmaz.
        self.0 = 0xffff_da61 * (self.0 & 0xffff_ffff) + (self.0 >> 32);
        self.0 & 0xffff_ffff
    }

    /// Dart `nextDouble()`: `[0, 1)`, 53 bit.
    pub fn next_double(&mut self) -> f64 {
        let high = self.next_u32() & ((1 << 26) - 1);
        let low = self.next_u32() & ((1 << 27) - 1);
        ((high << 27) + low) as f64 / (1_u64 << 53) as f64
    }
}
