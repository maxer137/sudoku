package com.maxer137.sudoku.data

import android.content.Context
import androidx.core.content.edit

/** User preferences for how the game looks and behaves. */
data class Settings(
    /** Tint the row and column of the selected cell. */
    val highlightRowAndColumn: Boolean = true,
    /** Tint every cell holding the same digit as the selected cell. */
    val highlightSameDigits: Boolean = true,
    /** Mark every digit that clashes with another in its row, column or box. */
    val showConflicts: Boolean = true,
    /** Offer hints about which technique to use next. */
    val showHintButton: Boolean = true,
    /** Offer to check whether any of the filled in digits are wrong. */
    val showCheckButton: Boolean = true,
    /** Show how long the player has been actively working on the puzzle. */
    val showTimer: Boolean = true,
    /** On screens wide enough to put the grid beside the number pad, put the pad on the left. */
    val numberPadOnLeft: Boolean = false,
)

/** Loads and saves [Settings] across app restarts. */
class SettingsStore(context: Context) {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    fun load(): Settings {
        val defaults = Settings()
        return Settings(
            highlightRowAndColumn = prefs.getBoolean(KEY_ROW_COL, defaults.highlightRowAndColumn),
            highlightSameDigits = prefs.getBoolean(KEY_SAME_DIGITS, defaults.highlightSameDigits),
            showConflicts = prefs.getBoolean(KEY_CONFLICTS, defaults.showConflicts),
            showHintButton = prefs.getBoolean(KEY_HINT, defaults.showHintButton),
            showCheckButton = prefs.getBoolean(KEY_CHECK, defaults.showCheckButton),
            showTimer = prefs.getBoolean(KEY_TIMER, defaults.showTimer),
            numberPadOnLeft = prefs.getBoolean(KEY_PAD_LEFT, defaults.numberPadOnLeft),
        )
    }

    fun save(settings: Settings) = prefs.edit {
        putBoolean(KEY_ROW_COL, settings.highlightRowAndColumn)
        putBoolean(KEY_SAME_DIGITS, settings.highlightSameDigits)
        putBoolean(KEY_CONFLICTS, settings.showConflicts)
        putBoolean(KEY_HINT, settings.showHintButton)
        putBoolean(KEY_CHECK, settings.showCheckButton)
        putBoolean(KEY_TIMER, settings.showTimer)
        putBoolean(KEY_PAD_LEFT, settings.numberPadOnLeft)
    }

    private companion object {
        const val KEY_ROW_COL = "highlight_row_and_column"
        const val KEY_SAME_DIGITS = "highlight_same_digits"
        const val KEY_CONFLICTS = "show_conflicts"
        const val KEY_HINT = "show_hint_button"
        const val KEY_CHECK = "show_check_button"
        const val KEY_TIMER = "show_timer"
        const val KEY_PAD_LEFT = "number_pad_on_left"
    }
}
