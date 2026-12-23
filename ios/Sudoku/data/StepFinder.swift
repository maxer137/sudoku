//
//  StepFinder.swift
//  Sudoku
//

import Foundation

/// `digit` as a possibility for `cell`.
struct Candidate: Hashable {
    let cell: Int
    let digit: Int
}

enum Technique: CaseIterable { case hiddenSingle, nakedSingle, lockedCandidates, nakedPair, xWing }

/// One logical deduction, either placing a digit or ruling out candidates.
///
/// The deduction holds because every candidate in `requires` is already ruled out.
struct Step {
    let technique: Technique
    /// Where the pattern is. For locked candidates: where it is, then where it rules things out.
    let houses: [House]
    let cells: [Int]
    let digits: [Int]
    var placement: Candidate? = nil
    var eliminations: [Candidate] = []
    let requires: [Candidate]
}

/// Solves a board one explainable `Step` at a time, easiest technique first.
///
/// The same board always gives the same steps, so nothing here may depend on the order of a
/// `Set` or `Dictionary`.
struct StepFinder {
    private(set) var values: [Int]
    private var open: [[Bool]]

    init(_ board: [Int]) {
        values = board
        open = (0..<81).map { cell in
            (0...9).map { d in d > 0 && board[cell] == 0 && kPeers[cell].allSatisfy { board[$0] != d } }
        }
    }

    func isOpen(_ candidate: Candidate) -> Bool { open[candidate.cell][candidate.digit] }

    func digits(of cell: Int) -> [Int] { (1...9).filter { open[cell][$0] } }

    func spots(for digit: Int, in house: House) -> [Int] { house.cells.filter { open[$0][digit] } }

    mutating func apply(_ step: Step) {
        if let placement = step.placement {
            values[placement.cell] = placement.digit
            open[placement.cell] = Array(repeating: false, count: 10)
            for p in kPeers[placement.cell] { open[p][placement.digit] = false }
        }
        for candidate in step.eliminations { open[candidate.cell][candidate.digit] = false }
    }

    func next() -> Step? {
        hiddenSingle() ?? nakedSingle() ?? lockedCandidates() ?? nakedPair() ?? xWing()
    }

    private func hiddenSingle() -> Step? {
        for house in House.all {
            for d in 1...9 {
                let spots = spots(for: d, in: house)
                guard spots.count == 1, !house.cells.contains(where: { values[$0] == d }) else { continue }
                let cell = spots[0]
                return Step(
                    technique: .hiddenSingle,
                    houses: [house],
                    cells: [cell],
                    digits: [d],
                    placement: Candidate(cell: cell, digit: d),
                    requires: house.cells.filter { $0 != cell }.map { Candidate(cell: $0, digit: d) }
                )
            }
        }
        return nil
    }

    private func nakedSingle() -> Step? {
        for cell in 0..<81 {
            let digits = digits(of: cell)
            guard digits.count == 1 else { continue }
            let d = digits[0]
            return Step(
                technique: .nakedSingle,
                houses: [House.boxOf(cell)],
                cells: [cell],
                digits: [d],
                placement: Candidate(cell: cell, digit: d),
                requires: (1...9).filter { $0 != d }.map { Candidate(cell: cell, digit: $0) }
            )
        }
        return nil
    }

    /// All spots for a digit in one house share a second house, so the rest of that one can't have it.
    private func lockedCandidates() -> Step? {
        for source in House.all {
            for d in 1...9 {
                let spots = spots(for: d, in: source)
                guard spots.count >= 2 else { continue }
                for target in House.all where target != source {
                    let targetCells = target.cells
                    guard spots.allSatisfy(targetCells.contains) else { continue }
                    let eliminations = self.spots(for: d, in: target)
                        .filter { !spots.contains($0) }
                        .map { Candidate(cell: $0, digit: d) }
                    guard !eliminations.isEmpty else { continue }
                    return Step(
                        technique: .lockedCandidates,
                        houses: [source, target],
                        cells: spots,
                        digits: [d],
                        eliminations: eliminations,
                        requires: source.cells.filter { !spots.contains($0) }.map { Candidate(cell: $0, digit: d) }
                    )
                }
            }
        }
        return nil
    }

    private func nakedPair() -> Step? {
        for house in House.all {
            let candidates = house.cells
                .map { (cell: $0, digits: digits(of: $0)) }
                .filter { $0.digits.count == 2 }
            for (i, first) in candidates.enumerated() {
                let cells = candidates.filter { $0.digits == first.digits }.map(\.cell)
                // only look at each pair once, from its first cell
                guard cells.count == 2, !candidates[..<i].contains(where: { $0.digits == first.digits }) else { continue }
                let eliminations = house.cells
                    .filter { !cells.contains($0) }
                    .flatMap { cell in first.digits.map { Candidate(cell: cell, digit: $0) } }
                    .filter(isOpen)
                guard !eliminations.isEmpty else { continue }
                let others = (1...9).filter { !first.digits.contains($0) }
                return Step(
                    technique: .nakedPair,
                    houses: [house],
                    cells: cells,
                    digits: first.digits,
                    eliminations: eliminations,
                    requires: cells.flatMap { cell in others.map { Candidate(cell: cell, digit: $0) } }
                )
            }
        }
        return nil
    }

    private func xWing() -> Step? {
        for lines in [House.rows, House.columns] {
            for d in 1...9 {
                // for each line, where along it (0...8) d can still go
                let spots = lines.map { line in (0..<9).filter { open[line.cells[$0]][d] } }
                for a in 0..<9 where spots[a].count == 2 {
                    for b in (a + 1)..<9 where spots[b] == spots[a] {
                        let wing = [lines[a], lines[b]]
                        let eliminations = lines
                            .filter { !wing.contains($0) }
                            .flatMap { line in spots[a].map { Candidate(cell: line.cells[$0], digit: d) } }
                            .filter(isOpen)
                        guard !eliminations.isEmpty else { continue }
                        let cells = wing.flatMap { line in spots[a].map { line.cells[$0] } }
                        return Step(
                            technique: .xWing,
                            houses: wing,
                            cells: cells,
                            digits: [d],
                            eliminations: eliminations,
                            requires: wing.flatMap(\.cells)
                                .filter { !cells.contains($0) }
                                .map { Candidate(cell: $0, digit: d) }
                        )
                    }
                }
            }
        }
        return nil
    }
}
