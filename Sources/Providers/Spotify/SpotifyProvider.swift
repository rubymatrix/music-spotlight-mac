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
import Foundation

/// Spotify support. Now playing and playback go through the desktop app's AppleScript support.
/// Search and playlists go through the Web API, which needs the user to sign in.
@MainActor
final class SpotifyProvider: MediaProvider {
    let name = "Spotify"
    let changeNotification: Notification.Name? = Notification.Name("com.spotify.client.PlaybackStateChanged")
    let auth = SpotifyAuth()
    private lazy var api = SpotifyAPI(auth: auth)

    var isSignedIn: Bool { auth.isSignedIn }

    // MARK: Playback

    func nowPlaying() -> NowPlaying? {
        // The "is running" check stops AppleScript from launching Spotify just to ask.
        // Times are sent as whole milliseconds so the result doesn't depend on the user's
        // decimal separator.
        let script = """
            if application "Spotify" is running then
                tell application "Spotify"
                    if player state is stopped then return ""
                    set t to current track
                    set positionMs to round (player position * 1000)
                    return (id of t) & tab & (name of t) & tab & (artist of t) & tab & (album of t) & tab & ¬
                        (artwork url of t) & tab & (player state as string) & tab & ¬
                        (positionMs as string) & tab & ((duration of t) as string)
                end tell
            end if
            return ""
            """
        guard let output = AppleScript.run(script), !output.isEmpty else { return nil }
        let fields = output.components(separatedBy: "\t")
        guard fields.count == 8 else { return nil }
        return NowPlaying(
            id: fields[0],
            title: fields[1],
            artist: fields[2],
            album: fields[3],
            artworkURL: URL(string: fields[4]),
            isPlaying: fields[5] == "playing",
            position: (Double(fields[6]) ?? 0) / 1000,
            duration: (Double(fields[7]) ?? 0) / 1000
        )
    }

    func playPause() { AppleScript.run(#"tell application "Spotify" to playpause"#) }
    func next() { AppleScript.run(#"tell application "Spotify" to next track"#) }
    func previous() { AppleScript.run(#"tell application "Spotify" to previous track"#) }

    func seek(to position: TimeInterval) {
        let seconds = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), max(0, position))
        AppleScript.run(#"tell application "Spotify" to set player position to "# + seconds)
    }

    func play(_ item: MediaItem) {
        play(uri: item.id, context: item.kind == .track ? item.contextID : nil)
    }

    private func play(uri: String, context: String?) {
        // URIs go into AppleScript source, so only accept the plain spotify:kind:id shape.
        guard Self.isSafeURI(uri) else { return }
        if let context, Self.isSafeURI(context) {
            AppleScript.run(#"tell application "Spotify" to play track "\#(uri)" in context "\#(context)""#)
        } else {
            AppleScript.run(#"tell application "Spotify" to play track "\#(uri)""#)
        }
    }

    private static func isSafeURI(_ uri: String) -> Bool {
        uri.range(of: #"^spotify:[a-z]+:[A-Za-z0-9]+$"#, options: .regularExpression) != nil
    }

    // MARK: Web API

    func search(_ query: String, kind: MediaKind?) async throws -> [MediaItem] {
        try await api.search(query, kind: kind)
    }

    let librarySections: [LibrarySection] = [.playlists, .recentlyPlayed, .topTracks, .topArtists, .savedAlbums]

    func library(_ section: LibrarySection) async throws -> [MediaItem] {
        switch section {
        case .playlists: try await api.playlists()
        case .recentlyPlayed: try await api.recentlyPlayed()
        case .topTracks: try await api.topTracks()
        case .topArtists: try await api.topArtists()
        case .savedAlbums: try await api.savedAlbums()
        }
    }

    func lastPlaylist() async throws -> MediaItem? {
        try await api.lastPlaylist()
    }

    // MARK: Options

    private enum Action {
        static let play = MediaAction(id: "play", title: "Play", systemImage: "play.fill")
        static let playAlbum = MediaAction(id: "playAlbum", title: "Play Album", systemImage: "square.stack")
        static let queue = MediaAction(id: "queue", title: "Add to Queue", systemImage: "text.badge.plus")
        static let copyLink = MediaAction(id: "copyLink", title: "Copy Spotify Link", systemImage: "link")
        static let open = MediaAction(id: "open", title: "Show in Spotify", systemImage: "arrow.up.forward.app")
    }

    func actions(for item: MediaItem) -> [MediaAction] {
        var actions = [Action.play]
        if item.kind == .track {
            if item.contextID != nil { actions.append(Action.playAlbum) }
            actions.append(Action.queue)
        }
        if item.webURL != nil { actions.append(Action.copyLink) }
        actions.append(Action.open)
        return actions
    }

    func perform(_ action: MediaAction, on item: MediaItem) async throws {
        switch action.id {
        case Action.play.id:
            play(item)
        case Action.playAlbum.id:
            if let album = item.contextID { play(uri: album, context: nil) }
        case Action.queue.id:
            try await api.addToQueue(item.id)
        case Action.copyLink.id:
            if let url = item.webURL {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
        case Action.open.id:
            if Self.isSafeURI(item.id), let url = URL(string: item.id) {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }
}
