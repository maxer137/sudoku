package com.maxer137.sudoku.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class HintTest {
    private fun puzzles(difficulty: Difficulty) = (1L..15L).map { Sudoku.puzzle(difficulty, Random(it)) }

    private fun Sudoku.found(skipped: Set<Hint> = emptySet()) =
        (findHint(skipped) as HintResult.Found).hint

    private fun Sudoku.fill(cell: Int, value: Int) = with(cell / 9, cell % 9, Cell.Filled(Digit(value)))

    @Test
    fun steps_onlyEverDeduceTheTruth_andFinishEveryPuzzle() {
        for (difficulty in Difficulty.entries) for (puzzle in puzzles(difficulty)) {
            val solution = puzzle.solution()!!
            val finder = StepFinder(puzzle.toValues())
            while (finder.values.any { it == 0 }) {
                val step = finder.next()
                assertNotNull("stuck on $difficulty", step)
                step!!.placement?.let { assertEquals(solution[it.cell], it.digit) }
                step.eliminations.forEach { assertNotEquals(solution[it.cell], it.digit) }
                finder.apply(step)
            }
        }
    }

    @Test
    fun findHint_hardPuzzlesUseEveryTechnique() {
        val techniques = mutableSetOf<Technique>()
        for (puzzle in puzzles(Difficulty.HARD)) {
            val solution = puzzle.solution()!!
            var board = puzzle
            val skipped = mutableSetOf<Hint>()
            while (!board.isSolved) {
                val hint = board.found(skipped)
                techniques += hint.technique
                if (!hint.placesDigit) {
                    assertTrue("repeated hint", skipped.add(hint))
                    continue
                }
                val cell = hint.cells.singleOrNull()?.toCell()
                    ?: hint.houses.single().cells.single { solution[it] == hint.digits.single().value }
                board = board.fill(cell, solution[cell])
            }
        }
        assertEquals(Technique.entries.toSet(), techniques)
    }

    @Test
    fun findHint_neverGivesTheCellTogetherWithItsDigit() {
        for (difficulty in Difficulty.entries) for (puzzle in puzzles(difficulty)) {
            val hint = puzzle.found()
            if (hint.placesDigit) assertTrue(hint.cells.isEmpty() || hint.digits.isEmpty())
        }
    }

    @Test
    fun findHint_leavesOutEliminationsAlreadyInTheNotes() {
        // from a hard board that needs an elimination, note exactly the candidates that remain true
        val board = boardNeedingElimination()
        val solution = board.solution()!!
        val noted = (0 until 81).fold(board) { b, cell -> b.toggleNote(cell / 9, cell % 9, Digit(solution[cell])) }
        assertTrue(noted.found().placesDigit)
    }

    @Test
    fun findHint_keepsEliminationsStillInTheNotes() {
        val board = boardNeedingElimination()
        val all = Cell.Notes((1..9).map { Digit(it) }.toSet())
        val noted = (0 until 81).fold(board) { b, cell ->
            if (b[cell / 9, cell % 9] == Cell.Empty) b.with(cell / 9, cell % 9, all) else b
        }
        assertEquals(board.found(), noted.found())
    }

    @Test
    fun findHint_wrongDigitGivesNoHint() {
        val puzzle = puzzles(Difficulty.EASY).first()
        val cell = puzzle.toValues().indexOfFirst { it == 0 }
        val wrong = puzzle.fill(cell, puzzle.solution()!![cell] % 9 + 1)
        assertEquals(HintResult.HasMistakes, wrong.findHint())
    }

    @Test
    fun findHint_unsolvableGivensHaveNoHint() {
        assertEquals(HintResult.Unavailable, Sudoku.empty().findHint())
    }

    private fun boardNeedingElimination(): Sudoku {
        for (puzzle in puzzles(Difficulty.HARD)) {
            val solution = puzzle.solution()!!
            var board = puzzle
            while (!board.isSolved) {
                val hint = board.found()
                if (!hint.placesDigit) return board
                val cell = hint.cells.singleOrNull()?.toCell()
                    ?: hint.houses.single().cells.single { solution[it] == hint.digits.single().value }
                board = board.fill(cell, solution[cell])
            }
        }
        error("no hard puzzle needs an elimination")
    }
}
