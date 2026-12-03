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
import Observation

@MainActor
@Observable
final class PlayerModel {
    private(set) var nowPlaying: NowPlaying?
    private(set) var results: [MediaItem] = []
    /// Shown at the top of the Playlists list so the user can pick up where they left off.
    private(set) var lastPlaylist: MediaItem?
    /// Each library list as last loaded, so switching between them is instant.
    private(set) var library: [LibrarySection: [MediaItem]] = [:]
    private(set) var isSearching = false
    /// A short status or error line shown at the bottom of the panel.
    private(set) var message: String?
    /// The highlighted row in whichever list is showing. Nil until the user picks one.
    var selection: Int?

    var query = "" {
        didSet {
            if query != oldValue { scheduleSearch() }
        }
    }

    /// Which kind of search result to show. Nil shows every kind.
    var filter: MediaKind? {
        didSet {
            guard filter != oldValue else { return }
            selection = visibleItems.isEmpty ? nil : 0
            scheduleSearch(immediately: true)
        }
    }
    static let filters: [MediaKind?] = [nil, .track, .artist, .album, .playlist]

    /// Which library list shows when the search bar is empty.
    var librarySection: LibrarySection = .playlists {
        didSet {
            guard librarySection != oldValue else { return }
            selection = nil
            loadLibrary()
        }
    }

    @ObservationIgnored private let provider: any MediaProvider
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var refreshTimer: Timer?
    @ObservationIgnored var onOpenSettings: (() -> Void)?

    var providerName: String { provider.name }
    var isSignedIn: Bool { provider.isSignedIn }
    var librarySections: [LibrarySection] { provider.librarySections }

    /// Search results while searching, otherwise the chosen library list.
    var visibleItems: [MediaItem] {
        if query.isEmpty {
            let items = library[librarySection] ?? []
            guard librarySection == .playlists, let lastPlaylist else { return items }
            return [lastPlaylist] + items
        }
        // Filter what we already have so the list changes at once, before the new search returns.
        guard let filter else { return results }
        return results.filter { $0.kind == filter }
    }

    init(provider: any MediaProvider) {
        self.provider = provider
        if let name = provider.changeNotification {
            DistributedNotificationCenter.default().addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    // MARK: Panel lifecycle

    func panelDidShow() {
        refresh()
        // Now playing has no change notification for position, so poll while the panel is open.
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        loadLibrary()
        loadLastPlaylist()
    }

    func panelDidHide() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    func openSettings() {
        onOpenSettings?()
    }

    // MARK: Playback

    func refresh() {
        let latest = provider.nowPlaying()
        if latest != nowPlaying { nowPlaying = latest }
    }

    // The provider's change notification refreshes the view once the app has acted.
    func playPause() { provider.playPause() }
    func next() { provider.next() }
    func previous() { provider.previous() }

    /// The panel's back and forward keys and mouse buttons: they change the search filter while
    /// results are showing, and skip tracks otherwise.
    func goBack() {
        if query.isEmpty { previous() } else { cycleFilter(by: -1) }
    }

    func goForward() {
        if query.isEmpty { next() } else { cycleFilter(by: 1) }
    }

    private func cycleFilter(by offset: Int) {
        let filters = Self.filters
        let index = filters.firstIndex(of: filter) ?? 0
        filter = filters[(index + offset + filters.count) % filters.count]
    }

    func seek(to position: TimeInterval) {
        provider.seek(to: position)
        refresh()
    }

    func play(_ item: MediaItem) {
        provider.play(item)
        message = nil
        query = ""
        selection = nil
    }

    // MARK: Lists and keyboard

    func moveSelection(by offset: Int) {
        let count = visibleItems.count
        guard count > 0 else { return }
        guard let current = selection else {
            selection = offset > 0 ? 0 : count - 1
            return
        }
        selection = min(max(current + offset, 0), count - 1)
    }

    func playSelection() {
        guard let selection, visibleItems.indices.contains(selection) else { return }
        play(visibleItems[selection])
    }

    func actions(for item: MediaItem) -> [MediaAction] {
        provider.actions(for: item)
    }

    func perform(_ action: MediaAction, on item: MediaItem) {
        message = nil
        Task {
            do {
                try await provider.perform(action, on: item)
                if action.id != "play" { message = "\(action.title): \(item.title)" }
            } catch {
                message = error.localizedDescription
            }
        }
    }

    // MARK: Loading

    private func loadLastPlaylist() {
        guard provider.isSignedIn else {
            lastPlaylist = nil
            return
        }
        Task {
            // This row is a shortcut, not something the user asked for, so failures stay quiet.
            lastPlaylist = try? await provider.lastPlaylist()
        }
    }

    private func loadLibrary() {
        guard provider.isSignedIn else {
            library = [:]
            return
        }
        let section = librarySection
        message = nil
        Task {
            do {
                library[section] = try await provider.library(section)
            } catch {
                // Don't show an error that belongs to a list the user has already switched away from.
                if section == librarySection { message = error.localizedDescription }
            }
        }
    }

    private func scheduleSearch(immediately: Bool = false) {
        searchTask?.cancel()
        message = nil
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            results = []
            selection = nil
            isSearching = false
            filter = nil
            return
        }
        guard provider.isSignedIn else {
            results = []
            message = "Sign in to \(provider.name) in Settings to search."
            return
        }

        let kind = filter
        searchTask = Task { [weak self] in
            // Wait for a pause in typing before calling the service.
            if !immediately { try? await Task.sleep(for: .milliseconds(250)) }
            guard let self, !Task.isCancelled else { return }
            isSearching = true
            do {
                let found = try await provider.search(text, kind: kind)
                guard !Task.isCancelled else { return }
                results = found
                selection = found.isEmpty ? nil : 0
                message = found.isEmpty ? "No results for “\(text)”." : nil
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                message = error.localizedDescription
            }
            isSearching = false
        }
    }
}
