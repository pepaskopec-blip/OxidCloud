import Foundation
import SwiftUI

public enum AppDetailRoute: Hashable, Sendable {
    case artist(SCUser)
    case playlist(SCPlaylist)
    case localPlaylist(UUID)
}

public struct ToastMessage: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let icon: String
    public let text: String
    public let isError: Bool
}

@MainActor
@Observable
public final class AppState {
    public let settings: SettingsStore
    public let library: LocalLibraryStore
    public let auth: AuthService
    public let offline: OfflineDownloadService
    public let voice: VoiceAssistantService
    public let player: AudioPlayerEngine

    // Navigation & UI state
    public var selectedDestination: SidebarDestination = .discover
    public var navigationPath: [AppDetailRoute] = []
    public var showInspector = false
    public var inspectorTab: InspectorTab = .queue
    public var showStageOverlay = false
    public var showCommandPalette = false
    public var showSignInSheet = false
    public var showCreatePlaylistSheet = false
    public var showCreateCloudPlaylistSheet = false
    public var showImportPlaylistSheet = false
    public var showEQSheet = false
    public var showVoicePopover = false
    public var composeMessageTarget: SCUser?
    public var pendingTrackForNewPlaylist: SCTrack?
    public var globalSearchQuery = ""
    public var activeToast: ToastMessage?

    // Cached Discover state
    public var discoverSelections: [SCSelection] = []
    public var featuredTracks: [SCTrack] = []
    public var isLoadingDiscover = false
    public var discoverError: String?

    // Oxid Wave active state
    public var waveVibe: WaveVibe = .nightDrive
    public var waveGenre: String = "All"
    public var waveFreshOnly: Bool = false
    public var waveDiscovery: WaveDiscoveryMode = .balanced
    public var isGeneratingWave = false

    private var toastTask: Task<Void, Never>?

    public init() {
        let settings = SettingsStore()
        let library = LocalLibraryStore()
        let auth = AuthService()
        let offline = OfflineDownloadService()
        let voice = VoiceAssistantService()
        let player = AudioPlayerEngine(settings: settings, library: library, offline: offline)
        self.settings = settings
        self.library = library
        self.auth = auth
        self.offline = offline
        self.voice = voice
        self.player = player
    }

    public func bootstrap() async {
        await DiagnosticsLogger.shared.log("OxidCloud launched", category: "APP")
        async let sessionRestore: () = auth.restoreSessionIfAvailable()
        async let discoverLoad: () = loadDiscoverIfNeeded()
        _ = await (sessionRestore, discoverLoad)
    }

    public func loadDiscoverIfNeeded(force: Bool = false) async {
        if !force && !discoverSelections.isEmpty { return }
        isLoadingDiscover = true
        discoverError = nil
        do {
            let selections = try await SoundCloudAPI.shared.fetchMixedSelections(limit: 12)
            self.discoverSelections = selections.filter { !$0.playlists.isEmpty }

            // Hydrate featured tracks cleanly without letting a single playlist failure fail Discover
            let candidatePlaylist = self.discoverSelections
                .first(where: { $0.title.localizedCaseInsensitiveContains("Trending") })?.playlists.first
                ?? self.discoverSelections.first?.playlists.first

            if let candidatePlaylist,
               let (_, tracks) = try? await SoundCloudAPI.shared.fetchFullPlaylist(candidatePlaylist),
               !tracks.isEmpty {
                self.featuredTracks = Array(tracks.prefix(16))
            } else if let search = try? await SoundCloudAPI.shared.searchTracks(query: "electronic", limit: 16) {
                self.featuredTracks = search.collection
            }
        } catch {
            // Fallback to trending search if mixed-selections fails
            if let search = try? await SoundCloudAPI.shared.searchTracks(query: "electronic", limit: 16),
               !search.collection.isEmpty {
                self.featuredTracks = search.collection
            } else {
                self.discoverError = error.localizedDescription
            }
            await DiagnosticsLogger.shared.log("Discover load issue: \(error.localizedDescription)", category: "API", level: "ERROR")
        }
        isLoadingDiscover = false
    }

