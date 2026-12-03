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
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.rubymatrix.MusicSpotlight", category: "app")

/// The app lives in the menu bar (LSUIElement in project.yml), with no Dock icon.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let spotify = SpotifyProvider()
    private lazy var model = PlayerModel(provider: spotify)
    private var panel: FloatingPanel?
    private var hotKey: HotKeyMonitor?
    private var settings: SettingsWindowController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = FloatingPanel(rootView: PanelView(model: model))
        panel.onEscape = { [weak self] in self?.handleEscape() }
        panel.onHide = { [weak self] in self?.model.panelDidHide() }
        panel.onPrevious = { [weak self] in self?.model.goBack() }
        panel.onNext = { [weak self] in self?.model.goForward() }
        panel.trackSkipModifiers = { ShortcutStore.load().modifierFlags }
        self.panel = panel

        let monitor = HotKeyMonitor { [weak self] in self?.togglePanel() }
        if !monitor.register(ShortcutStore.load()) {
            logger.error("Could not register the global shortcut. Another app may be using it.")
        }
        hotKey = monitor

        settings = SettingsWindowController(model: SettingsModel(hotKey: monitor, spotify: spotify.auth))
        model.onOpenSettings = { [weak self] in self?.openSettings() }

        setUpStatusItem()
    }

    func togglePanel() {
        guard let panel else { return }
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            model.panelDidShow()
            panel.makeKeyAndOrderFront(nil)
        }
    }

    /// Esc clears the search first, then closes the panel, like Spotlight.
    private func handleEscape() {
        if model.query.isEmpty {
            panel?.orderOut(nil)
        } else {
            model.query = ""
        }
    }

    private func openSettings() {
        panel?.orderOut(nil)
        settings?.show()
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "Music Spotlight")

        let menu = NSMenu()
        menu.addItem(withTitle: "Show Music Spotlight", action: #selector(showFromMenu), keyEquivalent: "")
            .target = self
        menu.addItem(withTitle: "About Music Spotlight", action: #selector(showAbout), keyEquivalent: "")
            .target = self
        menu.addItem(withTitle: "Settings…", action: #selector(settingsFromMenu), keyEquivalent: ",")
            .target = self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit Music Spotlight", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func showFromMenu() {
        if panel?.isVisible != true { togglePanel() }
    }

    @objc private func showAbout() {
        let credits = NSMutableAttributedString(
            string: "github.com/rubymatrix/music-spotlight-mac",
            attributes: [
                .link: URL(string: "https://github.com/rubymatrix/music-spotlight-mac") as Any,
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            ])
        credits.setAlignment(.center, range: NSRange(location: 0, length: credits.length))
        // A menu bar app isn't active by default, so the window would open behind other apps.
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    @objc private func settingsFromMenu() {
        openSettings()
    }
}
