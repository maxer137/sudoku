use serde::{Deserialize, Serialize};

use crate::board::{CELLS, Values};
use crate::random::Random;
use crate::solver::Solver;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, uniffi::Enum)]
#[serde(rename_all = "snake_case")]
pub enum Difficulty {
    Easy,
    Medium,
    Hard,
}

impl Difficulty {
    /// How hard the techniques are that a puzzle takes, see [`Solver::rate`].
    pub(crate) fn level(self) -> u8 {
        match self {
            Self::Easy => 1,
            Self::Medium => 2,
            Self::Hard => 3,
        }
    }

    /// Clues aren't removed anymore once there are this few.
    fn min_givens(self) -> usize {
        match self {
            Self::Easy => 36,
            Self::Medium => 30,
            Self::Hard => 0,
        }
    }
}

/// The seed of a puzzle that is the same for everyone who plays it on `date` (like 20261231).
/// `index` counts the puzzles of this difficulty that the player already started that day.
pub(crate) fn daily_seed(date: &str, difficulty: Difficulty, index: u32) -> String {
    let index = if index == 0 { String::new() } else { index.to_string() };
    format!("{}{date}{index}", difficulty.level())
}

/// Makes a puzzle that takes exactly the techniques of `difficulty`. This can take a moment.
///
/// **Any change gives everyone different puzzles.**
pub(crate) fn generate(difficulty: Difficulty, random: &mut Random) -> Values {
    let level = difficulty.level();
    loop {
        let mut puzzle = solved(random);
        let mut givens = CELLS;
        for cell in random.shuffled::<CELLS>() {
            let digit = std::mem::take(&mut puzzle[cell]);
            match Solver::new(&puzzle).rate(level) {
                None => puzzle[cell] = digit,
                Some(rating) => {
                    givens -= 1;
                    if givens <= difficulty.min_givens() && rating == level {
                        break;
                    }
                }
            }
        }
        if Solver::new(&puzzle).rate(level) == Some(level) {
            return puzzle;
        }
    }
}

/// Shuffles the digits, rows and columns of a solved board, such that it stays solved.
fn solved(random: &mut Random) -> Values {
    let digits = random.shuffled::<9>();
    let rows = shuffled_lines(random);
    let columns = shuffled_lines(random);
    std::array::from_fn(|cell| {
        let (row, column) = (rows[cell / 9], columns[cell % 9]);
        digits[(3 * (row % 3) + row / 3 + column) % 9] as u8 + 1
    })
}

