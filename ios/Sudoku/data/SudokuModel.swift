//
//  SudokuModel.swift
//  Sudoku
//

import Foundation
import Observation
import SudokuCore

/// SwiftUI has something with this name too.
typealias Settings = SudokuCore.Settings

/// Lets the screens follow the current game and the settings, which the core keeps in files.
@Observable
final class SudokuModel {
    private(set) var game: Game?
    /// The difficulty of `game`, unless that is solved.
    private(set) var unfinished: Difficulty?
    private(set) var settings: Settings
    /// The difficulty of the puzzle that is being made, if any.
    private(set) var generating: Difficulty?

    @ObservationIgnored private let store: Store

    /// Versions before there was a core kept everything in `UserDefaults`. It takes over what is
    /// in `oldDefaults` once, and leaves those as they are.
    init(directory: URL, oldDefaults: [String: Any] = [:]) throws {
        store = Store(storage: try openDirectory(path: directory.path))
        let store = store
        logFailure { try store.importOld(values: oldDefaults.compactMapValues(text)) }
        game = store.game()
        settings = store.settings()
        updateUnfinished()
    }

    private func updateUnfinished() {
        let new = game.flatMap { $0.view().isSolved ? nil : $0.difficulty() }
        // most moves don't change it, so then nothing has to be drawn again
        if new != unfinished { unfinished = new }
    }

    /// Replaces `game` by a new one, which can take a moment. Returns false if it's already busy
    /// doing so.
    func startGame(_ difficulty: Difficulty) async -> Bool {
        guard generating == nil else { return false }
        generating = difficulty
        let store = store
        let today = today()
        game = await Task.detached(priority: .userInitiated) {
            store.newGame(difficulty: difficulty, today: today)
        }.value
        updateUnfinished()
        generating = nil
        return true
    }

    /// Stores `game` in the background. Has to be called after every move.
    func saveGame() {
        updateUnfinished()
        let store = store
        Task.detached { logFailure { try store.saveGame(nowMs: monotonicNowMs()) } }
    }

    /// Stores `game` before returning, for when the app may be closed any moment.
    func saveGameNow() {
        logFailure { try store.saveGame(nowMs: monotonicNowMs()) }
    }

    func changeSettings(_ new: Settings) {
        settings = new
        logFailure { try store.saveSettings(settings: new) }
    }
}

/// The clock that a `Game` uses.
nonisolated func monotonicNowMs() -> Int64 {
    Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000)
}

/// The game goes on if it can't be stored, for example because the device is full.
nonisolated private func logFailure(_ action: () throws -> Void) {
    do {
        try action()
    } catch {
        NSLog("Storing or reading failed: %@", "\(error)")
    }
}

/// Numbers and booleans are both an `NSNumber`, of which the core understands the text.
nonisolated private func text(_ value: Any) -> String? {
    value as? String ?? (value as? NSNumber)?.stringValue
}

nonisolated private func today() -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyyMMdd"
    formatter.locale = Locale(identifier: "en_US_POSIX")
    return formatter.string(from: Date())
}

extension SudokuModel {
    /// The one that the app uses.
    static func standard() -> SudokuModel {
        let defaults = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:))
        // there is always a directory for this
        return try! SudokuModel(
            directory: .applicationSupportDirectory.appending(path: "Sudoku"),
            oldDefaults: defaults ?? [:]
        )
    }

    /// For previews, without a game and with the default settings.
    static func empty() -> SudokuModel {
        try! SudokuModel(directory: .temporaryDirectory.appending(path: UUID().uuidString))
    }
}
