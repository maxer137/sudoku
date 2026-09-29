//
//  MainMenu.swift
//  Sudoku
//

import SwiftUI

struct MainMenu: View {
    let onStart: (Difficulty) -> Void
    var continueDifficulty: Difficulty? = nil
    var onContinue: () -> Void = {}
    var generating: Difficulty? = nil

    private var isEnabled: Bool { generating == nil }

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            VStack(spacing: 8) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.tint)
                Text("Sudoku")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
            }

            Spacer()

            VStack(spacing: 12) {
                if let continueDifficulty {
                    Button(action: onContinue) {
                        Label("Continue \(continueDifficulty.label)", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!isEnabled)
                }

                ForEach(Difficulty.allCases, id: \.self) { difficulty in
                    Button(action: { onStart(difficulty) }) {
                        HStack {
                            Label(difficulty.label, systemImage: difficulty.symbolName)
                                .foregroundStyle(difficulty.tint)
                            Spacer()
                            if generating == difficulty {
                                ProgressView()
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(!isEnabled)
                }
            }
        }
        .padding(32)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private extension Difficulty {
    var label: String {
        switch self {
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
        }
    }

    var symbolName: String {
        switch self {
        case .easy: "1.circle.fill"
        case .medium: "2.circle.fill"
        case .hard: "3.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .easy: .green
        case .medium: .orange
        case .hard: .red
        }
    }
}

#Preview {
    MainMenu(onStart: { _ in }, continueDifficulty: .medium)
}

#Preview("Generating") {
    MainMenu(onStart: { _ in }, generating: .hard)
}
