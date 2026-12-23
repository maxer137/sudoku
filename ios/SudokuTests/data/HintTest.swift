//
//  HintTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

@MainActor
struct HintTest {
    @Test func steps_onlyEverDeduceTheTruth_andFinishEveryPuzzle() throws {
        for puzzle in HardPuzzles.all {
            let solution = try #require(puzzle.solution())
            var finder = StepFinder(puzzle.toValues())
            while finder.values.contains(0) {
                let step = try #require(finder.next(), "stuck")
                if let placement = step.placement {
                    #expect(solution[placement.cell] == placement.digit)
                }
                #expect(step.eliminations.allSatisfy { solution[$0.cell] != $0.digit })
                finder.apply(step)
            }
        }
    }

    @Test func findHint_hardPuzzlesUseEveryTechnique() throws {
        var techniques = Set<Technique>()
        for puzzle in HardPuzzles.all {
            let solution = try #require(puzzle.solution())
            var board = puzzle
            var skipped = Set<Hint>()
            while !board.isSolved {
                let hint = try found(board, skipped: skipped)
                techniques.insert(hint.technique)
                if hint.placesDigit {
                    board = try follow(hint, on: board, solution: solution)
                } else {
                    #expect(skipped.insert(hint).inserted, "repeated hint")
                }
            }
        }
        #expect(techniques == Set(Technique.allCases))
    }

    @Test func findHint_neverGivesTheCellTogetherWithItsDigit() throws {
        for puzzle in HardPuzzles.all {
            let solution = try #require(puzzle.solution())
            var board = puzzle
            var skipped = Set<Hint>()
            while !board.isSolved {
                let hint = try found(board, skipped: skipped)
                if hint.placesDigit {
                    #expect(hint.cells.isEmpty || hint.digits.isEmpty)
                    board = try follow(hint, on: board, solution: solution)
                } else {
                    skipped.insert(hint)
                }
            }
        }
    }

    @Test func findHint_sameBoardGivesSameHint() throws {
        let board = try boardNeedingElimination()
        let first = board.findHint(skipped: [])
        for _ in 0..<5 { #expect(board.findHint(skipped: []) == first) }
    }

    @Test func findHint_leavesOutEliminationsAlreadyInTheNotes() throws {
        // from a hard board that needs an elimination, note exactly the candidates that remain true
        let board = try boardNeedingElimination()
        let solution = try #require(board.solution())
        var noted = board
        for cell in 0..<81 where board[cell / 9, cell % 9] == .empty {
            noted = noted.toggleNote(row: cell / 9, col: cell % 9, digit: Digit(solution[cell]))
        }
        #expect(try found(noted, skipped: []).placesDigit)
    }

    @Test func findHint_keepsEliminationsStillInTheNotes() throws {
        let board = try boardNeedingElimination()
        let all = Cell.notes(Set((1...9).map { Digit($0) }))
        var noted = board
        for cell in 0..<81 where board[cell / 9, cell % 9] == .empty {
            noted = noted.with(row: cell / 9, col: cell % 9, cell: all)
        }
        #expect(try found(board, skipped: []) == found(noted, skipped: []))
    }

    @Test func findHint_wrongDigitGivesNoHint() throws {
        let puzzle = HardPuzzles.all[0]
        let solution = try #require(puzzle.solution())
        let cell = try #require(puzzle.toValues().firstIndex(of: 0))
        #expect(puzzle.fill(cell, solution[cell] % 9 + 1).findHint(skipped: []) == .hasMistakes)
    }

    @Test func findHint_unsolvableGivensHaveNoHint() {
        #expect(Sudoku.empty().findHint(skipped: []) == .unavailable)
    }

    private struct NoHint: Error {}

    private func found(_ board: Sudoku, skipped: Set<Hint>) throws -> Hint {
        guard case .found(let hint) = board.findHint(skipped: skipped) else { throw NoHint() }
        return hint
    }

    /// Places the digit that `hint` is about.
    private func follow(_ hint: Hint, on board: Sudoku, solution: [Int]) throws -> Sudoku {
        let cell = try #require(
            hint.cells.first?.cell ?? hint.houses[0].cells.first { solution[$0] == hint.digits.first?.value }
        )
        return board.fill(cell, solution[cell])
    }

    private func boardNeedingElimination() throws -> Sudoku {
        for puzzle in HardPuzzles.all {
            let solution = try #require(puzzle.solution())
            var board = puzzle
            while !board.isSolved {
                let hint = try found(board, skipped: [])
                if !hint.placesDigit { return board }
                board = try follow(hint, on: board, solution: solution)
            }
        }
        throw NoHint()
    }
}
