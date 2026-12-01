import SwiftUI

public struct CommandPaletteView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var query = ""
    @State private var quickTracks: [SCTrack] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var isInputFocused: Bool

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var looksLikeURL: Bool {
        let q = query.lowercased()
        return q.contains("soundcloud.com/") || q.contains("on.soundcloud.com/")
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: looksLikeURL ? "link" : "command")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(palette.accent)

                TextField("Search SoundCloud, paste a URL, or run a command…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16, weight: .medium))
                    .focused($isInputFocused)
                    .onSubmit {
                        handleSubmit()
                    }

                if isSearching {
                    ProgressView().controlSize(.small)
                }

                Button {
                    appState.showCommandPalette = false
                } label: {
                    Text("ESC")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 5).fill(palette.surfaceElevated))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider().overlay(palette.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if looksLikeURL {
                        commandRow(
                            icon: "play.circle.fill",
                            title: "Open & Play SoundCloud Link",
                            subtitle: query,
                            shortcut: "↩"
                        ) {
                            let target = query
                            appState.showCommandPalette = false
                            Task { await appState.resolveAndOpenSoundCloudURL(target) }
                        }
                    }

                    if !quickTracks.isEmpty {
                        sectionHeader("SOUNDCLOUD TRACKS")
                        ForEach(quickTracks.prefix(6)) { track in
                            Button {
                                appState.player.play(track: track, contextQueue: quickTracks)
                                appState.showCommandPalette = false
                            } label: {
                                HStack(spacing: 10) {
                                    ArtworkView(url: track.artwork(size: .t200), cornerRadius: 6)
                                        .frame(width: 34, height: 34)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(track.title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(palette.textPrimary)
                                            .lineLimit(1)
                                        Text(track.user.displayName)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(palette.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(track.formattedDuration)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.textMuted)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated.opacity(0.6)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    sectionHeader("QUICK ACTIONS")

                    commandRow(icon: "water.waves", title: "Launch Oxid Wave", subtitle: "Personalized stream boosted 3× by Superlikes", shortcut: "") {
                        appState.selectedDestination = .wave
                        appState.navigationPath.removeAll()
                        appState.showCommandPalette = false
                        Task { await appState.startOxidWave() }
                    }

                    commandRow(icon: "bolt.heart.fill", title: "Open Moments Feed (30s Hooks)", subtitle: "Discover the best 30 seconds of every track", shortcut: "") {
                        appState.selectedDestination = .moments
                        appState.navigationPath.removeAll()
                        appState.showCommandPalette = false
                    }

                    commandRow(icon: "slider.vertical.3", title: "Open 10-Band EQ & Audio FX Studio", subtitle: "Slowed + Reverb, Nightcore, 8D Spatial, Bass Boost", shortcut: "⇧⌘E") {
                        appState.showCommandPalette = false
                        appState.showEQSheet = true
                    }

                    commandRow(icon: "text.quote", title: "Show Synced Lyrics", subtitle: "Live vocal-synced lyrics & manual search", shortcut: "⌘Y") {
                        appState.showCommandPalette = false
                        appState.inspectorTab = .lyrics
                        appState.showInspector = true
                    }

                    commandRow(icon: "square.and.arrow.down", title: "Import Playlist (Spotify / M3U / Text)", subtitle: "Auto-match tracks onto SoundCloud", shortcut: "⇧⌘I") {
                        appState.showCommandPalette = false
                        appState.showImportPlaylistSheet = true
                    }

                    commandRow(icon: "mic.fill", title: "Open Oxid Voice Assistant", subtitle: "On-device voice & natural command control", shortcut: "⇧⌘V") {
                        appState.showCommandPalette = false
                        appState.showVoicePopover = true
                    }

                    commandRow(icon: "sparkles", title: "Toggle Oxid Stage Visualizer", subtitle: "Immersive full-window ambient player", shortcut: "⌘E") {
                        appState.showCommandPalette = false
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                            appState.showStageOverlay.toggle()
                        }
                    }

                    commandRow(icon: "bookmark.fill", title: "Pin Cue Point at Current Position", subtitle: "Save a jump marker on the waveform", shortcut: "C") {
                        appState.addCueAtCurrentPosition()
                        appState.showCommandPalette = false
                    }

                    commandRow(icon: "moon.zzz.fill", title: "Sleep Timer: 30 Minutes", subtitle: "Gentle fade-out before pausing", shortcut: "") {
                        appState.player.startSleepTimer(minutes: 30)
                        appState.showToast(icon: "moon.zzz.fill", text: "Sleep timer set for 30 min")
                        appState.showCommandPalette = false
                    }

                    commandRow(icon: "chart.bar.xaxis", title: "Open Listening Insights", subtitle: "Top artists, genres & listening time", shortcut: "") {
                        appState.selectedDestination = .stats
                        appState.navigationPath.removeAll()
                        appState.showCommandPalette = false
                    }

                    commandRow(icon: "plus.rectangle.on.folder", title: "Create New Local Playlist", subtitle: "Build a custom Oxid playlist", shortcut: "") {
                        appState.showCommandPalette = false
                        appState.pendingTrackForNewPlaylist = nil
                        appState.showCreatePlaylistSheet = true
                    }

                    commandRow(icon: "person.crop.circle", title: appState.auth.isAuthenticated ? "Refresh SoundCloud Account Sync" : "Sign In to SoundCloud", subtitle: appState.auth.currentUser?.displayName ?? "Sync stream, likes & playlists", shortcut: "") {
                        appState.showCommandPalette = false
                        if appState.auth.isAuthenticated {
                            Task {
                                await appState.auth.refreshRemoteLibrary()
                                appState.showToast(icon: "checkmark.circle", text: "SoundCloud library synced")
                            }
                        } else {
                            appState.showSignInSheet = true
                        }
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 380)
        }
        .frame(width: 560)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface.opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.accent.opacity(0.28), lineWidth: 1))
                .shadow(color: .black.opacity(0.6), radius: 34, y: 14)
        )
        .onAppear {
            isInputFocused = true
        }
        .onChange(of: query) { _, newValue in
            runQuickSearch(newValue)
        }
        .onExitCommand {
            appState.showCommandPalette = false
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .tracking(1.0)
            .foregroundStyle(palette.textMuted)
            .padding(.horizontal, 8)
            .padding(.top, 6)
    }

    private func commandRow(icon: String, title: String, subtitle: String, shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.accent)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textMuted)
                        .lineLimit(1)
                }

                Spacer()

                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(palette.surfaceElevated))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated.opacity(0.45)))
        }
        .buttonStyle(.plain)
    }

    private func runQuickSearch(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, !looksLikeURL else {
            quickTracks = []
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            isSearching = true
            if let res = try? await SoundCloudAPI.shared.searchTracks(query: trimmed, limit: 8) {
                guard !Task.isCancelled else { return }
                quickTracks = res.collection
            }
            isSearching = false
        }
    }

    private func handleSubmit() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if looksLikeURL {
            appState.showCommandPalette = false
            Task { await appState.resolveAndOpenSoundCloudURL(trimmed) }
        } else if let first = quickTracks.first {
            appState.player.play(track: first, contextQueue: quickTracks)
            appState.showCommandPalette = false
        } else {
            appState.globalSearchQuery = trimmed
            appState.selectedDestination = .search
            appState.navigationPath.removeAll()
            appState.showCommandPalette = false
        }
    }
}