    // MARK: - Unified Likes & Superlikes (3× Weight in Oxid Wave)

    public func isTrackLiked(_ trackID: Int) -> Bool {
        library.isLiked(trackID) || auth.remoteLikedTrackIDs.contains(trackID)
    }

    public func isTrackSuperliked(_ trackID: Int) -> Bool {
        library.isSuperliked(trackID)
    }

    public func isTrackReposted(_ trackID: Int) -> Bool {
        auth.remoteRepostedTrackIDs.contains(trackID)
    }

    public func toggleRepost(for track: SCTrack) {
        guard auth.isAuthenticated else {
            showToast(icon: "person.crop.circle.badge.exclamationmark", text: "Sign in to SoundCloud to repost tracks", isError: true)
            showSignInSheet = true
            return
        }
        let nextState = !auth.remoteRepostedTrackIDs.contains(track.id)
        Task { await auth.syncRepost(track: track, reposted: nextState) }
        showToast(
            icon: "arrow.2.squarepath",
            text: nextState ? "Reposted \"\(track.title)\"" : "Removed repost"
        )
    }

    public func isFollowingUser(_ userID: Int) -> Bool {
        auth.remoteFollowingUserIDs.contains(userID)
    }

    public func toggleFollow(for user: SCUser) {
        guard auth.isAuthenticated else {
            showToast(icon: "person.crop.circle.badge.exclamationmark", text: "Sign in to SoundCloud to follow artists", isError: true)
            showSignInSheet = true
            return
        }
        let nextState = !auth.remoteFollowingUserIDs.contains(user.id)
        Task { await auth.syncFollow(userID: user.id, followed: nextState) }
        showToast(
            icon: nextState ? "person.badge.plus" : "person.badge.minus",
            text: nextState ? "Following \(user.displayName)" : "Unfollowed \(user.displayName)"
        )
    }

    public func isPlaylistLiked(_ playlist: SCPlaylist) -> Bool {
        guard let pid = playlist.id.intValue else { return false }
        return auth.remoteLikedPlaylistIDs.contains(pid)
    }

    public func togglePlaylistLike(_ playlist: SCPlaylist) {
        guard auth.isAuthenticated else {
            showToast(icon: "person.crop.circle.badge.exclamationmark", text: "Sign in to SoundCloud to like playlists", isError: true)
            showSignInSheet = true
            return
        }
        guard playlist.id.intValue != nil else { return }
        let next = !isPlaylistLiked(playlist)
        Task { await auth.syncPlaylistLike(playlist: playlist, liked: next) }
        showToast(icon: next ? "heart.fill" : "heart.slash", text: next ? "Liked playlist \"\(playlist.title)\"" : "Removed playlist like")
    }

    // MARK: - Official SoundCloud Stations (Track & Artist)

