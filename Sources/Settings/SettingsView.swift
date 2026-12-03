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

import SwiftUI

struct SettingsView: View {
    let model: SettingsModel
    @Bindable var spotify: SpotifyAuth

    var body: some View {
        Form {
            Section("Shortcut") {
                LabeledContent("Open Music Spotlight") {
                    HStack {
                        ShortcutRecorder(
                            shortcut: model.shortcut,
                            onRecord: model.setShortcut,
                            onRecordingChange: model.setRecording)
                        if model.shortcut != .default {
                            Button("Reset", action: model.resetShortcut)
                        }
                    }
                }
                if let error = model.shortcutError {
                    Text(error).foregroundStyle(.red)
                }
            }

            Section("General") {
                Toggle(
                    "Open at login",
                    isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                if let error = model.launchAtLoginError {
                    Text(error).foregroundStyle(.red)
                }
            }

            Section("Spotify") {
                if spotify.isSignedIn {
                    LabeledContent("Signed in") {
                        Button("Sign Out", action: model.signOut)
                    }
                } else {
                    TextField("Client ID", text: $spotify.clientID)
                    LabeledContent("Redirect URI") {
                        Text(SpotifyAuth.redirectURI).textSelection(.enabled)
                    }
                    Text(
                        "Create an app in the Spotify Developer Dashboard, add the redirect URI above, then paste the app's Client ID here."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if let dashboard = URL(string: "https://developer.spotify.com/dashboard") {
                        Link("Open Spotify Developer Dashboard", destination: dashboard)
                    }
                    HStack {
                        Button("Sign In to Spotify", action: model.signIn)
                            .disabled(
                                spotify.clientID.trimmingCharacters(in: .whitespaces).isEmpty || model.isSigningIn)
                        if model.isSigningIn {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                if let error = model.signInError {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A button that records the next key press with at least one modifier as the new shortcut.
private struct ShortcutRecorder: View {
    let shortcut: Shortcut
    let onRecord: (Shortcut) -> Void
    let onRecordingChange: (Bool) -> Void

    @State private var monitor: Any?

    var body: some View {
        Button(monitor == nil ? shortcut.displayString : "Type a shortcut…") {
            if monitor == nil { start() } else { stop() }
        }
        .frame(minWidth: 120)
        .onDisappear { stop() }
    }

    private func start() {
        onRecordingChange(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { handle(event) }
            return nil
        }
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 {  // Escape cancels
            stop()
            return
        }
        guard let recorded = Shortcut(event: event) else {
            NSSound.beep()
            return
        }
        stop()
        onRecord(recorded)
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        onRecordingChange(false)
    }
}
