//
//  Guidance.swift
//  Sudoku
//

import Foundation

/// One piece of advice, with the part of the grid it's about.
struct GuidanceStep: Equatable {
    /// Kept to a few words, leaving it to `areas` to say where.
    let text: String
    /// Rectangles of cells.
    var areas: [[Pos]] = []
    /// Where `areas` are, for those who can't see it.
    var location: String? = nil
}

/// Advice that gets more specific with each of its `steps`, which are shown one at a time.
struct Guidance: Equatable {
    let steps: [GuidanceStep]
    /// The technique this is about, if any, which the player can look up.
    var technique: Technique? = nil
    /// The hint this is about, if the player may say they already know it.
    var skippable: Hint? = nil
    /// Whether checking for mistakes is what to do next.
    var suggestsCheck: Bool = false
}

extension HintResult {
    var guidance: Guidance {
        switch self {
        case .found(let hint):
            Guidance(
                steps: [GuidanceStep(text: hint.technique.title)] + hint.details,
                technique: hint.technique,
                skippable: hint.placesDigit ? nil : hint
            )
        case .hasMistakes:
            Guidance(steps: [GuidanceStep(text: "Fix a mistake first")], suggestsCheck: true)
        case .unavailable:
            Guidance(steps: [GuidanceStep(text: "No hint available")])
        }
    }
}

extension CheckResult {
    var guidance: Guidance {
        switch self {
        case .correct:
            Guidance(steps: [GuidanceStep(text: "No mistakes so far")])
        case .mistake(let symptom, let pos):
            Guidance(steps: [
                GuidanceStep(text: "There's a mistake"),
                symptom?.step,
                [House.boxOf(pos.cell)].step("It's in this box"),
                [pos].step("This one is wrong"),
            ].compactMap { $0 })
        case .unavailable:
            Guidance(steps: [GuidanceStep(text: "Can't check this board")])
        }
    }
}

extension Technique {
    var title: String {
        switch self {
        case .hiddenSingle: "Hidden single"
        case .nakedSingle: "Naked single"
        case .lockedCandidates: "Locked candidates"
        case .nakedPair: "Naked pair"
        case .xWing: "X-wing"
        }
    }

    var explanation: String {
        switch self {
        case .hiddenSingle:
            "A digit has only one spot left in a row, column or box."
        case .nakedSingle:
            "A cell has only one digit left that fits."
        case .lockedCandidates:
            "A digit's only spots in a box are in one line, so it can't be elsewhere in that line. Or the other way around."
        case .nakedPair:
            "Two cells in a row, column or box fit only the same two digits, so no other cell there can have them."
        case .xWing:
            "A digit's only two spots in each of two rows line up, so it can't be elsewhere in those columns. Or the other way around."
        }
    }
}

private extension Hint {
    /// Narrows down where to look, then what for.
    var details: [GuidanceStep] {
        let house = [houses[0]]
        let digit = digits.first.map { "\($0.value)" } ?? ""
        return switch technique {
        case .hiddenSingle:
            [house.step("Look here"), house.step("Where does the \(digit) go?")]
        case .nakedSingle:
            [house.step("Look here"), cells.step("What fits here?")]
        case .lockedCandidates:
            [
                house.step("Look here"),
                house.step("Where can the \(digit) go?"),
                [houses[1]].step("So where can't it go here?"),
            ]
        case .nakedPair:
            [house.step("Look here"), cells.step("What fits these two?")]
        case .xWing:
            [houses.step("Look here"), houses.step("Where can the \(digit) go?")]
        }
    }
}

private extension Symptom {
    var step: GuidanceStep {
        switch problem {
        case .repeated(let house, let digit):
            [house].step("More than one \(digit.value) here")
        case .noPlace(let house, let digit):
            [house].step(
                isVisible ? "No place for a \(digit.value) here" : "A \(digit.value) will run out of room here"
            )
        case .noDigit(let pos):
            [pos].step(isVisible ? "Nothing fits here" : "Soon nothing will fit here")
        }
    }
}

private extension [House] {
    func step(_ text: String) -> GuidanceStep {
        GuidanceStep(
            text: text,
            areas: map(\.positions),
            location: map(\.label).joined(separator: " and ")
        )
    }
}

private extension [Pos] {
    func step(_ text: String) -> GuidanceStep {
        GuidanceStep(
            text: text,
            areas: map { [$0] },
            location: map { "row \($0.row + 1) column \($0.col + 1)" }.joined(separator: " and ")
        )
    }
}

private extension House {
    var label: String {
        switch kind {
        case .row: "row \(index + 1)"
        case .column: "column \(index + 1)"
        case .box: "the \(boxNames[index]) box"
        }
    }
}

private let boxNames = [
    "top left", "top middle", "top right",
    "middle left", "center", "middle right",
    "bottom left", "bottom middle", "bottom right",
]
