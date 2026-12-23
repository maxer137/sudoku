//
//  SavedGame.swift
//  Sudoku
//

import Foundation

struct SavedGame: Equatable {
    let difficulty: Difficulty
    let seed: String
    let sudoku: Sudoku
    var elapsedMs: Int64 = 0

    static func new(difficulty: Difficulty, seed: String) -> SavedGame {
        var generator = SeededGenerator(seed: seed)
        return SavedGame(difficulty: difficulty, seed: seed, sudoku: Sudoku.puzzle(target: difficulty, using: &generator))
    }
}

/// The seed of the `index`th `difficulty` puzzle played on `date` (`yyyyMMdd`): the difficulty's
/// level, then the date, then the index from the second puzzle on.
func dailySeed(date: String, difficulty: Difficulty, index: Int) -> String {
    "\(difficulty.level)\(date)" + (index == 0 ? "" : "\(index)")
}

extension Sudoku {
    enum DecodeError: Error { case invalidToken(String) }

    /// One token per cell, row by row: `.` empty, `g5` given, `f5` filled, `n135` notes.
    func encode() -> String {
        data.flatMap { $0 }.map { cell in
            switch cell {
            case .empty: "."
            case .given(let d): "g\(d.value)"
            case .filled(let d): "f\(d.value)"
            case .notes(let digits): "n" + digits.map(\.value).sorted().map(String.init).joined()
            }
        }.joined(separator: ",")
    }

    /// Inverse of `encode()`. Throws if `text` isn't a valid encoding.
    static func decode(_ text: String) throws -> Sudoku {
        let tokens = text.split(separator: ",", omittingEmptySubsequences: false)
        let cells: [Cell] = try tokens.map { token in
            guard let kind = token.first else { throw DecodeError.invalidToken(String(token)) }
            let digits = token.dropFirst().compactMap { $0.wholeNumberValue }.map(Digit.init)
            switch kind {
            case ".": return .empty
            case "g": guard let d = digits.first else { throw DecodeError.invalidToken(String(token)) }; return .given(d)
            case "f": guard let d = digits.first else { throw DecodeError.invalidToken(String(token)) }; return .filled(d)
            case "n": return .notes(Set(digits))
            default: throw DecodeError.invalidToken(String(token))
            }
        }
        guard cells.count == size * size else { throw DecodeError.invalidToken(text) }
        let rows = stride(from: 0, to: cells.count, by: size).map { Array(cells[$0..<$0 + size]) }
        return Sudoku(data: rows)
    }
}

final class GameStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> SavedGame? {
        guard
            let difficultyRaw = defaults.string(forKey: Keys.difficulty),
            let difficulty = Difficulty(rawValue: difficultyRaw),
            let seed = defaults.string(forKey: Keys.seed),
            let grid = defaults.string(forKey: Keys.grid),
            let sudoku = try? Sudoku.decode(grid)
        else { return nil }
        return SavedGame(difficulty: difficulty, seed: seed, sudoku: sudoku, elapsedMs: Int64(defaults.integer(forKey: Keys.elapsed)))
    }

    func save(_ game: SavedGame) {
        defaults.set(game.difficulty.rawValue, forKey: Keys.difficulty)
        defaults.set(game.seed, forKey: Keys.seed)
        defaults.set(game.sudoku.encode(), forKey: Keys.grid)
        defaults.set(Int(game.elapsedMs), forKey: Keys.elapsed)
    }

    func nextSeed(difficulty: Difficulty, today: String = GameStore.today()) -> String {
        let isNewDay = defaults.string(forKey: Keys.date) != today
        let index = isNewDay ? 0 : defaults.integer(forKey: countKey(difficulty))
        if isNewDay {
            defaults.set(today, forKey: Keys.date)
            for d in Difficulty.allCases { defaults.removeObject(forKey: countKey(d)) }
        }
        defaults.set(index + 1, forKey: countKey(difficulty))
        return dailySeed(date: today, difficulty: difficulty, index: index)
    }

    private enum Keys {
        static let difficulty = "difficulty"
        static let seed = "seed"
        static let grid = "grid"
        static let elapsed = "elapsed_ms"
        static let date = "date"
    }

    private func countKey(_ difficulty: Difficulty) -> String { "count_\(difficulty.rawValue)" }

    static func today() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: Date())
    }
}
