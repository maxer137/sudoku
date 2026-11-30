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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dismiss) private var dismiss

    @State private var sudoku: Sudoku
    @State private var history: [Sudoku] = []
    @State private var selected: Pos?
    @State private var notesMode = false
    @State private var timer: GameTimer
    @State private var showSettings = false
    @State private var fillResult: FillResult?
    // the latest guidance is kept after closing it, so reopening it continues where it was left
    @State private var guidance: Guidance?
    @State private var guidanceStep = 0
    @State private var showGuidance = false
    @State private var skippedHints: Set<Hint> = []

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
        // notes are part of working out a hint, so those leave it open
        if new.toValues() != sudoku.toValues() { showGuidance = false }
        sudoku = new
        if new.isFull { fillResult = new.isSolved ? .solved : .mistakes }
        updateTimer()
    }

    private var canUndo: Bool { !history.isEmpty && !sudoku.isSolved }

    private func undo() {
        guard canUndo else { return }
        sudoku = history.removeLast()
        showGuidance = false
        updateTimer()
    }

    private func setShowSettings(_ show: Bool) {
        showSettings = show
        updateTimer()
    }

    private func openGuidance(_ new: Guidance) {
        if new != guidance { guidanceStep = 0 }
        guidance = new
        showGuidance = true
    }

    private func openHint() { openGuidance(sudoku.findHint(skipped: skippedHints).guidance) }

    private func openCheck() { openGuidance(sudoku.check().guidance) }

    private func skip(_ opened: Guidance) {
        if let hint = opened.skippable { skippedHints.insert(hint) }
        openHint()
    }

    private var openedGuidance: Guidance? { showGuidance ? guidance : nil }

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
        .background(Color(.systemGroupedBackground))
        .safeAreaBar(edge: .bottom) {
            if !mergeBar { assistBar }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if mergeBar, let opened = openedGuidance {
                    guidanceLine(opened).frame(width: Metrics.guidanceWidthInToolbar)
                } else if settings.showTimer {
                    TimerText(timer: timer)
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if mergeBar && openedGuidance == nil {
                    toolButtons.labelStyle(.iconOnly)
                }
                Button { setShowSettings(true) } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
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
                if settings.showCheckButton {
                    Button("Check") {
                        fillResult = nil
                        openCheck()
                    }
                }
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
            showConflicts: settings.showConflicts,
            hinted: openedGuidance?.steps[guidanceStep].highlight ?? []
        )
    }

    /// Landscape phones are too short for a bar at the bottom, so there it shares the navigation bar.
    private var mergeBar: Bool { verticalSizeClass == .compact }

    /// The buttons that ask for guidance, or the guidance itself, which takes their place.
    /// Both are the same height, so that nothing else moves.
    private var assistBar: some View {
        // cross-fades, since morphing the glass made the buttons flash
        ZStack {
            if let opened = openedGuidance {
                guidanceLine(opened)
                    .padding(.leading, 20)
                    .padding(.trailing, 4)
                    .frame(height: Metrics.assistBarHeight)
                    .glassEffect()
                    .transition(.opacity)
            } else {
                HStack(spacing: 12) {
                    toolButtons
                        .buttonStyle(.glass)
                        .buttonBorderShape(.capsule)
                        .labelIconToTitleSpacing(6)
                }
                .frame(height: Metrics.assistBarHeight)
                .transition(.opacity)
            }
        }
        .glassEffectTransition(.identity)
        .frame(maxWidth: Metrics.assistBarMaxWidth)
        .padding(.horizontal, Metrics.screenPadding)
        .padding(.bottom, 8)
        .animation(.smooth(duration: 0.2), value: openedGuidance == nil)
    }

    private func guidanceLine(_ opened: Guidance) -> some View {
        GuidanceLine(
            guidance: opened,
            current: guidanceStep,
            onNext: { guidanceStep = min(guidanceStep + 1, opened.steps.count - 1) },
            onClose: { showGuidance = false },
            onSkip: { skip(opened) },
            onCheck: settings.showCheckButton ? { openCheck() } : nil
        )
    }

    @ViewBuilder
    private var toolButtons: some View {
        if settings.showHintButton {
            Button(action: openHint) { toolLabel("Hint", "lightbulb") }
                .disabled(sudoku.isSolved)
        }
        if settings.showCheckButton {
            Button(action: openCheck) { toolLabel("Check", "checkmark") }
                .disabled(sudoku.isSolved)
        }
        Button(action: undo) { toolLabel("Undo", "arrow.uturn.backward") }
            .disabled(!canUndo)
    }

    private func toolLabel(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .lineLimit(1)
            .frame(maxWidth: mergeBar ? nil : .infinity, minHeight: mergeBar ? nil : Metrics.keyLabelHeight)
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
    /// What `keyHeight` leaves after the padding that buttons add.
    static let keyLabelHeight: CGFloat = 34
    static let numberPadHeightPortrait: CGFloat = keyHeight * 3 + 8 * 2
    static let keypadWidthLandscape: CGFloat = 260
    static let touchedCornerRadius: CGFloat = 12
    static let assistBarHeight: CGFloat = 60
    static let assistBarMaxWidth: CGFloat = 480
    static let guidanceWidthInToolbar: CGFloat = 400
}

