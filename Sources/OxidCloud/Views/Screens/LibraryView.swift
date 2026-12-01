import SwiftUI

// MARK: - Likes View

public struct LikesView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var filterText = ""

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var filteredTracks: [SCTrack] {
        let all = appState.allLikedTracks
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.user.displayName.localizedCaseInsensitiveContains(q) ||
            ($0.genre?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Liked Tracks")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text("\(appState.allLikedTracks.count) tracks" + (appState.auth.isAuthenticated ? " · Synced with SoundCloud" : " · Stored locally"))
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer()

                    if !filteredTracks.isEmpty {
                        Button {
                            appState.player.playCollection(filteredTracks)
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))

                        Button {
                            appState.player.playCollection(filteredTracks, shuffled: true)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }
                }

                if !appState.allLikedTracks.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.textMuted)
                        TextField("Filter liked tracks…", text: $filterText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))
                }

                if filteredTracks.isEmpty {
                    ContentUnavailableView(
                        "No Liked Tracks Yet",
                        systemImage: "heart",
                        description: Text("Tap the heart on any track (or press L) to build your collection.")
                    )
                    .padding(.top, 50)
                } else {
                    VStack(spacing: 2) {
                        ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRowView(track: track, index: idx, contextTracks: filteredTracks, palette: palette)
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
    }
}

// MARK: - Playlists Overview

public struct PlaylistsView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Playlists")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text("Custom local Oxid playlists and synced SoundCloud sets")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer()
                    Button {
                        appState.showImportPlaylistSheet = true
                    } label: {
                        Label("Import Spotify / M3U", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                    if appState.auth.isAuthenticated {
                        Button {
                            appState.pendingTrackForNewPlaylist = nil
                            appState.showCreateCloudPlaylistSheet = true
                        } label: {
                            Label("New Cloud Playlist", systemImage: "icloud.and.arrow.up")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }

                    Button {
                        appState.pendingTrackForNewPlaylist = nil
                        appState.showCreatePlaylistSheet = true
                    } label: {
                        Label("New Local Playlist", systemImage: "plus")
                    }
                    .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                }

                // Local Custom Playlists
                VStack(alignment: .leading, spacing: 12) {
                    Text("Local Oxid Playlists")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.textPrimary)

                    if appState.library.localPlaylists.isEmpty {
                        HStack {
                            Text("Create local playlists without even needing an account — mix tracks from anywhere on SoundCloud.")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textSecondary)
                            Spacer()
                        }
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                            ForEach(appState.library.localPlaylists) { playlist in
                                localPlaylistCard(playlist)
                            }
                        }
                    }
                }

                // Remote SoundCloud Playlists
                if appState.auth.isAuthenticated {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("SoundCloud Playlists & Liked Sets")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(palette.textPrimary)

                        if appState.auth.remotePlaylists.isEmpty {
                            Text("No playlists found on your SoundCloud account yet.")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textMuted)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 14)], spacing: 14) {
                                ForEach(appState.auth.remotePlaylists) { playlist in
                                    PlaylistCardView(playlist: playlist, palette: palette, width: 170)
                                }
                            }
                        }
                    }
                }

                // Saved Official SoundCloud Stations
                if !appState.library.savedStations.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Saved Official SoundCloud Stations")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(palette.textPrimary)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                            ForEach(appState.library.savedStations) { station in
                                Button {
                                    appState.playSavedStation(station)
                                } label: {
                                    HStack(spacing: 12) {
                                        ArtworkView(url: soundCloudArtworkURL(from: station.artworkURL, size: .t200), cornerRadius: 10, fallbackIcon: "radio.fill")
                                            .frame(width: 52, height: 52)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(station.title)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(palette.textPrimary)
                                                .lineLimit(1)
                                            Text(station.subtitle)
                                                .font(.system(size: 11))
                                                .foregroundStyle(palette.accentSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(palette.accent)
                                    }
                                    .padding(10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(palette.surface)
                                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.border, lineWidth: 1))
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        appState.library.removeStation(id: station.id)
                                    } label: {
                                        Label("Remove Saved Station", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
    }

    private func localPlaylistCard(_ playlist: LocalPlaylist) -> some View {
        Button {
            appState.openLocalPlaylist(playlist.id)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                ArtworkView(url: playlist.tracks.first?.artwork(size: .t500), cornerRadius: 12, fallbackIcon: "music.note.list")
                    .frame(height: 150)
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Text("\(playlist.tracks.count) tracks · \(formatTimeInterval(playlist.totalDuration))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textMuted)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(palette.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                appState.player.playCollection(playlist.tracks)
            } label: {
                Label("Play Playlist", systemImage: "play.fill")
            }
            Button(role: .destructive) {
                appState.library.deletePlaylist(id: playlist.id)
            } label: {
                Label("Delete Playlist", systemImage: "trash")
            }
        }
    }
}

// MARK: - Local Playlist Detail

