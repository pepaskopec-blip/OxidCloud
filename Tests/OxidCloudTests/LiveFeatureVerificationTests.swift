import Foundation
import Testing
@testable import OxidCloud

/// Real end-to-end live verification tests exercising SoundCloud API v2, Stations, Social Profiles,
/// Search Filters, Waveforms, Threaded Comments, LRCLIB Synced Lyrics, HLS fMP4 Offline Download,
/// CoreAudio 10-band EQ & FX DSP Engine, Voice commands, and Diagnostics token redaction.
@Suite("OxidCloud Live End-to-End Verification", .serialized)
struct LiveFeatureVerificationTests {

    @Test("1. Client ID discovery, Discover mixed-selections, and Playlist hydration")
    func testDiscoverAndPlaylistHydration() async throws {
        let clientID = try await SoundCloudAPI.shared.discoverClientID()
        #expect(clientID.count >= 20)

        let selections = try await SoundCloudAPI.shared.fetchMixedSelections(limit: 8)
        #expect(!selections.isEmpty)

        let playlist = selections.flatMap(\.playlists).first
        let unwrapped = try #require(playlist, "Expected at least one playlist in mixed-selections")
        let (_, tracks) = try await SoundCloudAPI.shared.fetchFullPlaylist(unwrapped)
        #expect(!tracks.isEmpty)
        #expect(!tracks[0].title.isEmpty)
    }

    @Test("2. Search (Tracks, Users, Playlists) + Advanced Search Filters")
    func testSearchAndFilters() async throws {
        let tracks = try await SoundCloudAPI.shared.searchTracks(query: "electronic", limit: 5)
        #expect(!tracks.collection.isEmpty)

        let users = try await SoundCloudAPI.shared.searchUsers(query: "fredagain", limit: 3)
        #expect(!users.collection.isEmpty)

        let playlists = try await SoundCloudAPI.shared.searchPlaylists(query: "lofi", limit: 3)
        #expect(!playlists.collection.isEmpty)

        var filters = SearchTrackFilters()
        filters.duration = .long
        filters.createdAt = .lastMonth
        let filtered = try await SoundCloudAPI.shared.searchTracks(query: "techno", filters: filters, limit: 5)
        #expect(!filtered.collection.isEmpty)
        // Long filter means tracks >= ~10 minutes (600s)
        #expect(filtered.collection.contains(where: { $0.durationSeconds >= 500 }))
    }

    @Test("3. URL Resolver, Stream URL, 1800-Sample Waveform, Threaded Comments, and Related Radio")
    func testTrackPipeline() async throws {
        let resolved = try await SoundCloudAPI.shared.resolveURL("https://soundcloud.com/fredagain")
        guard case .user(let artist) = resolved else {
            Issue.record("Expected resolved resource to be a user")
            return
        }
        #expect(artist.id > 0)

        let search = try await SoundCloudAPI.shared.searchTracks(query: "ambient", limit: 5)
        let track = try #require(search.collection.first(where: { !$0.isPreviewOnly && $0.waveformURL != nil }) ?? search.collection.first)

        let streamURL = try await SoundCloudAPI.shared.resolveStreamURL(for: track, quality: .high)
        #expect(streamURL.scheme == "https")

        if let waveURL = track.waveformURL {
            let waveform = try await SoundCloudAPI.shared.fetchWaveform(urlString: waveURL)
            #expect(waveform.samples.count >= 100)
            #expect(waveform.normalizedBars(count: 80).count == 80)
        }

        let related = try await SoundCloudAPI.shared.fetchRelatedTracks(trackID: track.id, limit: 8)
        #expect(!related.isEmpty)

        _ = try await SoundCloudAPI.shared.fetchComments(trackID: track.id, limit: 10)
    }

    @Test("4. Official SoundCloud Track Station & Artist Station")
    func testOfficialStations() async throws {
        let search = try await SoundCloudAPI.shared.searchTracks(query: "lofi", limit: 3)
        let track = try #require(search.collection.first)

        let (trackStation, stationTracks) = try await SoundCloudAPI.shared.fetchTrackStation(trackID: track.id)
        #expect(!trackStation.title.isEmpty)
        #expect(stationTracks.count >= 5)

        let (_, artistStationTracks) = try await SoundCloudAPI.shared.fetchArtistStation(userID: track.user.id)
        #expect(!artistStationTracks.isEmpty)
    }

    @Test("5. Full Social Artist Profile (Popular, Latest, Likes, Reposts, Playlists, Followers, Followings)")
    func testSocialArtistProfileEndpoints() async throws {
        let users = try await SoundCloudAPI.shared.searchUsers(query: "fredagain", limit: 1)
        let artist = try #require(users.collection.first)

        async let fullUser = SoundCloudAPI.shared.fetchUser(id: artist.id)
        async let popular = SoundCloudAPI.shared.fetchUserPopularTracks(userID: artist.id, limit: 5)
        async let latest = SoundCloudAPI.shared.fetchUserTracks(userID: artist.id, limit: 5)
        async let likes = SoundCloudAPI.shared.fetchUserPublicLikes(userID: artist.id, limit: 5)
        async let reposts = SoundCloudAPI.shared.fetchUserReposts(userID: artist.id, limit: 5)
        async let playlists = SoundCloudAPI.shared.fetchUserPlaylists(userID: artist.id, limit: 5)
        async let followers = SoundCloudAPI.shared.fetchUserFollowers(userID: artist.id, limit: 5)
        async let followings = SoundCloudAPI.shared.fetchUserFollowings(userID: artist.id, limit: 5)

        let u = try await fullUser
        let pop = try await popular
        let lat = try await latest
        let lk = try await likes
        let rep = try await reposts
        let pls = try await playlists
        let flw = try await followers
        let flg = try await followings

        #expect(u.id == artist.id)
        #expect(!pop.isEmpty || !lat.isEmpty)
        #expect(!flw.isEmpty)
        // These endpoints must decode cleanly without throwing
        _ = (lk, rep, pls, flg)
    }

