<p align="center">
  <img src="marketing/mockups/02-github-social-banner.png" alt="OxidCloud — Native SoundCloud Studio for macOS" width="100%" />
</p>

<h1 align="center">OxidCloud</h1>

<p align="center">
  <strong>A modern, studio-grade native macOS SoundCloud client</strong> written in <strong>Swift 6</strong>, <strong>SwiftUI</strong>, <strong>AVFoundation</strong>, and <strong>CoreAudio</strong>.<br/>
  Zero Electron. Zero browser tabs. Ad-free playback, 10-band EQ &amp; DSP effects, Offline Mode, Synced Lyrics, Moments, Oxid Wave, and Creator Studio — all in a ~7 MB native Apple Silicon app.
</p>

<p align="center">
  <img src="marketing/mockups/01-web-hero-showcase.png" alt="OxidCloud Discover & Menu Bar Mini-Player" width="49%" />
  <img src="marketing/mockups/03-studio-eq-stage-showcase.png" alt="Oxid Stage & 10-Band CoreAudio EQ & FX" width="49%" />
</p>
<p align="center">
  <img src="marketing/mockups/07-oxid-wave-moments.png" alt="Oxid Wave & 30-Second Moments" width="49%" />
  <img src="marketing/mockups/08-creator-studio-themes.png" alt="Creator Studio & 8 Native Themes" width="49%" />
</p>

---

## Features

### Native Audio Engine & Studio DSP
- **Dual-Deck Equal-Power Crossfade**: Smooth cosine/sine transitions (`0–12 s`) between tracks.
- **10-Band Parametric Equalizer (`⇧⌘E`)**: Real-time CoreAudio `AVAudioEngine` DSP (`32 Hz – 16 kHz`) with 8 studio presets (*Flat, Bass Boost, Electronic Club, Vocal Clarity, Lo-Fi Warm, Acoustic, Treble Sparkle, Late Night*).
- **Real-Time Audio FX**: One-click **Slowed + Reverb**, **Nightcore**, **8D Spatial Audio** (360° stereo orbit), **Bass Boost** (+12 dB low-shelf), and **Hall Reverb** — completely free.
- **Pro Playback Deck**: Speed control (`0.5×–2.0×`), **DJ Vinyl Pitch (varispeed)** mode, **A–B Section Looping**, **Cue Points**, **Sleep Timer** (with 5s fade-out), and native **AirPlay / Audio Output Route Picker** (`AVRoutePickerView`).

### Discovery, Wave & Moments
- **Zero-Setup & Full Account Modes**: Browse Discover, Trending by Genre, Search, Artist Profiles, Waveforms, and Comments immediately — or sign in via native SoundCloud Web Sign-In (Keychain-backed OAuth) with full OAuth popup support.
- **Oxid Wave + Superlikes (3× Weight)**: Personalized infinite radio tuned by Vibe, Genre, Freshness, and Discovery balance, heavily boosted by tracks you **Superlike**.
- **Moments (30-Second Peak Hooks)**: Analyzes each track's 1800-sample waveform to loop its highest-energy 30-second drop/chorus, with one-click **Play Full Track From Here**.
- **Official SoundCloud Stations**: Launch and save 50-track **Track Stations** and **Artist Stations**.
- **Advanced Search Filters**: Filter tracks by duration (`<2m`, `2–10m`, `10–30m`, `30+m`), upload date (`Past 24h / Week / Month / Year`), genre/tag, and downloadable-only.

### Lyrics, Offline Mode & Library
- **Synced Lyrics (`⌘Y`)**: Live karaoke vocal-synced lyrics via LRCLIB (in Inspector & Oxid Stage), click any line to seek, plus manual search and a custom LRC/text editor.
- **True Offline Mode**: Pure-Swift parallel HLS fMP4 downloader saving tracks & entire playlists locally as `.m4a` files for zero-internet playback.
- **Local & Cloud Playlists**: Create, edit, and delete both local Oxid playlists and synced SoundCloud cloud playlists, like/unlike playlists, and **Import from Spotify URLs, `.m3u`, or text tracklists (`⇧⌘I`)**.
- **Synced Listening History & Oxid Recap**: View both local Oxid history and synced SoundCloud iOS/Android/Web play history, plus an on-device **Oxid Recap** (Listener Persona, Top Track/Artists/Genres, peak listening hour).

### Social & Creator Tools
- **Full Social Profiles**: Browse any user's *Popular*, *Latest*, *Likes*, *Reposts*, *Playlists*, and *Followers / Following* graph, follow/unfollow, message, or start an Artist Station.
- **Activity Notifications & Direct Messages Inbox**: View new followers, likes, reposts, comment replies, and send/receive SoundCloud DMs.
- **Threaded Comments & Native macOS Sharing**: Indented replies (`Reply`), delete your own comments, clickable commenter profiles, Repost button, and native macOS Share menus (`NSSharingServicePicker` — AirDrop, Messages, Mail) with **timestamped `#t=1:23` links**.
- **Creator Studio**: Upload audio tracks (`MP3/WAV/FLAC/M4A/AIFF`) directly from macOS, inspect track KPIs, edit metadata, and manage your uploads.

### Deep macOS Integration
- **Oxid Stage (`⌘E`)**: Immersive ambient visualizer with dynamic artwork lighting, reactive spectrum, synced lyrics, and live comments.
- **Menu Bar Mini-Player**: Built-in `MenuBarExtra` player with interactive waveform scrubbing.
- **Command Palette (`⌘K`)**: Instant search, paste any `soundcloud.com` URL to resolve & play, and run quick actions.
- **Oxid Voice (`⇧⌘V`)**: On-device macOS Speech Recognition (`SFSpeechRecognizer`) and natural command control.
- **Discord Rich Presence**: Native Unix IPC (`discord-ipc-0..9`) with zero external dependencies.
- **8 Themes, Custom Wallpapers & Customizable Player Bar** + sanitized diagnostic logs (`~/Library/Logs/OxidCloud/oxidcloud.log`).

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘K` | Command Palette (Search / Paste SoundCloud URL / Actions) |
| `Space` | Play / Pause |
| `⌘→` / `⌘←` | Next / Previous Track |
| `⌥⌘→` / `⌥⌘←` | Seek ±10 seconds |
| `⌘↑` / `⌘↓` | Volume Up / Down |
| `⌘L` | Like Current Track |
| `⌘E` | Toggle Oxid Stage Visualizer |
| `⇧⌘E` | 10-Band EQ & Audio FX Studio |
| `⌘Y` | Synced Lyrics |
| `⌘I` | Toggle Queue / Lyrics / Comments / Cues Inspector |
| `⇧⌘B` | Pin Cue Point at current position |
| `⇧⌘V` | Oxid Voice Assistant |
| `⇧⌘I` | Import Playlist (Spotify / M3U / Text) |
| `⌘,` | Settings |

---

## Build, Test & Package

Requires **macOS 14+** and **Xcode 16+ / Swift 6**.

```bash
# Run unit & live integration tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test

# Build, generate AppIcon.icns, package & sign dist/OxidCloud.app
chmod +x scripts/build_app.sh
./scripts/build_app.sh release

# Launch OxidCloud
open dist/OxidCloud.app
```

You can also open `Package.swift` directly in Xcode (`open Package.swift`).

---

## License

MIT License — see [LICENSE](LICENSE) for details.

*SoundCloud is a trademark of SoundCloud Ltd. OxidCloud is an independent, unofficial native macOS client.*
