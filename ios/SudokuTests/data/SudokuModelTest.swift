//
//  SudokuModelTest.swift
//  SudokuTests
//

import Foundation
import SudokuCore
import Testing
@testable import Sudoku

/// Uses files and defaults of its own, so this leaves the game on the device alone.
@MainActor
final class SudokuModelTest {
    private let suite = "SudokuModelTest-\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private lazy var directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)

    private func open() throws -> SudokuModel {
        try SudokuModel(directory: directory, oldDefaults: defaults.persistentDomain(forName: suite) ?? [:])
    }

    /// What versions without the core do.
    private func playOldVersion(today: String) {
        defaults.set("medium", forKey: "difficulty")
        defaults.set("2\(today)", forKey: "seed")
        defaults.set("g5,f9,n137" + String(repeating: ",.", count: 78), forKey: "grid")
        defaults.set(83_500, forKey: "elapsed_ms")
        defaults.set(today, forKey: "date")
        defaults.set(1, forKey: "count_medium")
        defaults.set(false, forKey: "show_timer")
        defaults.set(true, forKey: "number_pad_on_left")
    }

    private func today() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: Date())
    }

    private func clear() {
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func newInstallation_startsWithoutGame() throws {
        let model = try open()
        #expect(model.game == nil)
        #expect(model.unfinished == nil)
        #expect(model.settings.showTimer)
        #expect(!model.settings.numberPadOnLeft)
    }

    @Test func update_keepsGameAndSettings() throws {
        playOldVersion(today: today())
        for _ in 0..<2 {
            let model = try open()
            let game = try #require(model.game)
            #expect(game.difficulty() == .medium)
            #expect(Array(game.view().cells.prefix(3)) == [.given(digit: 5), .filled(digit: 9), .notes(digits: [1, 3, 7])])
            #expect(game.elapsedMs(nowMs: monotonicNowMs()) == 83_500)
            #expect(!model.settings.showTimer)
            #expect(model.settings.numberPadOnLeft)
            #expect(model.settings.showConflicts)
            // from now on it has files of its own
            clear()
        }
    }

    @Test func update_doesNotRepeatPuzzlesOfTheDay() async throws {
        let today = today()
        playOldVersion(today: today)
        let model = try open()
        #expect(await model.startGame(.medium))
        #expect(model.game?.seed() == "2\(today)1")
        #expect(model.unfinished == .medium)
        #expect(try open().game?.seed() == "2\(today)1")
        clear()
    }
}
