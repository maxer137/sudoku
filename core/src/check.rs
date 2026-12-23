use crate::board::{Board, CELLS, House, PEERS, Pos, Values};
use crate::steps::{Candidate, StepFinder, houses_and_digits};

/// Proof that a board can't be completed.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum Problem {
    /// The house holds the digit more than once.
    Repeated { house: House, digit: u8 },
    /// The house still needs the digit, but has no cell left for it.
    NoPlace { house: House, digit: u8 },
    /// No digit fits the empty cell.
    NoDigit { cell: usize },
}

/// A consequence of a wrong digit: evidence that it is wrong, without saying which it is.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) struct Symptom {
    pub(crate) problem: Problem,
    /// Whether the board shows this already, rather than after filling in some more digits.
    pub(crate) is_visible: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum CheckResult {
    Correct,
    /// The digit at `pos` is wrong, which causes the symptom if there is one.
    Mistake {
        symptom: Option<Symptom>,
        pos: Pos,
    },
    Unavailable,
}

impl Board {
    /// Compares the digits of the player (not their notes) to the solution.
    pub(crate) fn check(&self) -> CheckResult {
        let (Some(solution), Some(mistakes)) = (self.solution(), self.mistakes()) else {
            return CheckResult::Unavailable;
        };
        let Some(first) = mistakes.first() else { return CheckResult::Correct };
        let (symptom, culprit) = explain(&self.values(), &solution, &mistakes);
        CheckResult::Mistake { symptom, pos: Pos::of(culprit.unwrap_or(*first)) }
    }
}

/// Reasons on from `board` until something breaks. Returns what did, and the mistake behind it.
fn explain(
    board: &Values,
    solution: &Values,
    mistakes: &[usize],
) -> (Option<Symptom>, Option<usize>) {
    // A deduction that ruled out the truth can only have gone wrong because of a mistake: either
    // the cell in question holds one, or one that it can see holds the digit it should have had.
    let culprit = |ruled_out: &[Candidate]| {
        let causes = |mistake: usize, truth: &Candidate| {
            truth.cell == mistake
                || PEERS[mistake].contains(&truth.cell) && truth.digit == board[mistake]
        };
        mistakes.iter().copied().find(|mistake| {
            let mut truths = ruled_out.iter().filter(|other| solution[other.cell] == other.digit);
            truths.any(|truth| causes(*mistake, truth))
        })
    };

    if let Some((house, digit)) = repeated_digit(board) {
        let is_it = |cell: &usize| house.cells().contains(cell) && board[*cell] == digit;
        let symptom = Symptom { problem: Problem::Repeated { house, digit }, is_visible: true };
        return (Some(symptom), mistakes.iter().copied().find(is_it));
    }

    let mut finder = StepFinder::new(board);
    let mut found = None;
    let mut is_visible = true;
    loop {
        if let Some((problem, ruled_out)) = dead_end(&finder) {
            return (Some(Symptom { problem, is_visible }), found.or_else(|| culprit(&ruled_out)));
        }
        let Some(step) = finder.next() else { return (None, found) };
        found = found.or_else(|| culprit(&step.requires));
        finder.apply(&step);
        is_visible = false;
    }
}

fn repeated_digit(board: &Values) -> Option<(House, u8)> {
    houses_and_digits().find(|(house, digit)| {
        house.cells().iter().filter(|cell| board[**cell] == *digit).count() > 1
    })
}

