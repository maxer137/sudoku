//
//  SudokuCompletedDigitsTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

struct SudokuCompletedDigitsTest {
    private let solved: Sudoku = {
        var generator = SeededGenerator(seed: 1)
        return Sudoku.randomSolved(using: &generator)
    }()

    @Test func emptyGrid_hasNoCompletedDigits() {
        #expect(Sudoku.empty().completedDigits().isEmpty)
    }

    @Test func solvedGrid_hasAllDigitsCompleted() {
        #expect(solved.completedDigits() == Set((1...9).map(Digit.init)))
    }

    @Test func clearingACell_uncompletesItsDigit() {
        let digit = solved[0, 0].digitOrNil!
        let sudoku = solved.with(row: 0, col: 0, cell: .empty)
        #expect(sudoku.completedDigits() == Set((1...9).map(Digit.init)).subtracting([digit]))
    }
}
