import Foundation

public enum SoundCloudAPIError: LocalizedError, Sendable {
    case missingClientID
    case invalidURL
    case httpError(statusCode: Int, message: String)
    case decodingFailed(String)
    case noPlayableStream
    case authenticationRequired
    case unsupportedResolvedResource

    public var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "Could not acquire a SoundCloud client ID. Check your internet connection."
        case .invalidURL:
            return "Invalid SoundCloud URL."
        case .httpError(let code, let message):
            return "SoundCloud API error (\(code)): \(message)"
        case .decodingFailed(let detail):
            return "Failed to parse SoundCloud response: \(detail)"
        case .noPlayableStream:
            return "This track has no playable audio stream available."
        case .authenticationRequired:
            return "Sign in to your SoundCloud account to use this feature."
        case .unsupportedResolvedResource:
            return "That SoundCloud link could not be resolved to a track, playlist, or artist."
        }
    }
}

public actor SoundCloudAPI {
    public static let shared = SoundCloudAPI()

    private let baseURL = "https://api-v2.soundcloud.com"
    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"
    private let session: URLSession
    private let decoder: JSONDecoder

    private var cachedClientID: String?
    private var cachedAppVersion: String = "1732500000"
    private var oauthToken: String?
    private var waveformCache: [String: SCWaveform] = [:]
    private var trackCache: [Int: SCTrack] = [:]

    public init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 45
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15",
            "Accept": "application/json, text/javascript, */*; q=0.01",
            "Origin": "https://soundcloud.com",
            "Referer": "https://soundcloud.com/"
        ]
        self.session = URLSession(configuration: config)
        self.decoder = JSONDecoder()
    }

    public func setOAuthToken(_ token: String?) {
        self.oauthToken = token?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func currentClientID() async throws -> String {
        if let cachedClientID {
            return cachedClientID
        }
        return try await discoverClientID()
    }

    /// Scrapes the live SoundCloud web app JS bundles to extract a fresh `client_id` (and `app_version`).
    public func discoverClientID() async throws -> String {
        guard let homeURL = URL(string: "https://soundcloud.com") else {
            throw SoundCloudAPIError.invalidURL
        }
        var homeReq = URLRequest(url: homeURL)
        homeReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        homeReq.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let (homeData, _) = try await session.data(for: homeReq)
        guard let html = String(data: homeData, encoding: .utf8) else {
            throw SoundCloudAPIError.missingClientID
        }

        if let appVersionMatch = firstMatch(in: html, pattern: #"window\.__sc_version="([0-9]+)""#) {
            cachedAppVersion = appVersionMatch
        }

        let scriptURLs = allMatches(in: html, pattern: #"https://a-v2\.sndcdn\.com/assets/[^"]+\.js"#)
        for scriptString in scriptURLs.reversed() {
            guard let scriptURL = URL(string: scriptString) else { continue }
            var req = URLRequest(url: scriptURL)
            req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (jsData, _) = try? await session.data(for: req),
               let js = String(data: jsData, encoding: .utf8),
               let found = firstMatch(in: js, pattern: #"client_id:"([a-zA-Z0-9]{20,40})""#) {
                cachedClientID = found
                return found
            }
        }

        throw SoundCloudAPIError.missingClientID
    }

    // MARK: - Core Request Pipeline

    private func performRequest(
        pathOrURL: String,
        queryItems: [URLQueryItem] = [],
        method: String = "GET",
        body: Data? = nil,
        requireAuth: Bool = false,
        allowRetry: Bool = true
    ) async throws -> Data {
        if requireAuth && (oauthToken == nil || oauthToken?.isEmpty == true) {
            throw SoundCloudAPIError.authenticationRequired
        }

        let clientID = try await currentClientID()

        let urlString: String
        if pathOrURL.hasPrefix("http://") || pathOrURL.hasPrefix("https://") {
            urlString = pathOrURL
        } else {
            urlString = baseURL + pathOrURL
        }

        guard var components = URLComponents(string: urlString) else {
            throw SoundCloudAPIError.invalidURL
        }

        var items = components.queryItems ?? []
        for item in queryItems {
            items.removeAll { $0.name == item.name }
            items.append(item)
        }
        if !items.contains(where: { $0.name == "client_id" }) {
            items.append(URLQueryItem(name: "client_id", value: clientID))
        }
        if !items.contains(where: { $0.name == "app_version" }) {
            items.append(URLQueryItem(name: "app_version", value: cachedAppVersion))
        }
        components.queryItems = items

        guard let finalURL = components.url else {
            throw SoundCloudAPIError.invalidURL
        }

        var request = URLRequest(url: finalURL)
        request.httpMethod = method
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let token = oauthToken, !token.isEmpty {
            request.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SoundCloudAPIError.httpError(statusCode: -1, message: "No HTTP response")
        }

        if (http.statusCode == 401 || http.statusCode == 403), allowRetry, !requireAuth {
            cachedClientID = nil
            _ = try await discoverClientID()
            return try await performRequest(
                pathOrURL: pathOrURL,
                queryItems: queryItems,
                method: method,
                body: body,
                requireAuth: requireAuth,
                allowRetry: false
            )
        }

        guard (200..<300).contains(http.statusCode) else {
            let snippet = String(data: data.prefix(200), encoding: .utf8) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw SoundCloudAPIError.httpError(statusCode: http.statusCode, message: snippet)
        }

        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            let typeName = String(describing: T.self)
            let detail = String(describing: error)
            Task { await DiagnosticsLogger.shared.log("Decode failed for \(typeName): \(detail)", category: "API", level: "ERROR") }
            throw SoundCloudAPIError.decodingFailed(error.localizedDescription)
        }
    }

    // MARK: - Discover / Mixed Selections

    public func fetchMixedSelections(limit: Int = 10) async throws -> [SCSelection] {
        let data = try await performRequest(
            pathOrURL: "/mixed-selections",
            queryItems: [
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "variant_ids", value: "")
            ]
        )
        let response = try decode(SCMixedSelectionsResponse.self, from: data)
        return response.collection
    }

    // MARK: - Search

    public func searchTracks(
        query: String,
        filters: SearchTrackFilters = SearchTrackFilters(),
        limit: Int = 25,
        offset: Int = 0
    ) async throws -> SCCollection<SCTrack> {
        var items = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "linked_partitioning", value: "1")
        ]
        if let dur = filters.duration.apiValue {
            items.append(URLQueryItem(name: "filter.duration", value: dur))
        }
        if let created = filters.createdAt.apiValue {
            items.append(URLQueryItem(name: "filter.created_at", value: created))
        }
        let genreTag = filters.genreOrTag.trimmingCharacters(in: .whitespacesAndNewlines)
        if !genreTag.isEmpty {
            items.append(URLQueryItem(name: "filter.genre_or_tag", value: genreTag))
        }
        if filters.downloadableOnly {
            items.append(URLQueryItem(name: "filter.downloadable", value: "true"))
        }

        let data = try await performRequest(pathOrURL: "/search/tracks", queryItems: items)
        let result = try decode(SCCollection<SCTrack>.self, from: data)
        for track in result.collection { trackCache[track.id] = track }
        return result
    }

    public func searchUsers(query: String, limit: Int = 20, offset: Int = 0) async throws -> SCCollection<SCUser> {
        let data = try await performRequest(
            pathOrURL: "/search/users",
            queryItems: [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "linked_partitioning", value: "1")
            ]
        )
        return try decode(SCCollection<SCUser>.self, from: data)
    }

    public func searchPlaylists(query: String, limit: Int = 20, offset: Int = 0) async throws -> SCCollection<SCPlaylist> {
        let data = try await performRequest(
            pathOrURL: "/search/playlists",
            queryItems: [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "linked_partitioning", value: "1")
            ]
        )
        return try decode(SCCollection<SCPlaylist>.self, from: data)
    }

    // MARK: - Tracks & Hydration

    public func fetchTrack(id: Int) async throws -> SCTrack {
        if let cached = trackCache[id] { return cached }
        let data = try await performRequest(pathOrURL: "/tracks/\(id)")
        let track = try decode(SCTrack.self, from: data)
        trackCache[track.id] = track
        return track
    }

    public func hydrateTracks(ids: [Int]) async throws -> [SCTrack] {
        guard !ids.isEmpty else { return [] }
        var resolved: [Int: SCTrack] = [:]
        var missing: [Int] = []
        for id in ids {
            if let cached = trackCache[id] {
                resolved[id] = cached
            } else {
                missing.append(id)
            }
        }

        // Batch hydrate missing tracks in chunks of 45 (SoundCloud v2 limit is 50)
        let chunkSize = 45
        for start in stride(from: 0, to: missing.count, by: chunkSize) {
            let chunk = Array(missing[start..<min(start + chunkSize, missing.count)])
            let idList = chunk.map(String.init).joined(separator: ",")
            let data = try await performRequest(
                pathOrURL: "/tracks",
                queryItems: [URLQueryItem(name: "ids", value: idList)]
            )
            let tracks = try decode([SCTrack].self, from: data)
            for t in tracks {
                trackCache[t.id] = t
                resolved[t.id] = t
            }
        }

        return ids.compactMap { resolved[$0] }
    }

    public func fetchRelatedTracks(trackID: Int, limit: Int = 15) async throws -> [SCTrack] {
        let data = try await performRequest(
            pathOrURL: "/tracks/\(trackID)/related",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let result = try decode(SCCollection<SCTrack>.self, from: data)
        for t in result.collection { trackCache[t.id] = t }
        return result.collection
    }

    // MARK: - Playlists

    public func fetchFullPlaylist(_ playlist: SCPlaylist) async throws -> (playlist: SCPlaylist, tracks: [SCTrack]) {
        let fullPlaylist: SCPlaylist
        if playlist.isSystemPlaylist {
            if let permalink = playlist.permalinkURL,
               let resolved = try? await resolvePlaylist(url: permalink) {
                fullPlaylist = resolved
            } else if let stubs = playlist.tracks, !stubs.isEmpty {
                fullPlaylist = playlist
            } else {
                let encoded = playlist.id.description.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? playlist.id.description
                let data = try await performRequest(pathOrURL: "/system-playlists/\(encoded)")
                fullPlaylist = try decode(SCPlaylist.self, from: data)
            }
        } else if let intID = playlist.id.intValue {
            let data = try await performRequest(
                pathOrURL: "/playlists/\(intID)",
                queryItems: [URLQueryItem(name: "representation", value: "full")]
            )
            fullPlaylist = try decode(SCPlaylist.self, from: data)
        } else {
            fullPlaylist = playlist
        }

        let stubs = fullPlaylist.tracks ?? playlist.tracks ?? []
        var fullMap: [Int: SCTrack] = [:]
        var missingIDs: [Int] = []
        for stub in stubs {
            if let track = stub.asFullTrack {
                trackCache[track.id] = track
                fullMap[track.id] = track
            } else {
                missingIDs.append(stub.id)
            }
        }

        if !missingIDs.isEmpty {
            let hydrated = try await hydrateTracks(ids: missingIDs)
            for t in hydrated { fullMap[t.id] = t }
        }

        let orderedTracks = stubs.compactMap { fullMap[$0.id] }
        return (fullPlaylist, orderedTracks)
    }

    private func resolvePlaylist(url: String) async throws -> SCPlaylist {
        let data = try await performRequest(
            pathOrURL: "/resolve",
            queryItems: [URLQueryItem(name: "url", value: url)]
        )
        return try decode(SCPlaylist.self, from: data)
    }

    // MARK: - Resolve any SoundCloud URL

    public func resolveURL(_ rawURL: String) async throws -> SCResolvedResource {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SoundCloudAPIError.invalidURL }
        let normalized = trimmed.hasPrefix("http") ? trimmed : "https://\(trimmed)"

        let data = try await performRequest(
            pathOrURL: "/resolve",
            queryItems: [URLQueryItem(name: "url", value: normalized)]
        )

        struct KindProbe: Decodable { let kind: String? }
        let probe = try decode(KindProbe.self, from: data)
        switch probe.kind {
        case "track":
            let track = try decode(SCTrack.self, from: data)
            trackCache[track.id] = track
            return .track(track)
        case "playlist", "system-playlist":
            let playlist = try decode(SCPlaylist.self, from: data)
            return .playlist(playlist)
        case "user":
            let user = try decode(SCUser.self, from: data)
            return .user(user)
        default:
            throw SoundCloudAPIError.unsupportedResolvedResource
        }
    }

    // MARK: - Stream Resolution

    public func resolveStreamURL(for track: SCTrack, quality: AudioQualityPreference = .high) async throws -> URL {
        var targetTrack = track
        if targetTrack.media?.transcodings?.isEmpty ?? true {
            targetTrack = try await fetchTrack(id: track.id)
        }

        guard let transcodings = targetTrack.media?.transcodings, !transcodings.isEmpty else {
            throw SoundCloudAPIError.noPlayableStream
        }

        let selected = pickBestTranscoding(from: transcodings, quality: quality)
        var items: [URLQueryItem] = []
        if let auth = targetTrack.trackAuthorization, !auth.isEmpty {
            items.append(URLQueryItem(name: "track_authorization", value: auth))
        }

        let data = try await performRequest(pathOrURL: selected.url, queryItems: items)
        let response = try decode(SCStreamURLResponse.self, from: data)
        guard let url = URL(string: response.url) else {
            throw SoundCloudAPIError.noPlayableStream
        }
        return url
    }

    private func pickBestTranscoding(from transcodings: [SCTranscoding], quality: AudioQualityPreference) -> SCTranscoding {
        // Filter out snipped previews if full tracks are available
        let fullOnly = transcodings.filter { $0.snipped != true }
        let pool = fullOnly.isEmpty ? transcodings : fullOnly

        func score(_ tr: SCTranscoding) -> Int {
            var s = 0
            let proto = tr.format?.protocolName ?? ""
            let mime = tr.format?.mimeType ?? ""
            let q = tr.quality ?? ""

            // AVPlayer plays HLS AAC (mp4a) and MP3 natively and reliably on macOS
            if mime.contains("mp4a") || mime.contains("mpeg") { s += 20 }
            if proto == "hls" { s += 10 }
            if proto == "progressive" { s += 8 }

            switch quality {
            case .high:
                if q == "hq" { s += 40 }
                else if q == "sq" { s += 30 }
                else if q == "lq" { s += 5 }
            case .balanced:
                if q == "sq" { s += 40 }
                else if q == "hq" { s += 25 }
                else if q == "lq" { s += 10 }
            case .dataSaver:
                if q == "lq" { s += 40 }
                else if q == "sq" { s += 20 }
            }
            return s
        }

        return pool.max(by: { score($0) < score($1) }) ?? pool[0]
    }

    // MARK: - Waveform & Comments

    public func fetchWaveform(urlString: String) async throws -> SCWaveform {
        if let cached = waveformCache[urlString] {
            return cached
        }
        guard let url = URL(string: urlString) else {
            throw SoundCloudAPIError.invalidURL
        }
        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await session.data(for: req)
        let waveform = try decode(SCWaveform.self, from: data)
        waveformCache[urlString] = waveform
        return waveform
    }

    public func fetchComments(trackID: Int, limit: Int = 80) async throws -> [SCComment] {
        let data = try await performRequest(
            pathOrURL: "/tracks/\(trackID)/comments",
            queryItems: [
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "threaded", value: "1"),
                URLQueryItem(name: "filter_replies", value: "0")
            ]
        )
        let collection = try decode(SCCollection<SCComment>.self, from: data)
        return collection.collection.sorted { ($0.timestamp ?? Int.max) < ($1.timestamp ?? Int.max) }
    }

    // MARK: - Official SoundCloud Stations (Track & Artist)

    public func fetchTrackStation(trackID: Int) async throws -> (playlist: SCPlaylist, tracks: [SCTrack]) {
        let urn = "soundcloud:system-playlists:track-stations:\(trackID)"
        return try await fetchStation(urn: urn)
    }

    public func fetchArtistStation(userID: Int) async throws -> (playlist: SCPlaylist, tracks: [SCTrack]) {
        let urn = "soundcloud:system-playlists:artist-stations:\(userID)"
        return try await fetchStation(urn: urn)
    }

    public func fetchStation(urn: String) async throws -> (playlist: SCPlaylist, tracks: [SCTrack]) {
        let encoded = urn.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? urn
        let data = try await performRequest(pathOrURL: "/system-playlists/\(encoded)")
        let station = try decode(SCPlaylist.self, from: data)
        let stubs = station.tracks ?? []
        var fullMap: [Int: SCTrack] = [:]
        var missingIDs: [Int] = []
        for stub in stubs {
            if let full = stub.asFullTrack {
                trackCache[full.id] = full
                fullMap[full.id] = full
            } else {
                missingIDs.append(stub.id)
            }
        }
        if !missingIDs.isEmpty {
            let hydrated = try await hydrateTracks(ids: missingIDs)
            for t in hydrated { fullMap[t.id] = t }
        }
        let ordered = stubs.compactMap { fullMap[$0.id] }
        return (station, ordered)
    }

    // MARK: - Artists / Users

    public func fetchUser(id: Int) async throws -> SCUser {
        let data = try await performRequest(pathOrURL: "/users/\(id)")
        return try decode(SCUser.self, from: data)
    }

    public func fetchUserTracks(userID: Int, limit: Int = 30) async throws -> [SCTrack] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/tracks",
            queryItems: [
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "representation", value: "")
            ]
        )
        let res = try decode(SCCollection<SCTrack>.self, from: data)
        for t in res.collection { trackCache[t.id] = t }
        return res.collection
    }

    public func fetchUserPopularTracks(userID: Int, limit: Int = 20) async throws -> [SCTrack] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/toptracks",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let res = try decode(SCCollection<SCTrack>.self, from: data)
        for t in res.collection { trackCache[t.id] = t }
        return res.collection
    }

    public func fetchUserPlaylists(userID: Int, limit: Int = 20) async throws -> [SCPlaylist] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/playlists_without_albums",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let res = try decode(SCCollection<SCPlaylist>.self, from: data)
        return res.collection
    }

    public func fetchUserPublicLikes(userID: Int, limit: Int = 40) async throws -> [SCTrack] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/track_likes",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let res = try decode(SCCollection<SCLikedTrackItem>.self, from: data)
        let tracks = res.collection.compactMap(\.track)
        for t in tracks { trackCache[t.id] = t }
        return tracks
    }

    public func fetchUserReposts(userID: Int, limit: Int = 40) async throws -> [SCStreamItem] {
        let data = try await performRequest(
            pathOrURL: "/stream/users/\(userID)/reposts",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let res = try decode(SCCollection<SCStreamItem>.self, from: data)
        for item in res.collection {
            if let t = item.track { trackCache[t.id] = t }
        }
        return res.collection
    }

    public func fetchUserFollowers(userID: Int, limit: Int = 40) async throws -> [SCUser] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/followers",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let res = try decode(SCCollection<SCUser>.self, from: data)
        return res.collection
    }

    public func fetchUserFollowings(userID: Int, limit: Int = 40) async throws -> [SCUser] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/followings",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))]
        )
        let res = try decode(SCCollection<SCUser>.self, from: data)
        return res.collection
    }

    // MARK: - Authenticated Endpoints

    public func fetchMe() async throws -> SCUser {
        let data = try await performRequest(pathOrURL: "/me", requireAuth: true)
        return try decode(SCUser.self, from: data)
    }

    public func fetchStream(limit: Int = 25, nextHref: String? = nil) async throws -> SCCollection<SCStreamItem> {
        let target = nextHref ?? "/stream"
        let query = nextHref == nil ? [URLQueryItem(name: "limit", value: String(limit))] : []
        let data = try await performRequest(pathOrURL: target, queryItems: query, requireAuth: true)
        return try decode(SCCollection<SCStreamItem>.self, from: data)
    }

    public func fetchLikedTracks(userID: Int, limit: Int = 50, nextHref: String? = nil) async throws -> (tracks: [SCTrack], nextHref: String?) {
        let target = nextHref ?? "/users/\(userID)/track_likes"
        let query = nextHref == nil ? [URLQueryItem(name: "limit", value: String(limit))] : []
        let data = try await performRequest(pathOrURL: target, queryItems: query, requireAuth: true)
        let res = try decode(SCCollection<SCLikedTrackItem>.self, from: data)
        let tracks = res.collection.compactMap(\.track)
        for t in tracks { trackCache[t.id] = t }
        return (tracks, res.nextHref)
    }

    public func fetchUserLikedAndOwnedPlaylists(userID: Int, limit: Int = 40) async throws -> [SCPlaylist] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/playlists/liked_and_owned",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))],
            requireAuth: true
        )
        let res = try decode(SCCollection<SCLikedPlaylistItem>.self, from: data)
        return res.collection.compactMap(\.playlist)
    }

    public func setTrackLiked(userID: Int, trackID: Int, liked: Bool) async throws {
        _ = try await performRequest(
            pathOrURL: "/users/\(userID)/track_likes/\(trackID)",
            method: liked ? "PUT" : "DELETE",
            requireAuth: true
        )
    }

    public func setTrackReposted(userID: Int, trackID: Int, reposted: Bool) async throws {
        _ = try await performRequest(
            pathOrURL: "/me/track_reposts/\(trackID)",
            method: reposted ? "PUT" : "DELETE",
            requireAuth: true
        )
    }

    public func setUserFollowed(userID: Int, followed: Bool) async throws {
        _ = try await performRequest(
            pathOrURL: "/me/followings/\(userID)",
            method: followed ? "PUT" : "DELETE",
            requireAuth: true
        )
    }

    public func postComment(trackID: Int, body: String, timestampMs: Int, parentID: Int? = nil) async throws -> SCComment {
        struct CommentPayload: Encodable {
            let body: String
            let timestamp: Int
            let parent_id: Int?
        }
        let payload = try JSONEncoder().encode(CommentPayload(body: body, timestamp: max(0, timestampMs), parent_id: parentID))
        let data = try await performRequest(
            pathOrURL: "/tracks/\(trackID)/comments",
            method: "POST",
            body: payload,
            requireAuth: true
        )
        return try decode(SCComment.self, from: data)
    }

    public func deleteComment(commentID: Int) async throws {
        _ = try await performRequest(
            pathOrURL: "/comments/\(commentID)",
            method: "DELETE",
            requireAuth: true
        )
    }

    // MARK: - Cloud Playlists & Playlist Likes

    public func createCloudPlaylist(
        title: String,
        description: String = "",
        isPublic: Bool = true,
        trackIDs: [Int] = []
    ) async throws -> SCPlaylist {
        struct PlaylistBody: Encodable {
            struct Inner: Encodable {
                let title: String
                let description: String
                let sharing: String
                let tracks: [Int]
            }
            let playlist: Inner
        }
        let body = try JSONEncoder().encode(
            PlaylistBody(playlist: .init(title: title, description: description, sharing: isPublic ? "public" : "private", tracks: trackIDs))
        )
        let data = try await performRequest(
            pathOrURL: "/playlists",
            method: "POST",
            body: body,
            requireAuth: true
        )
        return try decode(SCPlaylist.self, from: data)
    }

    public func updateCloudPlaylist(
        playlistID: Int,
        title: String? = nil,
        description: String? = nil,
        isPublic: Bool? = nil,
        trackIDs: [Int]? = nil
    ) async throws -> SCPlaylist {
        var inner: [String: Any] = [:]
        if let title { inner["title"] = title }
        if let description { inner["description"] = description }
        if let isPublic { inner["sharing"] = isPublic ? "public" : "private" }
        if let trackIDs { inner["tracks"] = trackIDs }
        let body = try JSONSerialization.data(withJSONObject: ["playlist": inner])
        let data = try await performRequest(
            pathOrURL: "/playlists/\(playlistID)",
            method: "PUT",
            body: body,
            requireAuth: true
        )
        return try decode(SCPlaylist.self, from: data)
    }

    public func deleteCloudPlaylist(playlistID: Int) async throws {
        _ = try await performRequest(
            pathOrURL: "/playlists/\(playlistID)",
            method: "DELETE",
            requireAuth: true
        )
    }

    public func setPlaylistLiked(userID: Int, playlistID: Int, liked: Bool) async throws {
        _ = try await performRequest(
            pathOrURL: "/users/\(userID)/playlist_likes/\(playlistID)",
            method: liked ? "PUT" : "DELETE",
            requireAuth: true
        )
    }

    // MARK: - Synced Cloud Play History (Recently Played on Phone/Web)

    public func fetchCloudPlayHistory(limit: Int = 50) async throws -> [SCTrack] {
        let data = try await performRequest(
            pathOrURL: "/me/play-history/tracks",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))],
            requireAuth: true
        )
        let res = try decode(SCCollection<SCPlayHistoryItem>.self, from: data)
        let tracks = res.collection.compactMap(\.track)
        for t in tracks { trackCache[t.id] = t }
        return tracks
    }

    // MARK: - Activity Notifications & Direct Messages Inbox

    public func fetchActivities(limit: Int = 40) async throws -> [SCActivityItem] {
        let data: Data
        if let own = try? await performRequest(
            pathOrURL: "/me/activities/all/own",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))],
            requireAuth: true
        ) {
            data = own
        } else {
            data = try await performRequest(
                pathOrURL: "/me/activities",
                queryItems: [URLQueryItem(name: "limit", value: String(limit))],
                requireAuth: true
            )
        }
        let res = try decode(SCCollection<SCActivityItem>.self, from: data)
        return res.collection
    }

    public func fetchConversations(userID: Int, limit: Int = 30) async throws -> [SCConversation] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/conversations",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))],
            requireAuth: true
        )
        let res = try decode(SCCollection<SCConversation>.self, from: data)
        return res.collection
    }

    public func fetchConversationMessages(userID: Int, conversationID: String, limit: Int = 50) async throws -> [SCMessage] {
        let data = try await performRequest(
            pathOrURL: "/users/\(userID)/conversations/\(conversationID)/messages",
            queryItems: [URLQueryItem(name: "limit", value: String(limit))],
            requireAuth: true
        )
        let res = try decode(SCCollection<SCMessage>.self, from: data)
        return res.collection.reversed()
    }

    public func sendDirectMessage(fromUserID: Int, toUserID: Int, content: String) async throws {
        let payload = try JSONSerialization.data(withJSONObject: ["contents": content])
        _ = try await performRequest(
            pathOrURL: "/users/\(fromUserID)/conversations/\(toUserID)",
            method: "POST",
            body: payload,
            requireAuth: true
        )
    }

    // MARK: - Creator Studio (Manage & Upload Tracks)

    public func updateTrackMetadata(
        trackID: Int,
        title: String,
        description: String,
        genre: String,
        tagList: String,
        isPublic: Bool
    ) async throws -> SCTrack {
        let inner: [String: Any] = [
            "title": title,
            "description": description,
            "genre": genre,
            "tag_list": tagList,
            "sharing": isPublic ? "public" : "private"
        ]
        let payload = try JSONSerialization.data(withJSONObject: ["track": inner])
        let data = try await performRequest(
            pathOrURL: "/tracks/\(trackID)",
            method: "PUT",
            body: payload,
            requireAuth: true
        )
        let updated = try decode(SCTrack.self, from: data)
        trackCache[updated.id] = updated
        return updated
    }

    public func deleteTrack(trackID: Int) async throws {
        _ = try await performRequest(
            pathOrURL: "/tracks/\(trackID)",
            method: "DELETE",
            requireAuth: true
        )
        trackCache.removeValue(forKey: trackID)
    }

    public func uploadTrack(
        fileURL: URL,
        title: String,
        description: String,
        genre: String,
        tagList: String,
        isPublic: Bool
    ) async throws -> SCTrack {
        guard let token = oauthToken, !token.isEmpty else {
            throw SoundCloudAPIError.authenticationRequired
        }
        let clientID = try await currentClientID()
        let audioData = try Data(contentsOf: fileURL)
        let boundary = "OxidCloud-\(UUID().uuidString)"
        var body = Data()

        func appendField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        appendField("track[title]", title)
        appendField("track[description]", description)
        appendField("track[genre]", genre)
        appendField("track[tag_list]", tagList)
        appendField("track[sharing]", isPublic ? "public" : "private")

        let fileName = fileURL.lastPathComponent
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"track[asset_data]\"; filename=\"\(fileName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        guard let url = URL(string: "https://api.soundcloud.com/tracks?client_id=\(clientID)") else {
            throw SoundCloudAPIError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        request.timeoutInterval = 180

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            let snippet = String(data: data.prefix(200), encoding: .utf8) ?? "Upload rejected"
            throw SoundCloudAPIError.httpError(statusCode: code, message: snippet)
        }
        let created = try decode(SCTrack.self, from: data)
        trackCache[created.id] = created
        return created
    }

    // MARK: - Regex Helpers

    private func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[captureRange])
    }

    private func allMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