public struct LocalPlaylistDetailView: View {
    @Environment(AppState.self) private var appState
    public let playlistID: UUID
    public let palette: OxidPalette

    public init(playlistID: UUID, palette: OxidPalette) {
        self.playlistID = playlistID
        self.palette = palette
    }

    public var body: some View {
        if let playlist = appState.library.playlist(for: playlistID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 20) {
                        ArtworkView(url: playlist.tracks.first?.artwork(size: .t500), cornerRadius: 16, fallbackIcon: "music.note.list")
                            .frame(width: 156, height: 156)
                            .shadow(color: .black.opacity(0.4), radius: 14, y: 8)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("LOCAL OXID PLAYLIST")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(palette.accentSecondary)
                            Text(playlist.name)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(palette.textPrimary)
                            if !playlist.description.isEmpty {
                                Text(playlist.description)
                                    .font(.system(size: 13))
                                    .foregroundStyle(palette.textSecondary)
                            }
                            Text("\(playlist.tracks.count) tracks · \(formatTimeInterval(playlist.totalDuration))")
                                .font(.system(size: 12.5))
                                .foregroundStyle(palette.textMuted)

                            HStack(spacing: 10) {
                                Button {
                                    appState.player.playCollection(playlist.tracks)
                                } label: {
                                    Label("Play All", systemImage: "play.fill")
                                }
                                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                                .disabled(playlist.tracks.isEmpty)

                                Button {
                                    appState.player.playCollection(playlist.tracks, shuffled: true)
                                } label: {
                                    Label("Shuffle", systemImage: "shuffle")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                                .disabled(playlist.tracks.isEmpty)

                                Button(role: .destructive) {
                                    appState.library.deletePlaylist(id: playlist.id)
                                    appState.selectedDestination = .playlists
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                            }
                            .padding(.top, 4)
                        }
                        Spacer()
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 18).fill(palette.surface))

                    if playlist.tracks.isEmpty {
                        ContentUnavailableView(
                            "Playlist is Empty",
                            systemImage: "music.note.list",
                            description: Text("Right-click any track anywhere in OxidCloud and select \"Add to Local Playlist\".")
                        )
                        .padding(.top, 40)
                    } else {
                        VStack(spacing: 2) {
                            ForEach(Array(playlist.tracks.enumerated()), id: \.element.id) { idx, track in
                                TrackRowView(
                                    track: track,
                                    index: idx,
                                    contextTracks: playlist.tracks,
                                    palette: palette,
                                    customTrailingAction: {
                                        appState.library.removeTrack(trackID: track.id, fromPlaylist: playlist.id)
                                    },
                                    customTrailingIcon: "minus.circle"
                                )
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                    }
                }
                .padding(.horizontal, 26)
                .padding(.top, 22)
                .padding(.bottom, 28)
            }
            .background(palette.canvas)
        } else {
            ContentUnavailableView("Playlist Not Found", systemImage: "music.note.list")
        }
    }
}

// MARK: - Listening History View (Local + Synced SoundCloud Phone/Web History)