    public func startTrackStation(for track: SCTrack) {
        showToast(icon: "radio.fill", text: "Tuning Official Station for \"\(track.title)\"…")
        Task {
            do {
                let (station, tracks) = try await SoundCloudAPI.shared.fetchTrackStation(trackID: track.id)
                guard !tracks.isEmpty else {
                    showToast(icon: "exclamationmark.circle", text: "No station tracks returned", isError: true)
                    return
                }
                let saved = SavedStation(
                    id: "soundcloud:system-playlists:track-stations:\(track.id)",
                    title: station.title,
                    subtitle: "Track Station · \(track.user.displayName)",
                    artworkURL: track.artworkURL ?? track.user.avatarURL,
                    kind: "track",
                    seedID: track.id
                )
                library.saveStation(saved)
                player.playCollection(tracks, source: "Station · \(track.title)")
                showToast(icon: "radio.fill", text: "Started Station (\(tracks.count) tracks)")
            } catch {
                showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }

    public func startArtistStation(for user: SCUser) {
        showToast(icon: "radio.fill", text: "Tuning Artist Station for \(user.displayName)…")
        Task {
            do {
                let (station, tracks) = try await SoundCloudAPI.shared.fetchArtistStation(userID: user.id)
                guard !tracks.isEmpty else {
                    showToast(icon: "exclamationmark.circle", text: "No station tracks returned", isError: true)
                    return
                }
                let saved = SavedStation(
                    id: "soundcloud:system-playlists:artist-stations:\(user.id)",
                    title: station.title.isEmpty ? "\(user.displayName) Station" : station.title,
                    subtitle: "Artist Station",
                    artworkURL: user.avatarURL,
                    kind: "artist",
                    seedID: user.id
                )
                library.saveStation(saved)
                player.playCollection(tracks, source: "Station · \(user.displayName)")
                showToast(icon: "radio.fill", text: "Started \(user.displayName) Station (\(tracks.count) tracks)")
            } catch {
                showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }

    public func playSavedStation(_ saved: SavedStation) {
        showToast(icon: "radio.fill", text: "Loading \(saved.title)…")
        Task {
            do {
                let (_, tracks) = try await SoundCloudAPI.shared.fetchStation(urn: saved.id)
                guard !tracks.isEmpty else { return }
                player.playCollection(tracks, source: "Station · \(saved.title)")
            } catch {
                showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }

    public func toggleLike(for track: SCTrack) {
        let nowLiked = library.toggleLike(track)
        if auth.isAuthenticated {
            Task { await auth.syncLike(track: track, liked: nowLiked) }
        }
        showToast(
            icon: nowLiked ? "heart.fill" : "heart.slash",
            text: nowLiked ? "Liked \"\(track.title)\"" : "Removed from Likes"
        )
    }

    public func toggleSuperlike(for track: SCTrack) {
        let nowSuper = library.toggleSuperlike(track)
        if nowSuper && auth.isAuthenticated {
            Task { await auth.syncLike(track: track, liked: true) }
        }
        showToast(
            icon: nowSuper ? "star.fill" : "star.slash",
            text: nowSuper ? "Superliked \"\(track.title)\" (3× Wave weight)" : "Removed Superlike"
        )
    }

    public var allLikedTracks: [SCTrack] {
        var seen = Set<Int>()
        var combined: [SCTrack] = []
        for t in library.likedTracks where seen.insert(t.id).inserted { combined.append(t) }
        for t in auth.remoteLikedTracks where seen.insert(t.id).inserted { combined.append(t) }
        return combined
    }

    // MARK: - Offline Downloads

    public func downloadTrackOffline(_ track: SCTrack) {
        if offline.isDownloaded(track.id) {
            showToast(icon: "checkmark.circle.fill", text: "\"\(track.title)\" is already saved offline")
            return
        }
        showToast(icon: "arrow.down.circle", text: "Downloading \"\(track.title)\" for offline…")
        Task {
            do {
                _ = try await offline.downloadTrack(track, quality: settings.audioQuality)
                showToast(icon: "checkmark.circle.fill", text: "Saved \"\(track.title)\" offline")
            } catch {
                showToast(icon: "exclamationmark.triangle.fill", text: error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Oxid Wave Smart Personalized Stream

    public func startOxidWave() async {
        guard !isGeneratingWave else { return }
        isGeneratingWave = true
        defer { isGeneratingWave = false }

        var candidatePool: [SCTrack] = []

        // 1. Seed heavily from Superlikes (3× weight!) and Likes when not in Pure Discovery
        if waveDiscovery != .discovery {
            var weightedSeeds: [SCTrack] = []
            for track in library.superlikedTracks.prefix(6) {
                weightedSeeds.append(contentsOf: [track, track, track]) // 3× weight
            }
            for track in allLikedTracks.prefix(6) {
                weightedSeeds.append(track)
            }
            let pickedSeeds = Array(weightedSeeds.shuffled().prefix(3))
            for seed in pickedSeeds {
                if let related = try? await SoundCloudAPI.shared.fetchRelatedTracks(trackID: seed.id, limit: 10) {
                    candidatePool.append(contentsOf: related)
                }
                if waveDiscovery == .familiar {
                    candidatePool.append(seed)
                }
            }
        }

        // 2. Blend with chosen Vibe + Genre search
        let genreTerm = waveGenre == "All" ? "" : waveGenre
        let vibeHint = waveVibe.searchHints.randomElement() ?? waveVibe.rawValue
        let query = [genreTerm, vibeHint, waveFreshOnly ? "2026" : ""].filter { !$0.isEmpty }.joined(separator: " ")

        if let searchRes = try? await SoundCloudAPI.shared.searchTracks(query: query, limit: 25) {
            candidatePool.append(contentsOf: searchRes.collection)
        }

        // Deduplicate & optionally filter snipped previews
        var seen = Set<Int>()
        var deduped = candidatePool.filter { t in
            guard seen.insert(t.id).inserted else { return false }
            if settings.skipSnippedPreviews && t.isPreviewOnly { return false }
            return true
        }
        deduped.shuffle()

        if deduped.isEmpty {
            deduped = featuredTracks.shuffled()
        }

        guard !deduped.isEmpty else {
            showToast(icon: "exclamationmark.triangle", text: "Could not build Wave right now", isError: true)
            return
        }

        let label = "Oxid Wave · \(waveVibe.rawValue)" + (waveGenre == "All" ? "" : " · \(waveGenre)")
        player.playCollection(deduped, source: label)
        showToast(icon: "water.waves", text: "Started \(label) (\(deduped.count) tracks)")
    }

    // MARK: - Oxid Voice Command Parser

    public func executeVoiceCommand(_ raw: String, speakReply: Bool = true) {
        let cmd = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = cmd.lowercased()
        guard !lower.isEmpty else { return }

        func respond(_ text: String) {
            if speakReply {
                voice.speak(text)
            } else {
                voice.setResponse(text)
            }
            showToast(icon: "waveform.circle.fill", text: text)
        }

        if lower.hasPrefix("play ") || lower.hasPrefix("pust ") || lower.hasPrefix("pusť ") {
            let query = cmd.components(separatedBy: " ").dropFirst().joined(separator: " ")
            respond("Searching SoundCloud for \(query)")
            Task {
                if let res = try? await SoundCloudAPI.shared.searchTracks(query: query, limit: 10),
                   let first = res.collection.first {
                    player.play(track: first, contextQueue: res.collection, source: "Oxid Voice")
                    voice.setResponse("Playing \(first.title) by \(first.user.displayName)")
                } else {
                    respond("Couldn't find \(query) on SoundCloud")
                }
            }
        } else if lower.contains("next") || lower.contains("skip track") || lower.contains("další") {
            player.nextTrack()
            respond("Skipped to next track")
        } else if lower.contains("previous") || lower.contains("back track") || lower.contains("předchozí") {
            player.previousTrack()
            respond("Playing previous track")
        } else if lower.contains("pause") || lower.contains("stop") || lower.contains("pauza") {
            player.pause()
            respond("Paused")
        } else if lower.contains("resume") || lower == "play" || lower.contains("pokračuj") {
            if !player.isPlaying { player.togglePlayPause() }
            respond("Resuming playback")
        } else if lower.contains("louder") || lower.contains("volume up") || lower.contains("nahlas") {
            player.volume = min(1.0, player.volume + 0.15)
            respond("Volume \(Int(player.volume * 100)) percent")
        } else if lower.contains("quieter") || lower.contains("softer") || lower.contains("volume down") || lower.contains("potichu") {
            player.volume = max(0.05, player.volume - 0.15)
            respond("Volume \(Int(player.volume * 100)) percent")
        } else if lower.contains("mute") {
            player.isMuted.toggle()
            respond(player.isMuted ? "Muted" : "Unmuted")
        } else if lower.contains("superlike") || lower.contains("super like") {
            if let t = player.currentTrack {
                toggleSuperlike(for: t)
                respond("Superliked \(t.title)")
            }
        } else if lower.contains("like") {
            if let t = player.currentTrack {
                toggleLike(for: t)
                respond("Toggled like on \(t.title)")
            }
        } else if lower.contains("slowed") {
            settings.dsp.isNightcoreEnabled = false
            settings.dsp.isSlowedReverbEnabled.toggle()
            player.notifyDSPSettingsChanged()
            respond(settings.dsp.isSlowedReverbEnabled ? "Slowed and reverb enabled" : "Slowed and reverb disabled")
        } else if lower.contains("nightcore") {
            settings.dsp.isSlowedReverbEnabled = false
            settings.dsp.isNightcoreEnabled.toggle()
            player.notifyDSPSettingsChanged()
            respond(settings.dsp.isNightcoreEnabled ? "Nightcore enabled" : "Nightcore disabled")
        } else if lower.contains("8d") || lower.contains("spatial") {
            settings.dsp.is8DSpatialEnabled.toggle()
            player.notifyDSPSettingsChanged()
            respond(settings.dsp.is8DSpatialEnabled ? "8D spatial audio enabled" : "8D spatial audio disabled")
        } else if lower.contains("normal") || lower.contains("reset") {
            settings.dsp = AudioDSPSettings()
            player.playbackRate = 1.0
            player.notifyDSPSettingsChanged()
            respond("Audio effects reset to normal")
        } else if lower.contains("wave") || lower.contains("vlna") {
            selectedDestination = .wave
            navigationPath.removeAll()
            respond("Starting Oxid Wave")
            Task { await startOxidWave() }
        } else if lower.contains("moments") || lower.contains("momenty") {
            selectedDestination = .moments
            navigationPath.removeAll()
            respond("Opening Moments feed")
        } else if lower.contains("lyrics") || lower.contains("text") {
            inspectorTab = .lyrics
            showInspector = true
            respond("Showing synced lyrics")
        } else if lower.contains("skip") || lower.contains("forward") {
            let secs = extractNumber(from: lower) ?? 30
            player.seekRelative(secs)
            respond("Skipped ahead \(Int(secs)) seconds")
        } else if lower.contains("rewind") || lower.contains("back") {
            let secs = extractNumber(from: lower) ?? 15
            player.seekRelative(-secs)
            respond("Rewound \(Int(secs)) seconds")
        } else {
            // Default: search and play
            respond("Searching for \(cmd)")
            Task {
                if let res = try? await SoundCloudAPI.shared.searchTracks(query: cmd, limit: 10),
                   let first = res.collection.first {
                    player.play(track: first, contextQueue: res.collection, source: "Oxid Voice")
                }
            }
        }
    }

    private func extractNumber(from text: String) -> TimeInterval? {
        if text.contains("minute") { return 60 }
        let digits = text.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
        return Double(digits)
    }

    // MARK: - Navigation Helpers

    public func openArtist(_ user: SCUser) {
        showStageOverlay = false
        navigationPath.append(.artist(user))
    }

    public func openPlaylist(_ playlist: SCPlaylist) {
        showStageOverlay = false
        navigationPath.append(.playlist(playlist))
    }

    public func openLocalPlaylist(_ id: UUID) {
        showStageOverlay = false
        selectedDestination = .localPlaylist(id)
        navigationPath.removeAll()
    }

    public func resolveAndOpenSoundCloudURL(_ rawURL: String) async {
        showToast(icon: "link", text: "Resolving SoundCloud link…")
        do {
            let resource = try await SoundCloudAPI.shared.resolveURL(rawURL)
            switch resource {
            case .track(let track):
                player.play(track: track, source: "Direct Link")
                showToast(icon: "play.fill", text: "Playing \"\(track.title)\"")
            case .playlist(let playlist):
                openPlaylist(playlist)
                showToast(icon: "music.note.list", text: "Opened \"\(playlist.title)\"")
            case .user(let user):
                openArtist(user)
                showToast(icon: "person.fill", text: "Opened \(user.displayName)")
            }
        } catch {
            showToast(icon: "exclamationmark.triangle.fill", text: error.localizedDescription, isError: true)
        }
    }

    public func addCueAtCurrentPosition(label: String? = nil) {
        guard let track = player.currentTrack else { return }
        let cue = library.addCuePoint(trackID: track.id, timestamp: player.currentTime, label: label)
        showToast(icon: "bookmark.fill", text: "Pinned \(cue.label) at \(formatTimeInterval(cue.timestamp))")
    }

    public func showToast(icon: String, text: String, isError: Bool = false) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            activeToast = ToastMessage(icon: icon, text: text, isError: isError)
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                activeToast = nil
            }
        }
    }
}
