use std::collections::HashSet;

use crate::board::{CELLS, House, PEERS, SIZE, Values};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Technique {
    HiddenSingle,
    NakedSingle,
    LockedCandidates,
    NakedPair,
    XWing,
}

/// `digit` as a possibility for `cell`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub(crate) struct Candidate {
    pub(crate) cell: usize,
    pub(crate) digit: u8,
}

fn candidate(cell: usize, digit: u8) -> Candidate {
    Candidate { cell, digit }
}

/// One logical deduction, either placing a digit or ruling out candidates.
#[derive(Debug, Clone)]
pub(crate) struct Step {
    pub(crate) technique: Technique,
    /// Where the pattern is. For locked candidates: where it is, then where it rules things out.
    pub(crate) houses: Vec<House>,
    pub(crate) cells: Vec<usize>,
    pub(crate) digits: Vec<u8>,
    pub(crate) placement: Option<Candidate>,
    pub(crate) eliminations: Vec<Candidate>,
    /// The deduction holds because all of these are already ruled out.
    pub(crate) requires: Vec<Candidate>,
}

/// Solves a board one explainable [`Step`] at a time, easiest technique first.
pub(crate) struct StepFinder {
    pub(crate) values: Values,
    /// Whether every digit still fits in every cell.
    open: [[bool; 10]; CELLS],
}

impl StepFinder {
    pub(crate) fn new(board: &Values) -> Self {
        let fits = |cell: usize, digit: usize| {
            let digit = digit as u8;
            digit > 0 && board[cell] == 0 && PEERS[cell].iter().all(|peer| board[*peer] != digit)
        };
        let open = std::array::from_fn(|cell| std::array::from_fn(|digit| fits(cell, digit)));
        Self { values: *board, open }
    }

    pub(crate) fn is_open(&self, candidate: &Candidate) -> bool {
        self.open[candidate.cell][usize::from(candidate.digit)]
    }

    pub(crate) fn digits_of(&self, cell: usize) -> Vec<u8> {
        (1..=9).filter(|digit| self.is_open(&candidate(cell, *digit))).collect()
    }

    pub(crate) fn spots_for(&self, digit: u8, house: House) -> Vec<usize> {
        house.cells().into_iter().filter(|cell| self.is_open(&candidate(*cell, digit))).collect()
    }

    pub(crate) fn has(&self, digit: u8, house: House) -> bool {
        house.cells().iter().any(|cell| self.values[*cell] == digit)
    }

    pub(crate) fn apply(&mut self, step: &Step) {
        if let Some(Candidate { cell, digit }) = step.placement {
            self.values[cell] = digit;
            self.open[cell].fill(false);
            for peer in &PEERS[cell] {
                self.open[*peer][usize::from(digit)] = false;
            }
        }
        for Candidate { cell, digit } in &step.eliminations {
            self.open[*cell][usize::from(*digit)] = false;
        }
    }

    pub(crate) fn next(&self) -> Option<Step> {
        self.hidden_single()
            .or_else(|| self.naked_single())
            .or_else(|| self.locked_candidates())
            .or_else(|| self.naked_pair())
            .or_else(|| self.x_wing())
    }

    fn hidden_single(&self) -> Option<Step> {
        houses_and_digits().find_map(|(house, digit)| {
            let &[cell] = self.spots_for(digit, house).as_slice() else { return None };
            if self.has(digit, house) {
                return None;
            }
            let others = house.cells().into_iter().filter(|other| *other != cell);
            Some(Step {
                technique: Technique::HiddenSingle,
                houses: vec![house],
                cells: vec![cell],
                digits: vec![digit],
                placement: Some(candidate(cell, digit)),
                eliminations: Vec::new(),
                requires: others.map(|other| candidate(other, digit)).collect(),
            })
        })
    }

    fn naked_single(&self) -> Option<Step> {
        (0..CELLS).find_map(|cell| {
            let &[digit] = self.digits_of(cell).as_slice() else { return None };
            let others = (1..=9).filter(|other| *other != digit);
            Some(Step {
                technique: Technique::NakedSingle,
                houses: vec![House::box_of(cell)],
                cells: vec![cell],
                digits: vec![digit],
                placement: Some(candidate(cell, digit)),
                eliminations: Vec::new(),
                requires: others.map(|other| candidate(cell, other)).collect(),
            })
        })
    }

    /// All spots for a digit in one house share a second house, so the rest of that one can't
    /// have it.
    fn locked_candidates(&self) -> Option<Step> {
        houses_and_digits().find_map(|(source, digit)| {
            let spots = self.spots_for(digit, source);
            if spots.len() < 2 {
                return None;
            }
            House::all().filter(|target| *target != source).find_map(|target| {
                if !spots.iter().all(|spot| target.cells().contains(spot)) {
                    return None;
                }
                let mut others = self.spots_for(digit, target);
                others.retain(|cell| !spots.contains(cell));
                if others.is_empty() {
                    return None;
                }
                let elsewhere = source.cells().into_iter().filter(|cell| !spots.contains(cell));
                Some(Step {
                    technique: Technique::LockedCandidates,
                    houses: vec![source, target],
                    cells: spots.clone(),
                    digits: vec![digit],
                    placement: None,
                    eliminations: others.into_iter().map(|cell| candidate(cell, digit)).collect(),
                    requires: elsewhere.map(|cell| candidate(cell, digit)).collect(),
                })
            })
        })
    }

