package com.maxer137.sudoku.ui

import com.maxer137.sudoku.data.CheckResult
import com.maxer137.sudoku.data.Hint
import com.maxer137.sudoku.data.HintResult
import com.maxer137.sudoku.data.House
import com.maxer137.sudoku.data.HouseKind
import com.maxer137.sudoku.data.Pos
import com.maxer137.sudoku.data.Problem
import com.maxer137.sudoku.data.Symptom
import com.maxer137.sudoku.data.Technique

/** One piece of advice, with the part of the grid it's about. */
data class GuidanceStep(
    /** Kept to a few words, leaving it to [highlight] to say where. */
    val text: String,
    val highlight: Set<Pos> = emptySet(),
    /** Where [highlight] is, for those who can't see it. */
    val location: String? = null,
)

/** Advice that gets more specific with each of its [steps], which are shown one at a time. */
data class Guidance(
    val steps: List<GuidanceStep>,
    /** The technique this is about, if any, which the player can look up. */
    val technique: Technique? = null,
    /** The hint this is about, if the player may say they already know it. */
    val skippable: Hint? = null,
    /** Whether checking for mistakes is what to do next. */
    val suggestsCheck: Boolean = false,
)

fun HintResult.toGuidance(): Guidance = when (this) {
    is HintResult.Found -> Guidance(
        steps = listOf(GuidanceStep(hint.technique.title)) + hint.details(),
        technique = hint.technique,
        skippable = hint.takeUnless { it.placesDigit },
    )
    HintResult.HasMistakes -> Guidance(
        steps = listOf(GuidanceStep("Fix a mistake first")),
        suggestsCheck = true,
    )
    HintResult.Unavailable -> Guidance(listOf(GuidanceStep("No hint available")))
}

fun CheckResult.toGuidance(): Guidance = when (this) {
    CheckResult.Correct -> Guidance(listOf(GuidanceStep("No mistakes so far")))
    is CheckResult.Mistake -> Guidance(
        listOfNotNull(
            GuidanceStep("There's a mistake"),
            symptom?.toStep(),
            box.step("It's in this box"),
            setOf(pos).step("This one is wrong"),
        ),
    )
    CheckResult.Unavailable -> Guidance(listOf(GuidanceStep("Can't check this board")))
}

val Technique.title: String
    get() = when (this) {
        Technique.HIDDEN_SINGLE -> "Hidden single"
        Technique.NAKED_SINGLE -> "Naked single"
        Technique.LOCKED_CANDIDATES -> "Locked candidates"
        Technique.NAKED_PAIR -> "Naked pair"
        Technique.X_WING -> "X-wing"
    }

val Technique.explanation: String
    get() = when (this) {
        Technique.HIDDEN_SINGLE -> "A digit has only one spot left in a row, column or box."
        Technique.NAKED_SINGLE -> "A cell has only one digit left that fits."
        Technique.LOCKED_CANDIDATES ->
            "A digit's only spots in a box are in one line, so it can't be elsewhere in that line. Or the other way around."
        Technique.NAKED_PAIR ->
            "Two cells in a row, column or box fit only the same two digits, so no other cell there can have them."
        Technique.X_WING ->
            "A digit's only two spots in each of two rows line up, so it can't be elsewhere in those columns. Or the other way around."
    }

/** Narrows down where to look, then what for. */
private fun Hint.details(): List<GuidanceStep> {
    val house = houses.first()
    val digit = digits.firstOrNull()?.value
    return when (technique) {
        Technique.HIDDEN_SINGLE -> listOf(
            house.step("Look here"),
            house.step("Where does the $digit go?"),
        )
        Technique.NAKED_SINGLE -> listOf(
            house.step("Look here"),
            cells.step("What fits here?"),
        )
        Technique.LOCKED_CANDIDATES -> listOf(
            house.step("Look here"),
            house.step("Where can the $digit go?"),
            houses[1].step("So where can't it go here?"),
        )
        Technique.NAKED_PAIR -> listOf(
            house.step("Look here"),
            cells.step("What fits these two?"),
        )
        Technique.X_WING -> listOf(
            houses.step("Look here"),
            houses.step("Where can the $digit go?"),
        )
    }
}

private fun Symptom.toStep(): GuidanceStep = when (val problem = problem) {
    is Problem.Repeated -> problem.house.step("More than one ${problem.digit.value} here")
    is Problem.NoPlace -> problem.house.step(
        if (isVisible) "No place for a ${problem.digit.value} here"
        else "A ${problem.digit.value} will run out of room here",
    )
    is Problem.NoDigit -> setOf(problem.pos).step(
        if (isVisible) "Nothing fits here" else "Soon nothing will fit here",
    )
}

private fun House.step(text: String) = listOf(this).step(text)

private fun List<House>.step(text: String) =
    GuidanceStep(text, flatMap { it.positions }.toSet(), joinToString(" and ") { it.label })

private fun Set<Pos>.step(text: String) =
    GuidanceStep(text, this, joinToString(" and ") { "row ${it.row + 1} column ${it.col + 1}" })

private val House.label: String
    get() = when (kind) {
        HouseKind.ROW -> "row ${index + 1}"
        HouseKind.COLUMN -> "column ${index + 1}"
        HouseKind.BOX -> "the ${BoxNames[index]} box"
    }

private val BoxNames = listOf(
    "top left", "top middle", "top right",
    "middle left", "center", "middle right",
    "bottom left", "bottom middle", "bottom right",
)
