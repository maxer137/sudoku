//
//  SudokuConflictsTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

struct SudokuConflictsTest {
    private func filled(_ value: Int) -> Cell { .filled(Digit(value)) }

    @Test func conflicts_emptyGridHasNone() {
        #expect(Sudoku.empty().conflicts().isEmpty)
    }

    @Test func conflicts_sameDigitInRow() {
        let sudoku = Sudoku.empty().with(row: 4, col: 0, cell: filled(2)).with(row: 4, col: 8, cell: filled(2))
        #expect(sudoku.conflicts() == Set([Pos(row: 4, col: 0), Pos(row: 4, col: 8)]))
    }

    @Test func conflicts_sameDigitInColumn() {
        let sudoku = Sudoku.empty().with(row: 0, col: 3, cell: filled(7)).with(row: 8, col: 3, cell: filled(7))
        #expect(sudoku.conflicts() == Set([Pos(row: 0, col: 3), Pos(row: 8, col: 3)]))
    }

    @Test func conflicts_sameDigitInBox() {
        let sudoku = Sudoku.empty().with(row: 0, col: 0, cell: filled(5)).with(row: 2, col: 2, cell: filled(5))
        #expect(sudoku.conflicts() == Set([Pos(row: 0, col: 0), Pos(row: 2, col: 2)]))
    }

    @Test func conflicts_differentDigitsDontConflict() {
        let sudoku = Sudoku.empty().with(row: 0, col: 0, cell: filled(1)).with(row: 0, col: 1, cell: filled(2))
        #expect(sudoku.conflicts().isEmpty)
    }

    @Test func conflicts_sameDigitInUnrelatedCellsIsFine() {
        let sudoku = Sudoku.empty().with(row: 0, col: 0, cell: filled(3)).with(row: 4, col: 4, cell: filled(3))
        #expect(sudoku.conflicts().isEmpty)
    }

    @Test func conflicts_includesGivens() {
        var data = Array(repeating: Array(repeating: Cell.empty, count: Sudoku.size), count: Sudoku.size)
        data[0][0] = .given(Digit(9))
        let sudoku = Sudoku(data: data).with(row: 0, col: 5, cell: filled(9))
        #expect(sudoku.conflicts() == Set([Pos(row: 0, col: 0), Pos(row: 0, col: 5)]))
    }

    @Test func conflicts_ignoresNotes() {
        let sudoku = Sudoku.empty().with(row: 0, col: 0, cell: filled(4)).toggleNote(row: 0, col: 1, digit: Digit(4))
        #expect(sudoku.conflicts().isEmpty)
    }
}
