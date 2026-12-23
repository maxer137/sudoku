//
//  SudokuScreen.swift
//  Sudoku
//

import SudokuCore
import SwiftUI

private enum FillResult { case solved, mistakes }

struct SudokuScreen: View {
    let game: Game
    let settings: Settings
    let onSettingsChange: (Settings) -> Void
    let onSave: () -> Void
    let onSaveNow: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dismiss) private var dismiss

    /// Has to be updated after everything that changes the game.
    @State private var board: GameView
    @State private var selected: Pos?
    @State private var notesMode = false
    @State private var showSettings = false
    @State private var fillResult: FillResult?
    // the latest guidance is kept after closing it, so reopening it continues where it was left
    @State private var guidance: Guidance?
    @State private var guidanceStep = 0
    @State private var showGuidance = false

    init(
        game: Game,
        settings: Settings,
        onSettingsChange: @escaping (Settings) -> Void,
        onSave: @escaping () -> Void,
        onSaveNow: @escaping () -> Void
    ) {
        self.game = game
        self.settings = settings
        self.onSettingsChange = onSettingsChange
        self.onSave = onSave
        self.onSaveNow = onSaveNow
        _board = State(initialValue: game.view())
    }

    private func updateTimer() {
        setActive(scenePhase == .active && !showSettings)
    }

    /// The app may be closed any moment once this is false, so that saves the game right away.
    private func setActive(_ isActive: Bool) {
        game.setActive(isActive: isActive, nowMs: monotonicNowMs())
        board = game.view()
        if !isActive { onSaveNow() }
    }

    /// Changes the selected cell.
    private func play(_ move: (Pos) -> MoveResult) {
        guard let pos = selected else { return }
        switch move(pos) {
        case .nothing: return
        // part of working out a hint, so that stays open
        case .changedNotes: break
        case .changedDigits: showGuidance = false
        case .solved:
            showGuidance = false
            fillResult = .solved
        case .fullWithMistakes:
            showGuidance = false
            fillResult = .mistakes
        }
        board = game.view()
        onSave()
    }

    private func enter(_ digit: Int) {
        play { pos in
            notesMode
                ? game.toggleNote(pos: pos, digit: Int32(digit), nowMs: monotonicNowMs())
                : game.fill(pos: pos, digit: Int32(digit), nowMs: monotonicNowMs())
        }
    }

    private func erase() {
        play { game.erase(pos: $0, nowMs: monotonicNowMs()) }
    }

    private func undo() {
        guard board.canUndo else { return }
        game.undo(nowMs: monotonicNowMs())
        board = game.view()
        showGuidance = false
        onSave()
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

    private func openHint() { openGuidance(game.hint()) }

    private func openCheck() { openGuidance(game.check()) }

    private var openedGuidance: Guidance? { showGuidance ? guidance : nil }

    /// Moves the selection with the arrow keys.
    private func moveSelection(rows: Int, cols: Int) {
        guard let pos = selected else {
            selected = Pos(row: boardSize / 2, col: boardSize / 2)
            return
        }
        func clamp(_ index: Int) -> Int { min(max(index, 0), boardSize - 1) }
        selected = Pos(row: clamp(Int(pos.row) + rows), col: clamp(Int(pos.col) + cols))
    }

    private func cancel() {
        if showGuidance { showGuidance = false } else { selected = nil }
    }

    /// Keys that the system would otherwise use itself.
    private var keyCommands: some View {
        let commands = [
            KeyCommand(title: "Up", input: UIKeyCommand.inputUpArrow) { moveSelection(rows: -1, cols: 0) },
            KeyCommand(title: "Down", input: UIKeyCommand.inputDownArrow) { moveSelection(rows: 1, cols: 0) },
            KeyCommand(title: "Left", input: UIKeyCommand.inputLeftArrow) { moveSelection(rows: 0, cols: -1) },
            KeyCommand(title: "Right", input: UIKeyCommand.inputRightArrow) { moveSelection(rows: 0, cols: 1) },
            KeyCommand(title: "Erase", input: "\u{8}", action: erase),
            KeyCommand(title: "Erase", input: UIKeyCommand.inputDelete, action: erase),
            KeyCommand(title: showGuidance ? "Close" : "Deselect", input: UIKeyCommand.inputEscape, action: cancel),
        ]
        return KeyCommands(commands: commands, isActive: !showSettings && fillResult == nil)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }

    /// Other keys, which work regardless of which buttons are on screen. Invisible buttons, so
    /// that they work without focus and are listed when holding the command key.
    private var keyboardShortcuts: some View {
        ZStack {
            Button("Erase", action: erase).keyboardShortcut("0", modifiers: [])
            Button(notesMode ? "Pen" : "Notes") { notesMode.toggle() }.keyboardShortcut("n", modifiers: [])
            Button("Undo", action: undo).keyboardShortcut("z", modifiers: .command).disabled(!board.canUndo)
            if settings.showHintButton {
                Button("Hint", action: openHint).keyboardShortcut("h", modifiers: []).disabled(board.isSolved)
            }
            if settings.showCheckButton {
                Button("Check", action: openCheck).keyboardShortcut("c", modifiers: []).disabled(board.isSolved)
            }
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var gameBody: some View {
        GeometryReader { proxy in
            if proxy.size.width > proxy.size.height {
                landscapeBody(size: proxy.size)
            } else {
                portraitBody(size: proxy.size)
            }
        }
        .padding(Metrics.screenPadding)
        .background { keyboardShortcuts }
        .background { keyCommands }
    }

    var body: some View {
        gameBody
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
                    TimerText(game: game, isRunning: board.isTimerRunning)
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
                Text("You solved the puzzle in \(formatElapsed(game.elapsedMs(nowMs: monotonicNowMs()))).")
            case .mistakes:
                Text("The grid is full, but there are mistakes. Keep looking!")
            }
        }
        .onAppear { updateTimer() }
        .onDisappear { setActive(false) }
        .onChange(of: scenePhase) { _, _ in updateTimer() }
    }

    @ViewBuilder
    private var gridView: some View {
        SudokuGrid(
            cells: board.cells,
            conflictingCells: board.conflicts,
            selected: selected,
            onSelect: { selected = $0 },
            highlightRowAndColumn: settings.highlightRowAndColumn,
            highlightSameDigits: settings.highlightSameDigits,
            showConflicts: settings.showConflicts,
            hinted: openedGuidance?.steps[guidanceStep].areas.map(\.cells) ?? []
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
            onSkip: { openGuidance(game.skipHint()) },
            onCheck: settings.showCheckButton ? { openCheck() } : nil
        )
    }

    @ViewBuilder
    private var toolButtons: some View {
        if settings.showHintButton {
            Button(action: openHint) { toolLabel("Hint", "lightbulb") }
                .disabled(board.isSolved)
        }
        if settings.showCheckButton {
            Button(action: openCheck) { toolLabel("Check", "checkmark") }
                .disabled(board.isSolved)
        }
        Button(action: undo) { toolLabel("Undo", "arrow.uturn.backward") }
            .disabled(!board.canUndo)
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
            notesMode: $notesMode,
            completedDigits: board.completedDigits,
            onDigit: enter,
            onErase: erase
        )
    }

    @ViewBuilder
    private func portraitBody(size: CGSize) -> some View {
        // shrink the grid when the screen is too short to fit everything
        // short screens get wider, fewer rows of keys, which leaves more room for the grid
        let columns = size.height < Metrics.minHeightForSquarePad ? 5 : 3
        let gridSize = max(0, min(size.width, size.height - Metrics.numberPadHeight(columns: columns) - Metrics.gap))
        VStack(spacing: Metrics.gap) {
            gridView.frame(width: gridSize, height: gridSize)
            numberPad(columns: columns).frame(width: min(gridSize, Metrics.keypadWidth))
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
                numberPad(columns: 3).frame(width: min(Metrics.keypadWidth, halfWidth))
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
    static let keyHeight: CGFloat = 44
    /// What `keyHeight` leaves after the padding that buttons add.
    static let keyLabelHeight: CGFloat = 30
    static let modeSwitchWidth: CGFloat = 148
    static let modeRowHeight: CGFloat = 44
    static let keySpacing: CGFloat = 8
    static let minHeightForSquarePad: CGFloat = 540
    static func numberPadHeight(columns: Int) -> CGFloat {
        let rows = CGFloat((9 + columns - 1) / columns)
        return modeRowHeight + (keySpacing + keyHeight) * rows
    }
    static let keypadWidth: CGFloat = 264
    static let touchedCornerRadius: CGFloat = 12
    static let boardCornerRadius: CGFloat = 10
    static let cellCornerRadius: CGFloat = 6
    static let cellInset: CGFloat = 0.5
    static let assistBarHeight: CGFloat = 60
    static let assistBarMaxWidth: CGFloat = 480
    static let guidanceWidthInToolbar: CGFloat = 400
}

// MARK: - Grid

struct SudokuGrid: View {
    /// All of them, row by row.
    let cells: [Cell]
    let conflictingCells: [Pos]
    let selected: Pos?
    let onSelect: (Pos?) -> Void
    var highlightRowAndColumn: Bool = true
    var highlightSameDigits: Bool = true
    var showConflicts: Bool = true
    var hinted: [[Pos]] = []

    private var selectedDigit: Int32? {
        selected.flatMap { cells[$0.cell].digitOrNil }
    }

    private var conflicts: Set<Pos> {
        showConflicts ? Set(conflictingCells) : []
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Whether a finger is pressing. The selection turns to glass meanwhile, like the knob of a slider.
    @GestureState private var isTouching = false
    @State private var touch: Touch?
    @State private var haptics = UISelectionFeedbackGenerator()

    var body: some View {
        let conflicts = conflicts
        GeometryReader { proxy in
            let layout = BoardLayout(side: proxy.size.width)
            ZStack(alignment: .topLeading) {
                boardShape.fill(Color(.secondarySystemGroupedBackground))
                // a hint says where to look, so it isn't accompanied by anything else that does
                if let selected, highlightRowAndColumn, hinted.isEmpty {
                    let origin = layout.rect(of: selected).origin
                    Crosshair(x: origin.x, y: origin.y, thickness: layout.cell)
                        .fill(Color(.secondarySystemFill))
                        .clipShape(boardShape)
                        .transition(.opacity)
                }
                GridLines(layout: layout)
                forEachCell(layout) { pos in
                    CellBackground(isSameDigit: isSameDigit(pos))
                }
                // between the backgrounds and the digits, so that glass doesn't blur the digits
                if let selected {
                    let rect = layout.rect(of: selected)
                    SelectionBox(isTouched: isTouching, isConflict: conflicts.contains(selected))
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .transition(.opacity)
                }
                forEachCell(layout) { pos in
                    CellContent(
                        cell: cells[pos.cell],
                        noteHighlight: highlightSameDigits ? selectedDigit : nil,
                        isConflict: conflicts.contains(pos),
                        isOnSelection: pos == selected && !isTouching
                    )
                    .contentShape(.hoverEffect, .rect(cornerRadius: Metrics.cellCornerRadius))
                    .hoverEffect(.highlight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilityLabel(for: pos))
                    .accessibilityAddTraits(pos == selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { onSelect(pos == selected ? nil : pos) }
                }
                HintBubbles(areas: hinted, layout: layout)
                    .id(hinted)   // fades between hints
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isTouching) { _, isTouching, _ in isTouching = true }
                    .onChanged { drag in
                        let pos = layout.pos(at: drag.location)
                        if touch == nil {
                            haptics.prepare()
                            touch = Touch(start: pos, startTime: drag.time, startedOnSelection: pos == selected)
                        }
                        // only once, since every change to the state renders the grid again
                        if let current = touch, !current.hasMoved, pos != current.start { touch?.hasMoved = true }
                        if pos != selected { select(pos) }
                    }
                    .onEnded { drag in
                        if touch?.isDeselectingTap(endedAt: drag.time) == true { select(nil) }
                        touch = nil
                    }
            )
            // also covers touches that get cancelled, which don't end
            .onChange(of: isTouching) { _, isTouching in
                if !isTouching { touch = nil }
            }
            // one animation for everything that follows the selection, so that it all moves together
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: selected)
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isTouching)
            .animation(.easeInOut(duration: 0.2), value: hinted)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// Plays the haptics right away and keeps them ready for the next cell of a drag.
    private func select(_ pos: Pos?) {
        onSelect(pos)
        haptics.selectionChanged()
        haptics.prepare()
    }

    private func forEachCell<Content: View>(_ layout: BoardLayout, @ViewBuilder content: @escaping (Pos) -> Content) -> some View {
        ForEach(0..<boardSize * boardSize, id: \.self) { cell in
            let pos = Pos(cell: cell)
            let rect = layout.rect(of: pos)
            content(pos)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
        }
    }

    private func accessibilityLabel(for pos: Pos) -> String {
        let content = switch cells[pos.cell] {
        case .empty: "Empty"
        case .given(let digit): "\(digit), given"
        case .filled(let digit): "\(digit)"
        case .notes(let digits): "Notes " + digits.map { "\($0)" }.joined(separator: " ")
        }
        return "\(content), row \(pos.row + 1) column \(pos.col + 1)"
    }

    private func isSameDigit(_ pos: Pos) -> Bool {
        guard highlightSameDigits, pos != selected, let digit = selectedDigit else { return false }
        return cells[pos.cell].digitOrNil == digit
    }
}

/// What's known about the touch in progress.
private struct Touch {
    let start: Pos
    let startTime: Date
    let startedOnSelection: Bool
    var hasMoved = false

    /// Tapping the selected cell deselects it. Holding or dragging it doesn't.
    func isDeselectingTap(endedAt time: Date) -> Bool {
        startedOnSelection && !hasMoved && time.timeIntervalSince(startTime) < 0.4
    }
}

private let boardShape = RoundedRectangle(cornerRadius: Metrics.boardCornerRadius, style: .continuous)

/// Where everything is on the board.
private struct BoardLayout: Equatable {
    let side: CGFloat

    var cell: CGFloat { side / CGFloat(boardSize) }

    func rect(of pos: Pos) -> CGRect {
        CGRect(x: CGFloat(pos.col) * cell, y: CGFloat(pos.row) * cell, width: cell, height: cell)
    }

    /// The smallest rectangle around all of `area`.
    func rect(around area: [Pos]) -> CGRect {
        area.reduce(CGRect.null) { $0.union(rect(of: $1)) }
    }

    /// The cell at `point`, or the nearest one if it's outside of the board.
    func pos(at point: CGPoint) -> Pos {
        Pos(row: index(at: point.y), col: index(at: point.x))
    }

    private func index(at offset: CGFloat) -> Int {
        guard cell > 0 else { return 0 }
        return min(max(Int(offset / cell), 0), boardSize - 1)
    }
}

private struct CellBackground: View {
    let isSameDigit: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: Metrics.cellCornerRadius, style: .continuous)
            .inset(by: Metrics.cellInset)
            // always there, so that it can fade
            .fill(Color.accentColor.opacity(isSameDigit ? 0.18 : 0))
    }
}

