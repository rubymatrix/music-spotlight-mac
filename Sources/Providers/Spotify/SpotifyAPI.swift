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

/// The parts of the Spotify Web API the app uses: search, the user's playlists and the queue.
/// See https://developer.spotify.com/documentation/web-api
@MainActor
final class SpotifyAPI {
    private let auth: SpotifyAuth
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    init(auth: SpotifyAuth) {
        self.auth = auth
    }

    /// With no kind, returns a short mix of every kind. With a kind, returns more of just that kind.
    func search(_ query: String, kind: MediaKind?) async throws -> [MediaItem] {
        let type =
            switch kind {
            case nil: "track,artist,album,playlist"
            case .track: "track"
            case .album: "album"
            case .artist: "artist"
            case .playlist: "playlist"
            }
        let data = try await send(
            "GET", "/search",
            query: [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "type", value: type),
                URLQueryItem(name: "limit", value: kind == nil ? "5" : "10"),
            ])
        let response = try decoder.decode(SearchResponse.self, from: data)
        let tracks = (response.tracks?.items ?? []).compactMap { $0 }.map(\.item)
        let artists = (response.artists?.items ?? []).compactMap { $0 }.map(\.item)
        let albums = (response.albums?.items ?? []).compactMap { $0 }.map(\.item)
        let playlists = (response.playlists?.items ?? []).compactMap { $0 }.map(\.item)
        guard kind == nil else { return tracks + artists + albums + playlists }
        return tracks + artists.prefix(2) + albums.prefix(3) + playlists.prefix(3)
    }

    func playlists() async throws -> [MediaItem] {
        let data = try await send("GET", "/me/playlists", query: [URLQueryItem(name: "limit", value: "50")])
        let response = try decoder.decode(Page<Playlist>.self, from: data)
        return response.items.compactMap { $0 }.map(\.item)
    }

    /// Recently played songs, newest first, without repeats.
    func recentlyPlayed() async throws -> [MediaItem] {
        struct Play: Decodable { let track: Track? }
        let data = try await send(
            "GET", "/me/player/recently-played", query: [URLQueryItem(name: "limit", value: "50")])
        let plays = try decoder.decode(Page<Play>.self, from: data).items
        var seen = Set<String>()
        return plays.compactMap { $0?.track?.item }.filter { seen.insert($0.id).inserted }
    }

    /// The playlist behind the most recent play. Spotify only counts a song as played after about 30 seconds.
    func lastPlaylist() async throws -> MediaItem? {
        struct Context: Decodable {
            let type: String
            let uri: String
            let externalUrls: [String: String]?
        }
        struct Play: Decodable { let context: Context? }
        let data = try await send(
            "GET", "/me/player/recently-played", query: [URLQueryItem(name: "limit", value: "50")])
        let plays = try decoder.decode(Page<Play>.self, from: data).items
        guard let context = plays.lazy.compactMap({ $0?.context }).first(where: { $0.type == "playlist" }),
            let id = context.uri.split(separator: ":").last
        else { return nil }

        let item: MediaItem
        do {
            let data = try await send("GET", "/playlists/\(id)", query: [])
            item = try decoder.decode(Playlist.self, from: data).item
        } catch {
            // Spotify won't describe its own generated playlists (Daily Mix and so on) to apps like
            // this one, but they still play. See https://developer.spotify.com/blog/2024-11-27-changes-to-the-web-api
            item = MediaItem(
                id: context.uri, kind: .playlist, title: "Last playlist", subtitle: "", artworkURL: nil,
                contextID: nil, webURL: context.externalUrls?["spotify"].flatMap(URL.init(string:)))
        }
        return MediaItem(
            id: item.id, kind: .playlist, title: item.title, subtitle: "Continue listening",
            artworkURL: item.artworkURL, contextID: nil, webURL: item.webURL)
    }

    func topTracks() async throws -> [MediaItem] {
        let data = try await send("GET", "/me/top/tracks", query: [URLQueryItem(name: "limit", value: "50")])
        return try decoder.decode(Page<Track>.self, from: data).items.compactMap { $0?.item }
    }

    func topArtists() async throws -> [MediaItem] {
        let data = try await send("GET", "/me/top/artists", query: [URLQueryItem(name: "limit", value: "50")])
        return try decoder.decode(Page<Artist>.self, from: data).items.compactMap { $0?.item }
    }

    func savedAlbums() async throws -> [MediaItem] {
        struct Saved: Decodable { let album: Album? }
        let data = try await send("GET", "/me/albums", query: [URLQueryItem(name: "limit", value: "50")])
        return try decoder.decode(Page<Saved>.self, from: data).items.compactMap { $0?.album?.item }
    }

    /// Needs Spotify Premium and an active Spotify device.
    func addToQueue(_ uri: String) async throws {
        _ = try await send("POST", "/me/player/queue", query: [URLQueryItem(name: "uri", value: uri)])
    }

    private func send(_ method: String, _ path: String, query: [URLQueryItem], isRetry: Bool = false) async throws
        -> Data
    {
        var components = URLComponents(string: "https://api.spotify.com/v1" + path)
        components?.queryItems = query.isEmpty ? nil : query
        guard let url = components?.url else { throw SpotifyError.http(0, "Bad request URL.") }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(try await auth.accessToken())", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401, !isRetry {
            auth.invalidateAccessToken()
            return try await send(method, path, query: query, isRetry: true)
        }
        guard (200..<300).contains(status) else {
            let message = (try? decoder.decode(ErrorResponse.self, from: data))?.error.message ?? "Unknown error"
            // The user signed in before the app asked for this permission.
            if status == 403, message == "Insufficient client scope" { throw SpotifyError.missingPermission }
            throw SpotifyError.http(status, message)
        }
        return data
    }
}

