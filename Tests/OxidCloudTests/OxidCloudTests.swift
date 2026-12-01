import Foundation
import Testing
@testable import OxidCloud

@Suite("OxidCloud Models & Library")
struct OxidCloudTests {

    @Test("Decodes regular Int playlist and String system-playlist IDs")
    func testFlexiblePlaylistDecoding() throws {
        let regularJSON = """
        {
            "id": 1988906940,
            "kind": "playlist",
            "title": "Buzzing Electronic",
            "artwork_url": "https://i1.sndcdn.com/artworks-abc-large.jpg",
            "track_count": 20,
            "tracks": [{"id": 101}, {"id": 102}]
        }
        """.data(using: .utf8)!

        let systemJSON = """
        {
            "id": "soundcloud:system-playlists:trending-by-genre:trap",
            "kind": "system-playlist",
            "title": "Trap",
            "calculated_artwork_url": "https://i1.sndcdn.com/artworks-xyz-large.jpg",
            "tracks": [{"id": 555}]
        }
        """.data(using: .utf8)!

        let decoder = JSONDecoder()
        let regular = try decoder.decode(SCPlaylist.self, from: regularJSON)
        let system = try decoder.decode(SCPlaylist.self, from: systemJSON)

        #expect(regular.id == .int(1988906940))
        #expect(!regular.isSystemPlaylist)
        #expect(regular.artwork(size: .t500)?.absoluteString == "https://i1.sndcdn.com/artworks-abc-t500x500.jpg")
        #expect(regular.tracks?.count == 2)

        #expect(system.id == .string("soundcloud:system-playlists:trending-by-genre:trap"))
        #expect(system.isSystemPlaylist)
        #expect(system.artwork(size: .t500)?.absoluteString == "https://i1.sndcdn.com/artworks-xyz-t500x500.jpg")
    }

    @Test("Normalizes 1800-sample SoundCloud waveforms accurately")
    func testWaveformNormalization() {
        let samples = (0..<1800).map { $0 % 140 }
        let waveform = SCWaveform(width: 1800, height: 140, samples: samples)
        let bars = waveform.normalizedBars(count: 60)

        #expect(bars.count == 60)
        #expect(bars.allSatisfy { $0 >= 0.06 && $0 <= 1.0 })
    }

    @Test("Parses quoted and unquoted SoundCloud tag lists")
    func testTagParsing() {
        let user = SCUser(
            id: 1, username: "OxidArtist", fullName: nil, avatarURL: nil, permalinkURL: nil,
            permalink: nil, city: "Prague", countryCode: "CZ", description: nil,
            followersCount: 1200, followingsCount: 50, trackCount: 10, playlistCount: 2,
            likesCount: 40, verified: true, visuals: nil
        )
        let track = SCTrack(
            id: 42, title: "Copper Pulse", duration: 195_000, fullDuration: 195_000,
            artworkURL: nil, waveformURL: nil, permalinkURL: nil, genre: "Electronic",
            tagList: "techno \"deep house\" ambient \"liquid dnb\"", description: nil,
            createdAt: nil, playbackCount: 12500, likesCount: 400, repostsCount: 22,
            commentCount: 5, streamable: true, downloadable: false, policy: "ALLOW",
            monetizationModel: nil, trackAuthorization: nil, media: nil, user: user
        )

        #expect(track.parsedTags == ["techno", "deep house", "ambient", "liquid dnb"])
        #expect(track.formattedDuration == "3:15")
        #expect(user.locationString == "Prague, CZ")
        #expect(!track.isPreviewOnly)
    }

    @Test("Formats durations and compact numbers cleanly")
    func testFormatters() {
        #expect(formatTimeInterval(65) == "1:05")
        #expect(formatTimeInterval(3661) == "1:01:01")
        #expect(formatCompactNumber(950) == "950")
        #expect(formatCompactNumber(15_400) == "15.4K")
        #expect(formatCompactNumber(2_350_000) == "2.4M")
    }

