package com.maxer137.sudoku.data

/** Proof that a board can't be completed. */
sealed interface Problem {
    /** [house] holds [digit] more than once. */
    data class Repeated(val house: House, val digit: Digit) : Problem

    /** [house] still needs [digit], but has no cell left for it. */
    data class NoPlace(val house: House, val digit: Digit) : Problem

    /** No digit fits the empty cell at [pos]. */
    data class NoDigit(val pos: Pos) : Problem
}

/** A consequence of a wrong digit: evidence that it is wrong, without saying which it is. */
data class Symptom(
    val problem: Problem,
    /** Whether the board shows this already, rather than after filling in some more digits. */
    val isVisible: Boolean,
)

sealed interface CheckResult {
    data object Correct : CheckResult

    /** The digit at [pos] is wrong, which causes [symptom] if there is one. */
    data class Mistake(val symptom: Symptom?, val pos: Pos) : CheckResult {
        val box: House
            get() = House.boxOf(pos.toCell())
    }

    data object Unavailable : CheckResult
}

/** Compares the player's digits (not their notes) to the solution. */
fun Sudoku.check(): CheckResult {
    val solution = solution() ?: return CheckResult.Unavailable
    val mistakes = mistakes().orEmpty().map { it.toCell() }
    if (mistakes.isEmpty()) return CheckResult.Correct

    val (symptom, culprit) = explain(toValues(), solution, mistakes)
    return CheckResult.Mistake(symptom, (culprit ?: mistakes.first()).toPos())
}

/** Reasons on from [board] until something breaks. Returns what did, and the mistake behind it. */
private fun explain(board: IntArray, solution: IntArray, mistakes: List<Int>): Pair<Symptom?, Int?> {
    // a deduction that ruled out the truth can only have gone wrong because of a mistake: either
    // the cell in question holds one, or one that it can see holds the digit it should have had
    fun culprit(ruledOut: List<Candidate>): Int? {
        val truths = ruledOut.filter { solution[it.cell] == it.digit }
        return mistakes.firstOrNull { m ->
            truths.any { it.cell == m || (it.cell in PEERS[m] && it.digit == board[m]) }
        }
    }

    repeatedDigit(board)?.let { problem ->
        val culprit = mistakes.first { it in problem.house.cells && board[it] == problem.digit.value }
        return Symptom(problem, isVisible = true) to culprit
    }

    val finder = StepFinder(board)
    var culprit: Int? = null
    var isVisible = true
    while (true) {
        finder.deadEnd()?.let { (problem, ruledOut) ->
            return Symptom(problem, isVisible) to (culprit ?: culprit(ruledOut))
        }
        val step = finder.next() ?: return null to culprit
        if (culprit == null) culprit = culprit(step.requires)
        finder.apply(step)
        isVisible = false
    }
}

private fun repeatedDigit(board: IntArray): Problem.Repeated? {
    for (house in House.all) for (d in 1..9) {
        if (house.cells.count { board[it] == d } > 1) return Problem.Repeated(house, Digit(d))
    }
    return null
}

/** A cell or house that can't be completed anymore, and the candidates it's lacking. */
private fun StepFinder.deadEnd(): Pair<Problem, List<Candidate>>? {
    for (house in House.all) for (d in 1..9) {
        if (house.cells.none { values[it] == d } && spotsFor(d, house).isEmpty()) {
            return Problem.NoPlace(house, Digit(d)) to house.cells.map { Candidate(it, d) }
        }
    }
    for (cell in 0 until 81) {
        if (values[cell] == 0 && digitsOf(cell).isEmpty()) {
            return Problem.NoDigit(cell.toPos()) to (1..9).map { Candidate(cell, it) }
        }
    }
    return null
}
