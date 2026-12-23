/// Turns a seed into the same sequence of numbers on every platform, using SplitMix64.
///
/// This and [`Self::shuffled`] do exactly what the iOS app did before it used this crate, whose
/// shuffling was that of Swift. **Any change gives everyone different puzzles.**
pub(crate) struct Random(u64);

const STEP: u64 = 0x9E37_79B9_7F4A_7C15;

impl Random {
    pub(crate) fn new(seed: &str) -> Self {
        let state = seed.parse().unwrap_or_else(|_| {
            seed.bytes()
                .fold(5381, |hash: u64, byte| hash.wrapping_mul(33).wrapping_add(u64::from(byte)))
        });
        Self(if state == 0 { STEP } else { state })
    }

    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(STEP);
        let z = (self.0 ^ (self.0 >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        let z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    /// A number from 0 up to but not including `limit`, each just as likely.
    pub(crate) fn below(&mut self, limit: usize) -> usize {
        let limit = limit as u64;
        loop {
            let product = u128::from(self.next()) * u128::from(limit);
            // The first few would make some numbers slightly more likely.
            if product as u64 >= limit.wrapping_neg() % limit {
                return (product >> 64) as usize;
            }
        }
    }

    pub(crate) fn shuffled<const N: usize>(&mut self) -> [usize; N] {
        let mut items = std::array::from_fn(|index| index);
        for start in 0..N.saturating_sub(1) {
            items.swap(start, start + self.below(N - start));
        }
        items
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_seed_always_gives_the_same_numbers() {
        let mut random = Random::new("120260928");
        let numbers: [u64; 5] = std::array::from_fn(|_| random.next());
        assert_eq!(
            numbers,
            [
                7552476299470113508,
                5968854006887337877,
                2228462576767554590,
                5943702374862219936,
                10817709738137976186,
            ]
        );
    }

    #[test]
    fn any_text_can_be_a_seed() {
        for (seed, first) in [
            ("0", 7960286522194355700),
            ("+5", 7134611160154358618),
            ("abc", 14807273497080638100),
            ("99999999999999999999999", 11711273067225563369),
        ] {
            assert_eq!(Random::new(seed).next(), first, "{seed}");
        }
    }

    #[test]
    fn shuffling_never_changes() {
        #[rustfmt::skip]
        let expected = [
            31, 2, 73, 48, 38, 23, 41, 0, 17, 4, 8, 78, 75, 72, 71, 51, 1, 37, 57, 65, 61, 27, 42,
            47, 12, 11, 30, 3, 24, 50, 79, 33, 29, 46, 60, 62, 39, 25, 5, 7, 66, 77, 56, 45, 43,
            22, 64, 28, 9, 69, 70, 20, 53, 34, 49, 52, 68, 19, 14, 13, 67, 44, 10, 32, 58, 63, 6,
            40, 80, 15, 74, 36, 76, 59, 35, 54, 55, 18, 26, 21, 16,
        ];
        assert_eq!(Random::new("7").shuffled::<81>(), expected);
    }
}
