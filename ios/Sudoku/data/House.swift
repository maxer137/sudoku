//
//  House.swift
//  Sudoku
//

import Foundation

enum HouseKind: Hashable { case row, column, box }

/// A row, column or 3x3 box: nine cells that together hold every digit once.
struct House: Hashable {
    let kind: HouseKind
    let index: Int

    var positions: [Pos] { cells.map { Pos(cell: $0) } }

    var cells: [Int] {
        switch kind {
        case .row: kRows[index]
        case .column: kCols[index]
        case .box: kBoxes[index]
        }
    }

    static let rows = (0..<9).map { House(kind: .row, index: $0) }
    static let columns = (0..<9).map { House(kind: .column, index: $0) }
    static let boxes = (0..<9).map { House(kind: .box, index: $0) }

    // boxes first, since those are the easiest to scan
    static let all = boxes + rows + columns

    static func boxOf(_ cell: Int) -> House { boxes[cell / 9 / 3 * 3 + cell % 9 / 3] }
}

extension Pos {
    init(cell: Int) {
        self.init(row: cell / 9, col: cell % 9)
    }

    var cell: Int { row * 9 + col }
}

extension Sudoku {
    /// The digit of every cell, row by row, with 0 for cells without one.
    func toValues() -> [Int] {
        data.flatMap { $0 }.map { $0.digitOrNil?.value ?? 0 }
    }

    /// The solved digits, row by row, or nil if the givens can't be solved with the known techniques.
    func solution() -> [Int]? {
        let givens = data.flatMap { $0 }.map { cell in
            if case .given(let digit) = cell { digit.value } else { 0 }
        }
        let solver = LogicSolver(givens)
        guard solver.rate(Difficulty.hard.level) != nil else { return nil }
        return solver.values
    }
}
