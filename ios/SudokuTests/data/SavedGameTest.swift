//
//  SavedGameTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

private extension Sudoku {
    func toIntArray() -> [Int] {
        data.flatMap { $0 }.map { $0.digitOrNil?.value ?? 0 }
    }
}

struct SavedGameTest {
    @Test func dailySeed_firstPuzzleIsLevelAndDate() {
        #expect(dailySeed(date: "20260928", difficulty: .easy, index: 0) == "120260928")
        #expect(dailySeed(date: "20260928", difficulty: .hard, index: 0) == "320260928")
    }

    @Test func dailySeed_laterPuzzlesAppendTheirIndex() {
        #expect(dailySeed(date: "20260928", difficulty: .medium, index: 1) == "2202609281")
        #expect(dailySeed(date: "20260928", difficulty: .medium, index: 12) == "22026092812")
    }

    @Test func new_difficultiesOfTheSameDayHaveDifferentSolutions() {
        let date = "20260928"
        let solutions: [[Int]] = Difficulty.allCases.map { difficulty in
            let seed = dailySeed(date: date, difficulty: difficulty, index: 0)
            let solver = LogicSolver(SavedGame.new(difficulty: difficulty, seed: seed).sudoku.toIntArray())
            _ = solver.rate(difficulty.level)
            return solver.values
        }
        #expect(Set(solutions).count == solutions.count)
    }

    @Test func new_sameSeedGivesSamePuzzle() {
        let a = SavedGame.new(difficulty: .easy, seed: "20260928")
        let b = SavedGame.new(difficulty: .easy, seed: "20260928")
        #expect(a.sudoku == b.sudoku)
    }

    @Test func new_differentSeedGivesDifferentPuzzle() {
        let a = SavedGame.new(difficulty: .easy, seed: "20260928")
        let b = SavedGame.new(difficulty: .easy, seed: "202609281")
        #expect(a.sudoku != b.sudoku)
    }

    @Test func encode_roundTripsEveryCellKind() throws {
        let sudoku = Sudoku.empty()
            .with(row: 0, col: 0, cell: .given(Digit(5)))
            .with(row: 0, col: 1, cell: .filled(Digit(9)))
            .with(row: 8, col: 8, cell: .notes([Digit(1), Digit(3), Digit(7)]))
        #expect(try sudoku == Sudoku.decode(sudoku.encode()))
    }

    @Test func encode_roundTripsAGeneratedPuzzle() throws {
        let sudoku = SavedGame.new(difficulty: .easy, seed: "20260928").sudoku
        #expect(try sudoku == Sudoku.decode(sudoku.encode()))
    }
}
