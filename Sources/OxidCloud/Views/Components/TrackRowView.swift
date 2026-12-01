import AppKit
import SwiftUI

public struct TrackRowView: View {
    @Environment(AppState.self) private var appState

    public let track: SCTrack
    public let index: Int?
    public let contextTracks: [SCTrack]?
    public let palette: OxidPalette
    public let sourceLabel: String
    public let customTrailingAction: (() -> Void)?
    public let customTrailingIcon: String?

    @State private var isHovered = false

    public init(
        track: SCTrack,
        index: Int? = nil,
        contextTracks: [SCTrack]? = nil,
        palette: OxidPalette,
        sourceLabel: String = "Discover",
        customTrailingAction: (() -> Void)? = nil,
        customTrailingIcon: String? = nil
    ) {
        self.track = track
        self.index = index
        self.contextTracks = contextTracks
        self.palette = palette
        self.sourceLabel = sourceLabel
        self.customTrailingAction = customTrailingAction
        self.customTrailingIcon = customTrailingIcon
    }

    private var isCurrentTrack: Bool {
        appState.player.currentTrack?.id == track.id
    }

    private var isLiked: Bool {
        appState.isTrackLiked(track.id)
    }

    private var isSuperliked: Bool {
        appState.isTrackSuperliked(track.id)
    }

    private var isReposted: Bool {
        appState.isTrackReposted(track.id)
    }

    private var isDownloaded: Bool {
        appState.offline.isDownloaded(track.id)
    }

    public var body: some View {
        HStack(spacing: 12) {
            if let index {
                ZStack {
                    if isCurrentTrack {
                        PlayingBarsView(color: palette.accent, isAnimating: appState.player.isPlaying)
                    } else if isHovered {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accent)
                    } else {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.textMuted)
                    }
                }
                .frame(width: 24, alignment: .center)
            }

            // Artwork with hover play overlay
            ZStack {
                ArtworkView(url: track.artwork(size: .t200), cornerRadius: 8)
                    .frame(width: 44, height: 44)

                if isHovered || isCurrentTrack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 44, height: 44)

                    Image(systemName: isCurrentTrack && appState.player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .onTapGesture { handlePlayTap() }

            // Title & Artist
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(track.title)
                        .font(.system(size: 13.5, weight: isCurrentTrack ? .semibold : .medium))
                        .foregroundStyle(isCurrentTrack ? palette.accent : palette.textPrimary)
                        .lineLimit(1)

                    if isDownloaded {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color(hex: "#10B981"))
                            .help("Saved for Offline Playback")
                    }

