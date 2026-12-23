package com.maxer137.sudoku.data

/**
 * What to look for next, without the answer: [cells] is never given together with the digit
 * to place there.
 */
data class Hint(
    val technique: Technique,
    /** Where to look. For locked candidates: where the pattern is, then what it affects. */
    val houses: List<House>,
    /** The cells worth looking at, empty if they would give the answer away. */
    val cells: Set<Pos>,
    /** The digits worth looking at, empty if they would give the answer away. */
    val digits: Set<Digit>,
) {
    /** Whether following the hint places a digit, rather than only ruling out candidates. */
    val placesDigit: Boolean
        get() = technique == Technique.HIDDEN_SINGLE || technique == Technique.NAKED_SINGLE
}

sealed interface HintResult {
    data class Found(val hint: Hint) : HintResult

    /** A digit on the board is wrong, so reasoning from it would only mislead. */
    data object HasMistakes : HintResult
    data object Unavailable : HintResult
}

/**
 * The next step to take on this board, leaving out the hints in [skipped] and those the
 * player's notes show they already found.
 *
 * Notes are only used to tell what was found. They can't be used to reason from, since some
 * players only write down some of the candidates.
 */
fun Sudoku.findHint(skipped: Set<Hint> = emptySet()): HintResult {
    val mistakes = mistakes() ?: return HintResult.Unavailable
    if (mistakes.isNotEmpty()) return HintResult.HasMistakes

    val hint = stepsToNextDigit(toValues()).firstNotNullOfOrNull { (step, needed) ->
        step.toHint().takeUnless { hint ->
            step.placement == null && (hint in skipped || needed.all(::isNotedAsImpossible))
        }
    }
    return if (hint == null) HintResult.Unavailable else HintResult.Found(hint)
}

/** The positions of the player's wrong digits, or null if the solution isn't known. */
fun Sudoku.mistakes(): Set<Pos>? {
    val solution = solution() ?: return null
    return toValues().withIndex()
        .filter { (cell, value) -> value != 0 && value != solution[cell] }
        .map { (cell, _) -> cell.toPos() }
        .toSet()
}

private fun Sudoku.isNotedAsImpossible(candidate: Candidate): Boolean {
    val (row, col) = candidate.cell.toPos()
    val notes = this[row, col] as? Cell.Notes ?: return false
    return Digit(candidate.digit) !in notes.digits
}

/**
 * The steps up to and including the first one that places a digit, without those that turn
 * out not to contribute to it. Each comes with the eliminations that do contribute.
 */
private fun stepsToNextDigit(board: IntArray): List<Pair<Step, List<Candidate>>> {
    val finder = StepFinder(board)
    val steps = generateSequence { finder.next()?.also(finder::apply) }
        .takeWhileInclusive { it.placement == null }
    if (steps.lastOrNull()?.placement == null) return emptyList()

    // walk back from the digit to find which steps it depends on
    val initial = StepFinder(board)
    val required = mutableSetOf<Candidate>()
    val contributing = mutableListOf<Pair<Step, List<Candidate>>>()
    for (step in steps.asReversed()) {
        val needed = step.eliminations.filter { it in required }
        if (step.placement == null && needed.isEmpty()) continue
        contributing += step to needed
        required += step.requires.filter(initial::isOpen)
    }
    return contributing.asReversed()
}

private fun <T> Sequence<T>.takeWhileInclusive(predicate: (T) -> Boolean): List<T> = buildList {
    for (item in this@takeWhileInclusive) {
        add(item)
        if (!predicate(item)) break
    }
}

private fun Step.toHint() = Hint(
    technique = technique,
    houses = houses,
    cells = if (technique == Technique.HIDDEN_SINGLE) emptySet() else cells.map { it.toPos() }.toSet(),
    digits = if (technique == Technique.NAKED_SINGLE) emptySet() else digits.map { Digit(it) }.toSet(),
)
