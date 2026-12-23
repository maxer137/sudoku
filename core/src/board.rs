use std::sync::LazyLock;

pub(crate) const SIZE: usize = 9;
pub(crate) const CELLS: usize = SIZE * SIZE;

/// The digit of every cell, row by row, with 0 for cells without one.
pub(crate) type Values = [u8; CELLS];

/// The place of a cell, counted from the top left. Both are 0 to 8.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Record)]
pub struct Pos {
    pub row: i32,
    pub col: i32,
}

impl Pos {
    pub(crate) fn of(cell: usize) -> Self {
        Self { row: (cell / SIZE) as i32, col: (cell % SIZE) as i32 }
    }

    /// Counted row by row, or nothing if it isn't on the board.
    pub(crate) fn cell(self) -> Option<usize> {
        let on_board = |index: i32| usize::try_from(index).ok().filter(|index| *index < SIZE);
        Some(on_board(self.row)? * SIZE + on_board(self.col)?)
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Enum)]
pub enum Cell {
    Empty,
    /// Part of the puzzle, so it can't be changed.
    Given {
        digit: i32,
    },
    /// Filled in by the player.
    Filled {
        digit: i32,
    },
    /// Digits that the player considers, from low to high. There is at least one.
    Notes {
        digits: Vec<i32>,
    },
}

