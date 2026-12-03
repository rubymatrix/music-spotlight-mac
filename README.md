# Music Spotlight

A Spotlight-style music panel for the macOS menu bar. Press **Option+Space** to see what's playing, control
playback and search Spotify without leaving the app you're in.

![Music Spotlight panel showing the current song, playback controls and playlists](docs/preview.png)

## Features

- Now playing with artwork, play/pause, skip and a seek bar.
- Search songs, artists, albums and playlists, with filters for each.
- Your playlists, recent plays, top songs, top artists and saved albums.
- "Continue listening" to pick up the last playlist you played.
- Changeable shortcut. Esc or a click outside closes the panel.

## Requirements

- macOS 14 or later
- The Spotify desktop app
- Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) to build

## Getting started

```bash
scripts/run.sh
```

Playback controls work straight away. To search and see your library, connect Spotify:

1. Create an app in the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard).
2. Add `musiccontroller://callback` as a redirect URI and select the Web API.
3. Open Music Spotlight's Settings, paste the app's Client ID and sign in.

## License

Copyright © 2026 Joshua Tyree. Music Spotlight is free software under the
[GNU General Public License v3.0](LICENSE).

## More

- [docs/DESIGN.md](docs/DESIGN.md): how the app works and why.
- [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md): how to contribute.
