import Foundation

@MainActor
@Observable
public final class LocalLibraryStore {
    public private(set) var likedTracks: [SCTrack] = []
    public private(set) var likedTrackIDs: Set<Int> = []
    public private(set) var superlikedTracks: [SCTrack] = []
    public private(set) var superlikedTrackIDs: Set<Int> = []
    public private(set) var localPlaylists: [LocalPlaylist] = []
    public private(set) var cuePointsByTrack: [Int: [CuePoint]] = [:]
    public private(set) var customLyricsByTrack: [Int: TrackLyrics] = [:]
    public private(set) var savedStations: [SavedStation] = []
    public private(set) var history: [ListeningEvent] = []
    public private(set) var recentSearches: [String] = []

    private let storageURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private struct PersistedData: Codable {
        var likedTracks: [SCTrack]
        var superlikedTracks: [SCTrack]?
        var localPlaylists: [LocalPlaylist]
        var cuePointsByTrack: [Int: [CuePoint]]
        var customLyricsByTrack: [Int: TrackLyrics]?
        var savedStations: [SavedStation]?
        var history: [ListeningEvent]
        var recentSearches: [String]
    }

    public init(storageURL: URL? = nil) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let folder = appSupport.appendingPathComponent("OxidCloud", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storageURL = folder.appendingPathComponent("library.json")
        }

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        load()
    }

    // MARK: - Likes & Superlikes (3× Weight in Oxid Wave)

    public func isLiked(_ trackID: Int) -> Bool {
        likedTrackIDs.contains(trackID)
    }

    @discardableResult
    public func toggleLike(_ track: SCTrack) -> Bool {
        let nowLiked: Bool
        if likedTrackIDs.contains(track.id) {
            likedTrackIDs.remove(track.id)
            likedTracks.removeAll { $0.id == track.id }
            nowLiked = false
        } else {
            likedTrackIDs.insert(track.id)
            likedTracks.insert(track, at: 0)
            nowLiked = true
        }
        save()
        return nowLiked
    }

    public func isSuperliked(_ trackID: Int) -> Bool {
        superlikedTrackIDs.contains(trackID)
    }

    @discardableResult
    public func toggleSuperlike(_ track: SCTrack) -> Bool {
        let nowSuperliked: Bool
        if superlikedTrackIDs.contains(track.id) {
            superlikedTrackIDs.remove(track.id)
            superlikedTracks.removeAll { $0.id == track.id }
            nowSuperliked = false
        } else {
            superlikedTrackIDs.insert(track.id)
            superlikedTracks.insert(track, at: 0)
            // Superliking also ensures the track is liked
            if !likedTrackIDs.contains(track.id) {
                likedTrackIDs.insert(track.id)
                likedTracks.insert(track, at: 0)
            }
            nowSuperliked = true
        }
        save()
        return nowSuperliked
    }

    // MARK: - Custom Lyrics

    public func customLyrics(for trackID: Int) -> TrackLyrics? {
        customLyricsByTrack[trackID]
    }

    public func saveCustomLyrics(_ lyrics: TrackLyrics) {
        customLyricsByTrack[lyrics.trackID] = lyrics
        save()
    }

    public func clearCustomLyrics(for trackID: Int) {
        customLyricsByTrack.removeValue(forKey: trackID)
        save()
    }

    // MARK: - Saved Official SoundCloud Stations

    public func saveStation(_ station: SavedStation) {
        savedStations.removeAll { $0.id == station.id }
        savedStations.insert(station, at: 0)
        if savedStations.count > 30 {
            savedStations.removeLast(savedStations.count - 30)
        }
        save()
    }

    public func removeStation(id: String) {
        savedStations.removeAll { $0.id == id }
        save()
    }

    // MARK: - Local Playlists

    @discardableResult
    public func createPlaylist(name: String, description: String = "", initialTracks: [SCTrack] = []) -> LocalPlaylist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = LocalPlaylist(
            name: trimmed.isEmpty ? "Untitled Playlist" : trimmed,
            description: description,
            tracks: initialTracks
        )
        localPlaylists.insert(playlist, at: 0)
        save()
        return playlist
    }

    public func deletePlaylist(id: UUID) {
        localPlaylists.removeAll { $0.id == id }
        save()
    }

    public func renamePlaylist(id: UUID, newName: String) {
        guard let idx = localPlaylists.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        localPlaylists[idx].name = trimmed
        localPlaylists[idx].updatedAt = Date()
        save()
    }

    public func addTrack(_ track: SCTrack, toPlaylist id: UUID) {
        guard let idx = localPlaylists.firstIndex(where: { $0.id == id }) else { return }
        if !localPlaylists[idx].tracks.contains(where: { $0.id == track.id }) {
            localPlaylists[idx].tracks.append(track)
            localPlaylists[idx].updatedAt = Date()
            save()
        }
    }

    public func removeTrack(trackID: Int, fromPlaylist id: UUID) {
        guard let idx = localPlaylists.firstIndex(where: { $0.id == id }) else { return }
        localPlaylists[idx].tracks.removeAll { $0.id == trackID }
        localPlaylists[idx].updatedAt = Date()
        save()
    }

    public func playlist(for id: UUID) -> LocalPlaylist? {
        localPlaylists.first { $0.id == id }
    }

    // MARK: - Cue Points

    public func cuePoints(for trackID: Int) -> [CuePoint] {
        (cuePointsByTrack[trackID] ?? []).sorted { $0.timestamp < $1.timestamp }
    }

    @discardableResult
    public func addCuePoint(trackID: Int, timestamp: TimeInterval, label: String? = nil) -> CuePoint {
        let existing = cuePointsByTrack[trackID] ?? []
        let palette = ["#FF6B2B", "#F59E0B", "#10B981", "#38BDF8", "#A855F7", "#F43F5E"]
        let color = palette[existing.count % palette.count]
        let defaultLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cue = CuePoint(
            trackID: trackID,
            timestamp: max(0, timestamp),
            label: (defaultLabel?.isEmpty == false ? defaultLabel! : "Cue \(existing.count + 1)"),
            colorHex: color
        )
        var updated = existing
        updated.append(cue)
        cuePointsByTrack[trackID] = updated.sorted { $0.timestamp < $1.timestamp }
        save()
        return cue
    }

    public func removeCuePoint(trackID: Int, cueID: UUID) {
        cuePointsByTrack[trackID]?.removeAll { $0.id == cueID }
        if cuePointsByTrack[trackID]?.isEmpty == true {
            cuePointsByTrack.removeValue(forKey: trackID)
        }
        save()
    }

    // MARK: - Listening History & Recap Analytics

    public func recordPlay(track: SCTrack) {
        if let first = history.first, first.track.id == track.id, Date().timeIntervalSince(first.playedAt) < 10 {
            return
        }
        let event = ListeningEvent(track: track, playedAt: Date(), listenedSeconds: 0)
        history.insert(event, at: 0)
        if history.count > 2000 {
            history.removeLast(history.count - 2000)
        }
        save()
    }

    public func accumulateListeningTime(trackID: Int, deltaSeconds: TimeInterval) {
        guard deltaSeconds > 0, let idx = history.firstIndex(where: { $0.track.id == trackID }) else { return }
        history[idx].listenedSeconds += deltaSeconds
        if Int(history[idx].listenedSeconds) % 15 == 0 {
            save()
        }
    }

    public func clearHistory() {
        history.removeAll()
        save()
    }

    public func computeStats(for timeframe: RecapTimeframe = .allTime) -> ListeningStats {
        let now = Date()
        let filtered: [ListeningEvent]
        switch timeframe {
        case .week:
            let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
            filtered = history.filter { $0.playedAt >= cutoff }
        case .month:
            let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
            filtered = history.filter { $0.playedAt >= cutoff }
        case .allTime:
            filtered = history
        }

        let totalPlays = filtered.count
        let totalSeconds = filtered.reduce(0.0) { acc, event in
            acc + (event.listenedSeconds > 1 ? event.listenedSeconds : min(event.track.durationSeconds, 30))
        }

        var artistCounts: [Int: (name: String, count: Int)] = [:]
        var trackCounts: [Int: (track: SCTrack, count: Int)] = [:]
        var genreCounts: [String: Int] = [:]
        var hourCounts: [Int: Int] = [:]
        let cal = Calendar.current

        for event in filtered {
            let t = event.track
            let existingA = artistCounts[t.user.id] ?? (t.user.displayName, 0)
            artistCounts[t.user.id] = (existingA.name, existingA.count + 1)

            let existingT = trackCounts[t.id] ?? (t, 0)
            trackCounts[t.id] = (existingT.track, existingT.count + 1)

            if let genre = t.genre?.trimmingCharacters(in: .whitespacesAndNewlines), !genre.isEmpty {
                genreCounts[genre, default: 0] += 1
            }

            let hour = cal.component(.hour, from: event.playedAt)
            hourCounts[hour, default: 0] += 1
        }

        let topArtists = artistCounts
            .map { (name: $0.value.name, plays: $0.value.count, artistID: $0.key) }
            .sorted { $0.plays > $1.plays }
            .prefix(8)
        let topTracks = trackCounts
            .values
            .map { (track: $0.track, plays: $0.count) }
            .sorted { $0.plays > $1.plays }
            .prefix(10)
        let topGenres = genreCounts
            .map { (genre: $0.key, plays: $0.value) }
            .sorted { $0.plays > $1.plays }
            .prefix(8)
        let peakHour = hourCounts.max(by: { $0.value < $1.value })?.key

        let (personaTitle, personaSubtitle) = derivePersona(
            peakHour: peakHour,
            uniqueArtists: artistCounts.count,
            totalPlays: totalPlays,
            topGenre: topGenres.first?.genre
        )

        return ListeningStats(
            totalPlays: totalPlays,
            totalListeningSeconds: totalSeconds,
            uniqueTracks: trackCounts.count,
            uniqueArtists: artistCounts.count,
            superlikeCount: superlikedTracks.count,
            peakListeningHour: peakHour,
            personaTitle: personaTitle,
            personaSubtitle: personaSubtitle,
            topArtists: Array(topArtists),
            topTracks: Array(topTracks),
            topGenres: Array(topGenres)
        )
    }

    private func derivePersona(peakHour: Int?, uniqueArtists: Int, totalPlays: Int, topGenre: String?) -> (String, String) {
        guard totalPlays > 0 else {
            return ("Fresh Ears", "Play a few tracks to reveal your OxidCloud listener archetype.")
        }
        if let hour = peakHour, hour >= 22 || hour < 5 {
            return ("Night Owl Crate Digger", "Your peak sessions hit after midnight — deep cuts & late-night soundscapes.")
        }
        if uniqueArtists >= max(6, totalPlays / 2) {
            return ("SoundCloud Explorer", "Always chasing fresh underground artists across \(topGenre ?? "every genre").")
        }
        if let genre = topGenre, !genre.isEmpty {
            return ("\(genre) Devotee", "Locked into \(genre) with laser-focused taste and repeat energy.")
        }
        return ("Heavy Rotation Purist", "You know what hits — loyal to your favorite tracks and artists.")
    }

    // MARK: - Search History

    public func addRecentSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 12 {
            recentSearches.removeLast(recentSearches.count - 12)
        }
        save()
    }

    public func clearRecentSearches() {
        recentSearches.removeAll()
        save()
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let persisted = try? decoder.decode(PersistedData.self, from: data) else {
            return
        }
        self.likedTracks = persisted.likedTracks
        self.likedTrackIDs = Set(persisted.likedTracks.map(\.id))
        self.superlikedTracks = persisted.superlikedTracks ?? []
        self.superlikedTrackIDs = Set(self.superlikedTracks.map(\.id))
        self.localPlaylists = persisted.localPlaylists
        self.cuePointsByTrack = persisted.cuePointsByTrack
        self.customLyricsByTrack = persisted.customLyricsByTrack ?? [:]
        self.savedStations = persisted.savedStations ?? []
        self.history = persisted.history
        self.recentSearches = persisted.recentSearches
    }

    private func save() {
        let snapshot = PersistedData(
            likedTracks: likedTracks,
            superlikedTracks: superlikedTracks,
            localPlaylists: localPlaylists,
            cuePointsByTrack: cuePointsByTrack,
            customLyricsByTrack: customLyricsByTrack,
            savedStations: savedStations,
            history: history,
            recentSearches: recentSearches
        )
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
