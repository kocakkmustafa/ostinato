//! Küçük saf PRNG (SplitMix64). Yeni crate yok, libm yok, panik yok.

/// SplitMix64: aynı tohum her zaman aynı akışı verir.
#[derive(Debug, Clone)]
pub struct SplitMix64 {
    state: u64,
}

impl SplitMix64 {
    pub fn new(seed: u64) -> Self {
        Self { state: seed }
    }

    pub fn next_u64(&mut self) -> u64 {
        self.state = self.state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.state;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    /// `0..n` aralığında bir sayı; `n == 0` için 0.
    pub fn below(&mut self, n: usize) -> usize {
        if n == 0 {
            return 0;
        }
        let n64 = n as u64;
        // Modulo yanlılığını atmak için kalan bölgedeki değerler yeniden çekilir.
        let limit = (u64::MAX / n64) * n64;
        loop {
            let x = self.next_u64();
            if x < limit {
                return (x % n64) as usize;
            }
        }
    }

    /// Fisher-Yates karıştırma.
    pub fn shuffle<T>(&mut self, items: &mut [T]) {
        let len = items.len();
        for i in (1..len).rev() {
            let j = self.below(i + 1);
            if j <= i && i < len {
                items.swap(i, j);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_vector_seed_zero() {
        let mut r = SplitMix64::new(0);
        assert_eq!(r.next_u64(), 0xE220_A839_7B1D_CDAF);
    }

    #[test]
    fn same_seed_same_stream_different_seed_differs() {
        let mut a = SplitMix64::new(42);
        let mut b = SplitMix64::new(42);
        let mut c = SplitMix64::new(43);
        let xs: Vec<u64> = (0..8).map(|_| a.next_u64()).collect();
        let ys: Vec<u64> = (0..8).map(|_| b.next_u64()).collect();
        let zs: Vec<u64> = (0..8).map(|_| c.next_u64()).collect();
        assert_eq!(xs, ys);
        assert_ne!(xs, zs);
    }

    #[test]
    fn below_stays_in_range_and_is_roughly_uniform() {
        let mut r = SplitMix64::new(7);
        let mut hits = [0usize; 5];
        for _ in 0..5000 {
            let v = r.below(5);
            assert!(v < 5);
            if let Some(h) = hits.get_mut(v) {
                *h += 1;
            }
        }
        for h in hits {
            assert!((800..1200).contains(&h), "dağılım bozuk: {h}");
        }
        assert_eq!(r.below(0), 0);
        assert_eq!(r.below(1), 0);
    }

    #[test]
    fn shuffle_is_a_permutation_and_moves_things() {
        let mut moved = false;
        for seed in 0..50 {
            let mut r = SplitMix64::new(seed);
            let mut v: Vec<u32> = (0..6).collect();
            r.shuffle(&mut v);
            let mut sorted = v.clone();
            sorted.sort_unstable();
            assert_eq!(sorted, (0..6).collect::<Vec<u32>>());
            if v != (0..6).collect::<Vec<u32>>() {
                moved = true;
            }
        }
        assert!(moved);
    }
}
