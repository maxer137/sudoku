//
//  MistakeCheckTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

@MainActor
struct MistakeCheckTest {
    private let puzzle: Sudoku
    private let values: [Int]
    private let solution: [Int]

    init() throws {
        puzzle = HardPuzzles.all[0]
        values = puzzle.toValues()
        solution = try #require(puzzle.solution())
    }

    @Test func check_untouchedPuzzleIsCorrect() {
        #expect(puzzle.check() == .correct)
    }

    @Test func check_correctDigitsAreCorrect() {
        let solved = (0..<81).reduce(puzzle) { board, cell in board.fill(cell, solution[cell]) }
        #expect(solved.check() == .correct)
    }

    @Test func check_ignoresNotes() throws {
        let cell = try #require(values.firstIndex(of: 0))
        let wrong = Digit(solution[cell] % 9 + 1)
        #expect(puzzle.toggleNote(row: cell / 9, col: cell % 9, digit: wrong).check() == .correct)
    }

    @Test func check_unsolvableGivensCantBeChecked() {
        #expect(Sudoku.empty().check() == .unavailable)
    }

    @Test func check_everySingleWrongDigitIsLocated() throws {
        for cell in 0..<81 where values[cell] == 0 {
            for d in 1...9 where d != solution[cell] {
                let (_, pos) = try mistake(puzzle.fill(cell, d))
                #expect(pos == Pos(cell: cell))
            }
        }
    }

    @Test func check_repeatedDigitIsTheSymptom() throws {
        let cell = try #require((0..<81).first { c in
            values[c] == 0 && kRows[c / 9].contains { values[$0] != 0 }
        })
        let repeated = try #require(kRows[cell / 9].map { values[$0] }.first { $0 != 0 })
        let (symptom, _) = try mistake(puzzle.fill(cell, repeated))
        #expect(symptom?.isVisible == true)
        guard case .repeated(let house, let digit) = symptom?.problem else {
            Issue.record("expected a repeated digit, got \(String(describing: symptom))")
            return
        }
        #expect(digit == Digit(repeated))
        #expect(house.cells.contains(cell))
    }

    @Test func check_severalWrongDigitsPointAtOneOfThem() throws {
        var random = SeededGenerator(seed: 5)
        let empty = (0..<81).filter { values[$0] == 0 }
        for _ in 0..<100 {
            // a random mix of right and wrong digits
            var board = puzzle
            for cell in empty.shuffled(using: &random).prefix(Int.random(in: 2..<empty.count, using: &random)) {
                let isRandom = Int.random(in: 0..<8, using: &random) == 0
                board = board.fill(cell, isRandom ? Int.random(in: 1...9, using: &random) : solution[cell])
            }
            let mistakes = try #require(board.mistakes())
            if mistakes.isEmpty {
                #expect(board.check() == .correct)
            } else {
                let (symptom, pos) = try mistake(board)
                #expect(mistakes.contains(pos))
                expectVisibleSymptomIsReal(board, symptom)
            }
        }
    }

    private struct NotAMistake: Error {}

    private func mistake(_ board: Sudoku) throws -> (symptom: Symptom?, pos: Pos) {
        guard case .mistake(let symptom, let pos) = board.check() else { throw NotAMistake() }
        return (symptom, pos)
    }

    private func expectVisibleSymptomIsReal(_ board: Sudoku, _ symptom: Symptom?) {
        guard let symptom, symptom.isVisible else { return }
        let values = board.toValues()
        func fits(_ cell: Int, _ d: Int) -> Bool {
            values[cell] == 0 && !kPeers[cell].contains { values[$0] == d }
        }
        switch symptom.problem {
        case .repeated(let house, let digit):
            #expect(house.cells.filter { values[$0] == digit.value }.count > 1)
        case .noPlace(let house, let digit):
            #expect(!house.cells.contains { values[$0] == digit.value || fits($0, digit.value) })
        case .noDigit(let pos):
            #expect(!(1...9).contains { fits(pos.cell, $0) })
        }
    }
}
