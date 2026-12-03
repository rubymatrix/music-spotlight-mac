# Design

This document explains what Music Spotlight is, how it is built, and why. Read it before making changes that
affect how the app looks, behaves or is put together.

## What it is

Music Spotlight is a macOS app that works like a mix of the system's Now Playing controls and Spotlight.

- Press a global shortcut and a panel appears over whatever you are doing.
- The panel shows what is playing and has playback controls.
- A Spotlight-style search bar at the top searches the music service. From there you can play songs, switch
  playlists and use options that only make sense for that service.
- Press the shortcut again, press Esc, or click somewhere else, and the panel goes away.

Spotify is the first service. Apple Music and others come later.

## How it behaves

### The shortcut

The default shortcut is **Option+Space**, and users can change it.

We first planned to use Shift+Space, but people often still have Shift held down when they type a space after
a capital letter ("Hello World"). A global Shift+Space would open the panel instead of typing the space, in
every app. Option+Space avoids that and still feels like Spotlight's Command+Space.

Users change it in Settings by clicking the shortcut button and pressing the new combination. The shortcut
must include at least one modifier key. While recording, the current shortcut is paused so it can be recorded
again. The shortcut is saved in `UserDefaults`.

### The panel

- Opens in the center of the screen the first time.
- Remembers where the user drags it and opens there next time.
- Floats above other windows, including full-screen apps, and shows up on every Space.
- Takes keyboard focus so you can type in the search bar straight away, without switching away from the app
  you were using.
- Esc clears the search first, then closes the panel. The shortcut or a click outside also closes it.

While the panel is open:

- The shortcut's modifier keys with Left or Right skip to the previous or next track. With the default
  shortcut that is Option+Left and Option+Right. This replaces word-by-word cursor movement in the search
  bar for that key combination. Held keys don't repeat, so one press skips one track. While search results
  are showing, the same keys switch the result filter instead.
- The mouse's back and forward side buttons do the same while the pointer is over the panel.

With an empty search bar the panel shows what is playing, a progress bar you can drag to seek, and your
library. Buttons above the list switch between Playlists (the default), Recent, Top Songs, Top Artists and
saved Albums. Spotify doesn't let apps like this one read its recommended or "Made For You" playlists (see
https://developer.spotify.com/blog/2024-11-27-changes-to-the-web-api), so these lists come from the user's own
listening instead. The top row of Playlists is "Continue listening": the playlist behind the most recent play
in Spotify's recently played history. Spotify-made playlists it won't name show as "Last playlist" but still
play. Typing switches to search results.

### Search and results

- Results appear as you type, after a short pause. Spotify results show songs first, then artists, albums
  and playlists. Each row shows its kind (Song, Artist, Album, Playlist) on the right.
- Filter buttons above the results show All (the default), Songs, Artists, Albums or Playlists. Picking one
  searches again for more of that kind. The filter goes back to All when the search bar is cleared.
- Up and Down move the selection, Return plays it. Clicking a row plays it too.
- Each row has a "⋯" menu (also on right-click) with options from the provider. For Spotify: Play, Play
  Album (songs only), Add to Queue (songs only), Copy Spotify Link and Show in Spotify.
- Errors and confirmations show in a line at the bottom of the panel.

### The app

The app lives in the menu bar, in the status area at the top right, and has no Dock icon (`LSUIElement`).
The menu bar item opens the panel, opens Settings and quits the app.

### Settings

- The global shortcut.
- Open at login, through `SMAppService`.
- Spotify: Client ID, sign in and sign out.

## How it is built

```
project.yml              XcodeGen project definition, Info.plist keys, entitlements
Sources/
  App/                   App entry point, AppDelegate, PlayerModel
  HotKey/                Global shortcut, its saved setting and how it is shown
  Panel/                 FloatingPanel (the window) and PanelView (its content)
  Providers/             MediaProvider protocol and AppleScript helper
    Spotify/             SpotifyProvider, SpotifyAuth (sign-in), SpotifyAPI (Web API)
  Settings/              Settings window, view and model
  Support/               Keychain helper
```

```mermaid
flowchart LR
    HotKey[HotKeyMonitor] -->|shortcut pressed| AppDelegate
    AppDelegate -->|show / hide| Panel[FloatingPanel]
    Panel --> View[PanelView]
    View <--> Model[PlayerModel]
    Model --> Provider[MediaProvider]
    Provider --> Spotify[SpotifyProvider]
    Spotify -->|AppleScript| SpotifyApp[Spotify app]
    SpotifyApp -.->|playback changed| Model
```

- **`HotKeyMonitor`** registers the global shortcut with Carbon's `RegisterEventHotKey`. Unlike a keyboard
  event tap, this needs no Accessibility permission.
