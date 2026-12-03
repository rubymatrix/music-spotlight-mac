import AppKit
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "dev.musiccontroller", category: "app")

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

    @objc private func settingsFromMenu() {
        openSettings()
    }
}
