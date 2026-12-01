import Foundation

// MARK: - Artwork Helper

public enum ArtworkSize: String, Sendable {
    case small = "small"      // 32x32
    case badge = "badge"      // 47x47
    case large = "large"      // 100x100
    case t200 = "t200x200"    // 200x200
    case t300 = "t300x300"    // 300x300
    case t500 = "t500x500"    // 500x500
    case original = "original"
}

public func soundCloudArtworkURL(from raw: String?, size: ArtworkSize = .t500) -> URL? {
    guard let raw, !raw.isEmpty else { return nil }
    let replaced = raw
        .replacingOccurrences(of: "-large.", with: "-\(size.rawValue).")
        .replacingOccurrences(of: "-t500x500.", with: "-\(size.rawValue).")
        .replacingOccurrences(of: "-t300x300.", with: "-\(size.rawValue).")
        .replacingOccurrences(of: "-small.", with: "-\(size.rawValue).")
    return URL(string: replaced)
}

// MARK: - Flexible ID (SoundCloud uses Int for playlists & String URNs for system-playlists)

public enum FlexibleID: Hashable, Codable, Sendable, CustomStringConvertible {
    case int(Int)
    case string(String)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intValue = try? container.decode(Int.self) {
            self = .int(intValue)
        } else if let strValue = try? container.decode(String.self) {
            self = .string(strValue)
        } else {
            throw DecodingError.typeMismatch(
                FlexibleID.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected Int or String ID")
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        }
    }

    public var description: String {
        switch self {
        case .int(let value): return String(value)
        case .string(let value): return value
        }
    }

    public var intValue: Int? {
        if case .int(let v) = self { return v }
        return nil
    }
}

// MARK: - User

public struct SCUser: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let username: String
    public let fullName: String?
    public let avatarURL: String?
    public let permalinkURL: String?
    public let permalink: String?
    public let city: String?
    public let countryCode: String?
    public let description: String?
    public let followersCount: Int?
    public let followingsCount: Int?
    public let trackCount: Int?
    public let playlistCount: Int?
    public let likesCount: Int?
    public let verified: Bool?
    public let visuals: SCVisuals?

    enum CodingKeys: String, CodingKey {
        case id, username, city, description, verified, permalink, visuals
        case fullName = "full_name"
        case avatarURL = "avatar_url"
        case permalinkURL = "permalink_url"
        case countryCode = "country_code"
        case followersCount = "followers_count"
        case followingsCount = "followings_count"
        case trackCount = "track_count"
        case playlistCount = "playlist_count"
        case likesCount = "likes_count"
    }

    public var displayName: String {
        username.isEmpty ? (fullName ?? "Unknown Artist") : username
    }

    public var locationString: String? {
        let parts = [city, countryCode].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    public func avatar(size: ArtworkSize = .t300) -> URL? {
        soundCloudArtworkURL(from: avatarURL, size: size)
    }

    public var bannerURL: URL? {
        guard let raw = visuals?.visuals?.first?.visualURL else { return nil }
        return URL(string: raw)
    }
}

public struct SCVisuals: Hashable, Codable, Sendable {
    public let enabled: Bool?
    public let visuals: [SCVisualItem]?
}

public struct SCVisualItem: Hashable, Codable, Sendable {
    public let visualURL: String?
    enum CodingKeys: String, CodingKey {
        case visualURL = "visual_url"
    }
}

// MARK: - Media & Transcodings

public struct SCMedia: Hashable, Codable, Sendable {
    public let transcodings: [SCTranscoding]?
}

public struct SCTranscoding: Hashable, Codable, Sendable {
    public let url: String
    public let preset: String?
    public let duration: Int?
    public let snipped: Bool?
    public let format: SCTranscodingFormat?
    public let quality: String?
}

public struct SCTranscodingFormat: Hashable, Codable, Sendable {
    public let protocolName: String?
    public let mimeType: String?

    enum CodingKeys: String, CodingKey {
        case protocolName = "protocol"
        case mimeType = "mime_type"
    }
}

