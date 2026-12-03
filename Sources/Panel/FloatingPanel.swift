// Music Spotlight: a Spotlight-style music panel for the macOS menu bar.
// Copyright (C) 2026 Joshua Tyree
//
// This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation, either version 3 of the License, or (at your
// option) any later version.
//
// This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License
// for more details.
//
// You should have received a copy of the GNU General Public License along with this program. If not, see
// <https://www.gnu.org/licenses/>.

import AppKit
import SwiftUI

/// A Spotlight-style panel: floats above other windows and full-screen apps, takes keyboard
/// focus without activating the app, and remembers where the user drags it.
final class FloatingPanel: NSPanel {
    private static let frameName = "MainPanel"

    /// Called when Esc is pressed. If not set, Esc closes the panel.
    var onEscape: (() -> Void)?
    var onHide: (() -> Void)?
    var onPrevious: (() -> Void)?
    var onNext: (() -> Void)?
    /// The global shortcut's modifier keys. Holding them with Left or Right calls onPrevious or onNext.
    var trackSkipModifiers: (() -> NSEvent.ModifierFlags)?

    init(rootView: some View) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = [.preferredContentSize]
        contentView = hosting

        if !setFrameUsingName(Self.frameName) {
            centerOnMainScreen()
        }
        setFrameAutosaveName(Self.frameName)
    }

    // Borderless windows can't take keyboard focus by default. The search field needs it.
    override var canBecomeKey: Bool { true }

    // Close when the user clicks elsewhere, like Spotlight.
    override func resignKey() {
        super.resignKey()
        orderOut(nil)
    }

    override func orderOut(_ sender: Any?) {
        let wasVisible = isVisible
        super.orderOut(sender)
        if wasVisible { onHide?() }
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .keyDown where event.keyCode == 53:  // Escape
            if let onEscape { onEscape() } else { orderOut(nil) }
            return
        case .keyDown where isTrackSkip(event):
            // Holding the keys would skip through many tracks, so ignore key repeats.
            if !event.isARepeat {
                event.keyCode == 123 ? onPrevious?() : onNext?()
            }
            return
        case .otherMouseDown where event.buttonNumber == 3:  // Mouse "back" side button
            onPrevious?()
            return
        case .otherMouseDown where event.buttonNumber == 4:  // Mouse "forward" side button
            onNext?()
            return
        default:
            super.sendEvent(event)
        }
    }

    private func isTrackSkip(_ event: NSEvent) -> Bool {
        guard event.keyCode == 123 || event.keyCode == 124,  // Left, Right
            let required = trackSkipModifiers?(), !required.isEmpty
        else { return false }
        // Arrow keys also carry the function and numeric pad flags, so compare only the
        // four modifier keys.
        let pressed = event.modifierFlags.intersection([.control, .option, .shift, .command])
        return pressed == required
    }

    private func centerOnMainScreen() {
        guard let visible = NSScreen.main?.visibleFrame else { return center() }
        setFrameOrigin(NSPoint(x: visible.midX - frame.width / 2, y: visible.midY - frame.height / 2))
    }
}
