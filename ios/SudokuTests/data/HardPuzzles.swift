//
//  HardPuzzles.swift
//  SudokuTests
//

@testable import Sudoku

/// Puzzles made by `Sudoku.puzzle(target: .hard)`, which is too slow to run in every test.
/// Together they need every technique.
@MainActor
enum HardPuzzles {
    static let all = [
        "9...2.5.1.1.7............94..6.5..72...4.26..7....8...17..4...5.5.9..2..4..8.....",
        "........6.51...7..8....4.15.8971..6....8.........3.49...8..7...61..98...5.......3",
        ".283..61.7...1.8..........3....4.9.7..9.8..4..53......9.......8..1.3.7.....49.1..",
        "..2.5..6.........7..4.791...8.7...19....9....1.5..4.....6.25.3...8.4...25.....6..",
        "37..1..........5.....8.6..92...6....9.6.7.25......5.8.....3.6...1....7.8.2.7.9...",
        ".4...2...8....92.....6....14....3.2.......3..79...8.5458...7.....732......6.....9",
    ].map(parse)

    private static func parse(_ text: String) -> Sudoku {
        let cells = text.map { char -> Cell in char.wholeNumberValue.map { .given(Digit($0)) } ?? .empty }
        return Sudoku(data: (0..<9).map { Array(cells[$0 * 9..<$0 * 9 + 9]) })
    }
}

@MainActor
extension Sudoku {
    func fill(_ cell: Int, _ value: Int) -> Sudoku {
        with(row: cell / 9, col: cell % 9, cell: .filled(Digit(value)))
    }
}