                    if track.isPreviewOnly {
                        Text("GO+ PREVIEW")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(palette.accentSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accent.opacity(0.18)))
                    }
                }

                HStack(spacing: 6) {
                    Button {
                        appState.openArtist(track.user)
                    } label: {
                        HStack(spacing: 3) {
                            Text(track.user.displayName)
                                .font(.system(size: 12))
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(1)
                            if track.user.verified == true {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.accentSecondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    if let genre = track.genre, !genre.isEmpty {
                        Text("·")
                            .foregroundStyle(palette.textMuted)
                        Text(genre)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textMuted)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 10)

            if let plays = track.playbackCount, plays > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9))
                    Text(formatCompactNumber(plays))
                        .font(.system(size: 11, design: .monospaced))
                }
                .foregroundStyle(palette.textMuted)
                .frame(width: 64, alignment: .trailing)
            }

            // Offline Download Button
            if let progress = appState.offline.downloadingProgress[track.id] {
                ProgressView(value: progress)
                    .progressViewStyle(.circular)
                    .controlSize(.mini)
                    .frame(width: 16, height: 16)
            } else {
                Button {
                    appState.downloadTrackOffline(track)
                } label: {
                    Image(systemName: isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(isDownloaded ? Color(hex: "#10B981") : palette.textSecondary)
                }
                .buttonStyle(.plain)
                .opacity(isHovered || isDownloaded ? 1 : 0)
                .help(isDownloaded ? "Saved Offline" : "Download for Offline")
            }

            // Quick Queue button on hover
            Button {
                appState.player.addToQueue(track, source: "Added Manually")
                appState.showToast(icon: "text.badge.plus", text: "Added \"\(track.title)\" to queue")
            } label: {
                Image(systemName: "text.badge.plus")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.textSecondary)
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 1 : 0)
            .help("Add to Queue")

            // Repost button
            Button {
                appState.toggleRepost(for: track)
            } label: {
                Image(systemName: "arrow.2.squarepath")
                    .font(.system(size: 12.5))
                    .foregroundStyle(isReposted ? Color(hex: "#10B981") : palette.textMuted)
            }
            .buttonStyle(.plain)
            .opacity(isReposted || isHovered ? 1 : 0)
            .help(isReposted ? "Remove Repost" : "Repost Track")

            // Superlike button (3× Wave weight)
            Button {
                appState.toggleSuperlike(for: track)
            } label: {
                Image(systemName: isSuperliked ? "star.fill" : "star")
                    .font(.system(size: 12.5))
                    .foregroundStyle(isSuperliked ? Color(hex: "#FBBF24") : palette.textMuted)
            }
            .buttonStyle(.plain)
            .opacity(isSuperliked || isHovered ? 1 : 0)
            .help(isSuperliked ? "Remove Superlike" : "Superlike (3× Oxid Wave weight)")

            // Like button
            Button {
                appState.toggleLike(for: track)
            } label: {
                Image(systemName: isLiked ? "heart.fill" : "heart")
                    .font(.system(size: 13))
                    .foregroundStyle(isLiked ? palette.accent : palette.textMuted)
            }
            .buttonStyle(.plain)
            .opacity(isLiked || isHovered ? 1 : 0.35)
            .help(isLiked ? "Unlike" : "Like")

            if let customTrailingAction, let customTrailingIcon {
                Button(action: customTrailingAction) {
                    Image(systemName: customTrailingIcon)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textMuted)
                }
                .buttonStyle(.plain)
                .opacity(isHovered ? 1 : 0)
            }

            Text(track.formattedDuration)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(palette.textMuted)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    isCurrentTrack
                    ? palette.accent.opacity(0.11)
                    : (isHovered ? palette.surfaceElevated.opacity(0.85) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isCurrentTrack ? palette.accent.opacity(0.28) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) { handlePlayTap() }
        .contextMenu {
            Button {
                appState.player.play(track: track, contextQueue: contextTracks, source: sourceLabel)
            } label: {
                Label("Play Now", systemImage: "play.fill")
            }

            Button {
                appState.player.playNext(track, source: "Added Manually")
                appState.showToast(icon: "text.insert", text: "Playing \"\(track.title)\" next")
            } label: {
                Label("Play Next", systemImage: "text.insert")
            }

            Button {
                appState.player.addToQueue(track, source: "Added Manually")
                appState.showToast(icon: "text.badge.plus", text: "Added to Queue")
            } label: {
                Label("Add to Queue", systemImage: "text.badge.plus")
            }

            Button {
                appState.startTrackStation(for: track)
            } label: {
                Label("Start Official Track Station", systemImage: "radio.fill")
            }

            Button {
                startRelatedRadio()
            } label: {
                Label("Start Related Radio", systemImage: "dot.radiowaves.left.and.right")
            }

            Divider()

            Button {
                appState.toggleLike(for: track)
            } label: {
                Label(isLiked ? "Remove Like" : "Like Track", systemImage: isLiked ? "heart.slash" : "heart")
            }

            Button {
                appState.toggleRepost(for: track)
            } label: {
                Label(isReposted ? "Remove Repost" : "Repost on SoundCloud", systemImage: "arrow.2.squarepath")
            }

            Button {
                appState.toggleSuperlike(for: track)
            } label: {
                Label(isSuperliked ? "Remove Superlike" : "Superlike (3× Wave)", systemImage: isSuperliked ? "star.slash" : "star.fill")
            }

            Button {
                appState.downloadTrackOffline(track)
            } label: {
                Label(isDownloaded ? "Saved Offline" : "Download for Offline", systemImage: "arrow.down.circle")
            }

            if appState.auth.isAuthenticated {
                Menu("Add to SoundCloud Playlist") {
                    ForEach(appState.auth.ownedCloudPlaylists) { pl in
                        Button(pl.title) {
                            Task {
                                do {
                                    try await appState.auth.addTrack(track, toCloudPlaylist: pl)
                                    appState.showToast(icon: "icloud.and.arrow.up", text: "Added to SoundCloud playlist \"\(pl.title)\"")
                                } catch {
                                    appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
                                }
                            }
                        }
                    }
                    if !appState.auth.ownedCloudPlaylists.isEmpty {
                        Divider()
                    }
                    Button("New SoundCloud Playlist…") {
                        appState.pendingTrackForNewPlaylist = track
                        appState.showCreateCloudPlaylistSheet = true
                    }
                }
            }

            Menu("Add to Local Playlist") {
                ForEach(appState.library.localPlaylists) { playlist in
                    Button(playlist.name) {
                        appState.library.addTrack(track, toPlaylist: playlist.id)
                        appState.showToast(icon: "music.note.list", text: "Added to \"\(playlist.name)\"")
                    }
                }
                if !appState.library.localPlaylists.isEmpty {
                    Divider()
                }
                Button("New Playlist…") {
                    appState.pendingTrackForNewPlaylist = track
                    appState.showCreatePlaylistSheet = true
                }
            }

            Divider()

            Button {
                appState.openArtist(track.user)
            } label: {
                Label("Go to Artist", systemImage: "person.circle")
            }

            if let permalink = track.permalinkURL, let url = URL(string: permalink) {
                Button {
                    OxidShareHelper.presentNativeSharePicker(items: [url])
                } label: {
                    Label("Share via macOS (AirDrop, Messages…)", systemImage: "square.and.arrow.up")
                }

                Button {
                    OxidShareHelper.copyToClipboard(permalink)
                    appState.showToast(icon: "doc.on.doc", text: "Copied SoundCloud link")
                } label: {
                    Label("Copy SoundCloud Link", systemImage: "link")
                }

                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Open in Browser", systemImage: "safari")
                }
            }
        }
    }

    private func handlePlayTap() {
        if isCurrentTrack {
            appState.player.togglePlayPause()
        } else {
            appState.player.play(track: track, contextQueue: contextTracks, source: sourceLabel)
        }
    }

    private func startRelatedRadio() {
        appState.player.play(track: track, source: "Related Radio")
        Task {
            if let related = try? await SoundCloudAPI.shared.fetchRelatedTracks(trackID: track.id, limit: 20) {
                for item in related {
                    appState.player.addToQueue(item, source: "Related Radio")
                }
                appState.showToast(icon: "dot.radiowaves.left.and.right", text: "Queued \(related.count) radio tracks")
            }
        }
    }
}
