//
//  Board.swift
//  Sudoku
//

import SudokuCore

/// The number of rows and columns.
nonisolated let boardSize = 9

extension Pos {
    nonisolated init(row: Int, col: Int) {
        self.init(row: Int32(row), col: Int32(col))
    }

    /// The place of a cell that is counted row by row.
    nonisolated init(cell: Int) {
        self.init(row: cell / boardSize, col: cell % boardSize)
    }

    nonisolated var cell: Int { Int(row) * boardSize + Int(col) }
}

extension Cell {
    nonisolated var digitOrNil: Int32? {
        switch self {
        case .empty, .notes: nil
        case .filled(let digit), .given(let digit): digit
        }
    }
}
