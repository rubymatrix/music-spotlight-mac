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

import Foundation

struct NowPlaying: Equatable, Sendable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var artworkURL: URL?
    var isPlaying: Bool
    var position: TimeInterval
    var duration: TimeInterval
}

enum MediaKind: String, Sendable {
    case track, album, artist, playlist

    /// The label shown next to a search result.
    var displayName: String {
        switch self {
        case .track: "Song"
        case .album: "Album"
        case .artist: "Artist"
        case .playlist: "Playlist"
        }
    }
}

/// A list from the user's own library, shown when the search bar is empty.
enum LibrarySection: String, Sendable {
    case playlists, recentlyPlayed, topTracks, topArtists, savedAlbums

    var title: String {
        switch self {
        case .playlists: "Playlists"
        case .recentlyPlayed: "Recent"
        case .topTracks: "Top Songs"
        case .topArtists: "Top Artists"
        case .savedAlbums: "Albums"
        }
    }
}

/// Something the user can play: a song, album, artist or playlist.
struct MediaItem: Identifiable, Hashable, Sendable {
    /// The service's own ID for the item, for example a `spotify:track:...` URI.
    let id: String
    let kind: MediaKind
    let title: String
    let subtitle: String
    let artworkURL: URL?
    /// What to keep playing after this item, for example the album a song is on.
    let contextID: String?
    let webURL: URL?
}

/// An option shown next to a search result. Each provider decides which ones apply.
struct MediaAction: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let systemImage: String
}

/// One music service (Spotify, Apple Music, ...). Each service gets its own implementation so
/// the panel can offer options that only make sense for that service.
@MainActor
protocol MediaProvider: AnyObject {
    var name: String { get }
    /// Posted through DistributedNotificationCenter when playback changes, if the app has one.
    var changeNotification: Notification.Name? { get }
    /// Whether search and playlists are available. Playback controls work without signing in.
    var isSignedIn: Bool { get }

    func nowPlaying() -> NowPlaying?
    func playPause()
    func next()
    func previous()
    func seek(to position: TimeInterval)

    func play(_ item: MediaItem)
    /// Searches every kind when `kind` is nil, or only that kind.
    func search(_ query: String, kind: MediaKind?) async throws -> [MediaItem]
    /// The library lists this service offers, in the order the panel shows them.
    var librarySections: [LibrarySection] { get }
    func library(_ section: LibrarySection) async throws -> [MediaItem]
    /// The playlist the user most recently played from, if the service can tell.
    func lastPlaylist() async throws -> MediaItem?
    func actions(for item: MediaItem) -> [MediaAction]
    func perform(_ action: MediaAction, on item: MediaItem) async throws
}