/// A whole row and column. One shape rather than a tint per cell, so that it can move along
/// with the selection instead of jumping from cell to cell.
private struct Crosshair: Shape {
    var x: CGFloat
    var y: CGFloat
    let thickness: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, y) }
        set {
            x = newValue.first
            y = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(CGRect(x: 0, y: y, width: rect.width, height: thickness))
        path.addRect(CGRect(x: x, y: 0, width: thickness, height: rect.height))
        return path
    }
}

/// An empty bubble around each area to look at, which leaves what's inside as it is.
/// In the label color, since the accent color stands for the player's selection and digits.
private struct HintBubbles: View {
    let areas: [[Pos]]
    let layout: BoardLayout

    var body: some View {
        // several bubbles may be neighbors, so those stay within their own area
        let outset: CGFloat = areas.count == 1 ? 2 : -1
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(areas.indices, id: \.self) { index in
                let rect = layout.rect(around: areas[index]).insetBy(dx: -outset, dy: -outset)
                RoundedRectangle(cornerRadius: Metrics.boardCornerRadius + outset, style: .continuous)
                    .stroke(Color.primary, lineWidth: 2.5)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct GridLines: View {
    let layout: BoardLayout

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let cellColor: Color = contrast == .increased ? .secondary : Color(.separator)
        let boxColor = Color.primary.opacity(contrast == .increased ? 1 : 0.5)
        ZStack {
            lines { $0 % 3 != 0 }.stroke(cellColor, lineWidth: 0.5)
            lines { $0 % 3 == 0 }.stroke(boxColor, lineWidth: 1.5)
            boardShape.stroke(boxColor, lineWidth: 1.5)
        }
    }

    private func lines(where isIncluded: (Int) -> Bool) -> Path {
        Path { path in
            for i in 1..<boardSize where isIncluded(i) {
                let at = CGFloat(i) * layout.cell
                path.move(to: CGPoint(x: at, y: 0))
                path.addLine(to: CGPoint(x: at, y: layout.side))
                path.move(to: CGPoint(x: 0, y: at))
                path.addLine(to: CGPoint(x: layout.side, y: at))
            }
        }
    }
}

/// Fills its cell at rest. While touched, it's lifted off the grid and made of glass.
private struct SelectionBox: View {
    let isTouched: Bool
    let isConflict: Bool

    var body: some View {
        let shape = RoundedRectangle(
            cornerRadius: isTouched ? Metrics.touchedCornerRadius : Metrics.cellCornerRadius,
            style: .continuous
        )
        shape
            .fill((isConflict ? Color.red : Color.accentColor).opacity(isTouched ? 0.15 : 1))
            .glassEffect(isTouched ? .regular : .identity, in: shape)
            .padding(isTouched ? 0 : Metrics.cellInset)
            .scaleEffect(isTouched ? 1.35 : 1)
    }
}

private struct CellContent: View {
    let cell: Cell
    let noteHighlight: Int32?
    let isConflict: Bool
    /// Whether it's on top of the solid color of the selection.
    let isOnSelection: Bool

    private func color(_ normal: Color) -> Color {
        if isOnSelection { return .white }
        return isConflict ? .red : normal
    }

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
            Text("\(d)")
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(color(.primary))
        case .filled(let d):
            Text("\(d)")
                .font(.system(size: fontSize))
                .foregroundStyle(color(.accentColor))
        case .notes(let digits):
            NotesGrid(digits: digits, highlighted: noteHighlight, isOnSelection: isOnSelection).padding(2)
        }
    }
}

