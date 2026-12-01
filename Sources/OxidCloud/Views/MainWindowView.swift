import AppKit
import SwiftUI

public struct MainWindowView: View {
    @Environment(AppState.self) private var appState
    @State private var newPlaylistName = ""
    @State private var newPlaylistDesc = ""
    @State private var newCloudPlaylistName = ""
    @State private var newCloudPlaylistDesc = ""
    @State private var newCloudPlaylistIsPublic = true
    @State private var isCreatingCloudPlaylist = false

    public init() {}

    public var body: some View {
        @Bindable var state = appState
        let palette = OxidPalette.forTheme(appState.settings.selectedTheme)

        ZStack {
            // Optional Custom Wallpaper Backdrop
            if !appState.settings.customWallpaperPath.isEmpty,
               let nsImg = NSImage(contentsOfFile: appState.settings.customWallpaperPath) {
                Image(nsImage: nsImg)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .blur(radius: appState.settings.wallpaperBlur)
                    .opacity(appState.settings.wallpaperOpacity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                ZStack {
                    NavigationSplitView {
                        sidebar(palette: palette)
                            .navigationSplitViewColumnWidth(min: 205, ideal: 228, max: 265)
                    } detail: {
                        HStack(spacing: 0) {
                            NavigationStack(path: $state.navigationPath) {
                                destinationView(palette: palette)
                                    .navigationDestination(for: AppDetailRoute.self) { route in
                                        switch route {
                                        case .artist(let user):
                                            ArtistDetailView(user: user, palette: palette)
                                        case .playlist(let playlist):
                                            PlaylistDetailView(playlist: playlist, palette: palette)
                                        case .localPlaylist(let id):
                                            LocalPlaylistDetailView(playlistID: id, palette: palette)
                                        }
                                    }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            if state.showInspector {
                                InspectorDrawerView(palette: palette)
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            }
                        }
                    }
                    .background(palette.canvas)

                    // Immersive Oxid Stage Overlay (fills main workspace cleanly above PlayerDock)
                    if state.showStageOverlay {
                        NowPlayingStageView(palette: palette)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .zIndex(10)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Dedicated Bottom Player Bar (never overlaps sidebar, tracks, or inspector)
                PlayerDockView(palette: palette)
            }
            .background(palette.canvas)

            // Toast Notification HUD
            if let toast = state.activeToast {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: toast.icon)
                            .foregroundStyle(toast.isError ? .orange : palette.accent)
                        Text(toast.text)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.86))
                            .overlay(Capsule().stroke(toast.isError ? Color.orange.opacity(0.5) : palette.accent.opacity(0.45), lineWidth: 1))
                            .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                    )
                    .padding(.top, 18)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(30)
            }

            // ⌘K Command Palette Modal
            if state.showCommandPalette {
                ZStack {
                    Color.black.opacity(0.52)
                        .ignoresSafeArea()
                        .onTapGesture {
                            state.showCommandPalette = false
                        }

                    CommandPaletteView(palette: palette)
                        .padding(.bottom, 100)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(40)
            }
        }
        .preferredColorScheme(.dark)
        .tint(palette.accent)
        .sheet(isPresented: $state.showSignInSheet) {
            SignInSheetView(palette: palette)
                .environment(appState)
        }
        .sheet(isPresented: $state.showCreatePlaylistSheet) {
            createPlaylistSheet(palette: palette)
        }
        .sheet(isPresented: $state.showCreateCloudPlaylistSheet) {
            createCloudPlaylistSheet(palette: palette)
        }
        .sheet(item: $state.composeMessageTarget) { recipient in
            DirectMessageComposeSheet(recipient: recipient, palette: palette)
                .environment(appState)
        }
        .sheet(isPresented: $state.showEQSheet) {
            EqualizerFXView(palette: palette)
                .environment(appState)
        }
        .sheet(isPresented: $state.showImportPlaylistSheet) {
            PlaylistImportView(palette: palette)
                .environment(appState)
        }
        .task {
            await appState.bootstrap()
        }
    }

    // MARK: - Sidebar

    private func sidebar(palette: OxidPalette) -> some View {
        VStack(spacing: 0) {
            // Brand Header
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(palette.accentGradient)
                        .frame(width: 30, height: 30)
                        .shadow(color: palette.accent.opacity(0.45), radius: 8, y: 3)
                    Image(systemName: "waveform")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text("OxidCloud")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                    Text("Native Studio")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.textMuted)
                }

                Spacer()

                Button {
                    appState.showCommandPalette = true
                } label: {
                    Text("⌘K")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6).fill(palette.surfaceElevated))
                }
                .buttonStyle(.plain)
                .help("Open Command Palette (⌘K)")
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sidebarSection("EXPLORE", palette: palette) {
                        sidebarItem(.discover, title: "Discover", icon: "flame.fill", palette: palette)
                        sidebarItem(.wave, title: "Oxid Wave", icon: "water.waves", badge: appState.player.currentTrackSource.hasPrefix("Oxid Wave") ? "LIVE" : nil, palette: palette)
                        sidebarItem(.moments, title: "Moments", icon: "bolt.heart.fill", badge: "30S", palette: palette)
                        sidebarItem(.stream, title: "Stream", icon: "waveform.path.ecg", badge: appState.auth.isAuthenticated ? nil : "LOGIN", palette: palette)
                        sidebarItem(.search, title: "Search", icon: "magnifyingglass", palette: palette)
                        sidebarItem(.inbox, title: "Activity & Inbox", icon: "bell.badge.fill", palette: palette)
                    }

                    sidebarSection("LIBRARY", palette: palette) {
                        sidebarItem(.likes, title: "Liked Tracks", icon: "heart.fill", badge: appState.allLikedTracks.isEmpty ? nil : "\(appState.allLikedTracks.count)", palette: palette)
                        sidebarItem(.superlikes, title: "Superlikes", icon: "star.fill", badge: appState.library.superlikedTracks.isEmpty ? nil : "\(appState.library.superlikedTracks.count)", palette: palette)
                        sidebarItem(.offline, title: "Offline", icon: "arrow.down.circle.fill", badge: appState.offline.offlineTracks.isEmpty ? nil : "\(appState.offline.offlineTracks.count)", palette: palette)
                        sidebarItem(.playlists, title: "Playlists", icon: "music.note.list", palette: palette)
                        sidebarItem(.history, title: "History", icon: "clock.arrow.circlepath", palette: palette)
                        sidebarItem(.stats, title: "Oxid Recap", icon: "chart.bar.xaxis", palette: palette)
                        sidebarItem(.creatorStudio, title: "Creator Studio", icon: "square.and.arrow.up.circle.fill", palette: palette)
                    }

                    sidebarSection("LOCAL PLAYLISTS", palette: palette, trailingAction: {
                        appState.pendingTrackForNewPlaylist = nil
                        appState.showCreatePlaylistSheet = true
                    }) {
                        if appState.library.localPlaylists.isEmpty {
                            Text("Create a custom playlist")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.textMuted)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(appState.library.localPlaylists) { playlist in
                                sidebarItem(
                                    .localPlaylist(playlist.id),
                                    title: playlist.name,
                                    icon: "music.note",
                                    badge: "\(playlist.tracks.count)",
                                    palette: palette
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 14)
            }

            Divider().overlay(palette.border)

            // Account Footer
            accountFooter(palette: palette)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .background(palette.surface)
    }

    private func sidebarSection<Content: View>(
        _ title: String,
        palette: OxidPalette,
        trailingAction: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(palette.textMuted)
                Spacer()
                if let trailingAction {
                    Button(action: trailingAction) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("New Local Playlist")
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 2)

            content()
        }
    }

    private func sidebarItem(
        _ destination: SidebarDestination,
        title: String,
        icon: String,
        badge: String? = nil,
        palette: OxidPalette
    ) -> some View {
        let isSelected = appState.selectedDestination == destination && appState.navigationPath.isEmpty

        return Button {
            appState.selectedDestination = destination
            appState.navigationPath.removeAll()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accent : palette.textSecondary)
                    .frame(width: 18)

                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.textPrimary : palette.textSecondary)
                    .lineLimit(1)

                Spacer()

                if let badge {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(isSelected ? palette.accent : palette.textMuted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(isSelected ? palette.accent.opacity(0.16) : palette.surfaceElevated))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? palette.accent.opacity(0.14) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func accountFooter(palette: OxidPalette) -> some View {
        if let user = appState.auth.currentUser {
            HStack(spacing: 9) {
                Button {
                    appState.openArtist(user)
                } label: {
                    HStack(spacing: 9) {
                        ArtworkView(url: user.avatar(size: .large), cornerRadius: 15, fallbackIcon: "person.fill")
                            .frame(width: 30, height: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(user.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(1)
                            Text("Connected")
                                .font(.system(size: 10))
                                .foregroundStyle(Color(hex: "#10B981"))
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    Task {
                        await appState.auth.signOut()
                        appState.showToast(icon: "rectangle.portrait.and.arrow.right", text: "Signed out")
                    }
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textMuted)
                }
                .buttonStyle(.plain)
                .help("Sign Out")
            }
        } else {
            Button {
                appState.showSignInSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .foregroundStyle(palette.accent)
                    Text("Sign In to SoundCloud")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(palette.surfaceElevated)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.accent.opacity(0.25), lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Detail Destination Switch

    @ViewBuilder
    private func destinationView(palette: OxidPalette) -> some View {
        switch appState.selectedDestination {
        case .discover:
            DiscoverView(palette: palette)
        case .wave:
            WaveView(palette: palette)
        case .moments:
            MomentsView(palette: palette)
        case .stream:
            StreamView(palette: palette)
        case .search:
            SearchView(palette: palette)
        case .inbox:
            ActivityInboxView(palette: palette)
        case .likes:
            LikesView(palette: palette)
        case .superlikes:
            SuperlikesView(palette: palette)
        case .offline:
            OfflineView(palette: palette)
        case .playlists:
            PlaylistsView(palette: palette)
        case .history:
            HistoryView(palette: palette)
        case .stats:
            StatsView(palette: palette)
        case .creatorStudio:
            CreatorStudioView(palette: palette)
        case .localPlaylist(let id):
            LocalPlaylistDetailView(playlistID: id, palette: palette)
        }
    }

    // MARK: - Create Playlist Sheet

    private func createPlaylistSheet(palette: OxidPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Local Oxid Playlist")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(palette.textPrimary)

            TextField("Playlist name…", text: $newPlaylistName)
                .textFieldStyle(.roundedBorder)

            TextField("Description (optional)…", text: $newPlaylistDesc)
                .textFieldStyle(.roundedBorder)

            HStack {
                Spacer()
                Button("Cancel") {
                    newPlaylistName = ""
                    newPlaylistDesc = ""
                    appState.showCreatePlaylistSheet = false
                }
                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                Button("Create") {
                    let initial = appState.pendingTrackForNewPlaylist.map { [$0] } ?? []
                    let created = appState.library.createPlaylist(name: newPlaylistName, description: newPlaylistDesc, initialTracks: initial)
                    newPlaylistName = ""
                    newPlaylistDesc = ""
                    appState.pendingTrackForNewPlaylist = nil
                    appState.showCreatePlaylistSheet = false
                    appState.openLocalPlaylist(created.id)
                    appState.showToast(icon: "music.note.list", text: "Created \"\(created.name)\"")
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(palette.surface)
    }

    private func createCloudPlaylistSheet(palette: OxidPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "icloud.and.arrow.up")
                    .foregroundStyle(palette.accent)
                Text("New SoundCloud Playlist")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
            }

            TextField("Playlist title…", text: $newCloudPlaylistName)
                .textFieldStyle(.roundedBorder)

            TextField("Description (optional)…", text: $newCloudPlaylistDesc)
                .textFieldStyle(.roundedBorder)

            Toggle("Public Playlist", isOn: $newCloudPlaylistIsPublic)
                .toggleStyle(.switch)
                .tint(palette.accent)

            HStack {
                Spacer()
                Button("Cancel") {
                    newCloudPlaylistName = ""
                    newCloudPlaylistDesc = ""
                    appState.showCreateCloudPlaylistSheet = false
                }
                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                Button {
                    isCreatingCloudPlaylist = true
                    let trackIDs = appState.pendingTrackForNewPlaylist.map { [$0.id] } ?? []
                    let name = newCloudPlaylistName
                    let desc = newCloudPlaylistDesc
                    let pub = newCloudPlaylistIsPublic
                    Task {
                        defer { isCreatingCloudPlaylist = false }
                        do {
                            let created = try await appState.auth.createCloudPlaylist(
                                title: name,
                                description: desc,
                                isPublic: pub,
                                trackIDs: trackIDs
                            )
                            newCloudPlaylistName = ""
                            newCloudPlaylistDesc = ""
                            appState.pendingTrackForNewPlaylist = nil
                            appState.showCreateCloudPlaylistSheet = false
                            appState.openPlaylist(created)
                            appState.showToast(icon: "icloud.and.arrow.up", text: "Created SoundCloud playlist \"\(created.title)\"")
                        } catch {
                            appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
                        }
                    }
                } label: {
                    if isCreatingCloudPlaylist { ProgressView().controlSize(.small) } else { Text("Create on SoundCloud") }
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(newCloudPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCreatingCloudPlaylist)
            }
        }
        .padding(22)
        .frame(width: 400)
        .background(palette.surface)
    }
}
