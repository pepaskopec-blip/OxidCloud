import AppKit
import SwiftUI

public struct PlaylistDetailView: View {
    @Environment(AppState.self) private var appState
    public let initialPlaylist: SCPlaylist
    public let palette: OxidPalette

    @State private var playlist: SCPlaylist
    @State private var tracks: [SCTrack] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    public init(playlist: SCPlaylist, palette: OxidPalette) {
        self.initialPlaylist = playlist
        self.palette = palette
        self._playlist = State(initialValue: playlist)
    }

    private var totalDuration: TimeInterval {
        tracks.reduce(0) { $0 + $1.durationSeconds }
    }

    private var isOwnedCloudPlaylist: Bool {
        guard let myID = appState.auth.currentUser?.id, playlist.id.intValue != nil else { return false }
        return playlist.user?.id == myID
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                headerCard

                if isLoading {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Hydrating SoundCloud tracks…")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 50)
                } else if let errorMessage {
                    VStack(spacing: 10) {
                        Text(errorMessage)
                            .foregroundStyle(.orange)
                        Button("Retry") {
                            Task { await loadPlaylist() }
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                } else if tracks.isEmpty {
                    ContentUnavailableView("No Playable Tracks", systemImage: "music.note.list")
                        .padding(.top, 40)
                } else {
                    VStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                            TrackRowView(
                                track: track,
                                index: idx,
                                contextTracks: tracks,
                                palette: palette,
                                sourceLabel: playlist.title,
                                customTrailingAction: isOwnedCloudPlaylist ? {
                                    removeTrackFromCloudPlaylist(track)
                                } : nil,
                                customTrailingIcon: isOwnedCloudPlaylist ? "minus.circle" : nil
                            )
                        }
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(palette.surface)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
                    )
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
        .task(id: initialPlaylist.id) {
            await loadPlaylist()
        }
    }

    private var headerCard: some View {
        HStack(alignment: .center, spacing: 22) {
            ArtworkView(url: playlist.artwork(size: .t500), cornerRadius: 16, fallbackIcon: "music.note.list")
                .frame(width: 170, height: 170)
                .shadow(color: .black.opacity(0.45), radius: 18, y: 10)

            VStack(alignment: .leading, spacing: 8) {
                Text(playlist.isAlbum == true ? "ALBUM" : (playlist.isSystemPlaylist ? "CURATED MIX" : "PLAYLIST"))
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(palette.accentSecondary)

                Text(playlist.title)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    if let user = playlist.user {
                        Button {
                            appState.openArtist(user)
                        } label: {
                            Text(user.displayName)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(palette.accent)
                        }
                        .buttonStyle(.plain)
                        Text("·").foregroundStyle(palette.textMuted)
                    }
                    Text("\(tracks.isEmpty ? playlist.effectiveTrackCount : tracks.count) tracks")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textSecondary)
                    if totalDuration > 0 {
                        Text("· \(formatTimeInterval(totalDuration))")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textMuted)
                    }
                }

                if let desc = playlist.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(desc)
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(3)
                }

                HStack(spacing: 10) {
                    Button {
                        appState.player.playCollection(tracks)
                    } label: {
                        Label("Play All", systemImage: "play.fill")
                    }
                    .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                    .disabled(tracks.isEmpty)

                    Button {
                        appState.player.playCollection(tracks, shuffled: true)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .disabled(tracks.isEmpty)

                    Button {
                        _ = appState.library.createPlaylist(name: playlist.title, description: playlist.description ?? "", initialTracks: tracks)
                        appState.showToast(icon: "square.and.arrow.down", text: "Saved local copy of \"\(playlist.title)\"")
                    } label: {
                        Label("Save Local Copy", systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .disabled(tracks.isEmpty)

                    Button {
                        downloadAllTracks()
                    } label: {
                        Label("Download All Offline", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .disabled(tracks.isEmpty)

                    if playlist.id.intValue != nil && !isOwnedCloudPlaylist {
                        Button {
                            appState.togglePlaylistLike(playlist)
                        } label: {
                            let liked = appState.isPlaylistLiked(playlist)
                            Label(liked ? "Liked" : "Like Playlist", systemImage: liked ? "heart.fill" : "heart")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }

                    if isOwnedCloudPlaylist {
                        Button(role: .destructive) {
                            deleteCloudPlaylist()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }

                    ShareMenuButton(
                        title: playlist.title,
                        urlString: playlist.permalinkURL,
                        palette: palette,
                        pillStyle: true
                    )
                }
                .padding(.top, 4)
            }

            Spacer()
        }
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [palette.accent.opacity(0.16), palette.surfaceElevated, palette.surface],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(palette.border, lineWidth: 1))
        )
    }

    private func loadPlaylist() async {
        isLoading = true
        errorMessage = nil
        do {
            let result = try await SoundCloudAPI.shared.fetchFullPlaylist(initialPlaylist)
            self.playlist = result.playlist
            self.tracks = result.tracks
        } catch {
            self.errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func downloadAllTracks() {
        let toDownload = tracks.filter { !appState.offline.isDownloaded($0.id) }
        guard !toDownload.isEmpty else {
            appState.showToast(icon: "checkmark.circle.fill", text: "All tracks in this playlist are already offline")
            return
        }
        appState.showToast(icon: "arrow.down.circle", text: "Downloading \(toDownload.count) tracks for Offline Mode…")
        Task {
            for track in toDownload {
                _ = try? await appState.offline.downloadTrack(track, quality: appState.settings.audioQuality)
            }
            appState.showToast(icon: "checkmark.circle.fill", text: "Finished downloading \"\(playlist.title)\" offline")
        }
    }

    private func removeTrackFromCloudPlaylist(_ track: SCTrack) {
        Task {
            do {
                let remaining = try await appState.auth.removeTrack(trackID: track.id, fromCloudPlaylist: playlist)
                self.tracks = remaining
                appState.showToast(icon: "minus.circle", text: "Removed \"\(track.title)\" from SoundCloud playlist")
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }

    private func deleteCloudPlaylist() {
        Task {
            do {
                try await appState.auth.deleteCloudPlaylist(playlist)
                appState.navigationPath.removeAll()
                appState.selectedDestination = .playlists
                appState.showToast(icon: "trash", text: "Deleted SoundCloud playlist \"\(playlist.title)\"")
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }
}
