package com.maxer137.sudoku.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.maxer137.sudoku.R
import com.maxer137.sudoku.core.Cell
import com.maxer137.sudoku.core.Game
import com.maxer137.sudoku.core.Guidance
import com.maxer137.sudoku.core.MoveResult
import com.maxer137.sudoku.core.Pos
import com.maxer137.sudoku.core.Settings
import com.maxer137.sudoku.data.now
import com.maxer137.sudoku.ui.theme.SudokuTheme
import com.maxer137.sudoku.ui.theme.ThemePreviews
import kotlinx.coroutines.delay

@Composable
fun SudokuScreen(
    game: Game,
    settings: Settings,
    onSettingsChange: (Settings) -> Unit,
    onSave: () -> Unit,
    onSaveNow: () -> Unit,
    onExit: () -> Unit,
    modifier: Modifier = Modifier,
) {
    // has to be updated after everything that changes the game
    var view by remember { mutableStateOf(game.view()) }
    var selected by remember { mutableStateOf<Pos?>(null) }
    var notesMode by remember { mutableStateOf(false) }
    var isResumed by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var fillResult by remember { mutableStateOf<MoveResult?>(null) }
    // the latest guidance is kept after closing it, so reopening it continues where it was left
    var guidance by remember { mutableStateOf<Guidance?>(null) }
    var guidanceStep by remember { mutableIntStateOf(0) }
    var showGuidance by remember { mutableStateOf(false) }

    fun updateTimer() {
        game.setActive(isResumed && !showSettings, now())
        view = game.view()
    }

    fun play(move: Game.() -> MoveResult) {
        when (val result = game.move()) {
            MoveResult.NOTHING -> return
            // part of working out a hint, so that stays open
            MoveResult.CHANGED_NOTES -> {}
            MoveResult.CHANGED_DIGITS -> showGuidance = false
            MoveResult.SOLVED, MoveResult.FULL_WITH_MISTAKES -> {
                showGuidance = false
                fillResult = result
            }
        }
        view = game.view()
        onSave()
    }

    fun undo() {
        game.undo(now())
        showGuidance = false
        view = game.view()
        onSave()
    }

    fun setShowSettings(show: Boolean) {
        showSettings = show
        updateTimer()
        onSave()
    }

    fun openGuidance(new: Guidance) {
        if (new != guidance) guidanceStep = 0
        guidance = new
        showGuidance = true
    }

    fun openHint() = openGuidance(game.hint())

    fun openCheck() = openGuidance(game.check())

    val openedGuidance = guidance?.takeIf { showGuidance }

    BackHandler(enabled = openedGuidance != null) { showGuidance = false }

    LifecycleResumeEffect(Unit) {
        isResumed = true
        updateTimer()
        onPauseOrDispose {
            isResumed = false
            updateTimer()
            onSaveNow()
        }
    }

    val tools = listOfNotNull(
        Tool(R.drawable.ic_hint, "Hint", !view.isSolved, ::openHint).takeIf { settings.showHintButton },
        Tool(R.drawable.ic_check, "Check", !view.isSolved, ::openCheck).takeIf { settings.showCheckButton },
        Tool(R.drawable.ic_undo, "Undo", view.canUndo, ::undo),
    )
    val guidanceLine: @Composable (Guidance) -> Unit = { opened ->
        GuidanceLine(
            guidance = opened,
            current = guidanceStep,
            onNext = { guidanceStep = minOf(guidanceStep + 1, opened.steps.lastIndex) },
            onClose = { showGuidance = false },
            onSkip = { openGuidance(game.skipHint()) },
            onCheck = if (settings.showCheckButton) ::openCheck else null,
        )
    }
    val header: @Composable (withTools: Boolean) -> Unit = { withTools ->
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onExit) {
                Icon(painterResource(R.drawable.ic_arrow_back), contentDescription = "Back")
            }
            // whatever the buttons leave over
            Box(Modifier.weight(1f)) {
                if (settings.showTimer) TimerText(game, isRunning = view.isTimerRunning)
            }
            if (withTools) tools.forEach { tool ->
                IconButton(onClick = tool.onClick, enabled = tool.enabled) {
                    Icon(painterResource(tool.icon), contentDescription = tool.label)
                }
            }
            IconButton(onClick = { setShowSettings(true) }) {
                Icon(painterResource(R.drawable.ic_settings), contentDescription = "Settings")
            }
        }
    }
    // guidance takes the place of the buttons that ask for it
    val assistStrip: @Composable () -> Unit = {
        Box(Modifier.fillMaxWidth().heightIn(min = AssistStripHeight), contentAlignment = Alignment.Center) {
            if (openedGuidance != null) {
                guidanceLine(openedGuidance)
            } else {
                Row {
                    tools.forEach { tool ->
                        TextButton(tool.onClick, Modifier.weight(1f), enabled = tool.enabled) {
                            Icon(painterResource(tool.icon), contentDescription = null, Modifier.size(20.dp))
                            Text(tool.label, Modifier.padding(start = 8.dp), maxLines = 1, softWrap = false)
                        }
                    }
                }
            }
        }
    }
    val grid: @Composable (Modifier) -> Unit = { gridModifier ->
        SudokuGrid(
            cells = view.cells,
            conflicts = view.conflicts,
            selected = selected,
            onCellClick = { selected = it },
            modifier = gridModifier,
            highlightRowAndColumn = settings.highlightRowAndColumn,
            highlightSameDigits = settings.highlightSameDigits,
            showConflicts = settings.showConflicts,
            hinted = openedGuidance?.steps?.get(guidanceStep)?.areas.orEmpty().flatMap { it.cells }.toSet(),
        )
    }
    val numberPad: @Composable (columns: Int, Modifier) -> Unit = { columns, padModifier ->
        NumberPad(
            columns = columns,
            notesMode = notesMode,
            completedDigits = view.completedDigits,
            onDigit = { d ->
                selected?.let { play { if (notesMode) toggleNote(it, d, now()) else fill(it, d, now()) } }
            },
            onClear = { selected?.let { play { erase(it, now()) } } },
            onToggleNotes = { notesMode = !notesMode },
            modifier = padModifier,
        )
    }

    BoxWithConstraints(modifier.padding(ScreenPadding)) {
        if (maxWidth > maxHeight) {
            // grid and pad each get their own half,
            // so on a foldable neither crosses the crease
            val halfWidth = (maxWidth - Gap) / 2
            val gridSize = minOf(halfWidth, maxHeight)
            val padAlignment = if (settings.numberPadOnLeft) Alignment.BottomStart else Alignment.BottomEnd
            // too short for a strip of its own
            val mergeStrip = maxHeight < HeaderHeight + AssistStripHeight + KeypadHeight + Gap
            Row(horizontalArrangement = Arrangement.spacedBy(Gap)) {
                val gridHalf = @Composable {
                    Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                        grid(Modifier.size(gridSize))
                    }
                }
                if (!settings.numberPadOnLeft) gridHalf()
                Column(Modifier.weight(1f).fillMaxHeight()) {
                    if (mergeStrip) {
                        Box(Modifier.heightIn(min = AssistStripHeight), contentAlignment = Alignment.Center) {
                            if (openedGuidance != null) guidanceLine(openedGuidance) else header(true)
                        }
                    } else {
                        header(false)
                    }
                    Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = padAlignment) {
                        Column(horizontalAlignment = if (settings.numberPadOnLeft) Alignment.Start else Alignment.End) {
                            if (!mergeStrip) assistStrip()
                            numberPad(3, Modifier.width(minOf(KeypadWidth, halfWidth)))
                        }
                    }
                }
                if (settings.numberPadOnLeft) gridHalf()
            }
        } else {
            // shrink the grid when the screen is too short to fit everything
            val gridSize = minOf(maxWidth, maxHeight - HeaderHeight - AssistStripHeight - NumberPadHeight - Gap * 2)
            Column(
                verticalArrangement = Arrangement.spacedBy(Gap),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                header(false)
                grid(Modifier.size(gridSize.coerceAtLeast(0.dp)))
                // the strip has enough room around its content to go without gaps
                Column {
                    assistStrip()
                    numberPad(5, Modifier)
                }
            }
        }
    }

    if (showSettings) {
        SettingsSheet(
            settings = settings,
            onSettingsChange = onSettingsChange,
            onDismiss = { setShowSettings(false) },
        )
    }

    fillResult?.let { result ->
        FillResultDialog(
            result = result,
            elapsedMs = game.elapsedMs(now()),
            onDismiss = { fillResult = null },
            onExit = onExit,
            onCheck = if (settings.showCheckButton) ::openCheck else null,
        )
    }
}

