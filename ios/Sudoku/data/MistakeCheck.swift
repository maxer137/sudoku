//
//  MistakeCheck.swift
//  Sudoku
//

import Foundation

/// Proof that a board can't be completed.
enum Problem: Equatable {
    /// `house` holds `digit` more than once.
    case repeated(house: House, digit: Digit)
    /// `house` still needs `digit`, but has no cell left for it.
    case noPlace(house: House, digit: Digit)
    /// No digit fits the empty cell at `pos`.
    case noDigit(pos: Pos)
}

/// A consequence of a wrong digit: evidence that it is wrong, without saying which it is.
struct Symptom: Equatable {
    let problem: Problem
    /// Whether the board shows this already, rather than after filling in some more digits.
    let isVisible: Bool
}

enum CheckResult: Equatable {
    case correct
    /// The digit at `pos` is wrong, which causes `symptom` if there is one.
    case mistake(symptom: Symptom?, pos: Pos)
    case unavailable
}

extension Sudoku {
    /// Compares the player's digits (not their notes) to the solution.
    func check() -> CheckResult {
        guard let solution = solution(), let mistakes = mistakes()?.map(\.cell) else { return .unavailable }
        guard let first = mistakes.first else { return .correct }

        let (symptom, culprit) = explain(board: toValues(), solution: solution, mistakes: mistakes)
        return .mistake(symptom: symptom, pos: Pos(cell: culprit ?? first))
    }
}

/// Reasons on from `board` until something breaks. Returns what did, and the mistake behind it.
private func explain(board: [Int], solution: [Int], mistakes: [Int]) -> (symptom: Symptom?, culprit: Int?) {
    // a deduction that ruled out the truth can only have gone wrong because of a mistake: either
    // the cell in question holds one, or one that it can see holds the digit it should have had
    func culprit(_ ruledOut: [Candidate]) -> Int? {
        let truths = ruledOut.filter { solution[$0.cell] == $0.digit }
        return mistakes.first { m in
            truths.contains { $0.cell == m || (kPeers[m].contains($0.cell) && $0.digit == board[m]) }
        }
    }

    if let (house, d) = repeatedDigit(board) {
        let culprit = mistakes.first { house.cells.contains($0) && board[$0] == d }
        return (Symptom(problem: .repeated(house: house, digit: Digit(d)), isVisible: true), culprit)
    }

    var finder = StepFinder(board)
    var found: Int?
    var isVisible = true
    while true {
        if let (problem, ruledOut) = finder.deadEnd() {
            return (Symptom(problem: problem, isVisible: isVisible), found ?? culprit(ruledOut))
        }
        guard let step = finder.next() else { return (nil, found) }
        if found == nil { found = culprit(step.requires) }
        finder.apply(step)
        isVisible = false
    }
}

private func repeatedDigit(_ board: [Int]) -> (house: House, digit: Int)? {
    for house in House.all {
        for d in 1...9 where house.cells.filter({ board[$0] == d }).count > 1 {
            return (house, d)
        }
    }
    return nil
}

private extension StepFinder {
    /// A cell or house that can't be completed anymore, and the candidates it's lacking.
    func deadEnd() -> (problem: Problem, ruledOut: [Candidate])? {
        for house in House.all {
            for d in 1...9 {
                guard !house.cells.contains(where: { values[$0] == d }), spots(for: d, in: house).isEmpty else { continue }
                return (.noPlace(house: house, digit: Digit(d)), house.cells.map { Candidate(cell: $0, digit: d) })
            }
        }
        for cell in 0..<81 where values[cell] == 0 && digits(of: cell).isEmpty {
            return (.noDigit(pos: Pos(cell: cell)), (1...9).map { Candidate(cell: cell, digit: $0) })
        }
        return nil
    }
}