// MARK: - Track

public struct SCTrack: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let title: String
    public let duration: Int
    public let fullDuration: Int?
    public let artworkURL: String?
    public let waveformURL: String?
    public let permalinkURL: String?
    public let genre: String?
    public let tagList: String?
    public let description: String?
    public let createdAt: String?
    public let playbackCount: Int?
    public let likesCount: Int?
    public let repostsCount: Int?
    public let commentCount: Int?
    public let streamable: Bool?
    public let downloadable: Bool?
    public let policy: String?
    public let monetizationModel: String?
    public let trackAuthorization: String?
    public let media: SCMedia?
    public let user: SCUser

    enum CodingKeys: String, CodingKey {
        case id, title, duration, genre, description, streamable, downloadable, policy, media, user
        case fullDuration = "full_duration"
        case artworkURL = "artwork_url"
        case waveformURL = "waveform_url"
        case permalinkURL = "permalink_url"
        case tagList = "tag_list"
        case createdAt = "created_at"
        case playbackCount = "playback_count"
        case likesCount = "likes_count"
        case repostsCount = "reposts_count"
        case commentCount = "comment_count"
        case monetizationModel = "monetization_model"
        case trackAuthorization = "track_authorization"
    }

    public var durationSeconds: TimeInterval {
        TimeInterval(duration) / 1000.0
    }

    public var isPreviewOnly: Bool {
        if policy == "SNIP" { return true }
        if let transcodings = media?.transcodings, !transcodings.isEmpty {
            return transcodings.allSatisfy { $0.snipped == true }
        }
        return false
    }

    public var isGoPlus: Bool {
        policy == "SNIP" || monetizationModel == "SUB_HIGH_TIER"
    }

    public func artwork(size: ArtworkSize = .t500) -> URL? {
        soundCloudArtworkURL(from: artworkURL ?? user.avatarURL, size: size)
    }

    public var formattedDuration: String {
        formatTimeInterval(durationSeconds)
    }

    public var parsedTags: [String] {
        guard let tagList, !tagList.isEmpty else { return [] }
        var tags: [String] = []
        var current = ""
        var inQuotes = false
        for char in tagList {
            if char == "\"" {
                inQuotes.toggle()
            } else if char == " " && !inQuotes {
                if !current.isEmpty {
                    tags.append(current)
                    current = ""
                }
            } else {
                current.append(char)
            }
        }
        if !current.isEmpty { tags.append(current) }
        return tags
    }
}

/// Playlist responses often contain partial track stubs containing only `id` until hydrated via `/tracks?ids=...`.
public struct SCTrackStub: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let title: String?
    public let duration: Int?
    public let fullDuration: Int?
    public let artworkURL: String?
    public let waveformURL: String?
    public let permalinkURL: String?
    public let genre: String?
    public let tagList: String?
    public let description: String?
    public let createdAt: String?
    public let playbackCount: Int?
    public let likesCount: Int?
    public let repostsCount: Int?
    public let commentCount: Int?
    public let streamable: Bool?
    public let downloadable: Bool?
    public let policy: String?
    public let monetizationModel: String?
    public let trackAuthorization: String?
    public let media: SCMedia?
    public let user: SCUser?

    enum CodingKeys: String, CodingKey {
        case id, title, duration, genre, description, streamable, downloadable, policy, media, user
        case fullDuration = "full_duration"
        case artworkURL = "artwork_url"
        case waveformURL = "waveform_url"
        case permalinkURL = "permalink_url"
        case tagList = "tag_list"
        case createdAt = "created_at"
        case playbackCount = "playback_count"
        case likesCount = "likes_count"
        case repostsCount = "reposts_count"
        case commentCount = "comment_count"
        case monetizationModel = "monetization_model"
        case trackAuthorization = "track_authorization"
    }

    public var asFullTrack: SCTrack? {
        guard let title, let duration, let user else { return nil }
        return SCTrack(
            id: id,
            title: title,
            duration: duration,
            fullDuration: fullDuration,
            artworkURL: artworkURL,
            waveformURL: waveformURL,
            permalinkURL: permalinkURL,
            genre: genre,
            tagList: tagList,
            description: description,
            createdAt: createdAt,
            playbackCount: playbackCount,
            likesCount: likesCount,
            repostsCount: repostsCount,
            commentCount: commentCount,
            streamable: streamable,
            downloadable: downloadable,
            policy: policy,
            monetizationModel: monetizationModel,
            trackAuthorization: trackAuthorization,
            media: media,
            user: user
        )
    }
}

