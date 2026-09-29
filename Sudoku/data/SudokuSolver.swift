//
//  SudokuSolver.swift
//  Sudoku
//

import Foundation

/// `level` is the hardest technique tier a puzzle may need. `minGivens` stops clue removal early.
enum Difficulty: String, CaseIterable, Codable {
    case easy, medium, hard

    var level: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard: 3
        }
    }

    var minGivens: Int {
        switch self {
        case .easy: 36
        case .medium: 30
        case .hard: 0
        }
    }
}

private let kAll = 0x1FF
private func bit(_ d: Int) -> Int { 1 << (d - 1) }

private let kRows: [[Int]] = (0..<9).map { r in (0..<9).map { c in r * 9 + c } }
private let kCols: [[Int]] = (0..<9).map { c in (0..<9).map { r in r * 9 + c } }
private let kBoxes: [[Int]] = (0..<9).map { b in (0..<9).map { k in (b / 3 * 3 + k / 3) * 9 + (b % 3 * 3 + k % 3) } }
private let kUnits: [[Int]] = kRows + kCols + kBoxes
private let kPeers: [[Int]] = (0..<81).map { i in
    var peers = Set<Int>()
    for unit in kUnits where unit.contains(i) {
        for p in unit where p != i { peers.insert(p) }
    }
    return Array(peers)
}

final class LogicSolver {
    private(set) var values: [Int]
    private var cand: [Int]

    init(_ puzzle: [Int]) {
        values = puzzle
        cand = [Int](repeating: 0, count: 81)
        for i in 0..<81 where values[i] == 0 {
            var c = kAll
            for p in kPeers[i] where values[p] != 0 { c &= ~bit(values[p]) }
            cand[i] = c
        }
    }

    private func place(_ i: Int, _ d: Int) {
        values[i] = d
        cand[i] = 0
        for p in kPeers[i] { cand[p] &= ~bit(d) }
    }

    @discardableResult
    private func eliminate(_ i: Int, _ d: Int) -> Bool {
        guard cand[i] & bit(d) != 0 else { return false }
        cand[i] &= ~bit(d)
        return true
    }

    // Level 1
    private func hiddenSingle() -> Bool {
        for u in kUnits {
            for d in 1...9 {
                let spots = u.filter { values[$0] == 0 && cand[$0] & bit(d) != 0 }
                if spots.count == 1 && !u.contains(where: { values[$0] == d }) {
                    place(spots[0], d)
                    return true
                }
            }
        }
        return false
    }

    // Level 2
    private func nakedSingle() -> Bool {
        for i in 0..<81 where values[i] == 0 && cand[i].nonzeroBitCount == 1 {
            place(i, cand[i].trailingZeroBitCount + 1)
            return true
        }
        return false
    }

    private func nakedPair() -> Bool {
        var changed = false
        for u in kUnits {
            let pairs = u.filter { values[$0] == 0 && cand[$0].nonzeroBitCount == 2 }
            for a in 0..<pairs.count {
                for b in (a + 1)..<pairs.count {
                    let m = cand[pairs[a]]
                    guard m == cand[pairs[b]] else { continue }
                    for o in u where o != pairs[a] && o != pairs[b] && values[o] == 0 {
                        for d in 1...9 where m & bit(d) != 0 {
                            if eliminate(o, d) { changed = true }
                        }
                    }
                }
            }
        }
        return changed
    }

    // pointing pairs + box/line reduction
    private func lockedCandidates() -> Bool {
        var changed = false
        for box in kBoxes {
            for d in 1...9 {
                let cells = box.filter { cand[$0] & bit(d) != 0 }
                guard cells.count >= 2 else { continue }
                let line: [Int]?
                if cells.allSatisfy({ $0 / 9 == cells[0] / 9 }) {
                    line = kRows[cells[0] / 9]
                } else if cells.allSatisfy({ $0 % 9 == cells[0] % 9 }) {
                    line = kCols[cells[0] % 9]
                } else {
                    line = nil
                }
                guard let line else { continue }
                for o in line where !box.contains(o) {
                    if eliminate(o, d) { changed = true }
                }
            }
        }
        for line in kRows + kCols {
            for d in 1...9 {
                let cells = line.filter { cand[$0] & bit(d) != 0 }
                guard cells.count >= 2 else { continue }
                let boxIdx = (cells[0] / 9 / 3) * 3 + (cells[0] % 9 / 3)
                if cells.allSatisfy({ ($0 / 9 / 3) * 3 + ($0 % 9 / 3) == boxIdx }) {
                    for o in kBoxes[boxIdx] where !line.contains(o) {
                        if eliminate(o, d) { changed = true }
                    }
                }
            }
        }
        return changed
    }

    // Level 3
    private func xWing() -> Bool {
        var changed = false
        for lines in [kRows, kCols] {
            for d in 1...9 {
                let pos: [[Int]] = lines.map { l in (0..<9).filter { cand[l[$0]] & bit(d) != 0 } }
                for a in 0..<9 {
                    guard pos[a].count == 2 else { continue }
                    for b in (a + 1)..<9 where pos[b] == pos[a] {
                        for o in 0..<9 where o != a && o != b {
                            for p in pos[a] where eliminate(lines[o][p], d) { changed = true }
                        }
                    }
                }
            }
        }
        return changed
    }

    /// Returns the hardest level needed, or nil if stuck within `maxLevel`.
    func rate(_ maxLevel: Int) -> Int? {
        let techniques: [(level: Int, apply: () -> Bool)] = [
            (1, hiddenSingle),
            (2, nakedSingle), (2, nakedPair), (2, lockedCandidates),
            (3, xWing),
            // add XY-Wing, Swordfish, coloring... as level 3
        ]
        var hardest = 1
        while values.contains(0) {
            guard let step = techniques.first(where: { $0.level <= maxLevel && $0.apply() }) else { return nil }
            hardest = max(hardest, step.level)
        }
        return hardest
    }
}
