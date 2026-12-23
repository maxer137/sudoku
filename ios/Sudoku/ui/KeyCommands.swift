//
//  KeyCommands.swift
//  Sudoku
//

import SwiftUI
import UIKit

struct KeyCommand {
    let title: String
    /// One of the `UIKeyCommand.input` constants.
    let input: String
    let action: () -> Void
}

/// Receives keys of a hardware keyboard that the system otherwise uses itself, like the arrow keys
/// to move the focus. `keyboardShortcut` can't take precedence over those.
struct KeyCommands: UIViewRepresentable {
    let commands: [KeyCommand]
    /// False while something else is on top, which should get the keys instead.
    let isActive: Bool

    func makeUIView(context: Context) -> KeyCommandView { KeyCommandView() }

    func updateUIView(_ view: KeyCommandView, context: Context) {
        view.commands = commands
        view.isActive = isActive
    }
}

final class KeyCommandView: UIView {
    var commands: [KeyCommand] = []
    var isActive = false {
        didSet { updateFirstResponder() }
    }

    override var canBecomeFirstResponder: Bool { isActive }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateFirstResponder()
    }

    private func updateFirstResponder() {
        guard isActive != isFirstResponder else { return }
        // not in the middle of a view update
        DispatchQueue.main.async { [weak self] in
            guard let self, window != nil else { return }
            if isActive { becomeFirstResponder() } else { resignFirstResponder() }
        }
    }

    override var keyCommands: [UIKeyCommand]? {
        commands.map { command in
            let key = UIKeyCommand(
                title: command.title,
                action: #selector(runCommand(_:)),
                input: command.input
            )
            key.wantsPriorityOverSystemBehavior = true
            return key
        }
    }

    @objc private func runCommand(_ key: UIKeyCommand) {
        commands.first { $0.input == key.input }?.action()
    }
}
