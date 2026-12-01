import SwiftUI

public struct DiscoverView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var quickURL = ""
    @State private var selectedGenreChip: String?
    @State private var genreTracks: [SCTrack] = []
    @State private var isLoadingGenre = false

    private let quickGenres = [
        "Electronic", "Lo-Fi", "Techno", "Drum & Bass",
        "Hip-Hop", "House", "Ambient", "Indie", "Synthwave", "Phonk"
    ]

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                heroHeader

                quickURLBar

                genreChipsSection

                if let selectedGenreChip {
                    genreResultsSection(genre: selectedGenreChip)
                }

                // Trending / Featured Tracks
                if !appState.featuredTracks.isEmpty {
                    featuredTracksSection
                }

                // Curated SoundCloud Mixed Selections
                if appState.isLoadingDiscover && appState.discoverSelections.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Connecting to SoundCloud…")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 50)
                } else if let error = appState.discoverError, appState.discoverSelections.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 32))
                            .foregroundStyle(palette.accent)
                        Text("Could not load SoundCloud Discover")
                            .font(.system(size: 15, weight: .semibold))
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("Retry") {
                            Task { await appState.loadDiscoverIfNeeded(force: true) }
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                } else {
                    ForEach(appState.discoverSelections) { selection in
                        if !selection.playlists.isEmpty {
                            selectionCarousel(selection)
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

    // MARK: - Hero Header

    private var heroHeader: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text("NATIVE SOUNDCLOUD STUDIO")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(1.3)
                        .foregroundStyle(palette.accentSecondary)
                }

                Text("Discover on OxidCloud")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textPrimary)

                Text("Ad-free native playback, dual-deck crossfade, high-res waveforms, timed comments, and cue points.")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    if !appState.featuredTracks.isEmpty {
                        Button {
                            appState.player.playCollection(appState.featuredTracks)
                        } label: {
                            Label("Play Trending", systemImage: "play.fill")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))

                        Button {
                            appState.player.playCollection(appState.featuredTracks, shuffled: true)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }

                    Button {
                        appState.showCommandPalette = true
                    } label: {
                        Label("Quick Launch ⌘K", systemImage: "command")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                }
                .padding(.top, 4)
            }

            Spacer(minLength: 16)

            if let spotlight = appState.featuredTracks.first {
                Button {
                    appState.player.play(track: spotlight, contextQueue: appState.featuredTracks)
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        ArtworkView(url: spotlight.artwork(size: .t500), cornerRadius: 16)
                            .frame(width: 152, height: 152)
                            .shadow(color: palette.accent.opacity(0.28), radius: 22, y: 10)

                        LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("SPOTLIGHT")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(palette.accentSecondary)
                            Text(spotlight.title)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(10)
                    }
                    .frame(width: 152, height: 152)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [palette.accent.opacity(0.18), palette.surfaceElevated, palette.surface],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(palette.accent.opacity(0.22), lineWidth: 1)
                )
        )
    }

    // MARK: - Quick SoundCloud URL Resolver

    private var quickURLBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .font(.system(size: 13))
                .foregroundStyle(palette.accent)

            TextField("Paste any soundcloud.com track, playlist, or artist URL to open immediately…", text: $quickURL)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .onSubmit { resolveURL() }

            if !quickURL.isEmpty {
                Button("Open") {
                    resolveURL()
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.surface)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.border, lineWidth: 1))
        )
    }

    // MARK: - Genre Explorer Pills

    private var genreChipsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Explore by Vibe & Genre")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                if selectedGenreChip != nil {
                    Button("Clear Filter") {
                        selectedGenreChip = nil
                        genreTracks = []
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .buttonStyle(.plain)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickGenres, id: \.self) { genre in
                        let isSelected = selectedGenreChip == genre
                        Button {
                            selectGenre(genre)
                        } label: {
                            Text(genre)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .white : palette.textSecondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surfaceElevated))
                                        .overlay(Capsule().stroke(isSelected ? Color.clear : palette.border, lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func genreResultsSection(genre: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Top in \(genre)")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                if !genreTracks.isEmpty {
                    Button("Play All") {
                        appState.player.playCollection(genreTracks)
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                }
            }

            if isLoadingGenre {
                ProgressView().padding(.vertical, 20)
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(genreTracks.prefix(10).enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(track: track, index: idx, contextTracks: genreTracks, palette: palette)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
            }
        }
    }

    // MARK: - Featured Tracks

    private var featuredTracksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Trending Right Now")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Button {
                    Task { await appState.loadDiscoverIfNeeded(force: true) }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 2) {
                ForEach(Array(appState.featuredTracks.prefix(10).enumerated()), id: \.element.id) { idx, track in
                    TrackRowView(track: track, index: idx, contextTracks: appState.featuredTracks, palette: palette)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(palette.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.border, lineWidth: 1))
            )
        }
    }

    // MARK: - Curated Carousels

    private func selectionCarousel(_ selection: SCSelection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selection.title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                if let desc = selection.description, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textMuted)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(selection.playlists) { playlist in
                        PlaylistCardView(playlist: playlist, palette: palette)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Actions

    private func resolveURL() {
        let target = quickURL
        quickURL = ""
        Task { await appState.resolveAndOpenSoundCloudURL(target) }
    }

    private func selectGenre(_ genre: String) {
        if selectedGenreChip == genre {
            selectedGenreChip = nil
            genreTracks = []
            return
        }
        selectedGenreChip = genre
        isLoadingGenre = true
        Task {
            defer { isLoadingGenre = false }
            if let result = try? await SoundCloudAPI.shared.searchTracks(query: genre, limit: 15) {
                genreTracks = result.collection
            }
        }
    }
}
