//
//  SeededGenerator.swift
//  Sudoku
//

import Foundation

/// A deterministic random source: the same seed always produces the same sequence.
/// Used so a daily puzzle's seed reproduces exactly the same grid on every device.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

extension SeededGenerator {
    /// Derives a seed from a decimal string such as a daily puzzle seed.
    init(seed: String) {
        self.init(seed: UInt64(seed) ?? SeededGenerator.hash(seed))
    }

    private static func hash(_ text: String) -> UInt64 {
        var result: UInt64 = 5381
        for byte in text.utf8 { result = (result &* 33) &+ UInt64(byte) }
        return result
    }
}
