//
//  Sudoku.swift
//  Sudoku
//

import Foundation

struct Pos: Hashable {
    let row: Int
    let col: Int
}

struct Digit: Hashable {
    let value: Int

    init(_ value: Int) {
        precondition((1...9).contains(value), "Value of cell must be 1..9, got \(value)")
        self.value = value
    }
}

enum Cell: Equatable {
    case empty
    case filled(Digit)
    case given(Digit)
    case notes(Set<Digit>)
}

extension Cell {
    var digitOrNil: Digit? {
        switch self {
        case .empty, .notes: nil
        case .filled(let digit), .given(let digit): digit
        }
    }

    var isEditable: Bool {
        if case .given = self { return false }
        return true
    }
}

private enum Unit: Hashable { case row(Int), col(Int), box(Int) }

struct Sudoku: Equatable {
    static let size = 9

    let data: [[Cell]]

    init(data: [[Cell]]) {
        precondition(
            data.count == Self.size && data.allSatisfy { $0.count == Self.size },
            "Sudoku must be \(Self.size)x\(Self.size)"
        )
        self.data = data
    }

    subscript(row: Int, col: Int) -> Cell {
        data[row][col]
    }

    func with(row: Int, col: Int, cell: Cell) -> Sudoku {
        guard self[row, col].isEditable else { return self }   // locked, ignore
        var newData = data
        newData[row][col] = cell
        return Sudoku(data: newData)
    }

    /// Adds `digit` to the cell's notes, or removes it if already noted.
    func toggleNote(row: Int, col: Int, digit: Digit) -> Sudoku {
        var notes: Set<Digit> = if case .notes(let existing) = self[row, col] { existing } else { [] }
        if notes.contains(digit) { notes.remove(digit) } else { notes.insert(digit) }
        return with(row: row, col: col, cell: notes.isEmpty ? .empty : .notes(notes))
    }

    /// Every cell whose digit also appears elsewhere in its row, column or 3x3 box.
    func conflicts() -> Set<Pos> {
        struct Key: Hashable { let unit: Unit; let digit: Digit }
        let positions = (0..<Self.size).flatMap { r in (0..<Self.size).map { c in Pos(row: r, col: c) } }
        // each unit is keyed by kind and index so row 0 and column 0 don't collide
        let unitsOf: [(Pos) -> Unit] = [
            { .row($0.row) },
            { .col($0.col) },
            { .box($0.row / 3 * 3 + $0.col / 3) },
        ]
        var result = Set<Pos>()
        for unitOf in unitsOf {
            var groups: [Key: [Pos]] = [:]
            for pos in positions {
                guard let digit = self[pos.row, pos.col].digitOrNil else { continue }
                groups[Key(unit: unitOf(pos), digit: digit), default: []].append(pos)
            }
            for group in groups.values where group.count > 1 {
                result.formUnion(group)
            }
        }
        return result
    }

    func completedDigits() -> Set<Digit> {
        var counts: [Digit: Int] = [:]
        for row in data {
            for cell in row {
                if let digit = cell.digitOrNil { counts[digit, default: 0] += 1 }
            }
        }
        return Set(counts.filter { $0.value >= Self.size }.keys)
    }

    var isFull: Bool {
        data.allSatisfy { row in row.allSatisfy { $0.digitOrNil != nil } }
    }

    var isSolved: Bool {
        isFull && conflicts().isEmpty
    }
}

extension Sudoku {
    static func empty() -> Sudoku {
        Sudoku(data: Array(repeating: Array(repeating: .empty, count: size), count: size))
    }

    /// Every cell gets a random digit. Almost certainly NOT a valid sudoku.
    static func random<R: RandomNumberGenerator>(using generator: inout R) -> Sudoku {
        Sudoku(data: (0..<size).map { _ in (0..<size).map { _ in .filled(Digit(Int.random(in: 1...9, using: &generator))) } })
    }

    /// A random valid solved grid.
    static func randomSolved<R: RandomNumberGenerator>(using generator: inout R) -> Sudoku {
        let digits = Array(1...9).shuffled(using: &generator)

        func order() -> [Int] {
            (0...2).shuffled(using: &generator).flatMap { g in
                (0...2).shuffled(using: &generator).map { g * 3 + $0 }
            }
        }

        let rows = order()
        let cols = order()
        let data = rows.map { r in
            cols.map { c in Cell.filled(Digit(digits[(3 * (r % 3) + r / 3 + c) % 9])) }
        }
        return Sudoku(data: data)
    }

    static func randomSolved() -> Sudoku {
        var generator = SystemRandomNumberGenerator()
        return randomSolved(using: &generator)
    }

    static func puzzle<R: RandomNumberGenerator>(target: Difficulty, using generator: inout R) -> Sudoku {
        while true {
            let solved = randomSolved(using: &generator)
            var grid = (0..<81).map { solved[$0 / size, $0 % size].digitOrNil?.value ?? 0 }

            var givens = 81
            for i in (0..<81).shuffled(using: &generator) {
                let d = grid[i]
                grid[i] = 0
                // keep the removal only if a solver capped at the target tier still finishes it
                guard let level = LogicSolver(grid).rate(target.level) else {
                    grid[i] = d
                    continue
                }
                givens -= 1
                if givens <= target.minGivens && level == target.level { break }
            }

            // floor check: the puzzle must actually need the target tier
            guard LogicSolver(grid).rate(target.level) == target.level else { continue }

            let data = (0..<size).map { r in
                (0..<size).map { c -> Cell in
                    let v = grid[r * size + c]
                    return v != 0 ? .given(Digit(v)) : .empty
                }
            }
            return Sudoku(data: data)
        }
    }

    static func puzzle(target: Difficulty) -> Sudoku {
        var generator = SystemRandomNumberGenerator()
        return puzzle(target: target, using: &generator)
    }
}
