package com.maxer137.sudoku.data

enum class HouseKind { ROW, COLUMN, BOX }

/** A row, column or 3x3 box: nine cells that together hold every digit once. */
data class House(val kind: HouseKind, val index: Int) {
    val positions: Set<Pos>
        get() = cells.map { it.toPos() }.toSet()

    internal val cells: IntArray
        get() = when (kind) {
            HouseKind.ROW -> ROWS[index]
            HouseKind.COLUMN -> COLS[index]
            HouseKind.BOX -> BOXES[index]
        }

    internal companion object {
        val rows = List(9) { House(HouseKind.ROW, it) }
        val columns = List(9) { House(HouseKind.COLUMN, it) }
        val boxes = List(9) { House(HouseKind.BOX, it) }

        // boxes first, since those are the easiest to scan
        val all = boxes + rows + columns

        fun boxOf(cell: Int) = boxes[cell / 9 / 3 * 3 + cell % 9 / 3]
    }
}

internal fun Int.toPos() = Pos(this / 9, this % 9)
internal fun Pos.toCell() = row * 9 + col

/** The digit of every cell, row by row, with 0 for cells without one. */
internal fun Sudoku.toValues(): IntArray =
    data.flatten().map { it.digitOrNull?.value ?: 0 }.toIntArray()

/** The solved digits, row by row, or null if the givens can't be solved with the known techniques. */
internal fun Sudoku.solution(): IntArray? {
    val givens = data.flatten().map { (it as? Cell.Given)?.digit?.value ?: 0 }.toIntArray()
    val solver = LogicSolver(givens)
    solver.rate(Difficulty.HARD.level) ?: return null
    return solver.values
}
