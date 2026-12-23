//
//  Hint.swift
//  Sudoku
//

import Foundation

/// What to look for next, without the answer: `cells` is never given together with the digit
/// to place there.
struct Hint: Hashable {
    let technique: Technique
    /// Where to look. For locked candidates: where the pattern is, then what it affects.
    let houses: [House]
    /// The cells worth looking at, empty if they would give the answer away.
    let cells: [Pos]
    /// The digits worth looking at, empty if they would give the answer away.
    let digits: [Digit]

    /// Whether following the hint places a digit, rather than only ruling out candidates.
    var placesDigit: Bool { technique == .hiddenSingle || technique == .nakedSingle }
}

enum HintResult: Equatable {
    case found(Hint)
    /// A digit on the board is wrong, so reasoning from it would only mislead.
    case hasMistakes
    case unavailable
}

extension Sudoku {
    /// The next step to take on this board, leaving out the hints in `skipped` and those the
    /// player's notes show they already found.
    ///
    /// Notes are only used to tell what was found. They can't be used to reason from, since some
    /// players only write down some of the candidates.
    func findHint(skipped: Set<Hint>) -> HintResult {
        guard let mistakes = mistakes() else { return .unavailable }
        guard mistakes.isEmpty else { return .hasMistakes }

        for (step, needed) in stepsToNextDigit(toValues()) {
            let hint = Hint(step)
            if step.placement == nil && (skipped.contains(hint) || needed.allSatisfy(isNotedAsImpossible)) { continue }
            return .found(hint)
        }
        return .unavailable
    }

    /// The positions of the player's wrong digits, row by row, or nil if the solution isn't known.
    func mistakes() -> [Pos]? {
        guard let solution = solution() else { return nil }
        return toValues().enumerated()
            .filter { cell, value in value != 0 && value != solution[cell] }
            .map { Pos(cell: $0.offset) }
    }

    private func isNotedAsImpossible(_ candidate: Candidate) -> Bool {
        let pos = Pos(cell: candidate.cell)
        guard case .notes(let digits) = self[pos.row, pos.col] else { return false }
        return !digits.contains(Digit(candidate.digit))
    }
}

/// The steps up to and including the first one that places a digit, without those that turn
/// out not to contribute to it. Each comes with the eliminations that do contribute.
private func stepsToNextDigit(_ board: [Int]) -> [(step: Step, needed: [Candidate])] {
    var finder = StepFinder(board)
    var steps: [Step] = []
    repeat {
        guard let step = finder.next() else { return [] }
        finder.apply(step)
        steps.append(step)
    } while steps.last?.placement == nil

    // walk back from the digit to find which steps it depends on
    let initial = StepFinder(board)
    var required: Set<Candidate> = []
    var contributing: [(step: Step, needed: [Candidate])] = []
    for step in steps.reversed() {
        let needed = step.eliminations.filter(required.contains)
        if step.placement == nil && needed.isEmpty { continue }
        contributing.append((step, needed))
        required.formUnion(step.requires.filter(initial.isOpen))
    }
    return contributing.reversed()
}

private extension Hint {
    init(_ step: Step) {
        self.init(
            technique: step.technique,
            houses: step.houses,
            cells: step.technique == .hiddenSingle ? [] : step.cells.map { Pos(cell: $0) },
            digits: step.technique == .nakedSingle ? [] : step.digits.map { Digit($0) }
        )
    }
}
