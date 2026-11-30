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

/// The tables above, flattened to raw memory. Generating one hard puzzle takes thousands of calls
/// to `LogicSolver.rate`, and nested arrays and closures made those very slow in debug builds.
private enum Table {
    static let units = flatten(kUnits)   // 27 * 9
    static let peers = flatten(kPeers)   // 81 * 20
    static let boxOf = flatten([(0..<81).map { $0 / 27 * 3 + $0 % 9 / 3 }])

    private static func flatten(_ nested: [[Int]]) -> UnsafePointer<Int> {
        let flat = nested.flatMap { $0 }
        let pointer = UnsafeMutablePointer<Int>.allocate(capacity: flat.count)
        pointer.initialize(from: flat, count: flat.count)
        return UnsafePointer(pointer)   // never freed, it's used for as long as the app runs
    }
}

final class LogicSolver {
    private let digits: UnsafeMutablePointer<Int>
    private let cand: UnsafeMutablePointer<Int>
    private let units = Table.units
    private let peers = Table.peers
    private let boxOf = Table.boxOf
    private var remaining = 0

    var values: [Int] { Array(UnsafeBufferPointer(start: digits, count: 81)) }

    init(_ puzzle: [Int]) {
        precondition(puzzle.count == 81)
        digits = .allocate(capacity: 81)
        cand = .allocate(capacity: 81)
        digits.initialize(from: puzzle, count: 81)
        cand.initialize(repeating: 0, count: 81)
        var i = 0
        while i < 81 {
            if digits[i] == 0 {
                remaining += 1
                var c = kAll
                var k = i * 20
                let end = k + 20
                while k < end {
                    let d = digits[peers[k]]
                    if d != 0 { c &= ~(1 << (d - 1)) }
                    k += 1
                }
                cand[i] = c
            }
            i += 1
        }
    }

    deinit {
        digits.deallocate()
        cand.deallocate()
    }

    private func place(_ i: Int, mask: Int) {
        digits[i] = mask.trailingZeroBitCount + 1
        cand[i] = 0
        remaining -= 1
        var k = i * 20
        let end = k + 20
        while k < end {
            cand[peers[k]] &= ~mask
            k += 1
        }
    }

    // Level 1
    private func hiddenSingle() -> Bool {
        var u = 0
        while u < 243 {
            // digits that fit at least one cell, at least two cells, or are already placed
            var once = 0, twice = 0, placed = 0
            var k = u
            while k < u + 9 {
                let cell = units[k]
                let c = cand[cell]
                twice |= once & c
                once |= c
                let d = digits[cell]
                if d != 0 { placed |= 1 << (d - 1) }
                k += 1
            }
            let singles = once & ~twice & ~placed
            if singles != 0 {
                let mask = singles & -singles   // lowest digit first
                k = u
                while k < u + 9 {
                    if cand[units[k]] & mask != 0 {
                        place(units[k], mask: mask)
                        return true
                    }
                    k += 1
                }
            }
            u += 9
        }
        return false
    }

    // Level 2
    private func nakedSingle() -> Bool {
        var i = 0
        while i < 81 {
            let c = cand[i]
            if c != 0 && c & (c - 1) == 0 {
                place(i, mask: c)
                return true
            }
            i += 1
        }
        return false
    }

    private func nakedPair() -> Bool {
        var changed = false
        var u = 0
        while u < 243 {
            // positions in the unit that had two candidates to begin with
            var pairs = 0
            var k = 0
            while k < 9 {
                let c = cand[units[u + k]]
                let rest = c & (c - 1)
                if c != 0 && rest != 0 && rest & (rest - 1) == 0 { pairs |= 1 << k }
                k += 1
            }
            var first = pairs
            while first != 0 {
                let a = units[u + first.trailingZeroBitCount]
                first &= first - 1
                var second = first
                while second != 0 {
                    let b = units[u + second.trailingZeroBitCount]
                    second &= second - 1
                    let m = cand[a]
                    if m != cand[b] { continue }
                    k = 0
                    while k < 9 {
                        let o = units[u + k]
                        if o != a && o != b && cand[o] & m != 0 {
                            cand[o] &= ~m
                            changed = true
                        }
                        k += 1
                    }
                }
            }
            u += 9
        }
        return changed
    }

