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

struct PanelView: View {
    @Bindable var model: PlayerModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            if model.query.isEmpty {
                NowPlayingView(model: model)
                    .padding(16)
                Divider()
                LibraryView(model: model)
            } else {
                FilterBar(model: model)
                ItemList(items: model.visibleItems, showsKind: true, model: model)
            }
            if let message = model.message {
                Divider()
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
        }
        .frame(width: 560, height: 460, alignment: .top)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        // Clicking a filter shouldn't take focus away from the search bar.
        .onChange(of: model.filter) { searchFocused = true }
        .onChange(of: model.librarySection) { searchFocused = true }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if note.object is FloatingPanel { searchFocused = true }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            TextField("Search \(model.providerName)", text: $model.query)
                .textFieldStyle(.plain)
                .font(.title2)
                .focused($searchFocused)
                .onSubmit { model.playSelection() }
                .onKeyPress(.downArrow) {
                    model.moveSelection(by: 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    model.moveSelection(by: -1)
                    return .handled
                }
            if model.isSearching {
                ProgressView().controlSize(.small)
            }
            Button(action: model.openSettings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Settings")
        }
        .padding(16)
    }
}

// MARK: - Now playing

private struct NowPlayingView: View {
    let model: PlayerModel

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                Artwork(url: model.nowPlaying?.artworkURL, size: 72, cornerRadius: 8)

                VStack(alignment: .leading, spacing: 4) {
                    if let track = model.nowPlaying {
                        Text(track.title).font(.headline).lineLimit(1)
                        Text(track.artist).foregroundStyle(.secondary).lineLimit(1)
                        Text(track.album).font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                    } else {
                        Text("Nothing playing in \(model.providerName)")
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 18) {
                    Button(action: model.previous) {
                        Image(systemName: "backward.fill")
                    }
                    .accessibilityLabel("Previous track")
                    .help("Previous track (\(ShortcutStore.load().modifierSymbols)← or mouse back button)")
                    Button(action: model.playPause) {
                        Image(systemName: model.nowPlaying?.isPlaying == true ? "pause.fill" : "play.fill")
                            .font(.title)
                            .frame(width: 30)
                    }
                    .accessibilityLabel(model.nowPlaying?.isPlaying == true ? "Pause" : "Play")
                    Button(action: model.next) {
                        Image(systemName: "forward.fill")
                    }
                    .accessibilityLabel("Next track")
                    .help("Next track (\(ShortcutStore.load().modifierSymbols)→ or mouse forward button)")
                }
                .buttonStyle(.plain)
                .font(.title2)
            }

            if let track = model.nowPlaying, track.duration > 0 {
                ProgressRow(position: track.position, duration: track.duration, onSeek: model.seek(to:))
            }
        }
    }
}

private struct ProgressRow: View {
    let position: TimeInterval
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void

    /// Set while the user drags, so the once-a-second refresh doesn't fight the slider.
    @State private var dragPosition: TimeInterval?

    var body: some View {
        HStack(spacing: 8) {
            Text(Self.format(dragPosition ?? position))
                .monospacedDigit()
            Slider(
                value: Binding(
                    get: { dragPosition ?? position },
                    set: { dragPosition = $0 }
                ),
                in: 0...max(duration, 1)
            ) { editing in
                if !editing, let dragPosition {
                    onSeek(dragPosition)
                    self.dragPosition = nil
                }
            }
            .controlSize(.small)
            .accessibilityLabel("Playback position")
            Text(Self.format(duration))
                .monospacedDigit()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Lists

private struct LibraryView: View {
    @Bindable var model: PlayerModel

    var body: some View {
        if model.isSignedIn {
            VStack(alignment: .leading, spacing: 0) {
                ChipBar(options: model.librarySections, selection: $model.librarySection, title: \.title)
                ItemList(items: model.visibleItems, showsKind: false, model: model)
            }
        } else {
            VStack(spacing: 10) {
                Text("Sign in to \(model.providerName) to search and switch playlists.")
                    .foregroundStyle(.secondary)
                Button("Open Settings", action: model.openSettings)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct FilterBar: View {
    @Bindable var model: PlayerModel

    var body: some View {
        ChipBar(options: PlayerModel.filters, selection: $model.filter, title: Self.title(for:))
            .help("Switch with \(ShortcutStore.load().modifierSymbols)← and → or the mouse side buttons")
    }

    private static func title(for kind: MediaKind?) -> String {
        switch kind {
        case nil: "All"
        case .track: "Songs"
        case .album: "Albums"
        case .artist: "Artists"
        case .playlist: "Playlists"
        }
    }
}

/// A left-aligned row of capsule buttons where one is selected, like the filters in Music.
private struct ChipBar<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                chip(for: option)
            }
        }
        .controlSize(.small)
        .buttonBorderShape(.capsule)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    @ViewBuilder private func chip(for option: Value) -> some View {
        let button = Button(title(option)) { selection = option }
        if selection == option {
            button
                .buttonStyle(.borderedProminent)
                .accessibilityAddTraits(.isSelected)
        } else {
            button.buttonStyle(.bordered)
        }
    }
}

private struct ItemList: View {
    let items: [MediaItem]
    let showsKind: Bool
    let model: PlayerModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    // Keyed by position: the same playlist can appear twice (as "Continue listening" and in
                    // the list), and duplicate IDs confuse SwiftUI and scrolling.
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        ItemRow(
                            item: item,
                            isSelected: model.selection == index,
                            showsKind: showsKind,
                            actions: model.actions(for: item),
                            onPlay: { model.play(item) },
                            onAction: { model.perform($0, on: item) }
                        )
                        .id(index)
                    }
                }
                .padding(8)
            }
            .onChange(of: model.selection) { _, selection in
                if let selection, items.indices.contains(selection) {
                    proxy.scrollTo(selection)
                }
            }
        }
    }
}

private struct ItemRow: View {
    let item: MediaItem
    let isSelected: Bool
    let showsKind: Bool
    let actions: [MediaAction]
    let onPlay: () -> Void
    let onAction: (MediaAction) -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Artwork(url: item.artworkURL, size: 36, cornerRadius: item.kind == .artist ? 18 : 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if showsKind {
                Text(item.kind.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Menu {
                actionButtons
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .opacity(isSelected || isHovering ? 1 : 0)
            .accessibilityLabel("More options for \(item.title)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(background, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(perform: onPlay)
        .contextMenu { actionButtons }
    }

    private var background: Color {
        if isSelected { return Color.accentColor.opacity(0.25) }
        if isHovering { return Color.primary.opacity(0.06) }
        return .clear
    }

    @ViewBuilder private var actionButtons: some View {
        ForEach(actions) { action in
            Button(action.title, systemImage: action.systemImage) { onAction(action) }
        }
    }
}

private struct Artwork: View {
    let url: URL?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().aspectRatio(contentMode: .fill)
        } placeholder: {
            Image(systemName: "music.note")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.quaternary)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}