// MARK: - Playlist / System Playlist

public struct SCPlaylist: Identifiable, Hashable, Codable, Sendable {
    public let id: FlexibleID
    public let kind: String?
    public let title: String
    public let description: String?
    public let artworkURL: String?
    public let calculatedArtworkURL: String?
    public let permalinkURL: String?
    public let isAlbum: Bool?
    public let trackCount: Int?
    public let duration: Int?
    public let likesCount: Int?
    public let createdAt: String?
    public let user: SCUser?
    public let tracks: [SCTrackStub]?

    enum CodingKeys: String, CodingKey {
        case id, kind, title, description, duration, user, tracks
        case artworkURL = "artwork_url"
        case calculatedArtworkURL = "calculated_artwork_url"
        case permalinkURL = "permalink_url"
        case isAlbum = "is_album"
        case trackCount = "track_count"
        case likesCount = "likes_count"
        case createdAt = "created_at"
    }

    public var isSystemPlaylist: Bool {
        kind == "system-playlist"
    }

    public var effectiveTrackCount: Int {
        trackCount ?? tracks?.count ?? 0
    }

    public func artwork(size: ArtworkSize = .t500) -> URL? {
        let candidate = artworkURL
            ?? calculatedArtworkURL
            ?? tracks?.first(where: { $0.artworkURL != nil })?.artworkURL
            ?? user?.avatarURL
        return soundCloudArtworkURL(from: candidate, size: size)
    }

    public var subtitle: String {
        if let user {
            return user.displayName
        }
        return isSystemPlaylist ? "SoundCloud Curated" : "Playlist"
    }
}

// MARK: - Lossy Array Decoding Helper (Resilient to SoundCloud API v2 mixed/promo items)

private struct AnyCodableSkip: Decodable {}

private func decodeLossyArray<T: Decodable, K: CodingKey>(
    from container: KeyedDecodingContainer<K>,
    forKey key: K
) -> [T] {
    guard var unkeyed = try? container.nestedUnkeyedContainer(forKey: key) else {
        return []
    }
    var result: [T] = []
    while !unkeyed.isAtEnd {
        if let element = try? unkeyed.decode(T.self) {
            result.append(element)
        } else {
            _ = try? unkeyed.decode(AnyCodableSkip.self)
        }
    }
    return result
}

// MARK: - Mixed Selections (Discover)

public struct SCMixedSelectionsResponse: Codable, Sendable {
    public let collection: [SCSelection]
    public let nextHref: String?

    enum CodingKeys: String, CodingKey {
        case collection
        case nextHref = "next_href"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.collection = decodeLossyArray(from: container, forKey: .collection)
        self.nextHref = try container.decodeIfPresent(String.self, forKey: .nextHref)
    }
}

public struct SCSelection: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let title: String
    public let description: String?
    public let items: SCSelectionItems?

    enum CodingKeys: String, CodingKey {
        case id, urn, title, description, items
    }

    public init(id: String, title: String, description: String? = nil, items: SCSelectionItems? = nil) {
        self.id = id
        self.title = title
        self.description = description
        self.items = items
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let flexID = try? container.decode(FlexibleID.self, forKey: .id) {
            self.id = flexID.description
        } else if let urn = try? container.decode(String.self, forKey: .urn) {
            self.id = urn
        } else {
            self.id = UUID().uuidString
        }
        self.title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? "Curated Selection"
        self.description = try? container.decodeIfPresent(String.self, forKey: .description)
        self.items = try? container.decodeIfPresent(SCSelectionItems.self, forKey: .items)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(items, forKey: .items)
    }

    public var playlists: [SCPlaylist] {
        items?.collection ?? []
    }
}