public struct HistoryView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var selectedSource = 0 // 0 = Local Oxid, 1 = SoundCloud Synced

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        let localEvents = appState.library.history
        let localTracks = localEvents.map(\.track)
        let cloudTracks = appState.auth.cloudPlayHistory

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recently Played")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text(selectedSource == 0 ? "Tracks played in OxidCloud on this Mac" : "Synced listening history from your SoundCloud account (iOS, Android & Web)")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer()

                    if appState.auth.isAuthenticated {
                        Picker("Source", selection: $selectedSource) {
                            Text("Oxid Local").tag(0)
                            Text("SoundCloud Synced").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 240)
                    }

                    if selectedSource == 0 && !localEvents.isEmpty {
                        Button("Clear Local") {
                            appState.library.clearHistory()
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    } else if selectedSource == 1 {
                        Button {
                            Task { await appState.auth.refreshCloudHistory() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }
                }

                if selectedSource == 0 {
                    if localEvents.isEmpty {
                        ContentUnavailableView(
                            "No Local History Yet",
                            systemImage: "clock",
                            description: Text("Tracks you play in OxidCloud will show up here automatically.")
                        )
                        .padding(.top, 50)
                    } else {
                        VStack(spacing: 2) {
                            ForEach(Array(localEvents.prefix(100).enumerated()), id: \.element.id) { idx, event in
                                TrackRowView(track: event.track, index: idx, contextTracks: localTracks, palette: palette, sourceLabel: "History")
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                    }
                } else {
                    if cloudTracks.isEmpty {
                        ContentUnavailableView(
                            "No Synced Cloud History",
                            systemImage: "icloud",
                            description: Text("Tracks you play on SoundCloud iOS, Android, or Web appear here.")
                        )
                        .padding(.top, 50)
                    } else {
                        VStack(spacing: 2) {
                            ForEach(Array(cloudTracks.enumerated()), id: \.element.id) { idx, track in
                                TrackRowView(track: track, index: idx, contextTracks: cloudTracks, palette: palette, sourceLabel: "Cloud History")
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
        .onChange(of: selectedSource) { _, next in
            if next == 1 {
                Task { await appState.auth.refreshCloudHistory() }
            }
        }
    }
}

// MARK: - Oxid Recap & Listening Insights View

public struct StatsView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var timeframe: RecapTimeframe = .allTime

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        let stats = appState.library.computeStats(for: timeframe)

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(palette.accent)
                            Text("OXID RECAP")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.3)
                                .foregroundStyle(palette.accentSecondary)
                        }
                        Text("How Much You Really Listened")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text("Private, on-device listening recap & sonic fingerprint")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer()
                    Picker("Timeframe", selection: $timeframe) {
                        ForEach(RecapTimeframe.allCases) { tf in
                            Text(tf.rawValue).tag(tf)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                }

                // Listener Persona Hero Card
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOUR LISTENER PERSONA")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(palette.accentSecondary)
                        Text(stats.personaTitle)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text(stats.personaSubtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                        if let peak = stats.peakListeningHour {
                            Text("Peak listening hour: \(String(format: "%02d:00", peak))")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accent)
                                .padding(.top, 2)
                        }
                    }
                    Spacer()
                    if let topTrack = stats.topTracks.first {
                        Button {
                            appState.player.play(track: topTrack.track, source: "Oxid Recap")
                        } label: {
                            HStack(spacing: 12) {
                                ArtworkView(url: topTrack.track.artwork(size: .t200), cornerRadius: 10)
                                    .frame(width: 64, height: 64)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("#1 TRACK · \(topTrack.plays)×")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(palette.accentSecondary)
                                    Text(topTrack.track.title)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(palette.textPrimary)
                                        .lineLimit(1)
                                    Text(topTrack.track.user.displayName)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.textSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .padding(12)
                            .frame(width: 245, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface.opacity(0.85)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [palette.accent.opacity(0.22), palette.surfaceElevated, palette.surface],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.accent.opacity(0.25), lineWidth: 1))
                )

                // KPI Cards
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 14)], spacing: 14) {
                    kpiCard(title: "Total Plays", value: "\(stats.totalPlays)", icon: "play.circle.fill")
                    kpiCard(title: "Listening Time", value: formatHoursMinutes(stats.totalListeningSeconds), icon: "headphones")
                    kpiCard(title: "Unique Tracks", value: "\(stats.uniqueTracks)", icon: "music.note")
                    kpiCard(title: "Artists", value: "\(stats.uniqueArtists)", icon: "person.2.fill")
                    kpiCard(title: "Superlikes", value: "\(stats.superlikeCount)", icon: "star.fill")
                }

                if stats.totalPlays == 0 {
                    ContentUnavailableView(
                        "Start Listening to Unlock Insights",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Your top artists, genres, and most-played tracks will appear here as you play music.")
                    )
                    .padding(.top, 30)
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        // Top Artists
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Artists")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.textPrimary)
                            let maxPlays = max(1, stats.topArtists.first?.plays ?? 1)
                            ForEach(Array(stats.topArtists.enumerated()), id: \.offset) { idx, entry in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("\(idx + 1). \(entry.name)")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(palette.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(entry.plays) plays")
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(palette.textMuted)
                                    }
                                    GeometryReader { geo in
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(palette.accentGradient)
                                            .frame(width: geo.size.width * CGFloat(entry.plays) / CGFloat(maxPlays), height: 6)
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(palette.surface))

                        // Top Genres
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Genres")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(palette.textPrimary)
                            if stats.topGenres.isEmpty {
                                Text("No tagged genres recorded yet.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(palette.textMuted)
                            } else {
                                let maxGenre = max(1, stats.topGenres.first?.plays ?? 1)
                                ForEach(Array(stats.topGenres.enumerated()), id: \.offset) { _, entry in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(entry.genre)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(palette.textPrimary)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("\(entry.plays)")
                                                .font(.system(size: 11.5, design: .monospaced))
                                                .foregroundStyle(palette.textMuted)
                                        }
                                        GeometryReader { geo in
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(palette.accentSecondary.opacity(0.85))
                                                .frame(width: geo.size.width * CGFloat(entry.plays) / CGFloat(maxGenre), height: 6)
                                        }
                                        .frame(height: 6)
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(palette.surface))
                    }

                    // Most Played Tracks
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Most Played Tracks")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                        let allTop = stats.topTracks.map(\.track)
                        VStack(spacing: 2) {
                            ForEach(Array(stats.topTracks.enumerated()), id: \.element.track.id) { idx, item in
                                TrackRowView(track: item.track, index: idx, contextTracks: allTop, palette: palette)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
    }

    private func kpiCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.accent)
                Spacer()
            }
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textPrimary)
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(palette.textMuted)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(palette.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
        )
    }

    private func formatHoursMinutes(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds / 60)
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        return "\(max(1, mins))m"
    }
}