// MARK: - Grid

struct SudokuGrid: View {
    let sudoku: Sudoku
    let selected: Pos?
    let onCellClick: (Pos) -> Void
    var highlightRowAndColumn: Bool = true
    var highlightSameDigits: Bool = true
    var showConflicts: Bool = true
    var hinted: Set<Pos> = []

    private var selectedDigit: Digit? {
        selected.flatMap { sudoku[$0.row, $0.col].digitOrNil }
    }

    private var conflicts: Set<Pos> {
        showConflicts ? sudoku.conflicts() : []
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether a finger is pressing. The selection turns to glass meanwhile, like the knob of a slider.
    @GestureState private var isTouching = false

    var body: some View {
        let conflicts = conflicts
        GeometryReader { proxy in
            let cellSize = proxy.size.width / CGFloat(Sudoku.size)
            ZStack(alignment: .topLeading) {
                Color(.secondarySystemGroupedBackground)
                cells(cellSize) { pos in
                    CellBackground(isGiven: !sudoku[pos.row, pos.col].isEditable, isSameDigit: isSameDigit(pos))
                }
                if let selected, highlightRowAndColumn {
                    Crosshair(row: CGFloat(selected.row), col: CGFloat(selected.col))
                        .fill(Color(.secondarySystemFill), style: FillStyle(eoFill: true))
                }
                GridLines()
                // between the backgrounds and the digits, so that glass doesn't blur the digits
                if let selected {
                    SelectionBox(isTouched: isTouching)
                        .frame(width: cellSize, height: cellSize)
                        .offset(x: cellSize * CGFloat(selected.col), y: cellSize * CGFloat(selected.row))
                }
                HintOutline(cells: hinted, cellSize: cellSize)
                    .transition(.opacity)
                    .id(hinted)   // fades between hints
                    .allowsHitTesting(false)
                cells(cellSize) { pos in
                    CellContent(
                        cell: sudoku[pos.row, pos.col],
                        noteHighlight: highlightSameDigits ? selectedDigit : nil,
                        isConflict: conflicts.contains(pos)
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilityLabel(for: pos))
                    .accessibilityAddTraits(pos == selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onCellClick(pos) }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isTouching) { _, isTouching, _ in isTouching = true }
                    .onChanged { drag in
                        let pos = Pos(
                            row: min(max(Int(drag.location.y / cellSize), 0), Sudoku.size - 1),
                            col: min(max(Int(drag.location.x / cellSize), 0), Sudoku.size - 1)
                        )
                        if pos != selected { onCellClick(pos) }
                    }
            )
            // one animation for everything that follows the selection, so that it all moves together
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: selected)
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isTouching)
            .animation(.easeInOut(duration: 0.2), value: hinted)
        }
        .aspectRatio(1, contentMode: .fit)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func cells<Content: View>(_ size: CGFloat, @ViewBuilder content: @escaping (Pos) -> Content) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<Sudoku.size, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<Sudoku.size, id: \.self) { col in
                        content(Pos(row: row, col: col)).frame(width: size, height: size)
                    }
                }
            }
        }
    }

    private func accessibilityLabel(for pos: Pos) -> String {
        let content = switch sudoku[pos.row, pos.col] {
        case .empty: "Empty"
        case .given(let digit): "\(digit.value), given"
        case .filled(let digit): "\(digit.value)"
        case .notes(let digits): "Notes " + digits.map(\.value).sorted().map(String.init).joined(separator: " ")
        }
        return "\(content), row \(pos.row + 1) column \(pos.col + 1)"
    }

    private func isSameDigit(_ pos: Pos) -> Bool {
        guard highlightSameDigits, pos != selected, let digit = selectedDigit else { return false }
        return sudoku[pos.row, pos.col].digitOrNil == digit
    }
}