private val ScreenPadding = 16.dp
private val Gap = 16.dp
private val KeyHeight = 48.dp
// rough sizes of the controls, only used to fit the grid around them
private val HeaderHeight = 48.dp
private val NumberPadHeight = KeyHeight * 3 + 8.dp * 2
private val AssistStripHeight = 56.dp
private val KeypadWidth = 240.dp
private val KeypadHeight = KeyHeight * 4 + 8.dp * 3

private class Tool(
    @param:DrawableRes val icon: Int,
    val label: String,
    val enabled: Boolean,
    val onClick: () -> Unit,
)

@Composable
private fun FillResultDialog(
    result: MoveResult,
    elapsedMs: Long,
    onDismiss: () -> Unit,
    onExit: () -> Unit,
    onCheck: (() -> Unit)?,
) {
    when (result) {
        MoveResult.SOLVED -> AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text("Congratulations!") },
            text = { Text("You solved the puzzle in ${formatElapsed(elapsedMs)}.") },
            confirmButton = { TextButton(onClick = onExit) { Text("Main menu") } },
            dismissButton = { TextButton(onClick = onDismiss) { Text("Close") } },
        )
        else -> AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text("Not quite") },
            text = { Text("The grid is full, but there are mistakes. Keep looking!") },
            confirmButton = { TextButton(onClick = onDismiss) { Text("OK") } },
            dismissButton = onCheck?.let {
                { TextButton(onClick = { onDismiss(); it() }) { Text("Check") } }
            },
        )
    }
}

