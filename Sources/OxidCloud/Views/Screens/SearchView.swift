import SwiftUI

public enum SearchScope: String, CaseIterable {
    case all = "All"
    case tracks = "Tracks"
    case artists = "Artists"
    case playlists = "Playlists"
}

public struct SearchView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var scope: SearchScope = .all
    @State private var filters = SearchTrackFilters()
    @State private var showFilters = false
    @State private var tracks: [SCTrack] = []
    @State private var users: [SCUser] = []
    @State private var playlists: [SCPlaylist] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var debounceTask: Task<Void, Never>?

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var looksLikeSoundCloudURL: Bool {
        let q = appState.globalSearchQuery.lowercased()
        return q.contains("soundcloud.com/") || q.contains("on.soundcloud.com/")
    }

    public var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            // Search header bar
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.accent)

                    TextField("Search tracks, artists, playlists, or paste a SoundCloud URL…", text: $state.globalSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16, weight: .medium))
                        .onSubmit {
                            if looksLikeSoundCloudURL {
                                Task { await appState.resolveAndOpenSoundCloudURL(state.globalSearchQuery) }
                            } else {
                                triggerSearch(immediate: true)
                            }
                        }

                    if !state.globalSearchQuery.isEmpty {
                        Button {
                            state.globalSearchQuery = ""
                            tracks = []
                            users = []
                            playlists = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(palette.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(palette.surfaceElevated)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.border, lineWidth: 1))
                )

                if looksLikeSoundCloudURL {
                    HStack {
                        Image(systemName: "link.circle.fill")
                            .foregroundStyle(palette.accent)
                        Text("Detected a SoundCloud URL")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button("Open & Play Link") {
                            Task { await appState.resolveAndOpenSoundCloudURL(state.globalSearchQuery) }
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.accent.opacity(0.14)))
                }

                // Scope pills + Advanced Filters toggle
                HStack(spacing: 8) {
                    ForEach(SearchScope.allCases, id: \.self) { item in
                        Button {
                            scope = item
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 12.5, weight: scope == item ? .semibold : .medium))
                                .foregroundStyle(scope == item ? .white : palette.textSecondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(scope == item ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surface))
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        withAnimation(.easeOut(duration: 0.18)) { showFilters.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "line.3.horizontal.decrease.circle\(filters.isActive ? ".fill" : "")")
                            Text("Filters")
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(filters.isActive ? palette.accent : palette.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(filters.isActive ? palette.accent.opacity(0.16) : palette.surface)
                                .overlay(Capsule().stroke(filters.isActive ? palette.accent.opacity(0.45) : palette.border, lineWidth: 1))
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer()
                    if isSearching {
                        ProgressView().controlSize(.small)
                    }
                }

                if showFilters {
                    HStack(spacing: 10) {
                        Picker("Duration", selection: $filters.duration) {
                            ForEach(SearchDurationFilter.allCases) { d in
                                Text(d.rawValue).tag(d)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 120)

                        Picker("Uploaded", selection: $filters.createdAt) {
                            ForEach(SearchDateFilter.allCases) { d in
                                Text(d.rawValue).tag(d)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 118)

                        TextField("Genre or tag…", text: $filters.genreOrTag)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(palette.surfaceElevated))
                            .frame(width: 145)
                            .onSubmit { triggerSearch(immediate: true) }

                        Toggle("Downloadable", isOn: $filters.downloadableOnly)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 12))

                        Spacer()

                        if filters.isActive {
                            Button("Reset") {
                                filters = SearchTrackFilters()
                            }
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 11).fill(palette.surface))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 20)
            .padding(.bottom, 14)

            Divider().overlay(palette.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if state.globalSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        recentSearchesView
                    } else if let searchError {
                        Text(searchError)
                            .font(.system(size: 13))
                            .foregroundStyle(.orange)
                            .padding(.top, 20)
                    } else if !isSearching && tracks.isEmpty && users.isEmpty && playlists.isEmpty {
                        ContentUnavailableView.search(text: state.globalSearchQuery)
                            .padding(.top, 60)
                    } else {
                        resultsContent
                    }
                }
                .padding(.horizontal, 26)
                .padding(.top, 20)
                .padding(.bottom, 28)
            }
        }
        .background(palette.canvas)
        .onChange(of: appState.globalSearchQuery) { _, _ in
            triggerSearch(immediate: false)
        }
        .onChange(of: filters) { _, _ in
            triggerSearch(immediate: true)
        }
        .onAppear {
            if !appState.globalSearchQuery.isEmpty && tracks.isEmpty {
                triggerSearch(immediate: true)
            }
        }
    }

    private var recentSearchesView: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !appState.library.recentSearches.isEmpty {
                HStack {
                    Text("Recent Searches")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Spacer()
                    Button("Clear") {
                        appState.library.clearRecentSearches()
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accent)
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(appState.library.recentSearches, id: \.self) { recent in
                        Button {
                            appState.globalSearchQuery = recent
                            triggerSearch(immediate: true)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.textMuted)
                                Text(recent)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(palette.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Popular Queries")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.textPrimary)

                let suggestions = ["Fred again", "Boiler Room", "Lo-Fi Beats", "Liquid DnB", "Melodic Techno", "Underground Rap", "Deep House Mix", "Ambient Study"]
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            appState.globalSearchQuery = suggestion
                            triggerSearch(immediate: true)
                        } label: {
                            HStack {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(palette.accentSecondary)
                                Text(suggestion)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(palette.textPrimary)
                                Spacer()
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(palette.surfaceElevated)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.border, lineWidth: 1))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        if (scope == .all || scope == .tracks) && !tracks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Tracks")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Spacer()
                    Button("Play All") {
                        appState.player.playCollection(tracks)
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                }

                VStack(spacing: 2) {
                    let slice = scope == .all ? Array(tracks.prefix(12)) : tracks
                    ForEach(Array(slice.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(track: track, index: idx, contextTracks: slice, palette: palette)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
            }
        }

        if (scope == .all || scope == .artists) && !users.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Artists")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.textPrimary)

                let slice = scope == .all ? Array(users.prefix(8)) : users
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: 14)], spacing: 14) {
                    ForEach(slice) { user in
                        Button {
                            appState.openArtist(user)
                        } label: {
                            VStack(spacing: 10) {
                                ArtworkView(url: user.avatar(size: .t300), cornerRadius: 56, fallbackIcon: "person.fill")
                                    .frame(width: 112, height: 112)
                                VStack(spacing: 2) {
                                    HStack(spacing: 4) {
                                        Text(user.displayName)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(palette.textPrimary)
                                            .lineLimit(1)
                                        if user.verified == true {
                                            Image(systemName: "checkmark.seal.fill")
                                                .font(.system(size: 11))
                                                .foregroundStyle(palette.accentSecondary)
                                        }
                                    }
                                    Text("\(formatCompactNumber(user.followersCount)) followers")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(palette.textMuted)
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

        if (scope == .all || scope == .playlists) && !playlists.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Playlists & Albums")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.textPrimary)

                let slice = scope == .all ? Array(playlists.prefix(10)) : playlists
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 14)], spacing: 14) {
                    ForEach(slice) { playlist in
                        PlaylistCardView(playlist: playlist, palette: palette, width: 170)
                    }
                }
            }
        }
    }

    private func triggerSearch(immediate: Bool) {
        debounceTask?.cancel()
        let query = appState.globalSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !looksLikeSoundCloudURL else {
            isSearching = false
            return
        }

        debounceTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(320))
            }
            guard !Task.isCancelled else { return }
            isSearching = true
            searchError = nil
            appState.library.addRecentSearch(query)

            do {
                let activeFilters = self.filters
                async let t = SoundCloudAPI.shared.searchTracks(query: query, filters: activeFilters, limit: 25)
                async let u = SoundCloudAPI.shared.searchUsers(query: query, limit: 14)
                async let p = SoundCloudAPI.shared.searchPlaylists(query: query, limit: 14)
                let (trackRes, userRes, playlistRes) = try await (t, u, p)
                guard !Task.isCancelled else { return }
                self.tracks = trackRes.collection
                self.users = userRes.collection
                self.playlists = playlistRes.collection
            } catch {
                guard !Task.isCancelled else { return }
                self.searchError = error.localizedDescription
            }
            self.isSearching = false
        }
    }
}