private struct CellBackground: View {
    let isGiven: Bool
    let isSameDigit: Bool

    var body: some View {
        ZStack {
            if isGiven { Color(.quaternarySystemFill) }
            // always there, so that it can fade
            Color.accentColor.opacity(isSameDigit ? 0.18 : 0)
        }
    }
}

/// A whole row and column. One shape rather than a tint per cell, so that it can move along
/// with the selection instead of jumping from cell to cell. Fill it with the even-odd rule to
/// leave out the cell where they cross.
private struct Crosshair: Shape {
    var row: CGFloat
    var col: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(row, col) }
        set {
            row = newValue.first
            col = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let cell = rect.width / CGFloat(Sudoku.size)
        var path = Path()
        path.addRect(CGRect(x: 0, y: row * cell, width: rect.width, height: cell))
        path.addRect(CGRect(x: col * cell, y: 0, width: cell, height: rect.height))
        return path
    }
}

/// Runs along the grid lines around `cells`. An outline because the fills already mean something.
private struct HintOutline: View {
    let cells: Set<Pos>
    let cellSize: CGFloat

    @Environment(\.displayScale) private var displayScale

    private let lineWidth: CGFloat = 3

    var body: some View {
        path.fill(Color.accentColor)
    }

    private var path: Path {
        var path = Path()
        // whole pixels, since blurry edges show where the pieces overlap
        func snap(_ line: Int) -> CGFloat {
            ((CGFloat(line) * cellSize - lineWidth / 2) * displayScale).rounded() / displayScale
        }
        func edge(_ fromX: Int, _ fromY: Int, _ toX: Int, _ toY: Int) {
            path.addRect(CGRect(
                x: snap(fromX),
                y: snap(fromY),
                width: snap(toX) - snap(fromX) + lineWidth,
                height: snap(toY) - snap(fromY) + lineWidth
            ))
        }
        for pos in cells {
            let (r, c) = (pos.row, pos.col)
            if !cells.contains(Pos(row: r - 1, col: c)) { edge(c, r, c + 1, r) }
            if !cells.contains(Pos(row: r + 1, col: c)) { edge(c, r + 1, c + 1, r + 1) }
            if !cells.contains(Pos(row: r, col: c - 1)) { edge(c, r, c, r + 1) }
            if !cells.contains(Pos(row: r, col: c + 1)) { edge(c + 1, r, c + 1, r + 1) }
        }
        return path
    }
}