@Composable
fun SudokuGrid(
    cells: List<Cell>,
    conflicts: List<Pos>,
    selected: Pos?,
    onCellClick: (Pos) -> Unit,
    modifier: Modifier = Modifier,
    highlightRowAndColumn: Boolean = true,
    highlightSameDigits: Boolean = true,
    showConflicts: Boolean = true,
    hinted: Set<Pos> = emptySet(),
) {
    val lineColor = MaterialTheme.colorScheme.onSurface
    val selectedDigit = selected?.let { cells[it.row * 9 + it.col].digitOrNull }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .aspectRatio(1f)
            .border(2.dp, lineColor),
    ) {
        for (boxRow in 0 until 3) {
            Row(Modifier.weight(1f)) {
                for (boxCol in 0 until 3) {
                    Column(
                        Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .border(1.dp, lineColor)
                    ) {
                        for (row in boxRow * 3 until boxRow * 3 + 3) {
                            Row(Modifier.weight(1f)) {
                                for (col in boxCol * 3 until boxCol * 3 + 3) {
                                    val pos = Pos(row, col)
                                    val cell = cells[row * 9 + col]
                                    SudokuCell(
                                        cell = cell,
                                        highlight = when {
                                            pos == selected -> Highlight.Selected
                                            pos in hinted -> Highlight.Hint
                                            highlightSameDigits && selectedDigit != null &&
                                                cell.digitOrNull == selectedDigit -> Highlight.SameDigit
                                            highlightRowAndColumn && selected != null &&
                                                (row == selected.row || col == selected.col) -> Highlight.Peer
                                            else -> Highlight.None
                                        },
                                        isHinted = pos in hinted,
                                        noteHighlight = selectedDigit.takeIf { highlightSameDigits },
                                        isConflict = showConflicts && pos in conflicts,
                                        onClick = { onCellClick(pos) },
                                        modifier = Modifier
                                            .weight(1f)
                                            .fillMaxHeight(),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private enum class Highlight { Selected, Hint, SameDigit, Peer, None }

@Composable
private fun SudokuCell(
    cell: Cell,
    highlight: Highlight,
    isHinted: Boolean,
    noteHighlight: Int?,
    isConflict: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = MaterialTheme.colorScheme
    Box(
        modifier = modifier
            .border(0.5.dp, colors.outline)
            .background(if (cell is Cell.Given) colors.secondaryContainer else Color.Transparent)
            .background(
                when (highlight) {
                    Highlight.Selected -> colors.primaryContainer
                    Highlight.Hint -> colors.tertiary.copy(alpha = 0.5f)
                    Highlight.SameDigit -> colors.primary.copy(alpha = 0.5f)
                    Highlight.Peer -> colors.primary.copy(alpha = 0.3f)
                    Highlight.None -> Color.Transparent
                }
            )
            // the selection hides the tint of a hint
            .then(
                if (isHinted && highlight == Highlight.Selected) Modifier.border(3.dp, colors.tertiary)
                else Modifier
            )
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        if (cell is Cell.Notes) {
            NotesGrid(cell.digits, highlighted = noteHighlight)
        } else {
            Text(
                text = cell.digitOrNull?.toString() ?: "",
                style = MaterialTheme.typography.titleLarge,
                fontWeight = if (cell is Cell.Given) FontWeight.Bold else FontWeight.Normal,
            )
        }
        if (isConflict) {
            Box(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(3.dp)
                    .size(6.dp)
                    .background(colors.error, CircleShape)
            )
        }
    }
}

@Composable
private fun NotesGrid(digits: List<Int>, highlighted: Int?, modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.fillMaxSize().padding(1.dp)) {
        // size the text from the slot rather than a fixed style, since the slots
        // on a phone are smaller than labelSmall's line height (more so with font scaling)
        val slotSize = minOf(maxWidth, maxHeight) / 3
        val fontSize = with(LocalDensity.current) { (slotSize * NoteFontScale).toSp() }
        val style = MaterialTheme.typography.labelSmall.copy(
            fontSize = fontSize,
            lineHeight = fontSize,
            lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.Both),
        )
        Column(Modifier.fillMaxSize()) {
            for (r in 0 until 3) {
                Row(Modifier.weight(1f)) {
                    for (c in 0 until 3) {
                        val digit = r * 3 + c + 1
                        Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            if (digit in digits) {
                                val isHighlighted = digit == highlighted
                                Text(
                                    text = digit.toString(),
                                    style = style,
                                    maxLines = 1,
                                    softWrap = false,
                                    fontWeight = if (isHighlighted) FontWeight.Bold else FontWeight.Normal,
                                    color = if (isHighlighted) MaterialTheme.colorScheme.primary
                                    else MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

// fraction of a note slot's height used as font size, leaving a little room between notes
private const val NoteFontScale = 0.8f

private val Cell.digitOrNull: Int?
    get() = when (this) {
        is Cell.Given -> digit
        is Cell.Filled -> digit
        is Cell.Notes, Cell.Empty -> null
    }

/**
 * Shows how long the player has been working on [game]. Rather than polling, it sleeps until the displayed
 * second actually changes, and stops waking up entirely while the timer is paused.
 */
@Composable
private fun TimerText(game: Game, isRunning: Boolean, modifier: Modifier = Modifier) {
    var elapsedMs by remember { mutableLongStateOf(game.elapsedMs(now())) }
    LaunchedEffect(game, isRunning) {
        elapsedMs = game.elapsedMs(now())
        while (isRunning) {
            delay(1000 - elapsedMs % 1000)
            elapsedMs = game.elapsedMs(now())
        }
    }
    Text(
        text = formatElapsed(elapsedMs),
        style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = "tnum"),
        maxLines = 1,
        softWrap = false,
        modifier = modifier,
    )
}

/** `m:ss`, or `h:mm:ss` once past the hour. */
private fun formatElapsed(ms: Long): String {
    val total = ms / 1000
    val (h, m, s) = Triple(total / 3600, total / 60 % 60, total % 60)
    return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%d:%02d".format(m, s)
}

// less than the default, so "Notes: off" still fits on one line in the keypad
private val WideKeyPadding = PaddingValues(horizontal = 8.dp)

@Composable
private fun NumberPad(
    columns: Int,
    notesMode: Boolean,
    completedDigits: List<Int>,
    onDigit: (Int) -> Unit,
    onClear: () -> Unit,
    onToggleNotes: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        (1..9).chunked(columns).forEach { digits ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                digits.forEach { d ->
                    Button(
                        onClick = { onDigit(d) },
                        enabled = notesMode || d !in completedDigits,
                        modifier = Modifier.weight(1f).height(KeyHeight),
                    ) {
                        Text(d.toString())
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = onClear, modifier = Modifier.weight(1f).height(KeyHeight), contentPadding = WideKeyPadding) {
                Text("Clear")
            }
            if (notesMode) {
                FilledTonalButton(onClick = onToggleNotes, modifier = Modifier.weight(1f).height(KeyHeight), contentPadding = WideKeyPadding) {
                    Text("Notes: on")
                }
            } else {
                OutlinedButton(onClick = onToggleNotes, modifier = Modifier.weight(1f).height(KeyHeight), contentPadding = WideKeyPadding) {
                    Text("Notes: off")
                }
            }
        }
    }
}

/**
 * A board showing every cell state at once for preview
 */
@ThemePreviews
@Composable
private fun SudokuGridColorsPreview() {
    val givens = "93....6.2.26....5.......79.....3...13.894.5..41.5....71..4..2.8..2..9..56...7..1."
    val cells = givens.map { if (it == '.') Cell.Empty else Cell.Given(it.digitToInt()) }.toMutableList<Cell>()
    cells[2] = Cell.Filled(1)
    cells[3] = Cell.Filled(9)
    cells[4] = Cell.Notes(listOf(1, 5, 9))
    cells[18] = Cell.Notes(listOf(1, 9))
    cells[20] = Cell.Filled(3)
    SudokuTheme {
        Surface {
            SudokuGrid(
                cells = cells,
                conflicts = listOf(Pos(0, 0), Pos(0, 3), Pos(0, 1), Pos(2, 2)),
                selected = Pos(0, 0),
                onCellClick = {},
                modifier = Modifier.padding(8.dp),
            )
        }
    }
}
