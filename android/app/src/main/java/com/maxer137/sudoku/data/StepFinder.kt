package com.maxer137.sudoku.data

/** [digit] as a possibility for [cell]. */
internal data class Candidate(val cell: Int, val digit: Int)

enum class Technique { HIDDEN_SINGLE, NAKED_SINGLE, LOCKED_CANDIDATES, NAKED_PAIR, X_WING }

/**
 * One logical deduction, either placing a digit or ruling out candidates.
 *
 * The deduction holds because every candidate in [requires] is already ruled out.
 */
internal data class Step(
    val technique: Technique,
    /** Where the pattern is. For locked candidates: where it is, then where it rules things out. */
    val houses: List<House>,
    val cells: List<Int>,
    val digits: Set<Int>,
    val placement: Candidate? = null,
    val eliminations: List<Candidate> = emptyList(),
    val requires: List<Candidate>,
)

/** Solves a board one explainable [Step] at a time, easiest technique first. */
internal class StepFinder(board: IntArray) {
    val values = board.copyOf()
    private val open = Array(81) { cell ->
        BooleanArray(10) { d -> d > 0 && values[cell] == 0 && PEERS[cell].none { values[it] == d } }
    }

    fun isOpen(candidate: Candidate) = open[candidate.cell][candidate.digit]

    fun digitsOf(cell: Int): Set<Int> = (1..9).filter { open[cell][it] }.toSet()

    fun spotsFor(digit: Int, house: House): List<Int> = house.cells.filter { open[it][digit] }

    fun apply(step: Step) {
        step.placement?.let { (cell, digit) ->
            values[cell] = digit
            open[cell].fill(false)
            for (p in PEERS[cell]) open[p][digit] = false
        }
        for ((cell, digit) in step.eliminations) open[cell][digit] = false
    }

    fun next(): Step? =
        hiddenSingle() ?: nakedSingle() ?: lockedCandidates() ?: nakedPair() ?: xWing()

    private fun hiddenSingle(): Step? {
        for (house in House.all) for (d in 1..9) {
            val cell = spotsFor(d, house).singleOrNull() ?: continue
            if (house.cells.any { values[it] == d }) continue
            return Step(
                technique = Technique.HIDDEN_SINGLE,
                houses = listOf(house),
                cells = listOf(cell),
                digits = setOf(d),
                placement = Candidate(cell, d),
                requires = house.cells.filter { it != cell }.map { Candidate(it, d) },
            )
        }
        return null
    }

    private fun nakedSingle(): Step? {
        for (cell in 0 until 81) {
            val d = digitsOf(cell).singleOrNull() ?: continue
            return Step(
                technique = Technique.NAKED_SINGLE,
                houses = listOf(House.boxOf(cell)),
                cells = listOf(cell),
                digits = setOf(d),
                placement = Candidate(cell, d),
                requires = (1..9).filter { it != d }.map { Candidate(cell, it) },
            )
        }
        return null
    }

    /** All spots for a digit in one house share a second house, so the rest of that one can't have it. */
    private fun lockedCandidates(): Step? {
        for (source in House.all) for (d in 1..9) {
            val spots = spotsFor(d, source)
            if (spots.size < 2) continue
            for (target in House.all) {
                if (target == source || !spots.all { it in target.cells }) continue
                val eliminations = spotsFor(d, target).filter { it !in spots }.map { Candidate(it, d) }
                if (eliminations.isEmpty()) continue
                return Step(
                    technique = Technique.LOCKED_CANDIDATES,
                    houses = listOf(source, target),
                    cells = spots,
                    digits = setOf(d),
                    eliminations = eliminations,
                    requires = source.cells.filter { it !in spots }.map { Candidate(it, d) },
                )
            }
        }
        return null
    }

    private fun nakedPair(): Step? {
        for (house in House.all) {
            val pairs = house.cells.filter { digitsOf(it).size == 2 }.groupBy { digitsOf(it) }
            for ((digits, cells) in pairs) {
                if (cells.size != 2) continue
                val eliminations = house.cells.filter { it !in cells }
                    .flatMap { cell -> digits.map { Candidate(cell, it) } }
                    .filter(::isOpen)
                if (eliminations.isEmpty()) continue
                return Step(
                    technique = Technique.NAKED_PAIR,
                    houses = listOf(house),
                    cells = cells,
                    digits = digits,
                    eliminations = eliminations,
                    requires = cells.flatMap { cell -> ((1..9) - digits).map { Candidate(cell, it) } },
                )
            }
        }
        return null
    }

    private fun xWing(): Step? {
        for (lines in listOf(House.rows, House.columns)) for (d in 1..9) {
            // for each line, where along it (0..8) d can still go
            val spots = lines.map { line -> (0 until 9).filter { open[line.cells[it]][d] } }
            for (a in 0 until 9) for (b in a + 1 until 9) {
                if (spots[a].size != 2 || spots[a] != spots[b]) continue
                val wing = listOf(lines[a], lines[b])
                val eliminations = (lines - wing.toSet())
                    .flatMap { line -> spots[a].map { Candidate(line.cells[it], d) } }
                    .filter(::isOpen)
                if (eliminations.isEmpty()) continue
                val cells = wing.flatMap { line -> spots[a].map { line.cells[it] } }
                return Step(
                    technique = Technique.X_WING,
                    houses = wing,
                    cells = cells,
                    digits = setOf(d),
                    eliminations = eliminations,
                    requires = wing.flatMap { it.cells.toList() }.filter { it !in cells }.map { Candidate(it, d) },
                )
            }
        }
        return null
    }
}
