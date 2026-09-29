//
//  SudokuScreen.swift
//  Sudoku
//

import SwiftUI

private func monotonicNowMs() -> Int64 {
    Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000)
}

private enum FillResult { case solved, mistakes }

struct SudokuScreen: View {
    let game: SavedGame
    var onGameChange: (SavedGame) -> Void = { _ in }
    var settings: Settings = Settings()
    var onSettingsChange: (Settings) -> Void = { _ in }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    @State private var sudoku: Sudoku
    @State private var history: [Sudoku] = []
    @State private var selected: Pos?
    @State private var notesMode = false
    @State private var timer: GameTimer
    @State private var showSettings = false
    @State private var fillResult: FillResult?

    init(
        game: SavedGame,
        onGameChange: @escaping (SavedGame) -> Void = { _ in },
        settings: Settings = Settings(),
        onSettingsChange: @escaping (Settings) -> Void = { _ in }
    ) {
        self.game = game
        self.onGameChange = onGameChange
        self.settings = settings
        self.onSettingsChange = onSettingsChange
        _sudoku = State(initialValue: game.sudoku)
        _timer = State(initialValue: GameTimer(accumulatedMs: game.elapsedMs))
    }

    private func updateTimer() {
        let now = monotonicNowMs()
        let isPlaying = scenePhase == .active && !showSettings && !sudoku.isSolved
        timer = isPlaying ? timer.start(now: now) : timer.pause(now: now)
        onGameChange(SavedGame(difficulty: game.difficulty, seed: game.seed, sudoku: sudoku, elapsedMs: timer.elapsedMs(now: now)))
    }

    private func updateSudoku(_ new: Sudoku) {
        guard new != sudoku else { return }
        history.append(sudoku)
        sudoku = new
        if new.isFull { fillResult = new.isSolved ? .solved : .mistakes }
        updateTimer()
    }

    private var canUndo: Bool { !history.isEmpty && !sudoku.isSolved }

    private func undo() {
        guard canUndo else { return }
        sudoku = history.removeLast()
        updateTimer()
    }

    private func setShowSettings(_ show: Bool) {
        showSettings = show
        updateTimer()
    }

