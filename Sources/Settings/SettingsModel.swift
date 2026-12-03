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
import AuthenticationServices
import Observation
import ServiceManagement

@MainActor
@Observable
final class SettingsModel {
    private(set) var shortcut: Shortcut
    private(set) var shortcutError: String?
    private(set) var launchAtLogin: Bool
    private(set) var launchAtLoginError: String?
    private(set) var isSigningIn = false
    private(set) var signInError: String?

    let spotify: SpotifyAuth
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored private let hotKey: HotKeyMonitor

    init(hotKey: HotKeyMonitor, spotify: SpotifyAuth) {
        self.hotKey = hotKey
        self.spotify = spotify
        shortcut = ShortcutStore.load()
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Shortcut

    func setShortcut(_ newShortcut: Shortcut) {
        if hotKey.register(newShortcut) {
            shortcut = newShortcut
            ShortcutStore.save(newShortcut)
            shortcutError = nil
        } else {
            hotKey.register(shortcut)
            shortcutError = "Couldn't use \(newShortcut.displayString). Another app may already use it."
        }
    }

    func resetShortcut() {
        setShortcut(.default)
    }

    /// The global shortcut is paused while recording, so pressing the current shortcut records
    /// it instead of opening the panel.
    func setRecording(_ isRecording: Bool) {
        if isRecording {
            hotKey.unregister()
        } else {
            hotKey.register(shortcut)
        }
    }

    // MARK: Open at login

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Spotify

    func signIn() {
        isSigningIn = true
        signInError = nil
        Task {
            defer { isSigningIn = false }
            do {
                try await spotify.signIn(anchor: window)
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                // The user closed the sign-in window. Nothing to report.
            } catch {
                signInError = error.localizedDescription
            }
        }
    }

    func signOut() {
        spotify.signOut()
    }
}