    // pointing pairs + box/line reduction
    private func lockedCandidates() -> Bool {
        var changed = false
        var box = 0
        while box < 9 {
            let cells = (18 + box) * 9
            // which digits fit each row and column of the box
            var r0 = 0, r1 = 0, r2 = 0, c0 = 0, c1 = 0, c2 = 0, once = 0, twice = 0
            var k = 0
            while k < 9 {
                let c = cand[units[cells + k]]
                twice |= once & c
                once |= c
                if k < 3 { r0 |= c } else if k < 6 { r1 |= c } else { r2 |= c }
                let col = k % 3
                if col == 0 { c0 |= c } else if col == 1 { c1 |= c } else { c2 |= c }
                k += 1
            }
            if twice != 0 {
                let row = box / 3 * 3, col = 9 + box % 3 * 3
                if clear(r0 & ~r1 & ~r2 & twice, line: row, outside: box) { changed = true }
                if clear(r1 & ~r0 & ~r2 & twice, line: row + 1, outside: box) { changed = true }
                if clear(r2 & ~r0 & ~r1 & twice, line: row + 2, outside: box) { changed = true }
                if clear(c0 & ~c1 & ~c2 & twice, line: col, outside: box) { changed = true }
                if clear(c1 & ~c0 & ~c2 & twice, line: col + 1, outside: box) { changed = true }
                if clear(c2 & ~c0 & ~c1 & twice, line: col + 2, outside: box) { changed = true }
            }
            box += 1
        }
        var line = 0
        while line < 18 {
            let cells = line * 9
            // which digits fit each third of the line
            var s0 = 0, s1 = 0, s2 = 0, once = 0, twice = 0
            var k = 0
            while k < 9 {
                let c = cand[units[cells + k]]
                twice |= once & c
                once |= c
                if k < 3 { s0 |= c } else if k < 6 { s1 |= c } else { s2 |= c }
                k += 1
            }
            if twice != 0 {
                if clear(s0 & ~s1 & ~s2 & twice, box: boxOf[units[cells]], outside: line) { changed = true }
                if clear(s1 & ~s0 & ~s2 & twice, box: boxOf[units[cells + 3]], outside: line) { changed = true }
                if clear(s2 & ~s0 & ~s1 & twice, box: boxOf[units[cells + 6]], outside: line) { changed = true }
            }
            line += 1
        }
        return changed
    }

    /// Rules out `mask` in the cells of `line` (0-8 rows, 9-17 columns) that aren't in box `outside`.
    private func clear(_ mask: Int, line: Int, outside: Int) -> Bool {
        if mask == 0 { return false }
        var changed = false
        var k = line * 9
        let end = k + 9
        while k < end {
            let cell = units[k]
            if boxOf[cell] != outside && cand[cell] & mask != 0 {
                cand[cell] &= ~mask
                changed = true
            }
            k += 1
        }
        return changed
    }

    /// Rules out `mask` in the cells of `box` that aren't in line `outside` (0-8 rows, 9-17 columns).
    private func clear(_ mask: Int, box: Int, outside: Int) -> Bool {
        if mask == 0 { return false }
        var changed = false
        var k = (18 + box) * 9
        let end = k + 9
        while k < end {
            let cell = units[k]
            let isInLine = outside < 9 ? cell / 9 == outside : cell % 9 == outside - 9
            if !isInLine && cand[cell] & mask != 0 {
                cand[cell] &= ~mask
                changed = true
            }
            k += 1
        }
        return changed
    }

    // Level 3
    private func xWing() -> Bool {
        var changed = false
        var kind = 0
        while kind < 2 {
            let lines = kind * 81
            var mask = 1
            while mask <= kAll {
                // for each line, the positions (bits 0-8) where the digit is still a candidate
                withUnsafeTemporaryAllocation(of: Int.self, capacity: 9) { spots in
                    let pos = spots.baseAddress!
                    var l = 0
                    while l < 9 {
                        var bits = 0
                        var k = 0
                        while k < 9 {
                            if cand[units[lines + l * 9 + k]] & mask != 0 { bits |= 1 << k }
                            k += 1
                        }
                        pos[l] = bits
                        l += 1
                    }
                    var a = 0
                    while a < 9 {
                        let wing = pos[a]
                        let rest = wing & (wing - 1)
                        if wing != 0 && rest != 0 && rest & (rest - 1) == 0 {
                            let p = wing.trailingZeroBitCount, q = rest.trailingZeroBitCount
                            var b = a + 1
                            while b < 9 {
                                if pos[b] == wing {
                                    var o = 0
                                    while o < 9 {
                                        if o != a && o != b {
                                            let first = units[lines + o * 9 + p], second = units[lines + o * 9 + q]
                                            if (cand[first] | cand[second]) & mask != 0 {
                                                cand[first] &= ~mask
                                                cand[second] &= ~mask
                                                changed = true
                                            }
                                        }
                                        o += 1
                                    }
                                }
                                b += 1
                            }
                        }
                        a += 1
                    }
                }
                mask <<= 1
            }
            kind += 1
        }
        return changed
    }

    /// Returns the hardest level needed, or nil if stuck within `maxLevel`.
    func rate(_ maxLevel: Int) -> Int? {
        var hardest = 1
        while remaining > 0 {
            if hiddenSingle() { continue }
            if maxLevel >= 2 && (nakedSingle() || nakedPair() || lockedCandidates()) {
                hardest = max(hardest, 2)
            } else if maxLevel >= 3 && xWing() {
                // add XY-Wing, Swordfish, coloring... as level 3
                hardest = 3
            } else {
                return nil
            }
        }
        return hardest
    }
}
