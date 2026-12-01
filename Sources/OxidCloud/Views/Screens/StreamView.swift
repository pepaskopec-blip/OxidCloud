import SwiftUI

public struct StreamView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var items: [SCStreamItem] = []
    @State private var nextHref: String?
    @State private var isLoading = false
    @State private var errorMessage: String?

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var streamTracks: [SCTrack] {
        items.compactMap(\.track)
    }

    public var body: some View {
        Group {
            if !appState.auth.isAuthenticated {
                signedOutPlaceholder
            } else {
                streamContent
            }
        }
        .background(palette.canvas)
        .task(id: appState.auth.currentUser?.id) {
            if appState.auth.isAuthenticated && items.isEmpty {
                await loadStream(reset: true)
            }
        }
    }

    private var signedOutPlaceholder: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(palette.accent.opacity(0.16))
                    .frame(width: 84, height: 84)
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(palette.accent)
            }

            Text("Your SoundCloud Stream")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textPrimary)

            Text("Sign in with your SoundCloud account to load tracks and reposts from artists you follow, sync your Likes & Playlists, and post timed comments.")
                .font(.system(size: 13.5))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            Button {
                appState.showSignInSheet = true
            } label: {
                Label("Sign In to SoundCloud", systemImage: "person.crop.circle.badge.checkmark")
            }
            .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private var streamContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Following Stream")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                        if let user = appState.auth.currentUser {
                            Text("Latest drops & reposts for \(user.displayName)")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textSecondary)
                        }
                    }

                    Spacer()

                    if !streamTracks.isEmpty {
                        Button {
                            appState.player.playCollection(streamTracks)
                        } label: {
                            Label("Play Feed", systemImage: "play.fill")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                    }

                    Button {
                        Task { await loadStream(reset: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.orange)
                }

                if isLoading && items.isEmpty {
                    ProgressView("Loading your feed…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 60)
                } else {
                    LazyVStack(spacing: 8) {
                        ForEach(items) { item in
                            if let track = item.track {
                                VStack(alignment: .leading, spacing: 4) {
                                    if item.isRepost, let reposter = item.user {
                                        HStack(spacing: 5) {
                                            Image(systemName: "arrow.2.squarepath")
                                                .font(.system(size: 10))
                                            Text("Reposted by \(reposter.displayName)")
                                                .font(.system(size: 11, weight: .medium))
                                        }
                                        .foregroundStyle(palette.textMuted)
                                        .padding(.leading, 14)
                                    }
                                    TrackRowView(track: track, contextTracks: streamTracks, palette: palette)
                                }
                            } else if let playlist = item.playlist {
                                Button {
                                    appState.openPlaylist(playlist)
                                } label: {
                                    HStack(spacing: 12) {
                                        ArtworkView(url: playlist.artwork(size: .t200), cornerRadius: 8)
                                            .frame(width: 48, height: 48)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("PLAYLIST")
                                                .font(.system(size: 9.5, weight: .bold))
                                                .foregroundStyle(palette.accentSecondary)
                                            Text(playlist.title)
                                                .font(.system(size: 13.5, weight: .semibold))
                                                .foregroundStyle(palette.textPrimary)
                                            Text("\(playlist.subtitle) · \(playlist.effectiveTrackCount) tracks")
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(palette.textSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundStyle(palette.textMuted)
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if nextHref != nil {
                        Button {
                            Task { await loadStream(reset: false) }
                        } label: {
                            if isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Load More")
                            }
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
    }

    private func loadStream(reset: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            let res = try await SoundCloudAPI.shared.fetchStream(limit: 25, nextHref: reset ? nil : nextHref)
            if reset {
                items = res.collection
            } else {
                items.append(contentsOf: res.collection)
            }
            nextHref = res.nextHref
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
