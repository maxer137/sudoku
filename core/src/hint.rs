use crate::board::{Board, CELLS, Cell, House, Pos};
use crate::steps::{Candidate, Step, Technique, steps_to_next_digit};

/// What to look for next, without the answer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct Hint {
    pub(crate) technique: Technique,
    /// Where to look. For locked candidates: where the pattern is, then what it affects.
    pub(crate) houses: Vec<House>,
    /// The cells worth looking at, empty if they would give the answer away.
    pub(crate) cells: Vec<Pos>,
    /// The digits worth looking at, empty if they would give the answer away.
    pub(crate) digits: Vec<i32>,
}

impl Hint {
    fn new(step: &Step) -> Self {
        // Never both the cell and the digit to place there.
        let mut cells: Vec<_> = step.cells.iter().copied().map(Pos::of).collect();
        let mut digits: Vec<_> = step.digits.iter().copied().map(i32::from).collect();
        match step.technique {
            Technique::HiddenSingle => cells.clear(),
            Technique::NakedSingle => digits.clear(),
            _ => {}
        }
        Self { technique: step.technique, houses: step.houses.clone(), cells, digits }
    }

    /// Whether following the hint places a digit, rather than only ruling out candidates.
    pub(crate) fn places_digit(&self) -> bool {
        matches!(self.technique, Technique::HiddenSingle | Technique::NakedSingle)
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) enum HintResult {
    Found(Hint),
    /// A digit on the board is wrong, so reasoning from it would only mislead.
    HasMistakes,
    Unavailable,
}

impl Board {
    /// The next step to take, leaving out the hints in `skipped` and those that the notes of the
    /// player show they already found.
    ///
    /// Notes are only used to tell what was found. They can't be used to reason from, since some
    /// players only write down some of the candidates.
    pub(crate) fn find_hint(&self, skipped: &[Hint]) -> HintResult {
        match self.mistakes() {
            None => return HintResult::Unavailable,
            Some(mistakes) if !mistakes.is_empty() => return HintResult::HasMistakes,
            Some(_) => {}
        }
        let is_noted = |other: &Candidate| match &self.cells()[other.cell] {
            Cell::Notes { digits } => !digits.contains(&other.digit.into()),
            _ => false,
        };
        steps_to_next_digit(&self.values())
            .into_iter()
            .find_map(|(step, needed)| {
                let hint = Hint::new(&step);
                let is_known = skipped.contains(&hint) || needed.iter().all(is_noted);
                (step.placement.is_some() || !is_known).then_some(hint)
            })
            .map_or(HintResult::Unavailable, HintResult::Found)
    }

    /// The cells where the player filled in the wrong digit, or nothing if the solution isn't
    /// known.
    pub(crate) fn mistakes(&self) -> Option<Vec<usize>> {
        let solution = self.solution()?;
        let values = self.values();
        let is_wrong = |cell: &usize| values[*cell] != 0 && values[*cell] != solution[*cell];
        Some((0..CELLS).filter(is_wrong).collect())
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use std::collections::HashSet;

    use super::*;
    use crate::board::Values;
    use crate::board::tests::{empty, values};

    /// Together they need every technique.
    pub(crate) fn hard_puzzles() -> impl Iterator<Item = Board> {
        [
            "9...2.5.1.1.7............94..6.5..72...4.26..7....8...17..4...5.5.9..2..4..8.....",
            "........6.51...7..8....4.15.8971..6....8.........3.49...8..7...61..98...5.......3",
            ".283..61.7...1.8..........3....4.9.7..9.8..4..53......9.......8..1.3.7.....49.1..",
            "..2.5..6.........7..4.791...8.7...19....9....1.5..4.....6.25.3...8.4...25.....6..",
            "37..1..........5.....8.6..92...6....9.6.7.25......5.8.....3.6...1....7.8.2.7.9...",
            ".4...2...8....92.....6....14....3.2.......3..79...8.5458...7.....732......6.....9",
        ]
        .into_iter()
        .map(|puzzle| Board::puzzle(&values(puzzle)))
    }

    pub(crate) fn fill(board: &mut Board, cell: usize, digit: u8) {
        board.set(Pos::of(cell), Cell::Filled { digit: digit.into() });
    }

    fn found(board: &Board, skipped: &[Hint]) -> Hint {
        match board.find_hint(skipped) {
            HintResult::Found(hint) => hint,
            other => panic!("expected a hint, got {other:?}"),
        }
    }

    /// Places the digit that the hint is about.
    fn follow(hint: &Hint, board: &mut Board, solution: &Values) {
        let cell = match hint.cells.first() {
            Some(pos) => pos.cell().unwrap(),
            None => {
                let is_it = |cell: &usize| i32::from(solution[*cell]) == hint.digits[0];
                hint.houses[0].cells().into_iter().find(is_it).unwrap()
            }
        };
        fill(board, cell, solution[cell]);
    }

    fn board_needing_elimination() -> Board {
        for mut board in hard_puzzles() {
            let solution = board.solution().unwrap();
            while !board.is_solved() {
                let hint = found(&board, &[]);
                if !hint.places_digit() {
                    return board;
                }
                follow(&hint, &mut board, &solution);
            }
        }
        panic!("no puzzle needs an elimination");
    }

    #[test]
    fn hints_solve_hard_puzzles_with_every_technique_without_giving_the_answer() {
        let mut techniques = HashSet::new();
        for mut board in hard_puzzles() {
            let solution = board.solution().unwrap();
            let mut skipped = Vec::new();
            while !board.is_solved() {
                let hint = found(&board, &skipped);
                techniques.insert(hint.technique);
                if hint.places_digit() {
                    assert!(hint.cells.is_empty() != hint.digits.is_empty());
                    follow(&hint, &mut board, &solution);
                } else {
                    assert!(!skipped.contains(&hint), "repeated hint");
                    skipped.push(hint);
                }
            }
        }
        assert_eq!(techniques.len(), 5);
    }

    #[test]
    fn the_same_board_gives_the_same_hint() {
        let board = board_needing_elimination();
        assert_eq!(found(&board, &[]), found(&board, &[]));
    }

    #[test]
    fn eliminations_that_are_already_in_the_notes_are_left_out() {
        let mut board = board_needing_elimination();
        let solution = board.solution().unwrap();
        let values = board.values();
        // Exactly the candidates that remain true.
        for cell in (0..CELLS).filter(|cell| values[*cell] == 0) {
            board.toggle_note(Pos::of(cell), solution[cell].into());
        }
        assert!(found(&board, &[]).places_digit());
    }

    #[test]
    fn eliminations_that_are_still_in_the_notes_are_kept() {
        let board = board_needing_elimination();
        let mut noted = board.clone();
        for cell in (0..CELLS).filter(|cell| board.values()[*cell] == 0) {
            noted.set(Pos::of(cell), Cell::Notes { digits: (1..=9).collect() });
        }
        assert_eq!(found(&board, &[]), found(&noted, &[]));
    }

    #[test]
    fn a_wrong_digit_gives_no_hint() {
        let mut board = hard_puzzles().next().unwrap();
        let solution = board.solution().unwrap();
        let cell = board.values().iter().position(|digit| *digit == 0).unwrap();
        fill(&mut board, cell, solution[cell] % 9 + 1);
        assert_eq!(board.find_hint(&[]), HintResult::HasMistakes);
    }

    #[test]
    fn unsolvable_givens_have_no_hint() {
        assert_eq!(empty().find_hint(&[]), HintResult::Unavailable);
    }
}