public struct SCSelectionItems: Hashable, Codable, Sendable {
    public let collection: [SCPlaylist]

    enum CodingKeys: String, CodingKey {
        case collection
    }

    public init(collection: [SCPlaylist]) {
        self.collection = collection
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Lossily decode playlists; authenticated SoundCloud mixed-selections also include users/tracks/promos
        let raw: [SCPlaylist] = decodeLossyArray(from: container, forKey: .collection)
        self.collection = raw.filter { item in
            guard let kind = item.kind?.lowercased() else { return !item.title.isEmpty }
            return kind.contains("playlist") || kind.contains("album")
        }
    }
}

// MARK: - Comments (with Threaded Replies support)

public struct SCComment: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let body: String
    public let createdAt: String?
    public let timestamp: Int?
    public let trackID: Int?
    public let userID: Int?
    public let parentID: Int?
    public let user: SCUser

    enum CodingKeys: String, CodingKey {
        case id, body, timestamp, user
        case createdAt = "created_at"
        case trackID = "track_id"
        case userID = "user_id"
        case parentID = "parent_id"
    }

    public var timestampSeconds: TimeInterval? {
        guard let timestamp else { return nil }
        return TimeInterval(timestamp) / 1000.0
    }
}

// MARK: - Waveform

public struct SCWaveform: Codable, Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let samples: [Int]

    /// Downsamples the raw 1800-sample SoundCloud waveform into `targetCount` normalized bars (0.04...1.0).
    public func normalizedBars(count targetCount: Int) -> [Double] {
        guard !samples.isEmpty, targetCount > 0 else { return [] }
        let maxPeak = Double(max(height, samples.max() ?? 1, 1))
        let bucketSize = Double(samples.count) / Double(targetCount)
        var result: [Double] = []
        result.reserveCapacity(targetCount)
        for idx in 0..<targetCount {
            let start = Int(Double(idx) * bucketSize)
            let end = min(samples.count, max(start + 1, Int(Double(idx + 1) * bucketSize)))
            var peak = 0
            for i in start..<end {
                if samples[i] > peak { peak = samples[i] }
            }
            let normalized = max(0.06, min(1.0, Double(peak) / maxPeak))
            result.append(normalized)
        }
        return result
    }
}

// MARK: - Generic Paged Collection (Lossy so one malformed SoundCloud item never breaks a whole feed)

public struct SCCollection<T: Codable & Sendable>: Codable, Sendable {
    public let collection: [T]
    public let nextHref: String?
    public let totalResults: Int?

    enum CodingKeys: String, CodingKey {
        case collection
        case nextHref = "next_href"
        case totalResults = "total_results"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.collection = decodeLossyArray(from: container, forKey: .collection)
        self.nextHref = try? container.decodeIfPresent(String.self, forKey: .nextHref)
        self.totalResults = try? container.decodeIfPresent(Int.self, forKey: .totalResults)
    }
}

// MARK: - Stream & Like Wrappers

public struct SCStreamItem: Identifiable, Hashable, Codable, Sendable {
    public let type: String
    public let createdAt: String?
    public let user: SCUser?
    public let track: SCTrack?
    public let playlist: SCPlaylist?

    public var id: String {
        if let track { return "\(type)-track-\(track.id)-\(createdAt ?? "")" }
        if let playlist { return "\(type)-playlist-\(playlist.id.description)-\(createdAt ?? "")" }
        return "\(type)-\(createdAt ?? UUID().uuidString)"
    }

    public var isRepost: Bool {
        type.contains("repost")
    }

    enum CodingKeys: String, CodingKey {
        case type, user, track, playlist
        case createdAt = "created_at"
    }
}

public struct SCLikedTrackItem: Codable, Sendable {
    public let createdAt: String?
    public let track: SCTrack?
    enum CodingKeys: String, CodingKey {
        case createdAt = "created_at"
        case track
    }
}

