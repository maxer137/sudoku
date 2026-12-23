//
//  SudokuSolvedTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

struct SudokuSolvedTest {
    private let solved: Sudoku = {
        var generator = SeededGenerator(seed: 1)
        return Sudoku.randomSolved(using: &generator)
    }()

    @Test func emptyGrid_isNotFullOrSolved() {
        #expect(!Sudoku.empty().isFull)
        #expect(!Sudoku.empty().isSolved)
    }

    @Test func validGrid_isSolved() {
        #expect(solved.isFull)
        #expect(solved.isSolved)
    }

    @Test func gridWithOneEmptyCell_isNotFull() {
        let sudoku = solved.with(row: 4, col: 4, cell: .empty)
        #expect(!sudoku.isFull)
        #expect(!sudoku.isSolved)
    }

    @Test func gridWithNotes_isNotFull() {
        let sudoku = solved.with(row: 4, col: 4, cell: .notes([Digit(1)]))
        #expect(!sudoku.isFull)
    }

    @Test func fullGridWithAMistake_isNotSolved() {
        let digit = solved[0, 0].digitOrNil!.value
        let wrong = Digit(digit % 9 + 1)
        let sudoku = solved.with(row: 0, col: 0, cell: .filled(wrong))
        #expect(sudoku.isFull)
        #expect(!sudoku.isSolved)
    }
}