    @MainActor
    @Test("LocalLibraryStore persists likes, playlists, cue points, and stats")
    func testLocalLibraryStore() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("oxidcloud-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = LocalLibraryStore(storageURL: tempURL)
        let user = SCUser(
            id: 7, username: "SubZero", fullName: nil, avatarURL: nil, permalinkURL: nil,
            permalink: nil, city: nil, countryCode: nil, description: nil,
            followersCount: nil, followingsCount: nil, trackCount: nil, playlistCount: nil,
            likesCount: nil, verified: false, visuals: nil
        )
        let track = SCTrack(
            id: 9001, title: "Neon Drift", duration: 240_000, fullDuration: 240_000,
            artworkURL: nil, waveformURL: nil, permalinkURL: nil, genre: "Synthwave",
            tagList: nil, description: nil, createdAt: nil, playbackCount: 5000,
            likesCount: 200, repostsCount: 10, commentCount: 2, streamable: true,
            downloadable: false, policy: "ALLOW", monetizationModel: nil,
            trackAuthorization: nil, media: nil, user: user
        )

        #expect(store.toggleLike(track) == true)
        #expect(store.isLiked(track.id))

        let playlist = store.createPlaylist(name: "Late Night", initialTracks: [track])
        #expect(store.localPlaylists.count == 1)
        #expect(store.playlist(for: playlist.id)?.tracks.count == 1)

        _ = store.addCuePoint(trackID: track.id, timestamp: 48.5, label: "Drop")
        #expect(store.cuePoints(for: track.id).first?.label == "Drop")

        store.recordPlay(track: track)
        let stats = store.computeStats()
        #expect(stats.totalPlays == 1)
        #expect(stats.topGenres.first?.genre == "Synthwave")

        // Verify disk round-trip persistence + Superlikes
        #expect(store.toggleSuperlike(track) == true)
        #expect(store.isSuperliked(track.id))
        let reloaded = LocalLibraryStore(storageURL: tempURL)
        #expect(reloaded.isLiked(track.id))
        #expect(reloaded.isSuperliked(track.id))
        #expect(reloaded.localPlaylists.first?.name == "Late Night")
        #expect(reloaded.cuePoints(for: track.id).count == 1)
    }

    @Test("Parses synced LRC timestamps and M3U tracklists accurately")
    func testLyricsAndImporterParsers() {
        let lrc = """
        [ar:Daft Punk]
        [00:12.50]Around the world, around the world
        [01:05.25]Around the world
        """
        let lines = LyricsService.parseLRC(lrc)
        #expect(lines.count == 2)
        #expect(lines[0].time == 12.5)
        #expect(lines[0].text == "Around the world, around the world")
        #expect(lines[1].time == 65.25)

        let m3u = """
        #EXTM3U
        #EXTINF:210,Fred again.. - Delilah
        /Users/music/delilah.mp3
        Burial - Archangel
        """
        let parsed = PlaylistImportView.parseTrackLines(from: m3u)
        #expect(parsed == ["Fred again.. - Delilah", "Burial - Archangel"])

        var dsp = AudioDSPSettings()
        #expect(!dsp.requiresDSPGraph)
        dsp.isSlowedReverbEnabled = true
        #expect(dsp.requiresDSPGraph)
    }

    @MainActor
    @Test("Generates timestamped SoundCloud share URLs accurately")
    func testTimestampedShareURL() {
        let base = "https://soundcloud.com/artist/track"
        #expect(OxidShareHelper.timestampedURL(baseString: base, seconds: 83)?.absoluteString == "https://soundcloud.com/artist/track#t=1:23")
        #expect(OxidShareHelper.timestampedURL(baseString: base, seconds: 0)?.absoluteString == base)
    }

    @Test("Resiliently decodes authenticated mixed-selections containing non-playlist items")
    func testAuthenticatedMixedSelectionsResilience() throws {
        let json = """
        {
            "collection": [
                {
                    "id": "soundcloud:selections:personalized-artists",
                    "title": "Artists you should know",
                    "items": {
                        "collection": [
                            {"id": 123, "kind": "user", "username": "SomeArtist"},
                            {"kind": "promo-card"}
                        ]
                    }
                },
                {
                    "id": "soundcloud:selections:trending",
                    "title": "Trending by genre",
                    "items": {
                        "collection": [
                            {
                                "id": "soundcloud:system-playlists:trending:electronic",
                                "kind": "system-playlist",
                                "title": "Electronic",
                                "calculated_artwork_url": "https://i1.sndcdn.com/artworks-1-large.jpg"
                            },
                            {"id": 999, "kind": "user", "username": "MixedUserInCarousel"}
                        ]
                    }
                }
            ]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(SCMixedSelectionsResponse.self, from: json)
        #expect(decoded.collection.count == 2)
        #expect(decoded.collection[0].playlists.isEmpty)
        #expect(decoded.collection[1].playlists.count == 1)
        #expect(decoded.collection[1].playlists.first?.title == "Electronic")
    }

    @Test("Decodes threaded comments, activity items, and search filters accurately")
    func testSocialModelsAndFilters() throws {
        let commentJSON = """
        {
            "id": 500,
            "body": "Fire drop!",
            "timestamp": 42000,
            "track_id": 100,
            "user_id": 77,
            "parent_id": 499,
            "user": { "id": 77, "username": "Listener" }
        }
        """.data(using: .utf8)!
        let comment = try JSONDecoder().decode(SCComment.self, from: commentJSON)
        #expect(comment.parentID == 499)
        #expect(comment.userID == 77)
        #expect(comment.timestampSeconds == 42.0)

        var filters = SearchTrackFilters()
        #expect(!filters.isActive)
        filters.duration = .long
        filters.createdAt = .lastWeek
        #expect(filters.isActive)
        #expect(filters.duration.apiValue == "long")
        #expect(filters.createdAt.apiValue == "last_week")
    }
}