public struct SCLikedPlaylistItem: Codable, Sendable {
    public let createdAt: String?
    public let playlist: SCPlaylist?
    enum CodingKeys: String, CodingKey {
        case createdAt = "created_at"
        case playlist
    }
}

public struct SCStreamURLResponse: Codable, Sendable {
    public let url: String
}

// MARK: - Resolve Result

public enum SCResolvedResource: Sendable {
    case track(SCTrack)
    case playlist(SCPlaylist)
    case user(SCUser)
}

// MARK: - Activity Notifications, Direct Messages & Cloud Play History

public struct SCPlayHistoryItem: Identifiable, Hashable, Codable, Sendable {
    public let playedAt: Int?
    public let track: SCTrack?

    public var id: String {
        "\(track?.id ?? 0)-\(playedAt ?? 0)"
    }

    enum CodingKeys: String, CodingKey {
        case playedAt = "played_at"
        case track
    }
}

public struct SCActivityItem: Identifiable, Hashable, Codable, Sendable {
    public let type: String?
    public let createdAt: String?
    public let user: SCUser?
    public let track: SCTrack?
    public let playlist: SCPlaylist?
    public let comment: SCComment?

    public var id: String {
        "\(type ?? "act")-\(createdAt ?? "")-\(user?.id ?? 0)-\(track?.id ?? 0)-\(comment?.id ?? 0)"
    }

    enum CodingKeys: String, CodingKey {
        case type, user, track, playlist, comment
        case createdAt = "created_at"
    }

    public var summaryText: String {
        let t = (type ?? "").lowercased()
        if t.contains("affiliation") || t.contains("follow") { return "started following you" }
        if t.contains("comment") { return "commented on your track" }
        if t.contains("repost") { return "reposted your track" }
        if t.contains("favoriting") || t.contains("like") { return "liked your track" }
        if t.contains("mention") { return "mentioned you" }
        return t.replacingOccurrences(of: "-", with: " ").capitalized
    }

    public var symbolName: String {
        let t = (type ?? "").lowercased()
        if t.contains("affiliation") || t.contains("follow") { return "person.badge.plus.fill" }
        if t.contains("comment") { return "bubble.left.fill" }
        if t.contains("repost") { return "arrow.2.squarepath" }
        if t.contains("favoriting") || t.contains("like") { return "heart.fill" }
        return "bell.fill"
    }
}

public struct SCConversation: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let read: Bool?
    public let lastMessageSentAt: String?
    public let summary: String?
    public let users: [SCUser]?
    public let lastMessage: SCMessage?

    enum CodingKeys: String, CodingKey {
        case id, read, summary, users
        case lastMessageSentAt = "last_message_sent_at"
        case lastMessage = "last_message"
    }

    public func otherUser(myUserID: Int?) -> SCUser? {
        guard let users else { return nil }
        return users.first(where: { $0.id != myUserID }) ?? users.first
    }
}

public struct SCMessage: Identifiable, Hashable, Codable, Sendable {
    public let id: FlexibleID?
    public let content: String?
    public let sentAt: String?
    public let sender: SCUser?
    public let senderID: Int?

    public var stableID: String {
        id?.description ?? "\(sentAt ?? "")-\(senderID ?? sender?.id ?? 0)-\(content?.prefix(12) ?? "")"
    }

    enum CodingKeys: String, CodingKey {
        case id, content, sender
        case sentAt = "sent_at"
        case senderID = "sender_id"
    }
}

// MARK: - Formatting Helpers

public func formatTimeInterval(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded(.down))
    let hours = total / 3600
    let mins = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, mins, secs)
    }
    return String(format: "%d:%02d", mins, secs)
}

public func formatCompactNumber(_ value: Int?) -> String {
    guard let value, value > 0 else { return "0" }
    if value >= 1_000_000 {
        return String(format: "%.1fM", Double(value) / 1_000_000.0)
    } else if value >= 1_000 {
        return String(format: "%.1fK", Double(value) / 1_000.0)
    }
    return "\(value)"
}
