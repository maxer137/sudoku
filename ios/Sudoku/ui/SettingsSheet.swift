//
//  SettingsSheet.swift
//  Sudoku
//

import SudokuCore
import SwiftUI

struct SettingsSheet: View {
    let settings: Settings
    let onSettingsChange: (Settings) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Highlights") {
                    Toggle("Highlight row and column", isOn: binding(\.highlightRowAndColumn))
                    Toggle("Highlight identical numbers", isOn: binding(\.highlightSameDigits))
                    Toggle("Show conflicting numbers", isOn: binding(\.showConflicts))
                }
                Section("Help") {
                    Toggle("Show hint button", isOn: binding(\.showHintButton))
                    Toggle("Show mistake check button", isOn: binding(\.showCheckButton))
                }
                Section("Display") {
                    Toggle("Show timer", isOn: binding(\.showTimer))
                    Toggle("Number pad on the left", isOn: binding(\.numberPadOnLeft))
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func binding(_ keyPath: WritableKeyPath<Settings, Bool>) -> Binding<Bool> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { newValue in
                var updated = settings
                updated[keyPath: keyPath] = newValue
                onSettingsChange(updated)
            }
        )
    }
}

#Preview {
    SettingsSheet(settings: SudokuModel.empty().settings, onSettingsChange: { _ in })
}