// MARK: - Response models

private struct ErrorResponse: Decodable {
    struct Body: Decodable { let message: String }
    let error: Body
}

/// Spotify sometimes puts `null` in place of an item, especially in playlist results.
private struct Page<Item: Decodable>: Decodable {
    let items: [Item?]
}

private struct SearchResponse: Decodable {
    let tracks: Page<Track>?
    let artists: Page<Artist>?
    let albums: Page<Album>?
    let playlists: Page<Playlist>?
}

private struct SpotifyImage: Decodable {
    let url: String
}

private struct ArtistRef: Decodable {
    let name: String
}

private struct Track: Decodable {
    struct AlbumRef: Decodable {
        let uri: String
        let images: [SpotifyImage]?
    }
    let uri: String
    let name: String
    let artists: [ArtistRef]
    let album: AlbumRef
    let externalUrls: [String: String]?

    var item: MediaItem {
        MediaItem(
            id: uri, kind: .track, title: name,
            subtitle: artists.map(\.name).joined(separator: ", "),
            artworkURL: (album.images?.last?.url).flatMap(URL.init(string:)),
            contextID: album.uri,
            webURL: externalUrls?["spotify"].flatMap(URL.init(string:)))
    }
}

private struct Artist: Decodable {
    let uri: String
    let name: String
    let images: [SpotifyImage]?
    let externalUrls: [String: String]?

    var item: MediaItem {
        MediaItem(
            id: uri, kind: .artist, title: name, subtitle: "",
            artworkURL: (images?.last?.url).flatMap(URL.init(string:)),
            contextID: nil,
            webURL: externalUrls?["spotify"].flatMap(URL.init(string:)))
    }
}

private struct Album: Decodable {
    let uri: String
    let name: String
    let artists: [ArtistRef]
    let images: [SpotifyImage]?
    let externalUrls: [String: String]?

    var item: MediaItem {
        MediaItem(
            id: uri, kind: .album, title: name,
            subtitle: artists.map(\.name).joined(separator: ", "),
            artworkURL: (images?.last?.url).flatMap(URL.init(string:)),
            contextID: nil,
            webURL: externalUrls?["spotify"].flatMap(URL.init(string:)))
    }
}

private struct Playlist: Decodable {
    struct Owner: Decodable { let displayName: String? }
    let uri: String
    let name: String
    let owner: Owner?
    let images: [SpotifyImage]?
    let externalUrls: [String: String]?

    var item: MediaItem {
        MediaItem(
            id: uri, kind: .playlist, title: name, subtitle: owner?.displayName.map { "By \($0)" } ?? "",
            artworkURL: (images?.last?.url).flatMap(URL.init(string:)),
            contextID: nil,
            webURL: externalUrls?["spotify"].flatMap(URL.init(string:)))
    }
}