    private func setSelected(_ cell: Cell) {
        guard let pos = selected else { return }
        updateSudoku(sudoku.with(row: pos.row, col: pos.col, cell: cell))
    }

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width > proxy.size.height {
                landscapeBody(size: proxy.size)
            } else {
                portraitBody(size: proxy.size)
            }
        }
        .padding(Metrics.screenPadding)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if settings.showTimer { TimerText(timer: timer) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!canUndo)
                Button { setShowSettings(true) } label: { Image(systemName: "gearshape") }
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: { setShowSettings(false) }) {
            SettingsSheet(settings: settings, onSettingsChange: onSettingsChange)
        }
        .alert(
            fillResult == .solved ? "Congratulations!" : "Not quite",
            isPresented: Binding(get: { fillResult != nil }, set: { if !$0 { fillResult = nil } }),
            presenting: fillResult
        ) { result in
            switch result {
            case .solved:
                Button("Main Menu") { dismiss() }
                Button("Close", role: .cancel) { fillResult = nil }
            case .mistakes:
                Button("OK", role: .cancel) { fillResult = nil }
            }
        } message: { result in
            switch result {
            case .solved:
                Text("You solved the puzzle in \(formatElapsed(timer.elapsedMs(now: monotonicNowMs()))).")
            case .mistakes:
                Text("The grid is full, but there are mistakes. Keep looking!")
            }
        }
        .onAppear { updateTimer() }
        .onDisappear {
            let now = monotonicNowMs()
            let paused = timer.pause(now: now)
            timer = paused
            onGameChange(SavedGame(difficulty: game.difficulty, seed: game.seed, sudoku: sudoku, elapsedMs: paused.elapsedMs(now: now)))
        }
        .onChange(of: scenePhase) { _, _ in updateTimer() }
    }

    @ViewBuilder
    private var gridView: some View {
        SudokuGrid(
            sudoku: sudoku,
            selected: selected,
            onCellClick: { selected = $0 },
            highlightRowAndColumn: settings.highlightRowAndColumn,
            highlightSameDigits: settings.highlightSameDigits,
            showConflicts: settings.showConflicts
        )
    }

    @ViewBuilder
    private func numberPad(columns: Int) -> some View {
        NumberPad(
            columns: columns,
            notesMode: notesMode,
            completedDigits: sudoku.completedDigits(),
            onDigit: { d in
                if notesMode {
                    if let pos = selected { updateSudoku(sudoku.toggleNote(row: pos.row, col: pos.col, digit: Digit(d))) }
                } else {
                    setSelected(.filled(Digit(d)))
                }
            },
            onClear: { setSelected(.empty) },
            onToggleNotes: { notesMode.toggle() }
        )
    }

    @ViewBuilder
    private func portraitBody(size: CGSize) -> some View {
        // shrink the grid when the screen is too short to fit everything
        let gridSize = max(0, min(size.width, size.height - Metrics.numberPadHeightPortrait - Metrics.gap))
        VStack(spacing: Metrics.gap) {
            gridView.frame(width: gridSize, height: gridSize)
            numberPad(columns: 5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func landscapeBody(size: CGSize) -> some View {
        // grid and pad each get their own half, so on a foldable-style layout neither crosses the middle
        let halfWidth = (size.width - Metrics.gap) / 2
        let gridSize = min(halfWidth, size.height)
        let padAlignment: Alignment = settings.numberPadOnLeft ? .bottomLeading : .bottomTrailing
        HStack(spacing: Metrics.gap) {
            if !settings.numberPadOnLeft {
                Color.clear.overlay(gridView.frame(width: gridSize, height: gridSize))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ZStack(alignment: padAlignment) {
                Color.clear
                numberPad(columns: 3).frame(width: min(Metrics.keypadWidthLandscape, halfWidth))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if settings.numberPadOnLeft {
                Color.clear.overlay(gridView.frame(width: gridSize, height: gridSize))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private enum Metrics {
    static let screenPadding: CGFloat = 16
    static let gap: CGFloat = 16
    static let keyHeight: CGFloat = 48
    static let numberPadHeightPortrait: CGFloat = keyHeight * 3 + 8 * 2
    static let keypadWidthLandscape: CGFloat = 260
}

// MARK: - Grid

private enum Highlight { case none, selected, sameDigit, peer }

struct SudokuGrid: View {
    let sudoku: Sudoku
    let selected: Pos?
    let onCellClick: (Pos) -> Void
    var highlightRowAndColumn: Bool = true
    var highlightSameDigits: Bool = true
    var showConflicts: Bool = true

    private var selectedDigit: Digit? {
        selected.flatMap { sudoku[$0.row, $0.col].digitOrNil }
    }

    private var conflicts: Set<Pos> {
        showConflicts ? sudoku.conflicts() : []
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { boxRow in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { boxCol in
                        VStack(spacing: 0) {
                            ForEach(0..<3, id: \.self) { r in
                                HStack(spacing: 0) {
                                    ForEach(0..<3, id: \.self) { c in
                                        let pos = Pos(row: boxRow * 3 + r, col: boxCol * 3 + c)
                                        SudokuCell(
                                            cell: sudoku[pos.row, pos.col],
                                            highlight: highlight(for: pos),
                                            noteHighlight: highlightSameDigits ? selectedDigit : nil,
                                            isConflict: conflicts.contains(pos),
                                            onClick: { onCellClick(pos) }
                                        )
                                        .aspectRatio(1, contentMode: .fit)
                                    }
                                }
                            }
                        }
                        .overlay(Rectangle().stroke(Color.primary.opacity(0.55), lineWidth: 1))
                    }
                }
            }
        }
        .overlay(Rectangle().stroke(Color.primary, lineWidth: 2))
        .aspectRatio(1, contentMode: .fit)
    }

    private func highlight(for pos: Pos) -> Highlight {
        if pos == selected { return .selected }
        if highlightSameDigits, let digit = selectedDigit, sudoku[pos.row, pos.col].digitOrNil == digit { return .sameDigit }
        if highlightRowAndColumn, let sel = selected, pos.row == sel.row || pos.col == sel.col { return .peer }
        return .none
    }
}

private struct SudokuCell: View {
    let cell: Cell
    let highlight: Highlight
    let noteHighlight: Digit?
    let isConflict: Bool
    let onClick: () -> Void

    private var isGiven: Bool { if case .given = cell { true } else { false } }

    private var highlightColor: Color {
        switch highlight {
        case .selected: .accentColor.opacity(0.28)
        case .sameDigit: .accentColor.opacity(0.16)
        case .peer: Color(.systemGray5)
        case .none: .clear
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let fontSize = proxy.size.height * 0.5
            ZStack {
                if isGiven { Color(.secondarySystemBackground) }
                highlightColor
                content(fontSize: fontSize)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .overlay(Rectangle().stroke(Color(.separator), lineWidth: 0.5))
        .contentShape(Rectangle())
        .onTapGesture(perform: onClick)
    }

    @ViewBuilder
    private func content(fontSize: CGFloat) -> some View {
        switch cell {
        case .empty:
            EmptyView()
        case .given(let d):
            Text("\(d.value)")
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(isConflict ? Color.red : Color.primary)
        case .filled(let d):
            Text("\(d.value)")
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .foregroundStyle(isConflict ? Color.red : Color.accentColor)
        case .notes(let digits):
            NotesGrid(digits: digits, highlighted: noteHighlight)
        }
    }
}

private struct NotesGrid: View {
    let digits: Set<Digit>
    let highlighted: Digit?

    var body: some View {
        GeometryReader { proxy in
            // size the text from the slot rather than a fixed style, since the slots
            // on a phone are smaller than a fixed font's line height would allow
            let slot = min(proxy.size.width, proxy.size.height) / 3
            let fontSize = slot * 0.62
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { c in
                            let value = r * 3 + c + 1
                            let digit = Digit(value)
                            Group {
                                if digits.contains(digit) {
                                    let isHighlighted = digit == highlighted
                                    Text("\(value)")
                                        .font(.system(size: fontSize, weight: isHighlighted ? .bold : .regular, design: .rounded))
                                        .foregroundStyle(isHighlighted ? Color.accentColor : Color.secondary)
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(width: slot, height: slot)
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// Shows `timer`'s elapsed time. Rather than polling, it sleeps until the displayed
/// second actually changes, and stops waking up entirely while the timer is paused.
private struct TimerText: View {
    let timer: GameTimer

    @State private var elapsedMs: Int64 = 0
    @State private var tickTask: Task<Void, Never>?

    var body: some View {
        Text(formatElapsed(elapsedMs))
            .font(.system(.body, design: .rounded).monospacedDigit())
            .onAppear { restart() }
            .onChange(of: timer) { _, _ in restart() }
            .onDisappear { tickTask?.cancel() }
    }

    private func restart() {
        tickTask?.cancel()
        elapsedMs = timer.elapsedMs(now: monotonicNowMs())
        guard timer.isRunning else { return }
        tickTask = Task {
            while !Task.isCancelled {
                let ms = timer.elapsedMs(now: monotonicNowMs())
                let delayMs = 1000 - ms % 1000
                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                if Task.isCancelled { return }
                elapsedMs = timer.elapsedMs(now: monotonicNowMs())
            }
        }
    }
}

/// `m:ss`, or `h:mm:ss` once past the hour.
private func formatElapsed(_ ms: Int64) -> String {
    let total = ms / 1000
    let h = total / 3600, m = total / 60 % 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

// MARK: - Number pad

private struct NumberPad: View {
    let columns: Int
    let notesMode: Bool
    let completedDigits: Set<Digit>
    let onDigit: (Int) -> Void
    let onClear: () -> Void
    let onToggleNotes: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(stride(from: 1, through: 9, by: columns)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(start...min(start + columns - 1, 9), id: \.self) { d in
                        Button(String(d)) { onDigit(d) }
                            .frame(maxWidth: .infinity, minHeight: Metrics.keyHeight)
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .disabled(!notesMode && completedDigits.contains(Digit(d)))
                    }
                }
            }
            HStack(spacing: 8) {
                Button(action: onClear) {
                    Label("Clear", systemImage: "delete.left")
                        .frame(maxWidth: .infinity)
                }
                .frame(minHeight: Metrics.keyHeight)
                .buttonStyle(.bordered)
                .controlSize(.large)

                Group {
                    if notesMode {
                        Button(action: onToggleNotes) {
                            Label("Notes On", systemImage: "pencil.circle.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button(action: onToggleNotes) {
                            Label("Notes Off", systemImage: "pencil.circle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .frame(minHeight: Metrics.keyHeight)
                .controlSize(.large)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SudokuScreen(game: SavedGame.new(difficulty: .medium, seed: "20260928"))
    }
}
