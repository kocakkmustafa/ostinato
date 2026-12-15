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
        self.state
    }

    /// `0..n` aralığında bir sayı; `n == 0` için 0.
    pub fn below(&mut self, _n: usize) -> usize {
        0
    }

    /// Fisher-Yates karıştırma.
    pub fn shuffle<T>(&mut self, _items: &mut [T]) {}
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
