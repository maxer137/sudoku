//
//  Guidance.swift
//  Sudoku
//

import SudokuCore

extension GuidanceStep {
    /// Kept to a few words, leaving it to the highlighted cells to say where.
    var text: String {
        switch message {
        case .use(let technique): technique.title
        case .lookHere: "Look here"
        case .whereDoesItGo(let digit): "Where does the \(digit) go?"
        case .whereCanItGo(let digit): "Where can the \(digit) go?"
        case .whereCanItNotGo: "So where can't it go here?"
        case .whatFitsHere: "What fits here?"
        case .whatFitsTheseTwo: "What fits these two?"
        case .noHint: "No hint available"
        case .fixMistakeFirst: "Fix a mistake first"
        case .noMistakes: "No mistakes so far"
        case .cannotCheck: "Can't check this board"
        case .hasMistake: "There's a mistake"
        case .repeated(let digit): "More than one \(digit) here"
        case .noPlace(let digit, let isVisible):
            isVisible ? "No place for a \(digit) here" : "A \(digit) will run out of room here"
        case .nothingFits(let isVisible): isVisible ? "Nothing fits here" : "Soon nothing will fit here"
        case .mistakeInThisBox: "It's in this box"
        case .thisIsWrong: "This one is wrong"
        }
    }

    /// Where to look, for those who can't see what is highlighted.
    var location: String? {
        areas.isEmpty ? nil : areas.map(\.place.label).joined(separator: " and ")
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

private extension Place {
    var label: String {
        switch self {
        case .house(let house): house.label
        case .cell(let pos): "row \(pos.row + 1) column \(pos.col + 1)"
        }
    }
}

private extension House {
    var label: String {
        switch kind {
        case .row: "row \(index + 1)"
        case .column: "column \(index + 1)"
        case .box: "the \(boxNames[Int(index)]) box"
        }
    }
}

private let boxNames = [
    "top left", "top middle", "top right",
    "middle left", "center", "middle right",
    "bottom left", "bottom middle", "bottom right",
]
