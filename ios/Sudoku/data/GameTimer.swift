//
//  GameTimer.swift
//  Sudoku
//

import Foundation

/// Play time that only counts while the player is actually working on the puzzle.
///
/// Nothing ticks: the timer just remembers when the current running stretch began
/// (`runningSince`) and how much time earlier stretches added up to (`accumulatedMs`).
/// The elapsed time is computed on demand from a monotonic clock, so a paused or
/// hidden timer costs nothing.
///
/// All timestamps are milliseconds from a monotonic clock, never wall-clock time.
struct GameTimer: Equatable {
    var accumulatedMs: Int64 = 0
    var runningSince: Int64? = nil

    var isRunning: Bool { runningSince != nil }

    /// Starts (or resumes) counting from `now`. No-op if already running.
    func start(now: Int64) -> GameTimer {
        isRunning ? self : GameTimer(accumulatedMs: accumulatedMs, runningSince: now)
    }

    /// Stops counting at `now`, banking the current stretch. No-op if already paused.
    func pause(now: Int64) -> GameTimer {
        guard runningSince != nil else { return self }
        return GameTimer(accumulatedMs: elapsedMs(now: now), runningSince: nil)
    }

    /// Total active time up to `now`.
    func elapsedMs(now: Int64) -> Int64 {
        accumulatedMs + (runningSince.map { max(now - $0, 0) } ?? 0)
    }
}