private struct GridLines: View {
    var body: some View {
        Canvas { context, size in
            let cell = size.width / CGFloat(Sudoku.size)
            for isBoxLine in [false, true] {
                var path = Path()
                for i in 1..<Sudoku.size where (i % 3 == 0) == isBoxLine {
                    let at = cell * CGFloat(i)
                    path.move(to: CGPoint(x: at, y: 0))
                    path.addLine(to: CGPoint(x: at, y: size.height))
                    path.move(to: CGPoint(x: 0, y: at))
                    path.addLine(to: CGPoint(x: size.width, y: at))
                }
                let color: Color = isBoxLine ? .primary.opacity(0.55) : Color(.separator)
                context.stroke(path, with: .color(color), lineWidth: isBoxLine ? 1.5 : 0.5)
            }
        }
        .overlay(Rectangle().stroke(Color.primary.opacity(0.55), lineWidth: 1.5))
    }
}

/// Fills its cell at rest. While touched, it's lifted off the grid and made of glass.
private struct SelectionBox: View {
    let isTouched: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: isTouched ? Metrics.touchedCornerRadius : 0, style: .continuous)
        shape
            .fill(Color.accentColor.opacity(isTouched ? 0.15 : 0.35))
            .glassEffect(isTouched ? .regular : .identity, in: shape)
            .scaleEffect(isTouched ? 1.35 : 1)
    }
}

private struct CellContent: View {
    let cell: Cell
    let noteHighlight: Digit?
    let isConflict: Bool

    var body: some View {
        GeometryReader { proxy in
            content(fontSize: proxy.size.height * 0.56)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    @ViewBuilder
    private func content(fontSize: CGFloat) -> some View {
        switch cell {
        case .empty:
            EmptyView()
        case .given(let d):
            Text("\(d.value)")
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(isConflict ? Color.red : Color.primary)
        case .filled(let d):
            Text("\(d.value)")
                .font(.system(size: fontSize))
                .foregroundStyle(isConflict ? Color.red : Color.accentColor)
        case .notes(let digits):
            NotesGrid(digits: digits, highlighted: noteHighlight).padding(2)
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
                                        .font(.system(size: fontSize, weight: isHighlighted ? .bold : .regular))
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
            .font(.body.monospacedDigit())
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
        // renders all the glass in one go, rather than key by key
        GlassEffectContainer(spacing: 8) {
            keys
        }
    }

    private var keys: some View {
        VStack(spacing: 8) {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(stride(from: 1, through: 9, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(start...min(start + columns - 1, 9), id: \.self) { d in
                            let isCompleted = !notesMode && completedDigits.contains(Digit(d))
                            Button { onDigit(d) } label: {
                                Text("\(d)")
                                    .font(.title2)
                                    .foregroundStyle(isCompleted ? Color(.tertiaryLabel) : Color.primary)
                                    .frame(maxWidth: .infinity, minHeight: Metrics.keyLabelHeight)
                            }
                            .disabled(isCompleted)
                        }
                        if start + columns > 10 {   // fills up the last row
                            Button(action: onClear) {
                                Image(systemName: "delete.left")
                                    .foregroundStyle(Color.primary)
                                    .frame(maxWidth: .infinity, minHeight: Metrics.keyLabelHeight)
                            }
                            .accessibilityLabel("Clear")
                        }
                    }
                }
            }
            .buttonStyle(.glass)
            HStack(spacing: 8) {
                if columns == 3 {
                    Button(action: onClear) {
                        wideLabel("Clear", "delete.left").foregroundStyle(Color.primary)
                    }
                    .buttonStyle(.glass)
                }
                if notesMode {
                    Button(action: onToggleNotes) { wideLabel("Notes", "pencil") }
                        .buttonStyle(.glassProminent)
                        .accessibilityAddTraits(.isSelected)
                } else {
                    Button(action: onToggleNotes) { wideLabel("Notes", "pencil").foregroundStyle(Color.primary) }
                        .buttonStyle(.glass)
                }
            }
        }
        .buttonBorderShape(.capsule)
    }

    private func wideLabel(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).frame(maxWidth: .infinity, minHeight: Metrics.keyLabelHeight)
    }
}

#Preview {
    NavigationStack {
        SudokuScreen(game: SavedGame.new(difficulty: .medium, seed: "20260928"))
    }
}
