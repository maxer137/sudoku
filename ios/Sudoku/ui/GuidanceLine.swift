//
//  GuidanceLine.swift
//  Sudoku
//

import SudokuCore
import SwiftUI

/// Shows the step of `guidance` at index `current`. Its container provides the background.
struct GuidanceLine: View {
    let guidance: Guidance
    let current: Int
    let onNext: () -> Void
    let onClose: () -> Void
    var onSkip: (() -> Void)? = nil
    var onCheck: (() -> Void)? = nil

    @State private var showExplanation = false

    private var step: GuidanceStep { guidance.steps[current] }

    /// The technique stays visible as a caption once the steps get more specific.
    private var caption: String? { current > 0 ? guidance.technique?.title : nil }

    private var spokenText: String {
        [step.text, step.location].compactMap { $0 }.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(step.text)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel(spokenText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let technique = guidance.technique {
                iconButton("info.circle", label: "About \(technique.title)") { showExplanation = true }
            }

            if current < guidance.steps.count - 1 {
                action("Next", onNext).keyboardShortcut(.defaultAction)
            } else if guidance.canSkip, let onSkip {
                action("Skip", onSkip)
            } else if guidance.suggestsCheck, let onCheck {
                action("Check", onCheck)
            }

            iconButton("xmark", label: "Close", perform: onClose)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onClose)
        .onAppear { announce() }
        .onChange(of: spokenText) { _, _ in announce() }
        .alert(
            guidance.technique?.title ?? "",
            isPresented: $showExplanation,
            presenting: guidance.technique
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { technique in
            Text(technique.explanation)
        }
    }

    private func action(_ title: String, _ perform: @escaping () -> Void) -> some View {
        Button(title, action: perform)
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .fixedSize()
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    private func iconButton(_ symbol: String, label: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(label)
    }

    private func announce() {
        AccessibilityNotification.Announcement(spokenText).post()
    }
}

#Preview {
    GuidanceLine(
        guidance: Guidance(
            steps: [Message.hasMistake, .mistakeInThisBox].map { GuidanceStep(message: $0, areas: []) },
            technique: nil,
            canSkip: false,
            suggestsCheck: false
        ),
        current: 0,
        onNext: {},
        onClose: {}
    )
    .padding(.leading, 20)
    .glassEffect()
    .padding()
}
