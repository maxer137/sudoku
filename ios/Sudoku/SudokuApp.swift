//
//  SudokuApp.swift
//  Sudoku
//

import SwiftUI

@main
struct SudokuApp: App {
    @State private var model = SudokuModel.standard()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
