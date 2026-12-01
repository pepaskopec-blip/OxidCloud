import AppKit
import SwiftUI

public struct ArtistDetailView: View {
    @Environment(AppState.self) private var appState
    public let initialUser: SCUser
    public let palette: OxidPalette

    private enum ProfileTab: Int, CaseIterable {
        case popular = 0
        case latest = 1
        case likes = 2
        case reposts = 3
        case playlists = 4
        case network = 5
    }

    @State private var user: SCUser
    @State private var popularTracks: [SCTrack] = []
    @State private var latestTracks: [SCTrack] = []
    @State private var likedTracks: [SCTrack] = []
    @State private var repostItems: [SCStreamItem] = []
    @State private var playlists: [SCPlaylist] = []
    @State private var followers: [SCUser] = []
    @State private var followings: [SCUser] = []

    @State private var selectedTab: ProfileTab = .popular
    @State private var networkSubTab: Int = 0 // 0 = Followers, 1 = Following
    @State private var isLoading = true
    @State private var isLoadingNetwork = false
    @State private var didLoadNetwork = false

    public init(user: SCUser, palette: OxidPalette) {
        self.initialUser = user
        self.palette = palette
        self._user = State(initialValue: user)
    }

    private var repostTracks: [SCTrack] {
        repostItems.compactMap(\.track)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                artistBanner

                // Tabs
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        tabPill("Popular", tab: .popular, count: popularTracks.count)
                        tabPill("Latest", tab: .latest, count: latestTracks.count)
                        tabPill("Likes", tab: .likes, count: likedTracks.count)
                        tabPill("Reposts", tab: .reposts, count: repostItems.count)
                        tabPill("Playlists", tab: .playlists, count: playlists.count)
                        tabPill("Followers & Following", tab: .network, count: nil)

                        Spacer(minLength: 10)

                        if let tracksToPlay = activePlayableTracks, !tracksToPlay.isEmpty {
                            Button {
                                appState.player.playCollection(tracksToPlay, source: "\(user.displayName)")
                            } label: {
                                Label("Play All", systemImage: "play.fill")
                            }
                            .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                        }
                    }
                }

                if isLoading {
                    ProgressView("Loading profile…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 50)
                } else {
                    switch selectedTab {
                    case .popular:
                        trackListCard(popularTracks.isEmpty ? latestTracks : popularTracks, source: "\(user.displayName) · Popular")
                    case .latest:
                        trackListCard(latestTracks, source: "\(user.displayName) · Tracks")
                    case .likes:
                        trackListCard(likedTracks, emptyTitle: "No Public Likes", source: "\(user.displayName) · Likes")
                    case .reposts:
                        repostsSection
                    case .playlists:
                        if playlists.isEmpty {
                            ContentUnavailableView("No Public Playlists", systemImage: "music.note.list")
                                .padding(.top, 30)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 14)], spacing: 14) {
                                ForEach(playlists) { playlist in
                                    PlaylistCardView(playlist: playlist, palette: palette, width: 170)
                                }
                            }
                        }
                    case .network:
                        socialNetworkSection
                    }
                }

                if let bio = user.description, !bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("About \(user.displayName)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                        Text(bio)
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                            .textSelection(.enabled)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
        .task(id: initialUser.id) {
            await loadArtist()
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .network && !didLoadNetwork {
                Task { await loadSocialNetwork() }
            }
        }
    }

    private var activePlayableTracks: [SCTrack]? {
        switch selectedTab {
        case .popular: return popularTracks.isEmpty ? latestTracks : popularTracks
        case .latest: return latestTracks
        case .likes: return likedTracks
        case .reposts: return repostTracks
        case .playlists, .network: return nil
        }
    }

    private var artistBanner: some View {
        let isFollowed = appState.isFollowingUser(user.id)
        let isSelf = appState.auth.currentUser?.id == user.id

        return ZStack(alignment: .bottomLeading) {
            Group {
                if let bannerURL = user.bannerURL {
                    ArtworkView(url: bannerURL, cornerRadius: 20, fallbackIcon: "waveform")
                } else {
                    LinearGradient(
                        colors: [palette.accent.opacity(0.28), palette.surfaceElevated, palette.surface],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            .frame(height: 196)
            .overlay(
                LinearGradient(
                    colors: [.black.opacity(0.15), .black.opacity(0.84)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            )

            HStack(alignment: .bottom, spacing: 18) {
                ArtworkView(url: user.avatar(size: .t500), cornerRadius: 54, fallbackIcon: "person.fill")
                    .frame(width: 108, height: 108)
                    .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 2))
                    .shadow(color: .black.opacity(0.5), radius: 14, y: 6)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(user.displayName)
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        if user.verified == true {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(palette.accentSecondary)
                        }
                    }

                    HStack(spacing: 12) {
                        if let loc = user.locationString {
                            Label(loc, systemImage: "mappin.and.ellipse")
                        }

                        Button {
                            networkSubTab = 0
                            selectedTab = .network
                        } label: {
                            Label("\(formatCompactNumber(user.followersCount)) followers", systemImage: "person.2.fill")
                        }
                        .buttonStyle(.plain)

                        if let followingCount = user.followingsCount {
                            Button {
                                networkSubTab = 1
                                selectedTab = .network
                            } label: {
                                Text("\(formatCompactNumber(followingCount)) following")
                            }
                            .buttonStyle(.plain)
                        }

                        if let count = user.trackCount {
                            Label("\(count) tracks", systemImage: "waveform")
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.85))
                }

                Spacer()

                HStack(spacing: 8) {
                    if !isSelf {
                        Button {
                            appState.toggleFollow(for: user)
                        } label: {
                            Label(isFollowed ? "Following" : "Follow", systemImage: isFollowed ? "checkmark" : "plus")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))

                        if appState.auth.isAuthenticated {
                            Button {
                                appState.composeMessageTarget = user
                            } label: {
                                Label("Message", systemImage: "envelope.fill")
                            }
                            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                        }
                    }

                    Button {
                        appState.startArtistStation(for: user)
                    } label: {
                        Label("Station", systemImage: "radio.fill")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                    ShareMenuButton(
                        title: user.displayName,
                        urlString: user.permalinkURL,
                        palette: palette,
                        pillStyle: true
                    )
                }
            }
            .padding(20)
        }
    }

    private func tabPill(_ title: String, tab: ProfileTab, count: Int?) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            selectedTab = tab
        } label: {
            HStack(spacing: 5) {
                Text(title)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(isSelected ? .white.opacity(0.85) : palette.textMuted)
                }
            }
            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? .white : palette.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(isSelected ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surface))
            )
        }
        .buttonStyle(.plain)
    }

    private func trackListCard(_ tracks: [SCTrack], emptyTitle: String = "No Tracks Available", source: String) -> some View {
        Group {
            if tracks.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "waveform")
                    .padding(.top, 30)
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(track: track, index: idx, contextTracks: tracks, palette: palette, sourceLabel: source)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
            }
        }
    }

    private var repostsSection: some View {
        Group {
            if repostItems.isEmpty {
                ContentUnavailableView("No Reposts Yet", systemImage: "arrow.2.squarepath")
                    .padding(.top, 30)
            } else {
                VStack(spacing: 6) {
                    ForEach(repostItems) { item in
                        if let track = item.track {
                            TrackRowView(track: track, contextTracks: repostTracks, palette: palette, sourceLabel: "\(user.displayName) · Reposts")
                        } else if let playlist = item.playlist {
                            Button {
                                appState.openPlaylist(playlist)
                            } label: {
                                HStack(spacing: 12) {
                                    ArtworkView(url: playlist.artwork(size: .t200), cornerRadius: 8)
                                        .frame(width: 44, height: 44)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("REPOSTED PLAYLIST")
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
                                    Image(systemName: "chevron.right").foregroundStyle(palette.textMuted)
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
            }
        }
    }

    private var socialNetworkSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Network", selection: $networkSubTab) {
                Text("Followers (\(followers.count))").tag(0)
                Text("Following (\(followings.count))").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 280)

            let list = networkSubTab == 0 ? followers : followings
            if isLoadingNetwork && list.isEmpty {
                ProgressView("Loading users…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else if list.isEmpty {
                ContentUnavailableView(
                    networkSubTab == 0 ? "No Followers Listed" : "Not Following Anyone Yet",
                    systemImage: "person.2"
                )
                .padding(.top, 24)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 14)], spacing: 14) {
                    ForEach(list) { person in
                        Button {
                            appState.openArtist(person)
                        } label: {
                            VStack(spacing: 10) {
                                ArtworkView(url: person.avatar(size: .t300), cornerRadius: 48, fallbackIcon: "person.fill")
                                    .frame(width: 96, height: 96)
                                VStack(spacing: 2) {
                                    HStack(spacing: 4) {
                                        Text(person.displayName)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(palette.textPrimary)
                                            .lineLimit(1)
                                        if person.verified == true {
                                            Image(systemName: "checkmark.seal.fill")
                                                .font(.system(size: 10))
                                                .foregroundStyle(palette.accentSecondary)
                                        }
                                    }
                                    Text("\(formatCompactNumber(person.followersCount)) followers")
                                        .font(.system(size: 11))
                                        .foregroundStyle(palette.textMuted)
                                    if let loc = person.locationString {
                                        Text(loc)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(palette.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(palette.surface)
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func loadArtist() async {
        isLoading = true
        didLoadNetwork = false
        followers = []
        followings = []

        async let fullUser = try? SoundCloudAPI.shared.fetchUser(id: initialUser.id)
        async let pop = try? SoundCloudAPI.shared.fetchUserPopularTracks(userID: initialUser.id, limit: 25)
        async let lat = try? SoundCloudAPI.shared.fetchUserTracks(userID: initialUser.id, limit: 35)
        async let likes = try? SoundCloudAPI.shared.fetchUserPublicLikes(userID: initialUser.id, limit: 40)
        async let reps = try? SoundCloudAPI.shared.fetchUserReposts(userID: initialUser.id, limit: 40)
        async let pls = try? SoundCloudAPI.shared.fetchUserPlaylists(userID: initialUser.id, limit: 20)

        if let u = await fullUser { self.user = u }
        self.popularTracks = await pop ?? []
        self.latestTracks = await lat ?? []
        self.likedTracks = await likes ?? []
        self.repostItems = await reps ?? []
        self.playlists = await pls ?? []
        isLoading = false
    }

    private func loadSocialNetwork() async {
        isLoadingNetwork = true
        async let flw = try? SoundCloudAPI.shared.fetchUserFollowers(userID: initialUser.id, limit: 40)
        async let flg = try? SoundCloudAPI.shared.fetchUserFollowings(userID: initialUser.id, limit: 40)
        self.followers = await flw ?? []
        self.followings = await flg ?? []
        self.didLoadNetwork = true
        self.isLoadingNetwork = false
    }
}