/// Keeps lines that go through the same boxes together.
fn shuffled_lines(random: &mut Random) -> [usize; 9] {
    let mut lines = [0; 9];
    for (index, group) in random.shuffled::<3>().into_iter().enumerate() {
        for (offset, line) in random.shuffled::<3>().into_iter().enumerate() {
            lines[index * 3 + offset] = group * 3 + line;
        }
    }
    lines
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use crate::board::tests::{SOLVED, values};
    use crate::board::{Board, PEERS};
    use Difficulty::{Easy, Hard, Medium};

    pub(crate) fn puzzle(difficulty: Difficulty, seed: impl ToString) -> Board {
        Board::puzzle(&generate(difficulty, &mut Random::new(&seed.to_string())))
    }

    /// Players who picked the same day and difficulty expect the same puzzle, also if they have
    /// different versions of the app. So don't update these to make the test pass.
    #[test]
    fn daily_puzzles_never_change() {
        #[rustfmt::skip]
        let puzzles = [
            (Easy, "20260928", 0, "4.....62957...918..62....3..2.8..34..893....7.....7..62.7..8..3.51972..884..1...2"),
            (Easy, "20260928", 1, "3492.5...1..3....625.17.....34.52......9.1...91.6.3.2556..27.9.87..1.56..91......"),
            (Easy, "20260928", 12, "731....6..85426.3.......9858.9..5.27..4.7.8.9..78..6545...3....1..5...4..43.8..9."),
            (Easy, "20261223", 0, "...3.92.4.93.418....2876.9..3.....8.6.759......5.1..2....6249.8.46..7..3..9.356.."),
            (Easy, "20270101", 0, "..1.....9..53.7.....9...26.5....9.2.9...8.57..287..9433..52..978.2976.14..71...5."),
            (Medium, "20260928", 0, "93....6.2.26....5.......79.....3...13.894.5..41.5....71..4..2.8..2..9..56...7..1."),
            (Medium, "20260928", 1, "...53.....4..17...3.64.8......2.4...819..52.6.24.....7.6284...9.....3....7....8.4"),
            (Medium, "20260928", 12, "9.....6.82...3.7....85.7....123...6.48....1.....2......9...2..4..7....8.....89.5."),
            (Medium, "20261223", 0, ".5.8.71.9....29..612......771..3.6....5..4.....471..........5..568.7.2.3.93.6...."),
            (Medium, "20270101", 0, "8167....3....3..16......74......83.4.74....8.2.....6.91..4...37.37..6..84..9.3..."),
            (Hard, "20260928", 0, ".8.56.9.749....2.5....4......4...79..5...7.......8.5.37.29..3.......6.1...98....."),
            (Hard, "20260928", 1, ".....7..3.....927...15.6........2...54..9.3.....46.1.9..2..4.......8.63..78......"),
            (Hard, "20260928", 12, ".6....39..8...5.4...91.....87........4....51.....24.3....7....19...82.....59....."),
            (Hard, "20261223", 0, "..6.....2.8.......7..3..4.....5.91..3.........2....74.8..7.43...32.6.....9...5.1."),
        ];
        for (difficulty, date, index, expected) in puzzles {
            let seed = daily_seed(date, difficulty, index);
            let generated = generate(difficulty, &mut Random::new(&seed));
            assert_eq!(generated, values(expected), "{difficulty:?} {seed}");
        }
    }

    #[test]
    fn solved_boards_never_change() {
        let board = solved(&mut Random::new("120260928"));
        assert_eq!(board, values(SOLVED));
    }

    #[test]
    fn daily_seeds_start_with_the_level_and_date() {
        assert_eq!(daily_seed("20260928", Easy, 0), "120260928");
        assert_eq!(daily_seed("20260928", Hard, 0), "320260928");
        assert_eq!(daily_seed("20260928", Medium, 1), "2202609281");
        assert_eq!(daily_seed("20260928", Medium, 12), "22026092812");
    }

    #[test]
    fn puzzles_of_the_same_day_have_different_solutions() {
        let solution = |difficulty| {
            puzzle(difficulty, daily_seed("20260928", difficulty, 0)).solution().unwrap()
        };
        assert_ne!(solution(Easy), solution(Medium));
        assert_ne!(solution(Easy), solution(Hard));
        assert_ne!(solution(Medium), solution(Hard));
    }

    #[test]
    fn puzzles_have_one_solution_and_the_right_difficulty() {
        for difficulty in [Easy, Medium, Hard] {
            for seed in 1..=25 {
                let puzzle = puzzle(difficulty, seed).givens();
                assert_eq!(count_solutions(&puzzle), 1, "{difficulty:?} {seed}");
                let rating = Solver::new(&puzzle).rate(Hard.level());
                assert_eq!(rating, Some(difficulty.level()), "{difficulty:?} {seed}");
            }
        }
    }

    #[test]
    fn counting_solutions_works() {
        assert_eq!(count_solutions(&[0; CELLS]), 2);
        let mut contradiction = [0; CELLS];
        contradiction[0] = 1;
        contradiction[1] = 1;
        assert_eq!(count_solutions(&contradiction), 0);
        assert_eq!(count_solutions(&values(SOLVED)), 1);
    }

    /// Tries everything, without using the solver. Stops counting at two.
    fn count_solutions(puzzle: &Values) -> usize {
        fn fits(board: &Values, cell: usize, digit: u8) -> bool {
            PEERS[cell].iter().all(|peer| board[*peer] != digit)
        }
        fn search(board: &mut Values) -> usize {
            // The cell with the fewest options, which keeps the search small.
            let options = |cell: usize| (1..=9).filter(|digit| fits(board, cell, *digit)).count();
            let empty = (0..CELLS).filter(|cell| board[*cell] == 0);
            let Some(cell) = empty.min_by_key(|cell| options(*cell)) else { return 1 };
            let mut found = 0;
            for digit in 1..=9 {
                if found < 2 && fits(board, cell, digit) {
                    board[cell] = digit;
                    found += search(board);
                    board[cell] = 0;
                }
            }
            found
        }
        let is_valid = |cell: usize| puzzle[cell] == 0 || fits(puzzle, cell, puzzle[cell]);
        if !(0..CELLS).all(is_valid) {
            return 0;
        }
        search(&mut puzzle.clone()).min(2)
    }
}