    @Test("6. Synced Lyrics (LRCLIB live lookup & search)")
    func testLRCLibSyncedLyrics() async {
        let results = await LyricsService.shared.searchLyrics(query: "Daft Punk Around the World", forTrackID: 1)
        #expect(!results.isEmpty)
        #expect(results.contains(where: { $0.isSynced && !$0.lines.isEmpty }))
    }

    @MainActor
    @Test("7. Real HLS fMP4 Download + CoreAudio 10-Band EQ / Slowed+Reverb / 8D DSP Engine")
    func testHLSDownloadAndCoreAudioDSP() async throws {
        let search = try await SoundCloudAPI.shared.searchTracks(query: "lofi beat", limit: 8)
        // Pick a reasonably short non-preview track for fast download test
        let track = try #require(
            search.collection.first(where: { !$0.isPreviewOnly && $0.durationSeconds >= 20 && $0.durationSeconds <= 260 })
            ?? search.collection.first
        )

        let downloader = OfflineDownloadService()
        let localURL = try await downloader.ensureLocalAudioFileForDSP(track: track, quality: .balanced)
        #expect(FileManager.default.fileExists(atPath: localURL.path))

        let dspEngine = CoreAudioDSPEngine()
        var dsp = AudioDSPSettings()
        dsp.isEQEnabled = true
        dsp.bandGains = [4, 3, 1, 0, 0, 1, 2, 3, 2, 1]
        dsp.bassBoostDB = 5
        dsp.reverbMix = 30
        dsp.is8DSpatialEnabled = true
        dsp.isSlowedReverbEnabled = true
        dspEngine.applyDSP(dsp)
        dspEngine.setVolume(0.0) // Keep test silent!

        try dspEngine.load(fileURL: localURL, startAt: 2.0, autoPlay: false)
        #expect(dspEngine.isLoaded)
        #expect(dspEngine.duration > 10.0)
        dspEngine.seek(to: 8.0)
        #expect(abs(dspEngine.currentTime - 8.0) < 0.5)
        dspEngine.stop()
    }

    @MainActor
    @Test("8. Queue Attribution, A-B Loop, Voice Command Parser, and Token Redaction Logger")
    func testPlayerStateVoiceAndLogger() async {
        let state = AppState()
        let dummyUser = SCUser(
            id: 10, username: "Tester", fullName: nil, avatarURL: nil, permalinkURL: "https://soundcloud.com/tester",
            permalink: "tester", city: nil, countryCode: nil, description: nil,
            followersCount: 100, followingsCount: 10, trackCount: 5, playlistCount: 1,
            likesCount: 2, verified: false, visuals: nil
        )
        let t1 = SCTrack(
            id: 101, title: "Alpha", duration: 180_000, fullDuration: 180_000,
            artworkURL: nil, waveformURL: nil, permalinkURL: "https://soundcloud.com/tester/alpha",
            genre: "Electronic", tagList: nil, description: nil, createdAt: nil,
            playbackCount: 500, likesCount: 20, repostsCount: 2, commentCount: 0,
            streamable: true, downloadable: false, policy: "ALLOW", monetizationModel: nil,
            trackAuthorization: nil, media: nil, user: dummyUser
        )
        let t2 = SCTrack(
            id: 102, title: "Beta", duration: 200_000, fullDuration: 200_000,
            artworkURL: nil, waveformURL: nil, permalinkURL: "https://soundcloud.com/tester/beta",
            genre: "Techno", tagList: nil, description: nil, createdAt: nil,
            playbackCount: 800, likesCount: 40, repostsCount: 5, commentCount: 1,
            streamable: true, downloadable: false, policy: "ALLOW", monetizationModel: nil,
            trackAuthorization: nil, media: nil, user: dummyUser
        )

        state.player.addToQueue(t1, source: "Oxid Wave · Night Drive")
        state.player.playNext(t2, source: "Added Manually")
        #expect(state.player.queue.count == 2)
        #expect(state.player.queue[0].track.id == 102)
        #expect(state.player.queue[0].source == "Added Manually")
        #expect(state.player.queue[1].source == "Oxid Wave · Night Drive")

        // Test Voice commands without speaking aloud
        state.executeVoiceCommand("slowed", speakReply: false)
        #expect(state.settings.dsp.isSlowedReverbEnabled)
        state.executeVoiceCommand("8d", speakReply: false)
        #expect(state.settings.dsp.is8DSpatialEnabled)
        state.executeVoiceCommand("normal", speakReply: false)
        #expect(!state.settings.dsp.requiresDSPGraph)

        // Test DiagnosticsLogger redaction
        await DiagnosticsLogger.shared.log("Auth test OAuth secret12345 oauth_token=tok999 Signature=sigABC", category: "TEST")
        let recent = await DiagnosticsLogger.shared.readRecentLogs(maxBytes: 4096)
        #expect(!recent.contains("secret12345"))
        #expect(!recent.contains("tok999"))
        #expect(!recent.contains("sigABC"))
        #expect(recent.contains("[REDACTED]"))
    }
}