private struct NotesGrid: View {
    let digits: [Int32]
    let highlighted: Int32?
    let isOnSelection: Bool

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
                            let digit = Int32(r * 3 + c + 1)
                            Group {
                                if digits.contains(digit) {
                                    let isHighlighted = digit == highlighted
                                    Text("\(digit)")
                                        .font(.system(size: fontSize, weight: isHighlighted ? .bold : .regular))
                                        .foregroundStyle(isOnSelection ? Color.white : isHighlighted ? Color.accentColor : Color.secondary)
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

/// Shows how long the player has been working on `game`. Rather than polling, it sleeps until the displayed
/// second actually changes, and stops waking up entirely while the timer is paused.
private struct TimerText: View {
    let game: Game
    let isRunning: Bool

    @State private var elapsedMs: Int64 = 0
    @State private var tickTask: Task<Void, Never>?

    var body: some View {
        Text(formatElapsed(elapsedMs))
            .font(.body.monospacedDigit())
            .onAppear { restart() }
            .onChange(of: isRunning) { _, _ in restart() }
            .onDisappear { tickTask?.cancel() }
    }

    private func restart() {
        tickTask?.cancel()
        elapsedMs = game.elapsedMs(nowMs: monotonicNowMs())
        guard isRunning else { return }
        tickTask = Task {
            while !Task.isCancelled {
                let ms = game.elapsedMs(nowMs: monotonicNowMs())
                let delayMs = 1000 - ms % 1000
                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                if Task.isCancelled { return }
                elapsedMs = game.elapsedMs(nowMs: monotonicNowMs())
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
    @Binding var notesMode: Bool
    let completedDigits: [Int32]
    let onDigit: (Int) -> Void
    let onErase: () -> Void

    var body: some View {
        VStack(spacing: Metrics.keySpacing) {
            HStack {
                Picker("Input", selection: $notesMode) {
                    Text("Pen").tag(false)
                    Text("Notes").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: Metrics.modeSwitchWidth)
                Spacer()
                Button(action: onErase) {
                    Image(systemName: "eraser")
                        .frame(width: Metrics.modeRowHeight, height: Metrics.modeRowHeight)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain)
                .hoverEffect()
                .accessibilityLabel("Eraser")
            }
            .frame(height: Metrics.modeRowHeight)
            // renders all the glass in one go, rather than key by key
            GlassEffectContainer(spacing: Metrics.keySpacing) {
                keys
            }
        }
        .buttonBorderShape(.capsule)
    }

    private var keys: some View {
        Grid(horizontalSpacing: Metrics.keySpacing, verticalSpacing: Metrics.keySpacing) {
            ForEach(Array(stride(from: 1, through: 9, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start...min(start + columns - 1, 9), id: \.self) { d in
                        let isCompleted = !notesMode && completedDigits.contains(Int32(d))
                        Button { onDigit(d) } label: {
                            Text("\(d)")
                                .font(.title2)
                                .foregroundStyle(isCompleted ? Color(.tertiaryLabel) : Color.primary)
                                .frame(maxWidth: .infinity, minHeight: Metrics.keyLabelHeight)
                        }
                        .keyboardShortcut(KeyEquivalent(Character("\(d)")), modifiers: [])
                        .disabled(isCompleted)
                    }
                }
            }
        }
        .buttonStyle(.glass)
    }
}

#Preview {
    @Previewable @State var model = SudokuModel.empty()
    NavigationStack {
        if let game = model.game {
            SudokuScreen(
                game: game,
                settings: model.settings,
                onSettingsChange: model.changeSettings,
                onSave: model.saveGame,
                onSaveNow: model.saveGameNow
            )
        }
    }
    .task { _ = await model.startGame(.medium) }
}
