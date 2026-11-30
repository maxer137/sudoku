//
//  Settings.swift
//  Sudoku
//

import Foundation

/// User preferences for how the game looks and behaves.
struct Settings: Equatable {
    /// Tint the row and column of the selected cell.
    var highlightRowAndColumn: Bool = true
    /// Tint every cell holding the same digit as the selected cell.
    var highlightSameDigits: Bool = true
    /// Mark every digit that clashes with another in its row, column or box.
    var showConflicts: Bool = true
    /// Offer hints about which technique to use next.
    var showHintButton: Bool = true
    /// Offer to check whether any of the filled in digits are wrong.
    var showCheckButton: Bool = true
    /// Show how long the player has been actively working on the puzzle.
    var showTimer: Bool = true
    /// On screens wide enough to put the grid beside the number pad, put the pad on the left.
    var numberPadOnLeft: Bool = false
}

/// Loads and saves `Settings` across app launches.
final class SettingsStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> Settings {
        let defaultValues = Settings()
        return Settings(
            highlightRowAndColumn: defaults.object(forKey: Keys.rowCol) as? Bool ?? defaultValues.highlightRowAndColumn,
            highlightSameDigits: defaults.object(forKey: Keys.sameDigits) as? Bool ?? defaultValues.highlightSameDigits,
            showConflicts: defaults.object(forKey: Keys.conflicts) as? Bool ?? defaultValues.showConflicts,
            showHintButton: defaults.object(forKey: Keys.hint) as? Bool ?? defaultValues.showHintButton,
            showCheckButton: defaults.object(forKey: Keys.check) as? Bool ?? defaultValues.showCheckButton,
            showTimer: defaults.object(forKey: Keys.timer) as? Bool ?? defaultValues.showTimer,
            numberPadOnLeft: defaults.object(forKey: Keys.padLeft) as? Bool ?? defaultValues.numberPadOnLeft
        )
    }

    func save(_ settings: Settings) {
        defaults.set(settings.highlightRowAndColumn, forKey: Keys.rowCol)
        defaults.set(settings.highlightSameDigits, forKey: Keys.sameDigits)
        defaults.set(settings.showConflicts, forKey: Keys.conflicts)
        defaults.set(settings.showHintButton, forKey: Keys.hint)
        defaults.set(settings.showCheckButton, forKey: Keys.check)
        defaults.set(settings.showTimer, forKey: Keys.timer)
        defaults.set(settings.numberPadOnLeft, forKey: Keys.padLeft)
    }

    private enum Keys {
        static let rowCol = "highlight_row_and_column"
        static let sameDigits = "highlight_same_digits"
        static let conflicts = "show_conflicts"
        static let hint = "show_hint_button"
        static let check = "show_check_button"
        static let timer = "show_timer"
        static let padLeft = "number_pad_on_left"
    }
}
