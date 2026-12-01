import AppKit
import SwiftUI

@main
struct OxidCloudApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup(id: "main") {
            MainWindowView()
                .environment(appState)
                .frame(minWidth: 980, minHeight: 650)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1260, height: 820)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Command Palette") {
                    withAnimation(.easeOut(duration: 0.16)) {
                        appState.showCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Search SoundCloud") {
                    appState.selectedDestination = .search
                    appState.navigationPath.removeAll()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("New Local Playlist") {
                    appState.pendingTrackForNewPlaylist = nil
                    appState.showCreatePlaylistSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("Import Playlist (Spotify / M3U)") {
                    appState.showImportPlaylistSheet = true
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            }

            CommandMenu("Playback") {
                Button(appState.player.isPlaying ? "Pause" : "Play") {
                    appState.player.togglePlayPause()
                }
                .keyboardShortcut(.space, modifiers: [])

                Button("Next Track") {
                    appState.player.nextTrack(fromAutoAdvance: false)
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)

                Button("Previous Track") {
                    appState.player.previousTrack()
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)

                Divider()

                Button("Seek Forward 10s") {
                    appState.player.seekRelative(10)
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])

                Button("Seek Backward 10s") {
                    appState.player.seekRelative(-10)
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])

                Divider()

                Button("Volume Up") {
                    appState.player.volume = min(1.0, appState.player.volume + 0.08)
                }
                .keyboardShortcut(.upArrow, modifiers: .command)

                Button("Volume Down") {
                    appState.player.volume = max(0.0, appState.player.volume - 0.08)
                }
                .keyboardShortcut(.downArrow, modifiers: .command)

                Button(appState.player.isMuted ? "Unmute" : "Mute") {
                    appState.player.isMuted.toggle()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                Divider()

                Button("Like Current Track") {
                    if let track = appState.player.currentTrack {
                        appState.toggleLike(for: track)
                    }
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Pin Cue Point") {
                    appState.addCueAtCurrentPosition()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Button("Toggle Oxid Stage") {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                        appState.showStageOverlay.toggle()
                    }
                }
                .keyboardShortcut("e", modifiers: .command)

                Button("10-Band EQ & Audio FX Studio") {
                    appState.showEQSheet.toggle()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Synced Lyrics") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        appState.inspectorTab = .lyrics
                        appState.showInspector = true
                    }
                }
                .keyboardShortcut("y", modifiers: .command)

                Button("Oxid Voice Assistant") {
                    appState.showVoicePopover.toggle()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("Toggle Queue, Lyrics & Comments Inspector") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        appState.showInspector.toggle()
                    }
                }
                .keyboardShortcut("i", modifiers: .command)
            }
        }

        // Native macOS Menu Bar Mini-Player
        MenuBarExtra(
            "OxidCloud",
            systemImage: appState.player.isPlaying ? "waveform" : "waveform.path",
            isInserted: Binding(
                get: { appState.settings.showMenuBarPlayer },
                set: { appState.settings.showMenuBarPlayer = $0 }
            )
        ) {
            MenuBarPlayerView()
                .environment(appState)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(appState)
        }
    }
}