- **`AppDelegate`** sets everything up, owns the menu bar item and shows or hides the panel.
- **`FloatingPanel`** is an `NSPanel`. It is a non-activating panel, so it can take keyboard focus without
  bringing the app to the front. It saves its position with `setFrameAutosaveName`.
- **`PanelView`** is the SwiftUI content: search bar, artwork, track details and controls.
- **`PlayerModel`** holds what the view shows: now playing, search results, playlists, the selected row
  and the status line. It passes actions to the current provider. While the panel is open it refreshes now
  playing once a second so the progress bar moves.
- **`MediaProvider`** is the protocol each music service implements. The panel only talks to this protocol, so
  service-specific code stays inside its provider.

### Getting what is playing

macOS has a private framework, MediaRemote, that reports what any app is playing. Since macOS 15.4, Apple
blocks third-party apps from using it. Workarounds exist but can break with any macOS update, so we don't use
it.

Instead, each provider talks to its own app:

- **Spotify:** the desktop app supports AppleScript for the current track, play/pause, next and previous. It
  also posts a system-wide notification (`com.spotify.client.PlaybackStateChanged`) when playback changes,
  which the model listens for to refresh the panel.
- **Apple Music (later):** Music.app supports AppleScript for the current track, controls, playlists and the
  user's library.

Scripts check that the music app is running before asking it anything. Otherwise AppleScript would launch the
app just to answer.

### Search and playlists

AppleScript can't search Spotify or list playlists. That needs the
[Spotify Web API](https://developer.spotify.com/documentation/web-api), which needs the user to sign in.

- Sign-in uses OAuth with PKCE through `ASWebAuthenticationSession`, so the app never contains a client
  secret. The redirect URI is `musiccontroller://callback`.
- Tokens are stored in the login keychain and refreshed shortly before they expire. If Spotify rejects the
  refresh token, the user is signed out and asked to sign in again.
- Scopes: `playlist-read-private` and `playlist-read-collaborative` for playlists,
  `user-modify-playback-state` for Add to Queue, `user-read-recently-played`, `user-top-read` and
  `user-library-read` for the Recent, Top and Albums lists. Users who signed in before a scope was added get
  "Insufficient client scope" from Spotify; the app turns that into a message asking them to sign in again.
- Playing a result still goes through AppleScript (`play track "<uri>" in context "<uri>"`), so playback
  doesn't need Spotify Premium. Add to Queue uses the Web API, which needs Premium and an active device.
- URIs are checked against `spotify:<kind>:<id>` before going into an AppleScript, so a bad value can't
  change the script.
- Spotify limits apps in development mode to a small number of users. Releasing to the public needs Spotify's
  approval. Check their current rules before planning a public release.

#### Setting up Spotify for development

1. Create an app in the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard).
2. Add `musiccontroller://callback` as a redirect URI and select the Web API.
3. Paste the app's Client ID in Music Spotlight's Settings and sign in.

### Permissions and distribution

- The first time the app controls Spotify, macOS asks the user to allow it. The reason shown comes from
  `NSAppleEventsUsageDescription` in `project.yml`.
- Run the app with `scripts/run.sh` or F5 in VS Code, which attaches the debugger after launch. If a
  debugger or terminal starts the app directly, macOS treats that tool as the app asking for permission and
  blocks Apple events with error -1743.
- The app uses the hardened runtime with the `com.apple.security.automation.apple-events` entitlement.
- Controlling other apps with AppleScript makes Mac App Store approval hard. The plan is to distribute outside
  the App Store, signed with a Developer ID and notarized.

## Tools

- Swift 6 language mode, macOS 14 or later.
- SwiftUI for the panel content, AppKit for the window, menu bar item and shortcut.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) generates the Xcode project from `project.yml`. The
  generated project is not committed.
- `swift format` for formatting. See [CODE_QUALITY.md](CODE_QUALITY.md).

## Status

Working in version 0.1:

- Menu bar app with a configurable global shortcut (Option+Space by default).
- Floating panel that opens centered and remembers its position.
- Spotify now playing, play/pause, next, previous and seeking.
- Spotify sign-in, search, your playlists, and per-result options.
- Settings for the shortcut, open at login and Spotify.

Not tested yet against a live Spotify account: sign-in, search, playlists and Add to Queue.

## Next steps

1. Apple Music provider.
2. Choosing a service when more than one music app is running.
3. More Spotify options, like saving a song to Liked Songs or adding it to a playlist.
4. Signing, notarization and a release build.

## Open questions

- How does the user choose a service when more than one music app is running?
- Should search results be able to start playback in a service other than the one currently playing?
