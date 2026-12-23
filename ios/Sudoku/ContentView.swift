//
//  ContentView.swift
//  Sudoku
//

import SudokuCore
import SwiftUI

struct ContentView: View {
    private let model: SudokuModel

    @State private var inGame: Bool

    init(model: SudokuModel) {
        self.model = model
        _inGame = State(initialValue: model.unfinished != nil)
    }

    var body: some View {
        NavigationStack {
            MainMenu(
                onStart: { difficulty in
                    Task {
                        if await model.startGame(difficulty) { inGame = true }
                    }
                },
                continueDifficulty: model.unfinished,
                onContinue: { inGame = true },
                generating: model.generating
            )
            .navigationDestination(isPresented: $inGame) {
                if let game = model.game {
                    SudokuScreen(
                        game: game,
                        settings: model.settings,
                        onSettingsChange: model.changeSettings,
                        onSave: model.saveGame,
                        onSaveNow: model.saveGameNow
                    )
                    .id(ObjectIdentifier(game))
                }
            }
        }
    }
}

#Preview {
    ContentView(model: .empty())
}
