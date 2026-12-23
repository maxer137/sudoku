use std::collections::HashMap;

use serde::{Deserialize, Serialize};

/// User preferences for how the game looks and behaves.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
#[serde(rename_all = "camelCase", default)]
pub struct Settings {
    /// Tint the row and column of the selected cell.
    pub highlight_row_and_column: bool,
    /// Tint every cell holding the same digit as the selected cell.
    pub highlight_same_digits: bool,
    /// Mark every digit that clashes with another in its row, column or box.
    pub show_conflicts: bool,
    /// Offer hints about which technique to use next.
    pub show_hint_button: bool,
    /// Offer to check whether any of the filled in digits are wrong.
    pub show_check_button: bool,
    /// Show how long the player has been working on the puzzle.
    pub show_timer: bool,
    /// On screens wide enough to put the board beside the number pad, put the pad on the left.
    pub number_pad_on_left: bool,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            highlight_row_and_column: true,
            highlight_same_digits: true,
            show_conflicts: true,
            show_hint_button: true,
            show_check_button: true,
            show_timer: true,
            number_pad_on_left: false,
        }
    }
}

impl Settings {
    /// What an older version of the app kept, or nothing if it never did.
    pub(crate) fn from_old(values: &HashMap<String, String>) -> Option<Self> {
        let mut settings = Self::default();
        let mut found = false;
        for (name, setting) in [
            ("highlight_row_and_column", &mut settings.highlight_row_and_column),
            ("highlight_same_digits", &mut settings.highlight_same_digits),
            ("show_conflicts", &mut settings.show_conflicts),
            ("show_hint_button", &mut settings.show_hint_button),
            ("show_check_button", &mut settings.show_check_button),
            ("show_timer", &mut settings.show_timer),
            ("number_pad_on_left", &mut settings.number_pad_on_left),
        ] {
            *setting = match values.get(name).map(String::as_str) {
                Some("true" | "1") => true,
                Some("false" | "0") => false,
                _ => continue,
            };
            found = true;
        }
        found.then_some(settings)
    }
}