impl Cell {
    pub(crate) fn digit(&self) -> Option<i32> {
        match self {
            Self::Given { digit } | Self::Filled { digit } => Some(*digit),
            Self::Empty | Self::Notes { .. } => None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum HouseKind {
    Row,
    Column,
    Box,
}

/// A row, column or 3x3 box: nine cells that together hold every digit once.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Record)]
pub struct House {
    pub kind: HouseKind,
    /// 0 to 8, from the top left.
    pub index: i32,
}

impl House {
    pub(crate) fn new(kind: HouseKind, index: usize) -> Self {
        Self { kind, index: index as i32 }
    }

    pub(crate) fn rows() -> impl Iterator<Item = Self> {
        (0..SIZE).map(|index| Self::new(HouseKind::Row, index))
    }

    pub(crate) fn columns() -> impl Iterator<Item = Self> {
        (0..SIZE).map(|index| Self::new(HouseKind::Column, index))
    }

    pub(crate) fn boxes() -> impl Iterator<Item = Self> {
        (0..SIZE).map(|index| Self::new(HouseKind::Box, index))
    }

    /// Boxes first, since those are the easiest to scan.
    pub(crate) fn all() -> impl Iterator<Item = Self> {
        Self::boxes().chain(Self::rows()).chain(Self::columns())
    }

    pub(crate) fn box_of(cell: usize) -> Self {
        Self::new(HouseKind::Box, box_index(cell))
    }

    pub(crate) fn cells(self) -> [usize; SIZE] {
        let i = self.index as usize;
        std::array::from_fn(|k| match self.kind {
            HouseKind::Row => i * SIZE + k,
            HouseKind::Column => k * SIZE + i,
            HouseKind::Box => (i / 3 * 3 + k / 3) * SIZE + i % 3 * 3 + k % 3,
        })
    }
}

pub(crate) fn box_index(cell: usize) -> usize {
    cell / SIZE / 3 * 3 + cell % SIZE / 3
}

/// The other cells in the row, column and box of every cell.
pub(crate) static PEERS: LazyLock<[[usize; 20]; CELLS]> = LazyLock::new(|| {
    std::array::from_fn(|cell| {
        let is_peer = |other: &usize| {
            *other != cell
                && (other / SIZE == cell / SIZE
                    || other % SIZE == cell % SIZE
                    || box_index(*other) == box_index(cell))
        };
        let mut peers = (0..CELLS).filter(is_peer);
        std::array::from_fn(|_| peers.next().expect("every cell has 20 peers"))
    })
});

#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct Board {
    cells: Vec<Cell>,
}

impl Board {
    /// A puzzle that the player hasn't started on.
    pub(crate) fn puzzle(givens: &Values) -> Self {
        let cell = |digit: &u8| match digit {
            0 => Cell::Empty,
            digit => Cell::Given { digit: i32::from(*digit) },
        };
        Self { cells: givens.iter().map(cell).collect() }
    }

    pub(crate) fn cells(&self) -> &[Cell] {
        &self.cells
    }

    /// Does nothing if the cell is given or not on the board.
    pub(crate) fn set(&mut self, pos: Pos, new: Cell) {
        if let Some(cell) = pos.cell().map(|cell| &mut self.cells[cell])
            && !matches!(cell, Cell::Given { .. })
        {
            *cell = new;
        }
    }

    /// Adds `digit` to the notes of the cell, or removes it if it's already there.
    pub(crate) fn toggle_note(&mut self, pos: Pos, digit: i32) {
        let Some(cell) = pos.cell() else { return };
        let mut digits = match &self.cells[cell] {
            Cell::Notes { digits } => digits.clone(),
            _ => Vec::new(),
        };
        match digits.binary_search(&digit) {
            Ok(index) => _ = digits.remove(index),
            Err(index) => digits.insert(index, digit),
        }
        self.set(pos, if digits.is_empty() { Cell::Empty } else { Cell::Notes { digits } });
    }

    pub(crate) fn values(&self) -> Values {
        std::array::from_fn(|cell| self.cells[cell].digit().unwrap_or(0) as u8)
    }

    pub(crate) fn givens(&self) -> Values {
        std::array::from_fn(|cell| match self.cells[cell] {
            Cell::Given { digit } => digit as u8,
            _ => 0,
        })
    }

    /// Every cell whose digit also appears elsewhere in its row, column or box.
    pub(crate) fn conflicts(&self) -> Vec<Pos> {
        let values = self.values();
        let clashes = |cell: &usize| {
            values[*cell] != 0 && PEERS[*cell].iter().any(|peer| values[*peer] == values[*cell])
        };
        (0..CELLS).filter(clashes).map(Pos::of).collect()
    }

    /// The digits that are on the board nine times or more.
    pub(crate) fn completed_digits(&self) -> Vec<i32> {
        let values = self.values();
        let count = |digit: i32| values.iter().filter(|value| i32::from(**value) == digit).count();
        (1..=9).filter(|digit| count(*digit) >= SIZE).collect()
    }

    pub(crate) fn is_full(&self) -> bool {
        self.cells.iter().all(|cell| cell.digit().is_some())
    }

    pub(crate) fn is_solved(&self) -> bool {
        self.is_full() && self.conflicts().is_empty()
    }

    /// One token per cell, row by row: `.` empty, `g5` given, `f5` filled, `n135` notes.
    pub(crate) fn encode(&self) -> String {
        let token = |cell: &Cell| match cell {
            Cell::Empty => ".".to_owned(),
            Cell::Given { digit } => format!("g{digit}"),
            Cell::Filled { digit } => format!("f{digit}"),
            Cell::Notes { digits } => "n"
                .chars()
                .chain(digits.iter().map(|digit| (b'0' + *digit as u8) as char))
                .collect(),
        };
        self.cells.iter().map(token).collect::<Vec<_>>().join(",")
    }

    /// The inverse of [`Self::encode`], or nothing if `text` isn't a board.
    pub(crate) fn decode(text: &str) -> Option<Self> {
        let cells = text.split(',').map(decode_cell).collect::<Option<Vec<_>>>()?;
        (cells.len() == CELLS).then_some(Self { cells })
    }
}

fn decode_cell(token: &str) -> Option<Cell> {
    let mut chars = token.chars();
    let kind = chars.next()?;
    let digit =
        |char: char| char.to_digit(10).filter(|digit| *digit != 0).map(|digit| digit as i32);
    let mut digits = chars.map(digit).collect::<Option<Vec<_>>>()?;
    match (kind, digits.as_slice()) {
        ('.', []) | ('n', []) => Some(Cell::Empty),
        ('g', [digit]) => Some(Cell::Given { digit: *digit }),
        ('f', [digit]) => Some(Cell::Filled { digit: *digit }),
        ('n', _) => {
            digits.sort_unstable();
            digits.dedup();
            Some(Cell::Notes { digits })
        }
        _ => None,
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    pub(crate) const SOLVED: &str =
        "418735629573629184962184735725896341689341257134257896297468513351972468846513972";

    pub(crate) fn values(text: &str) -> Values {
        let digits: Vec<u8> = text.chars().map(|c| c.to_digit(10).unwrap_or(0) as u8).collect();
        digits.try_into().unwrap()
    }

    pub(crate) fn empty() -> Board {
        Board::puzzle(&[0; CELLS])
    }

    pub(crate) fn pos(row: i32, col: i32) -> Pos {
        Pos { row, col }
    }

    fn filled(digits: &[(i32, i32, i32)]) -> Board {
        let mut board = empty();
        for (row, col, digit) in digits {
            board.set(pos(*row, *col), Cell::Filled { digit: *digit });
        }
        board
    }

    /// As if the player filled in all of it.
    fn solved() -> Board {
        let mut board = empty();
        for (cell, digit) in values(SOLVED).into_iter().enumerate() {
            board.set(Pos::of(cell), Cell::Filled { digit: digit.into() });
        }
        board
    }

    fn notes(digits: &[i32]) -> Cell {
        Cell::Notes { digits: digits.to_vec() }
    }

    #[test]
    fn every_house_holds_nine_different_cells() {
        assert_eq!(House::all().count(), 27);
        for kind in [
            House::rows().collect::<Vec<_>>(),
            House::columns().collect(),
            House::boxes().collect(),
        ] {
            let mut cells: Vec<_> = kind.into_iter().flat_map(House::cells).collect();
            cells.sort_unstable();
            assert_eq!(cells, (0..CELLS).collect::<Vec<_>>());
        }
        for cell in 0..CELLS {
            assert!(House::box_of(cell).cells().contains(&cell));
        }
    }

    #[test]
    fn toggling_a_note_adds_it_to_an_empty_cell() {
        let mut board = empty();
        board.toggle_note(pos(0, 0), 3);
        board.toggle_note(pos(0, 0), 2);
        assert_eq!(board.cells()[0], notes(&[2, 3]));
    }

    #[test]
    fn toggling_a_note_removes_an_existing_one() {
        let mut board = empty();
        for digit in [2, 3, 2] {
            board.toggle_note(pos(0, 0), digit);
        }
        assert_eq!(board.cells()[0], notes(&[3]));
    }

    #[test]
    fn removing_the_last_note_empties_the_cell() {
        let mut board = empty();
        board.toggle_note(pos(0, 0), 2);
        board.toggle_note(pos(0, 0), 2);
        assert_eq!(board.cells()[0], Cell::Empty);
    }

    #[test]
    fn a_note_replaces_a_filled_digit() {
        let mut board = filled(&[(0, 0, 5)]);
        board.toggle_note(pos(0, 0), 2);
        assert_eq!(board.cells()[0], notes(&[2]));
    }

    #[test]
    fn givens_cannot_be_changed() {
        let mut givens = [0; CELLS];
        givens[0] = 5;
        let puzzle = Board::puzzle(&givens);
        let mut board = puzzle.clone();
        board.toggle_note(pos(0, 0), 2);
        board.set(pos(0, 0), Cell::Filled { digit: 1 });
        board.set(pos(0, 0), Cell::Empty);
        assert_eq!(board, puzzle);
    }

    #[test]
    fn positions_outside_of_the_board_are_ignored() {
        let mut board = empty();
        for outside in [pos(-1, 0), pos(0, 9), pos(9, 0), pos(0, -1)] {
            board.set(outside, Cell::Filled { digit: 1 });
            board.toggle_note(outside, 1);
        }
        assert_eq!(board, empty());
    }

    #[test]
    fn the_same_digit_conflicts_in_a_row_column_or_box() {
        assert_eq!(empty().conflicts(), []);
        assert_eq!(filled(&[(4, 0, 2), (4, 8, 2)]).conflicts(), [pos(4, 0), pos(4, 8)]);
        assert_eq!(filled(&[(0, 3, 7), (8, 3, 7)]).conflicts(), [pos(0, 3), pos(8, 3)]);
        assert_eq!(filled(&[(0, 0, 5), (2, 2, 5)]).conflicts(), [pos(0, 0), pos(2, 2)]);
    }

    #[test]
    fn unrelated_cells_and_different_digits_do_not_conflict() {
        assert_eq!(filled(&[(0, 0, 1), (0, 1, 2)]).conflicts(), []);
        assert_eq!(filled(&[(0, 0, 3), (4, 4, 3)]).conflicts(), []);
    }

    #[test]
    fn givens_can_conflict() {
        let mut givens = [0; CELLS];
        givens[0] = 9;
        let mut board = Board::puzzle(&givens);
        board.set(pos(0, 5), Cell::Filled { digit: 9 });
        assert_eq!(board.conflicts(), [pos(0, 0), pos(0, 5)]);
    }

    #[test]
    fn notes_do_not_conflict() {
        let mut board = filled(&[(0, 0, 4)]);
        board.toggle_note(pos(0, 1), 4);
        assert_eq!(board.conflicts(), []);
    }

    #[test]
    fn digits_are_completed_once_they_are_everywhere() {
        assert!(empty().completed_digits().is_empty());
        let mut board = solved();
        assert_eq!(board.completed_digits(), (1..=9).collect::<Vec<_>>());
        // It holds a 4.
        board.set(pos(0, 0), Cell::Empty);
        assert_eq!(board.completed_digits(), [1, 2, 3, 5, 6, 7, 8, 9]);
    }

    #[test]
    fn only_a_full_board_without_conflicts_is_solved() {
        assert!(!empty().is_full() && !empty().is_solved());
        assert!(solved().is_full() && solved().is_solved());

        for unfinished in [Cell::Empty, notes(&[1])] {
            let mut board = solved();
            board.set(pos(4, 4), unfinished);
            assert!(!board.is_full() && !board.is_solved());
        }

        let mut board = solved();
        board.set(pos(0, 0), Cell::Filled { digit: 5 });
        assert!(board.is_full() && !board.is_solved());
    }

    #[test]
    fn every_kind_of_cell_survives_encoding() {
        let mut givens = [0; CELLS];
        givens[0] = 5;
        let mut board = Board::puzzle(&givens);
        board.set(pos(0, 1), Cell::Filled { digit: 9 });
        board.set(pos(8, 8), notes(&[1, 3, 7]));
        assert!(board.encode().starts_with("g5,f9,.,"));
        assert!(board.encode().ends_with(",.,n137"));
        assert_eq!(Board::decode(&board.encode()), Some(board));
    }

    #[test]
    fn invalid_boards_are_refused() {
        let with_first = |token: &str| format!("{token}{}", ",.".repeat(80));
        assert_eq!(Board::decode(&with_first(".")), Some(empty()));
        // Older versions could save a cell without any notes left like this.
        assert_eq!(Board::decode(&with_first("n")), Some(empty()));
        for token in ["", "x5", "g", "g0", "g12", "f", ".1", "nx", "n0"] {
            assert_eq!(Board::decode(&with_first(token)), None, "{token}");
        }
        assert_eq!(Board::decode(""), None);
        assert_eq!(Board::decode(&".,".repeat(81)), None);
    }
}
