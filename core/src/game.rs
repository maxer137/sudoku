use std::sync::{Mutex, MutexGuard};

use crate::board::{Board, Cell, Pos};
use crate::guidance::Guidance;
use crate::hint::{Hint, HintResult};
use crate::puzzle::{Difficulty, generate};
use crate::random::Random;
use crate::timer::Timer;

/// A puzzle that the player is working on.
///
/// Every `now_ms` is a time in milliseconds from a clock that never jumps. It doesn't matter when
/// that clock started, as long as it is the same one every time.
#[derive(Debug, uniffi::Object)]
pub struct Game {
    difficulty: Difficulty,
    seed: String,
    state: Mutex<State>,
}

#[derive(Debug)]
struct State {
    board: Board,
    /// What the board looked like before every change.
    history: Vec<Board>,
    timer: Timer,
    is_active: bool,
    latest_hint: Option<Hint>,
    skipped_hints: Vec<Hint>,
}

/// Everything to show on the screen, which only changes along with the board or the timer.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct GameView {
    /// All 81 cells, row by row.
    pub cells: Vec<Cell>,
    /// Every digit that clashes with another in its row, column or box.
    pub conflicts: Vec<Pos>,
    /// The digits that don't need to be filled in anymore.
    pub completed_digits: Vec<i32>,
    pub is_solved: bool,
    pub can_undo: bool,
    pub is_timer_running: bool,
}

/// What a move of the player did.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum MoveResult {
    Nothing,
    /// Only the notes are different.
    ChangedNotes,
    ChangedDigits,
    /// The board is full and right.
    Solved,
    /// The board is full, but not right.
    FullWithMistakes,
}

impl Game {
    /// Making the puzzle can take a moment.
    pub(crate) fn generate(difficulty: Difficulty, seed: String) -> Self {
        let puzzle = generate(difficulty, &mut Random::new(&seed));
        Self::resume(difficulty, seed, Board::puzzle(&puzzle), 0)
    }

    pub(crate) fn resume(
        difficulty: Difficulty,
        seed: String,
        board: Board,
        elapsed_ms: i64,
    ) -> Self {
        let state = State {
            board,
            history: Vec::new(),
            timer: Timer::paused_at(elapsed_ms),
            is_active: false,
            latest_hint: None,
            skipped_hints: Vec::new(),
        };
        Self { difficulty, seed, state: Mutex::new(state) }
    }

    pub(crate) fn board(&self) -> Board {
        self.state().board.clone()
    }

    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().expect("nothing panics while changing a game")
    }

    fn play(&self, now_ms: i64, change: impl FnOnce(&mut Board)) -> MoveResult {
        let mut state = self.state();
        let mut board = state.board.clone();
        change(&mut board);
        if board == state.board {
            return MoveResult::Nothing;
        }
        let result = if board.is_solved() {
            MoveResult::Solved
        } else if board.is_full() {
            MoveResult::FullWithMistakes
        } else if board.values() != state.board.values() {
            MoveResult::ChangedDigits
        } else {
            MoveResult::ChangedNotes
        };
        let previous = std::mem::replace(&mut state.board, board);
        state.history.push(previous);
        state.update_timer(now_ms);
        result
    }
}

impl State {
    fn update_timer(&mut self, now_ms: i64) {
        self.timer.set_running(self.is_active && !self.board.is_solved(), now_ms);
    }

    fn can_undo(&self) -> bool {
        !self.history.is_empty() && !self.board.is_solved()
    }

    fn hint(&mut self) -> Guidance {
        let result = self.board.find_hint(&self.skipped_hints);
        let guidance = Guidance::from(&result);
        self.latest_hint = match result {
            HintResult::Found(hint) => Some(hint),
            _ => None,
        };
        guidance
    }
}

#[uniffi::export]
impl Game {
    pub fn difficulty(&self) -> Difficulty {
        self.difficulty
    }

    /// Different for every puzzle of the same difficulty.
    pub fn seed(&self) -> String {
        self.seed.clone()
    }

    pub fn view(&self) -> GameView {
        let state = self.state();
        GameView {
            cells: state.board.cells().to_vec(),
            conflicts: state.board.conflicts(),
            completed_digits: state.board.completed_digits(),
            is_solved: state.board.is_solved(),
            can_undo: state.can_undo(),
            is_timer_running: state.timer.is_running(),
        }
    }

    /// Fills in a digit. Like the other moves, this does nothing if the cell is given.
    pub fn fill(&self, pos: Pos, digit: i32, now_ms: i64) -> MoveResult {
        self.play(now_ms, |board| {
            if (1..=9).contains(&digit) {
                board.set(pos, Cell::Filled { digit });
            }
        })
    }

    /// Adds a digit to the notes of a cell, or removes it if it's already there.
    pub fn toggle_note(&self, pos: Pos, digit: i32, now_ms: i64) -> MoveResult {
        self.play(now_ms, |board| {
            if (1..=9).contains(&digit) {
                board.toggle_note(pos, digit);
            }
        })
    }

    /// Clears a cell, whether it has a digit or notes.
    pub fn erase(&self, pos: Pos, now_ms: i64) -> MoveResult {
        self.play(now_ms, |board| board.set(pos, Cell::Empty))
    }

