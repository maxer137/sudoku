use std::array;
use std::sync::LazyLock;

use crate::board::{Board, CELLS, House, PEERS, SIZE, Values, box_index};
use crate::puzzle::Difficulty;

/// The rows, then the columns, then the boxes.
static UNITS: LazyLock<[[usize; SIZE]; 27]> = LazyLock::new(|| {
    let mut houses = House::rows().chain(House::columns()).chain(House::boxes());
    array::from_fn(|_| houses.next().expect("there are 27 houses").cells())
});

const FIRST_BOX: usize = 18;
const ALL_DIGITS: u16 = 0x1FF;

/// Solves puzzles with the techniques that a player would use.
///
/// Making a puzzle takes thousands of calls to [`Self::rate`], so this works with sets of digits
/// that are the bits of a number. **Any change to what it can solve gives everyone different
/// puzzles.** For the steps that a player can follow there is `StepFinder`.
pub(crate) struct Solver {
    values: Values,
    /// The digits that still fit in every empty cell.
    candidates: [u16; CELLS],
    remaining: usize,
}

impl Solver {
    pub(crate) fn new(puzzle: &Values) -> Self {
        let candidates = array::from_fn(|cell| {
            if puzzle[cell] != 0 {
                return 0;
            }
            let seen = PEERS[cell].iter().filter(|peer| puzzle[**peer] != 0);
            seen.fold(ALL_DIGITS, |left, peer| left & !(1 << (puzzle[*peer] - 1)))
        });
        let remaining = puzzle.iter().filter(|digit| **digit == 0).count();
        Self { values: *puzzle, candidates, remaining }
    }

    /// Returns the level of the hardest technique it takes, or nothing if it gets stuck.
    pub(crate) fn rate(&mut self, max_level: u8) -> Option<u8> {
        let mut hardest = 1;
        while self.remaining > 0 {
            if self.hidden_single() {
                continue;
            }
            if max_level >= 2
                && (self.naked_single() || self.naked_pair() || self.locked_candidates())
            {
                hardest = hardest.max(2);
            } else if max_level >= 3 && self.x_wing() {
                hardest = 3;
            } else {
                return None;
            }
        }
        Some(hardest)
    }

    fn place(&mut self, cell: usize, digit: u16) {
        self.values[cell] = digit.trailing_zeros() as u8 + 1;
        self.candidates[cell] = 0;
        self.remaining -= 1;
        for peer in &PEERS[cell] {
            self.candidates[*peer] &= !digit;
        }
    }

    /// Returns whether any of the digits was still possible.
    fn rule_out(&mut self, cell: usize, digits: u16) -> bool {
        let changes = self.candidates[cell] & digits != 0;
        self.candidates[cell] &= !digits;
        changes
    }

    fn hidden_single(&mut self) -> bool {
        for unit in UNITS.iter() {
            let (mut once, mut twice, mut placed) = (0, 0, 0);
            for cell in unit {
                let candidates = self.candidates[*cell];
                twice |= once & candidates;
                once |= candidates;
                if self.values[*cell] != 0 {
                    placed |= 1 << (self.values[*cell] - 1);
                }
            }
            let singles: u16 = once & !twice & !placed;
            if singles != 0 {
                let digit = singles & singles.wrapping_neg();
                if let Some(cell) = unit.iter().find(|cell| self.candidates[**cell] & digit != 0) {
                    self.place(*cell, digit);
                    return true;
                }
            }
        }
        false
    }

    fn naked_single(&mut self) -> bool {
        let Some(cell) = self.candidates.iter().position(|digits| digits.count_ones() == 1) else {
            return false;
        };
        self.place(cell, self.candidates[cell]);
        true
    }