    fn naked_pair(&self) -> Option<Step> {
        House::all().find_map(|house| {
            let pairs: Vec<_> = house
                .cells()
                .into_iter()
                .map(|cell| (cell, self.digits_of(cell)))
                .filter(|(_, digits)| digits.len() == 2)
                .collect();
            pairs.iter().find_map(|(_, digits)| {
                let same = pairs.iter().filter(|(_, other)| other == digits);
                let cells: Vec<_> = same.map(|(cell, _)| *cell).collect();
                if cells.len() != 2 {
                    return None;
                }
                let eliminations = self.open_in(
                    house.cells().into_iter().filter(|cell| !cells.contains(cell)),
                    digits,
                );
                if eliminations.is_empty() {
                    return None;
                }
                let others = (1..=9).filter(|digit| !digits.contains(digit));
                let requires =
                    others.flat_map(|digit| cells.iter().map(move |c| candidate(*c, digit)));
                Some(Step {
                    technique: Technique::NakedPair,
                    houses: vec![house],
                    requires: requires.collect(),
                    cells: cells.clone(),
                    digits: digits.clone(),
                    placement: None,
                    eliminations,
                })
            })
        })
    }

    fn x_wing(&self) -> Option<Step> {
        let directions: [Vec<House>; 2] = [House::rows().collect(), House::columns().collect()];
        for lines in &directions {
            for digit in 1..=9 {
                // For every line, where along it the digit still fits.
                let spots: Vec<Vec<usize>> = lines
                    .iter()
                    .map(|line| {
                        let cells = line.cells();
                        (0..SIZE).filter(|k| self.is_open(&candidate(cells[*k], digit))).collect()
                    })
                    .collect();
                for a in (0..SIZE).filter(|a| spots[*a].len() == 2) {
                    for b in (a + 1..SIZE).filter(|b| spots[*b] == spots[a]) {
                        let at_spots = |line: House| spots[a].iter().map(move |k| line.cells()[*k]);
                        let others = (0..SIZE).filter(|line| *line != a && *line != b);
                        let eliminations =
                            self.open_in(others.flat_map(|line| at_spots(lines[line])), &[digit]);
                        if eliminations.is_empty() {
                            continue;
                        }
                        let wing = vec![lines[a], lines[b]];
                        let cells: Vec<_> = wing.iter().flat_map(|line| at_spots(*line)).collect();
                        let elsewhere = wing.iter().flat_map(|line| line.cells());
                        return Some(Step {
                            technique: Technique::XWing,
                            requires: elsewhere
                                .filter(|cell| !cells.contains(cell))
                                .map(|cell| candidate(cell, digit))
                                .collect(),
                            houses: wing,
                            cells,
                            digits: vec![digit],
                            placement: None,
                            eliminations,
                        });
                    }
                }
            }
        }
        None
    }

    /// The candidates of `cells` that aren't ruled out yet, as far as they are one of `digits`.
    fn open_in(&self, cells: impl Iterator<Item = usize>, digits: &[u8]) -> Vec<Candidate> {
        cells
            .flat_map(|cell| digits.iter().map(move |digit| candidate(cell, *digit)))
            .filter(|candidate| self.is_open(candidate))
            .collect()
    }
}

pub(crate) fn houses_and_digits() -> impl Iterator<Item = (House, u8)> {
    House::all().flat_map(|house| (1..=9).map(move |digit| (house, digit)))
}

/// The steps up to and including the first one that places a digit, without those that turn out
/// not to contribute to it. Each comes with the eliminations that do contribute.
pub(crate) fn steps_to_next_digit(board: &Values) -> Vec<(Step, Vec<Candidate>)> {
    let mut finder = StepFinder::new(board);
    let mut steps: Vec<Step> = Vec::new();
    while steps.last().is_none_or(|step| step.placement.is_none()) {
        let Some(step) = finder.next() else { return Vec::new() };
        finder.apply(&step);
        steps.push(step);
    }

    // Walk back from the digit to find which steps it depends on.
    let initial = StepFinder::new(board);
    let mut required = HashSet::new();
    let mut contributing = Vec::new();
    for step in steps.into_iter().rev() {
        let needed: Vec<_> =
            step.eliminations.iter().filter(|other| required.contains(*other)).copied().collect();
        if step.placement.is_none() && needed.is_empty() {
            continue;
        }
        required.extend(step.requires.iter().filter(|other| initial.is_open(other)).copied());
        contributing.push((step, needed));
    }
    contributing.reverse();
    contributing
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::puzzle::Difficulty;
    use crate::puzzle::tests::puzzle;

    #[test]
    fn steps_only_deduce_the_truth_and_finish_every_puzzle() {
        for difficulty in [Difficulty::Easy, Difficulty::Medium, Difficulty::Hard] {
            for seed in 1..=15 {
                let puzzle = puzzle(difficulty, seed);
                let solution = puzzle.solution().unwrap();
                let mut finder = StepFinder::new(&puzzle.values());
                while finder.values.contains(&0) {
                    let step = finder.next().expect("it isn't solved yet");
                    let is_true = |other: &Candidate| solution[other.cell] == other.digit;
                    assert!(step.placement.iter().all(is_true));
                    assert!(!step.eliminations.iter().any(is_true));
                    finder.apply(&step);
                }
            }
        }
    }
}
