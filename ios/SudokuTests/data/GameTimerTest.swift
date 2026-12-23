//
//  GameTimerTest.swift
//  SudokuTests
//

import Testing
@testable import Sudoku

struct GameTimerTest {
    @Test func newTimer_isPausedAtZero() {
        let timer = GameTimer()
        #expect(!timer.isRunning)
        #expect(timer.elapsedMs(now: 5_000) == 0)
    }

    @Test func runningTimer_countsFromStart() {
        let timer = GameTimer().start(now: 1_000)
        #expect(timer.isRunning)
        #expect(timer.elapsedMs(now: 3_500) == 2_500)
    }

    @Test func pausedTimer_ignoresTimeWhilePaused() {
        let timer = GameTimer()
            .start(now: 0)
            .pause(now: 1_000)
            .start(now: 60_000)
            .pause(now: 62_000)
        #expect(timer.elapsedMs(now: 1_000_000) == 3_000)
    }

    @Test func start_whenRunning_keepsOriginalStart() {
        let timer = GameTimer().start(now: 0).start(now: 500)
        #expect(timer.elapsedMs(now: 1_000) == 1_000)
    }

    @Test func pause_whenPaused_changesNothing() {
        let timer = GameTimer().start(now: 0).pause(now: 1_000)
        #expect(timer == timer.pause(now: 9_000))
    }
}
