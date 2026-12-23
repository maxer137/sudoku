//
//  MainMenu.swift
//  Sudoku
//

import SudokuCore
import SwiftUI

struct MainMenu: View {
    let onStart: (Difficulty) -> Void
    var continueDifficulty: Difficulty? = nil
    var onContinue: () -> Void = {}
    var generating: Difficulty? = nil

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var isEnabled: Bool { generating == nil }

    var body: some View {
        GeometryReader { proxy in
            // only scrolls if the content doesn't fit, like with very large text
            ScrollView {
                layout
                    .padding(.horizontal, 32)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private var layout: some View {
        if verticalSizeClass == .compact {
            // landscape phones are too short to put the title above the buttons
            HStack(spacing: 32) {
                title.frame(maxWidth: .infinity)
                buttons.frame(maxWidth: 360)
            }
            .frame(maxWidth: 720)
        } else {
            VStack(spacing: 32) {
                Spacer()
                title
                Spacer()
                buttons
            }
            .padding(.vertical, 16)
            .frame(maxWidth: 360)
        }
    }

    private var title: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Sudoku")
                .font(.largeTitle.bold())
        }
    }

    private var buttons: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 12) {
                if let continueDifficulty {
                    Button(action: onContinue) {
                        Label("Continue \(continueDifficulty.label)", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                }

                ForEach([Difficulty.easy, .medium, .hard], id: \.self) { difficulty in
                    Button(action: { onStart(difficulty) }) {
                        HStack {
                            Label {
                                Text(difficulty.label)
                            } icon: {
                                Image(systemName: difficulty.symbolName).foregroundStyle(difficulty.tint)
                            }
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
                    .buttonStyle(.glass)
                }
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(!isEnabled)
        }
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

#Preview("Landscape", traits: .landscapeLeft) {
    MainMenu(onStart: { _ in }, continueDifficulty: .medium)
}