    /// Takes back the latest move. Does nothing once the puzzle is solved.
    pub fn undo(&self, now_ms: i64) {
        let mut state = self.state();
        if state.can_undo()
            && let Some(board) = state.history.pop()
        {
            state.board = board;
            state.update_timer(now_ms);
        }
    }

    /// Whether the player is looking at the puzzle. The timer only runs while that is so and the
    /// puzzle isn't solved.
    pub fn set_active(&self, is_active: bool, now_ms: i64) {
        let mut state = self.state();
        state.is_active = is_active;
        state.update_timer(now_ms);
    }

    /// How long the player has been working on the puzzle.
    pub fn elapsed_ms(&self, now_ms: i64) -> i64 {
        self.state().timer.elapsed_ms(now_ms)
    }

    /// Explains the next step to take.
    pub fn hint(&self) -> Guidance {
        self.state().hint()
    }

    /// Leaves out the latest hint from now on. Returns the next one.
    pub fn skip_hint(&self) -> Guidance {
        let mut state = self.state();
        if let Some(hint) = state.latest_hint.take_if(|hint| !hint.places_digit()) {
            state.skipped_hints.push(hint);
        }
        state.hint()
    }

    /// Explains whether any of the filled in digits are wrong.
    pub fn check(&self) -> Guidance {
        self.board().check().into()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::board::tests::{SOLVED, pos, values};
    use crate::guidance::Message;
    use crate::hint::tests::hard_puzzles;

    /// The top left cell is a 4 and the one next to it a 1. All others are given.
    fn almost_solved() -> Game {
        let mut givens = values(SOLVED);
        givens[0] = 0;
        givens[1] = 0;
        Game::resume(Difficulty::Easy, "1".to_owned(), Board::puzzle(&givens), 0)
    }

    #[test]
    fn moves_tell_what_they_did() {
        let game = almost_solved();
        assert_eq!(game.erase(pos(0, 0), 0), MoveResult::Nothing);
        assert_eq!(game.fill(pos(5, 5), 1, 0), MoveResult::Nothing);
        assert_eq!(game.fill(pos(0, 0), 10, 0), MoveResult::Nothing);
        assert_eq!(game.toggle_note(pos(0, 0), 4, 0), MoveResult::ChangedNotes);
        assert_eq!(game.fill(pos(0, 0), 4, 0), MoveResult::ChangedDigits);
        assert_eq!(game.fill(pos(0, 0), 4, 0), MoveResult::Nothing);
        assert_eq!(game.fill(pos(0, 1), 2, 0), MoveResult::FullWithMistakes);
        assert_eq!(game.fill(pos(0, 1), 1, 0), MoveResult::Solved);
    }

    #[test]
    fn moves_can_be_undone_until_the_puzzle_is_solved() {
        let game = almost_solved();
        let start = game.view();
        assert!(!start.can_undo);
        game.toggle_note(pos(0, 0), 4, 0);
        game.fill(pos(0, 0), 4, 0);
        game.undo(0);
        assert_eq!(game.view().cells[0], Cell::Notes { digits: vec![4] });
        game.undo(0);
        assert_eq!(game.view(), start);
        game.undo(0);
        assert_eq!(game.view(), start);

        game.fill(pos(0, 0), 4, 0);
        game.fill(pos(0, 1), 1, 0);
        assert!(game.view().is_solved && !game.view().can_undo);
        game.undo(0);
        assert!(game.view().is_solved);
    }

    #[test]
    fn the_timer_runs_while_playing_until_the_puzzle_is_solved() {
        let game = almost_solved();
        assert!(!game.view().is_timer_running);
        game.set_active(true, 1_000);
        assert!(game.view().is_timer_running);
        game.set_active(false, 3_000);
        game.set_active(true, 10_000);
        game.fill(pos(0, 0), 4, 11_000);
        game.fill(pos(0, 1), 1, 12_000);
        assert!(!game.view().is_timer_running);
        assert_eq!(game.elapsed_ms(99_000), 4_000);
        game.set_active(true, 99_000);
        assert_eq!(game.elapsed_ms(100_000), 4_000);
    }

    #[test]
    fn skipped_hints_do_not_come_back() {
        for board in hard_puzzles() {
            let solution = board.solution().unwrap();
            let game = Game::resume(Difficulty::Hard, "1".to_owned(), board, 0);
            let mut seen = Vec::new();
            while !game.view().is_solved {
                let mut hint = game.hint();
                while hint.can_skip {
                    assert!(!seen.contains(&hint));
                    seen.push(hint);
                    hint = game.skip_hint();
                }
                // Skipping doesn't work for hints that place a digit.
                assert_eq!(game.skip_hint(), hint);
                let empty = game.board().values().iter().position(|digit| *digit == 0).unwrap();
                game.fill(Pos::of(empty), solution[empty].into(), 0);
            }
        }
    }

    #[test]
    fn checking_finds_a_mistake() {
        let game = almost_solved();
        assert_eq!(game.check().steps[0].message, Message::NoMistakes);
        game.fill(pos(0, 0), 1, 0);
        assert_eq!(game.check().steps[0].message, Message::HasMistake);
        assert_eq!(game.hint().steps[0].message, Message::FixMistakeFirst);
    }
}
