package com.maxer137.sudoku.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class MistakeCheckTest {
    private val puzzle = Sudoku.puzzle(Difficulty.HARD, Random(1))
    private val solution = puzzle.solution()!!

    private fun Sudoku.fill(cell: Int, value: Int) = with(cell / 9, cell % 9, Cell.Filled(Digit(value)))

    @Test
    fun check_untouchedPuzzleIsCorrect() {
        assertEquals(CheckResult.Correct, puzzle.check())
    }

    @Test
    fun check_correctDigitsAreCorrect() {
        val solved = (0 until 81).fold(puzzle) { b, cell -> b.fill(cell, solution[cell]) }
        assertEquals(CheckResult.Correct, solved.check())
    }

    @Test
    fun check_ignoresNotes() {
        val cell = puzzle.toValues().indexOfFirst { it == 0 }
        val wrong = Digit(solution[cell] % 9 + 1)
        assertEquals(CheckResult.Correct, puzzle.toggleNote(cell / 9, cell % 9, wrong).check())
    }

    @Test
    fun check_unsolvableGivensCantBeChecked() {
        assertEquals(CheckResult.Unavailable, Sudoku.empty().check())
    }

    @Test
    fun check_everySingleWrongDigitIsLocated() {
        val values = puzzle.toValues()
        for (cell in 0 until 81) if (values[cell] == 0) for (d in 1..9) if (d != solution[cell]) {
            val result = puzzle.fill(cell, d).check() as CheckResult.Mistake
            assertEquals(cell.toPos(), result.pos)
        }
    }

    @Test
    fun check_repeatedDigitIsTheSymptom() {
        val values = puzzle.toValues()
        val cell = (0 until 81).first { c -> values[c] == 0 && ROWS[c / 9].any { values[it] != 0 } }
        val repeated = ROWS[cell / 9].map { values[it] }.first { it != 0 }
        val symptom = (puzzle.fill(cell, repeated).check() as CheckResult.Mistake).symptom!!
        assertTrue(symptom.isVisible)
        val problem = symptom.problem as Problem.Repeated
        assertEquals(Digit(repeated), problem.digit)
        assertTrue(cell in problem.house.cells)
    }

    @Test
    fun check_severalWrongDigitsPointAtOneOfThem() {
        val random = Random(5)
        val values = puzzle.toValues()
        val empty = (0 until 81).filter { values[it] == 0 }
        repeat(300) {
            // a random mix of right and wrong digits
            val board = empty.shuffled(random).take(random.nextInt(2, empty.size)).fold(puzzle) { b, cell ->
                b.fill(cell, if (random.nextInt(8) == 0) random.nextInt(1, 10) else solution[cell])
            }
            val mistakes = board.mistakes()!!
            val result = board.check()
            if (mistakes.isEmpty()) {
                assertEquals(CheckResult.Correct, result)
            } else {
                result as CheckResult.Mistake
                assertTrue(result.pos in mistakes)
                assertVisibleSymptomIsReal(board, result.symptom)
            }
        }
    }

    private fun assertVisibleSymptomIsReal(board: Sudoku, symptom: Symptom?) {
        if (symptom == null || !symptom.isVisible) return
        val values = board.toValues()
        fun fits(cell: Int, d: Int) = values[cell] == 0 && PEERS[cell].none { values[it] == d }
        when (val problem = symptom.problem) {
            is Problem.Repeated ->
                assertTrue(problem.house.cells.count { values[it] == problem.digit.value } > 1)
            is Problem.NoPlace ->
                assertTrue(problem.house.cells.none { values[it] == problem.digit.value || fits(it, problem.digit.value) })
            is Problem.NoDigit ->
                assertTrue((1..9).none { fits(problem.pos.toCell(), it) })
        }
    }
}