/// A cell or house that can't be completed anymore, and the candidates it's lacking.
fn dead_end(finder: &StepFinder) -> Option<(Problem, Vec<Candidate>)> {
    let no_place = houses_and_digits()
        .find(|(house, digit)| {
            !finder.has(*digit, *house) && finder.spots_for(*digit, *house).is_empty()
        })
        .map(|(house, digit)| {
            let lacking = house.cells().map(|cell| Candidate { cell, digit });
            (Problem::NoPlace { house, digit }, lacking.to_vec())
        });
    no_place.or_else(|| {
        let cell = (0..CELLS)
            .find(|cell| finder.values[*cell] == 0 && finder.digits_of(*cell).is_empty())?;
        let lacking = (1..=9).map(|digit| Candidate { cell, digit });
        Some((Problem::NoDigit { cell }, lacking.collect()))
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::board::tests::empty;
    use crate::hint::tests::{fill, hard_puzzles};
    use crate::random::Random;

    fn puzzle() -> (Board, Values, Values) {
        let puzzle = hard_puzzles().next().unwrap();
        let (values, solution) = (puzzle.values(), puzzle.solution().unwrap());
        (puzzle, values, solution)
    }

    fn mistake(board: &Board) -> (Option<Symptom>, Pos) {
        match board.check() {
            CheckResult::Mistake { symptom, pos } => (symptom, pos),
            other => panic!("expected a mistake, got {other:?}"),
        }
    }

    #[test]
    fn right_digits_are_correct() {
        let (mut board, _, solution) = puzzle();
        assert_eq!(board.check(), CheckResult::Correct);
        for (cell, digit) in solution.into_iter().enumerate() {
            fill(&mut board, cell, digit);
        }
        assert_eq!(board.check(), CheckResult::Correct);
    }

    #[test]
    fn notes_are_ignored() {
        let (mut board, values, solution) = puzzle();
        let cell = values.iter().position(|digit| *digit == 0).unwrap();
        board.toggle_note(Pos::of(cell), i32::from(solution[cell] % 9 + 1));
        assert_eq!(board.check(), CheckResult::Correct);
    }

    #[test]
    fn unsolvable_givens_cannot_be_checked() {
        assert_eq!(empty().check(), CheckResult::Unavailable);
    }

    #[test]
    fn every_single_wrong_digit_is_located() {
        let (puzzle, values, solution) = puzzle();
        for cell in (0..CELLS).filter(|cell| values[*cell] == 0) {
            for digit in (1..=9).filter(|digit| *digit != solution[cell]) {
                let mut board = puzzle.clone();
                fill(&mut board, cell, digit);
                assert_eq!(mistake(&board).1, Pos::of(cell));
            }
        }
    }

    #[test]
    fn a_repeated_digit_is_the_symptom() {
        let (mut board, values, _) = puzzle();
        let given_in_row = |cell: usize| {
            let row = House::rows().nth(cell / 9).unwrap().cells();
            row.into_iter().map(|other| values[other]).find(|digit| *digit != 0)
        };
        let (cell, repeated) = (0..CELLS)
            .filter(|cell| values[*cell] == 0)
            .find_map(|cell| Some((cell, given_in_row(cell)?)))
            .unwrap();
        fill(&mut board, cell, repeated);
        let symptom = mistake(&board).0.unwrap();
        assert!(symptom.is_visible);
        let Problem::Repeated { house, digit } = symptom.problem else {
            panic!("expected a repeated digit, got {symptom:?}");
        };
        assert_eq!(digit, repeated);
        assert!(house.cells().contains(&cell));
    }

    #[test]
    fn several_wrong_digits_point_at_one_of_them() {
        let (puzzle, _, solution) = puzzle();
        let mut random = Random::new("5");
        for _ in 0..300 {
            // A random mix of right and wrong digits.
            let mut board = puzzle.clone();
            let count = random.below(CELLS);
            for cell in random.shuffled::<CELLS>().into_iter().take(count) {
                let is_random = random.below(8) == 0;
                let digit = if is_random { random.below(9) as u8 + 1 } else { solution[cell] };
                fill(&mut board, cell, digit);
            }
            let mistakes = board.mistakes().unwrap();
            if mistakes.is_empty() {
                assert_eq!(board.check(), CheckResult::Correct);
            } else {
                let (symptom, pos) = mistake(&board);
                assert!(mistakes.contains(&pos.cell().unwrap()));
                if let Some(Symptom { problem, is_visible: true }) = symptom {
                    assert_is_real(&board.values(), problem);
                }
            }
        }
    }

    fn assert_is_real(board: &Values, problem: Problem) {
        let fits = |cell: usize, digit: u8| {
            board[cell] == 0 && PEERS[cell].iter().all(|peer| board[*peer] != digit)
        };
        let has = |house: House, digit: u8| {
            house.cells().iter().filter(|cell| board[**cell] == digit).count()
        };
        match problem {
            Problem::Repeated { house, digit } => assert!(has(house, digit) > 1),
            Problem::NoPlace { house, digit } => {
                assert_eq!(has(house, digit), 0);
                assert!(!house.cells().iter().any(|cell| fits(*cell, digit)));
            }
            Problem::NoDigit { cell } => assert!(!(1..=9).any(|digit| fits(cell, digit))),
        }
    }
}