    fn naked_pair(&mut self) -> bool {
        let mut changed = false;
        for unit in UNITS.iter() {
            // Those that have two candidates to begin with.
            let is_pair = unit.map(|cell| self.candidates[cell].count_ones() == 2);
            for a in 0..SIZE {
                for b in a + 1..SIZE {
                    let digits = self.candidates[unit[a]];
                    if !is_pair[a] || !is_pair[b] || digits != self.candidates[unit[b]] {
                        continue;
                    }
                    for other in (0..SIZE).filter(|other| *other != a && *other != b) {
                        changed |= self.rule_out(unit[other], digits);
                    }
                }
            }
        }
        changed
    }

    /// Digits that only fit in one line of a box can't be elsewhere in that line, and the other
    /// way around.
    fn locked_candidates(&mut self) -> bool {
        let mut changed = false;
        for index in 0..SIZE {
            let cells = UNITS[FIRST_BOX + index];
            let rows = self.only_in_third(&cells, |k| k / 3);
            let columns = self.only_in_third(&cells, |k| k % 3);
            for third in 0..3 {
                let row = UNITS[index / 3 * 3 + third];
                changed |= self.rule_out_except(&row, rows[third], |c| box_index(c) == index);
            }
            for third in 0..3 {
                let column = UNITS[SIZE + index % 3 * 3 + third];
                changed |= self.rule_out_except(&column, columns[third], |c| box_index(c) == index);
            }
        }
        for line in &UNITS[..FIRST_BOX] {
            let boxes = self.only_in_third(line, |k| k / 3);
            for third in 0..3 {
                let cells = UNITS[FIRST_BOX + box_index(line[third * 3])];
                changed |= self.rule_out_except(&cells, boxes[third], |c| line.contains(&c));
            }
        }
        changed
    }

    /// For every third of a house, the digits that fit at least twice and only there.
    fn only_in_third(&self, house: &[usize; SIZE], third_of: impl Fn(usize) -> usize) -> [u16; 3] {
        let (mut thirds, mut once, mut twice) = ([0; 3], 0, 0);
        for (k, cell) in house.iter().enumerate() {
            let candidates = self.candidates[*cell];
            twice |= once & candidates;
            once |= candidates;
            thirds[third_of(k)] |= candidates;
        }
        let [a, b, c] = thirds;
        [a & !b & !c & twice, b & !a & !c & twice, c & !a & !b & twice]
    }

    fn rule_out_except(
        &mut self,
        house: &[usize; SIZE],
        digits: u16,
        is_exception: impl Fn(usize) -> bool,
    ) -> bool {
        let mut changed = false;
        if digits != 0 {
            for cell in house.iter().filter(|cell| !is_exception(**cell)) {
                changed |= self.rule_out(*cell, digits);
            }
        }
        changed
    }

    fn x_wing(&mut self) -> bool {
        let mut changed = false;
        for lines in [&UNITS[..SIZE], &UNITS[SIZE..FIRST_BOX]] {
            for digit in (0..SIZE).map(|bit| 1 << bit) {
                // For every line, where along it the digit still fits.
                let spots: [u16; SIZE] = array::from_fn(|line| {
                    let fits = |k: &usize| self.candidates[lines[line][*k]] & digit != 0;
                    (0..SIZE).filter(fits).fold(0, |spots, k| spots | 1 << k)
                });
                for a in (0..SIZE).filter(|a| spots[*a].count_ones() == 2) {
                    for b in (a + 1..SIZE).filter(|b| spots[*b] == spots[a]) {
                        for line in (0..SIZE).filter(|line| *line != a && *line != b) {
                            for k in (0..SIZE).filter(|k| spots[a] & 1 << k != 0) {
                                changed |= self.rule_out(lines[line][k], digit);
                            }
                        }
                    }
                }
            }
        }
        changed
    }
}

impl Board {
    /// The digits of the solved puzzle, or nothing if it takes more than the known techniques.
    pub(crate) fn solution(&self) -> Option<Values> {
        let mut solver = Solver::new(&self.givens());
        solver.rate(Difficulty::Hard.level())?;
        Some(solver.values)
    }
}
