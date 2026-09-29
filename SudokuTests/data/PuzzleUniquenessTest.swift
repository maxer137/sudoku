//
//  PuzzleUniquenessTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

struct PuzzleUniquenessTest {
    private static let puzzlesPerDifficulty = 25

    @Test func easyPuzzles_haveOneSolution() { assertUnique(.easy) }
    @Test func mediumPuzzles_haveOneSolution() { assertUnique(.medium) }
    @Test func hardPuzzles_haveOneSolution() { assertUnique(.hard) }

    @Test func countSolutions_findsSeveralForAnEmptyGrid() {
        #expect(countSolutions(Array(repeating: 0, count: 81)) == 2)
    }

    @Test func countSolutions_findsNoneForAContradiction() {
        var grid = Array(repeating: 0, count: 81)
        grid[0] = 1
        grid[1] = 1
        #expect(countSolutions(grid) == 0)
    }

    private func assertUnique(_ difficulty: Difficulty) {
        for seed in 1...Self.puzzlesPerDifficulty {
            var generator = SeededGenerator(seed: UInt64(seed))
            let sudoku = Sudoku.puzzle(target: difficulty, using: &generator)
            let grid = (0..<81).map { sudoku[$0 / 9, $0 % 9].digitOrNil?.value ?? 0 }
            #expect(countSolutions(grid) == 1, "\(difficulty) puzzle from seed \(seed)")
        }
    }
}

/// Counts the solutions of `grid` (81 cells, 0 = empty) by backtracking, stopping at `limit`.
/// Always fills the cell with the fewest candidates first to keep the search small.
private func countSolutions(_ grid: [Int], limit: Int = 2) -> Int {
    var cells = grid

    func candidates(_ i: Int) -> Int {
        let row = i / 9, col = i % 9
        let boxRow = row / 3 * 3, boxCol = col / 3 * 3
        var used = 0
        for k in 0..<9 {
            used |= (1 << cells[row * 9 + k]) | (1 << cells[k * 9 + col]) | (1 << cells[(boxRow + k / 3) * 9 + boxCol + k % 3])
        }
        return 0x3FE & ~used
    }

    func search() -> Int {
        var best = -1
        var bestCandidates = 0
        for i in 0..<81 where cells[i] == 0 {
            let c = candidates(i)
            if best == -1 || c.nonzeroBitCount < bestCandidates.nonzeroBitCount {
                best = i
                bestCandidates = c
            }
        }
        guard best != -1 else { return 1 }
        var found = 0
        for d in 1...9 where bestCandidates & (1 << d) != 0 {
            cells[best] = d
            found += search()
            cells[best] = 0
            if found >= limit { break }
        }
        return found
    }

    for i in 0..<81 where cells[i] != 0 {
        let d = cells[i]
        cells[i] = 0
        let allowed = candidates(i) & (1 << d) != 0
        cells[i] = d
        if !allowed { return 0 }
    }
    return search()
}
