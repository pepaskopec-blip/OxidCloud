import SwiftUI

// MARK: - Offline Library View (Plays with Zero Internet)

public struct OfflineView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var filterText = ""

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var filteredRecords: [OfflineTrackRecord] {
        let all = appState.offline.offlineTracks
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.track.title.localizedCaseInsensitiveContains(q) ||
            $0.track.user.displayName.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        let tracks = filteredRecords.map(\.track)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(Color(hex: "#10B981"))
                            Text("OFFLINE LIBRARY")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(Color(hex: "#34D399"))
                        }
                        Text("Downloaded Tracks")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text("\(appState.offline.offlineTracks.count) tracks saved locally · \(appState.offline.formattedTotalOfflineSize) · Plays without internet")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    if !tracks.isEmpty {
                        Button {
                            appState.player.playCollection(tracks, source: "Offline Library")
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))

                        Button {
                            appState.player.playCollection(tracks, shuffled: true, source: "Offline Library")
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }
                }

                if !appState.offline.offlineTracks.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.textMuted)
                        TextField("Filter downloaded tracks…", text: $filterText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))
                }

                if filteredRecords.isEmpty {
                    ContentUnavailableView(
                        "No Offline Tracks Yet",
                        systemImage: "arrow.down.circle",
                        description: Text("Click the download button on any track or playlist to save AAC audio locally and listen without internet.")
                    )
                    .padding(.top, 50)
                } else {
                    VStack(spacing: 2) {
                        ForEach(Array(filteredRecords.enumerated()), id: \.element.id) { idx, record in
                            TrackRowView(
                                track: record.track,
                                index: idx,
                                contextTracks: tracks,
                                palette: palette,
                                sourceLabel: "Offline Library",
                                customTrailingAction: {
                                    appState.offline.removeOfflineTrack(trackID: record.track.id)
                                    appState.showToast(icon: "trash", text: "Removed offline copy of \"\(record.track.title)\"")
                                },
                                customTrailingIcon: "trash"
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
    }
}

// MARK: - Superlikes View (3× Weight in Oxid Wave)

public struct SuperlikesView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        let tracks = appState.library.superlikedTracks

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "star.fill")
                                .foregroundStyle(Color(hex: "#FBBF24"))
                            Text("3× OXID WAVE INFLUENCE")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(Color(hex: "#FBBF24"))
                        }
                        Text("Superlikes")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        Text("Tracks you love most — counted three times when Oxid Wave picks your next tracks.")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }

                    Spacer()

                    if !tracks.isEmpty {
                        Button {
                            appState.player.playCollection(tracks, source: "Superlikes")
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))

                        Button {
                            Task { await appState.startOxidWave() }
                        } label: {
                            Label("Launch Wave", systemImage: "water.waves")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }
                }

                if tracks.isEmpty {
                    ContentUnavailableView(
                        "No Superlikes Yet",
                        systemImage: "star",
                        description: Text("Tap the star icon on any track to Superlike it and supercharge your Oxid Wave recommendations.")
                    )
                    .padding(.top, 50)
                } else {
                    VStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRowView(track: track, index: idx, contextTracks: tracks, palette: palette, sourceLabel: "Superlikes")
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
