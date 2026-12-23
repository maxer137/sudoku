//
//  ContentView.swift
//  Sudoku
//

import SwiftUI

struct ContentView: View {
    private let settingsStore: SettingsStore
    private let gameStore: GameStore

    @State private var settings: Settings
    @State private var game: SavedGame?
    @State private var inGame: Bool
    @State private var generating: Difficulty?

    init() {
        let settingsStore = SettingsStore()
        let gameStore = GameStore()
        self.settingsStore = settingsStore
        self.gameStore = gameStore

        let loadedGame = gameStore.load()
        _settings = State(initialValue: settingsStore.load())
        _game = State(initialValue: loadedGame)
        _inGame = State(initialValue: loadedGame.map { !$0.sudoku.isSolved } ?? false)
    }

    private func updateGame(_ new: SavedGame) {
        game = new
        gameStore.save(new)
    }

    var body: some View {
        NavigationStack { 
            MainMenu(
                onStart: { difficulty in
                    guard generating == nil else { return }
                    generating = difficulty
                    Task {
                        let seed = gameStore.nextSeed(difficulty: difficulty)
                        let new = await Task.detached(priority: .userInitiated) {
                            SavedGame.new(difficulty: difficulty, seed: seed)
                        }.value
                        updateGame(new)
                        inGame = true
                        generating = nil
                    }
                },
                continueDifficulty: game.flatMap { $0.sudoku.isSolved ? nil : $0.difficulty },
                onContinue: { inGame = true },
                generating: generating
            )
            .navigationDestination(isPresented: $inGame) {
                if let game {
                    SudokuScreen(
                        game: game,
                        onGameChange: updateGame,
                        settings: settings,
                        onSettingsChange: { new in
                            settings = new
                            settingsStore.save(new)
                        }
                    )
                    .id("\(game.difficulty.rawValue)-\(game.seed)")
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
