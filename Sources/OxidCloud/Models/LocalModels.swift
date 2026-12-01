import Foundation

// MARK: - Local Playlists

public struct LocalPlaylist: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var description: String
    public var createdAt: Date
    public var updatedAt: Date
    public var tracks: [SCTrack]

    public init(
        id: UUID = UUID(),
        name: String,
        description: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        tracks: [SCTrack] = []
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.tracks = tracks
    }

    public var totalDuration: TimeInterval {
        tracks.reduce(0) { $0 + $1.durationSeconds }
    }
}

// MARK: - Cue Points

public struct CuePoint: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let trackID: Int
    public var timestamp: TimeInterval
    public var label: String
    public var colorHex: String
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        trackID: Int,
        timestamp: TimeInterval,
        label: String,
        colorHex: String = "#FF6B2B",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.trackID = trackID
        self.timestamp = timestamp
        self.label = label
        self.colorHex = colorHex
        self.createdAt = createdAt
    }
}

// MARK: - Listening History & Recap Stats

public struct ListeningEvent: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let track: SCTrack
    public let playedAt: Date
    public var listenedSeconds: TimeInterval

    public init(
        id: UUID = UUID(),
        track: SCTrack,
        playedAt: Date = Date(),
        listenedSeconds: TimeInterval = 0
    ) {
        self.id = id
        self.track = track
        self.playedAt = playedAt
        self.listenedSeconds = listenedSeconds
    }
}

public enum RecapTimeframe: String, CaseIterable, Identifiable, Sendable {
    case week = "This Week"
    case month = "This Month"
    case allTime = "All Time"

    public var id: String { rawValue }
}

public struct ListeningStats: Sendable {
    public let totalPlays: Int
    public let totalListeningSeconds: TimeInterval
    public let uniqueTracks: Int
    public let uniqueArtists: Int
    public let superlikeCount: Int
    public let peakListeningHour: Int?
    public let personaTitle: String
    public let personaSubtitle: String
    public let topArtists: [(name: String, plays: Int, artistID: Int)]
    public let topTracks: [(track: SCTrack, plays: Int)]
    public let topGenres: [(genre: String, plays: Int)]
}

// MARK: - Queue Item with Source Attribution

public struct QueuedTrack: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let track: SCTrack
    public let source: String

    public init(id: UUID = UUID(), track: SCTrack, source: String = "Queue") {
        self.id = id
        self.track = track
        self.source = source
    }
}

// MARK: - Synced Lyrics Models

public struct LyricLine: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let time: TimeInterval?
    public let text: String

    public init(id: UUID = UUID(), time: TimeInterval?, text: String) {
        self.id = id
        self.time = time
        self.text = text
    }
}

public struct TrackLyrics: Hashable, Codable, Sendable {
    public let trackID: Int
    public let title: String
    public let artist: String
    public let lines: [LyricLine]
    public let isSynced: Bool
    public let source: String
    public let rawLRC: String?

    public init(
        trackID: Int,
        title: String,
        artist: String,
        lines: [LyricLine],
        isSynced: Bool,
        source: String,
        rawLRC: String? = nil
    ) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.lines = lines
        self.isSynced = isSynced
        self.source = source
        self.rawLRC = rawLRC
    }
}

// MARK: - 10-Band EQ & Audio FX

public struct AudioDSPSettings: Hashable, Codable, Sendable {
    public static let bandFrequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    public static let bandLabels: [String] = ["32", "64", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"]

    public var isEQEnabled: Bool = false
    public var bandGains: [Float] = Array(repeating: 0, count: 10) // -12...12 dB
    public var presetName: String = "Flat"
    public var bassBoostDB: Float = 0       // 0...12 dB
    public var reverbMix: Float = 0         // 0...80 %
    public var is8DSpatialEnabled: Bool = false
    public var isSlowedReverbEnabled: Bool = false
    public var isNightcoreEnabled: Bool = false

    public init() {}

    public var requiresDSPGraph: Bool {
        let hasNonZeroEQ = isEQEnabled && bandGains.contains(where: { abs($0) > 0.15 })
        return hasNonZeroEQ
            || bassBoostDB > 0.15
            || reverbMix > 0.5
            || is8DSpatialEnabled
            || isSlowedReverbEnabled
            || isNightcoreEnabled
    }

    public static let presets: [(name: String, gains: [Float])] = [
        ("Flat",            [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("Bass Boost",      [6.5, 5.5, 4.0, 2.0, 0.5, 0, 0, 0.5, 1.0, 1.0]),
        ("Electronic Club", [5.0, 4.5, 2.0, 0, -1.0, 0.5, 2.5, 3.5, 4.0, 3.5]),
        ("Vocal Clarity",   [-2.0, -1.5, 0, 1.5, 3.5, 4.5, 3.5, 2.0, 0.5, -0.5]),
        ("Lo-Fi Warm",      [3.5, 4.0, 2.5, 1.5, 0.5, -1.0, -2.5, -4.0, -5.5, -6.5]),
        ("Acoustic",        [2.0, 1.5, 1.0, 0.5, 1.5, 1.5, 2.0, 2.5, 2.0, 1.5]),
        ("Treble Sparkle",  [-1.0, -0.5, 0, 0, 0.5, 1.5, 3.0, 4.5, 5.5, 6.0]),
        ("Late Night",      [-3.5, -2.0, 0.5, 2.0, 2.5, 2.0, 1.0, 0, -1.5, -2.5])
    ]
}

// MARK: - Oxid Wave Configuration

public enum WaveVibe: String, CaseIterable, Identifiable, Codable, Sendable {
    case energy = "Energy"
    case chill = "Chill"
    case focus = "Focus"
    case nightDrive = "Night Drive"
    case hype = "Hype"
    case melancholy = "Melancholy"
    case underground = "Underground"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .energy: return "bolt.fill"
        case .chill: return "cloud.moon.fill"
        case .focus: return "headphones"
        case .nightDrive: return "car.fill"
        case .hype: return "flame.fill"
        case .melancholy: return "drop.fill"
        case .underground: return "waveform.badge.magnifyingglass"
        }
    }

    public var searchHints: [String] {
        switch self {
        case .energy: return ["energetic", "upbeat", "club", "festival"]
        case .chill: return ["chill", "lofi", "downtempo", "smooth"]
        case .focus: return ["ambient", "instrumental", "study", "deep focus"]
        case .nightDrive: return ["synthwave", "night drive", "darkwave", "cyberpunk"]
        case .hype: return ["trap", "phonk", "banger", "bass"]
        case .melancholy: return ["sad", "melodic", "emotional", "indie"]
        case .underground: return ["underground", "boiler room", "bootleg", "remix"]
        }
    }
}

public enum WaveDiscoveryMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case familiar = "Familiar"
    case balanced = "Balanced"
    case discovery = "Pure Discovery"

    public var id: String { rawValue }
}

// MARK: - Moments Item

public struct MomentItem: Identifiable, Hashable, Sendable {
    public let id: Int
    public let track: SCTrack
    public let hookStartSeconds: TimeInterval
    public let hookDurationSeconds: TimeInterval
    public let waveform: SCWaveform?

    public init(track: SCTrack, hookStartSeconds: TimeInterval, hookDurationSeconds: TimeInterval = 30, waveform: SCWaveform? = nil) {
        self.id = track.id
        self.track = track
        self.hookStartSeconds = hookStartSeconds
        self.hookDurationSeconds = hookDurationSeconds
        self.waveform = waveform
    }
}

// MARK: - Offline Downloaded Track

public struct OfflineTrackRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: Int { track.id }
    public let track: SCTrack
    public let fileName: String
    public let fileSizeBytes: Int64
    public let downloadedAt: Date

    public init(track: SCTrack, fileName: String, fileSizeBytes: Int64, downloadedAt: Date = Date()) {
        self.track = track
        self.fileName = fileName
        self.fileSizeBytes = fileSizeBytes
        self.downloadedAt = downloadedAt
    }
}

// MARK: - Playback Controls & Preferences

public enum RepeatMode: String, CaseIterable, Codable, Sendable {
    case off = "Off"
    case all = "All"
    case one = "One"

    public var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    public var symbolName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

public enum AudioQualityPreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case high = "High (AAC 160k / HQ)"
    case balanced = "Balanced (Standard)"
    case dataSaver = "Data Saver (Low)"

    public var id: String { rawValue }
}

public enum OxidThemeID: String, CaseIterable, Codable, Sendable, Identifiable {
    case oxidAmber = "Oxid Amber"
    case obsidianCopper = "Obsidian Copper"
    case soundCloudClassic = "SoundCloud Flame"
    case crimsonNeon = "Crimson Neon"
    case midnightCobalt = "Midnight Cobalt"
    case amethystNight = "Amethyst Night"
    case emeraldStudio = "Emerald Studio"
    case arcticGraphite = "Arctic Graphite"

    public var id: String { rawValue }
}

// MARK: - Advanced Search Filters & Saved Official Stations

public enum SearchDurationFilter: String, CaseIterable, Identifiable, Sendable {
    case any = "Any Length"
    case short = "< 2 min"
    case medium = "2–10 min"
    case long = "10–30 min"
    case epic = "30+ min"

    public var id: String { rawValue }
    public var apiValue: String? {
        switch self {
        case .any: return nil
        case .short: return "short"
        case .medium: return "medium"
        case .long: return "long"
        case .epic: return "epic"
        }
    }
}

public enum SearchDateFilter: String, CaseIterable, Identifiable, Sendable {
    case any = "Anytime"
    case lastDay = "Past 24h"
    case lastWeek = "Past Week"
    case lastMonth = "Past Month"
    case lastYear = "Past Year"

    public var id: String { rawValue }
    public var apiValue: String? {
        switch self {
        case .any: return nil
        case .lastDay: return "last_day"
        case .lastWeek: return "last_week"
        case .lastMonth: return "last_month"
        case .lastYear: return "last_year"
        }
    }
}

public struct SearchTrackFilters: Equatable, Sendable {
    public var duration: SearchDurationFilter = .any
    public var createdAt: SearchDateFilter = .any
    public var genreOrTag: String = ""
    public var downloadableOnly: Bool = false

    public init() {}

    public var isActive: Bool {
        duration != .any || createdAt != .any || !genreOrTag.trimmingCharacters(in: .whitespaces).isEmpty || downloadableOnly
    }
}

public struct SavedStation: Identifiable, Hashable, Codable, Sendable {
    public let id: String // URN e.g. soundcloud:system-playlists:track-stations:123
    public let title: String
    public let subtitle: String
    public let artworkURL: String?
    public let kind: String // "track" or "artist"
    public let seedID: Int
    public let savedAt: Date

    public init(id: String, title: String, subtitle: String, artworkURL: String?, kind: String, seedID: Int, savedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.artworkURL = artworkURL
        self.kind = kind
        self.seedID = seedID
        self.savedAt = savedAt
    }
}

public enum SidebarDestination: Hashable, Sendable {
    case discover
    case wave
    case moments
    case stream
    case search
    case inbox
    case likes
    case superlikes
    case offline
    case playlists
    case history
    case stats
    case creatorStudio
    case localPlaylist(UUID)
}

public enum InspectorTab: String, CaseIterable, Sendable {
    case queue = "Queue"
    case lyrics = "Lyrics"
    case comments = "Comments"
    case info = "Cues & Info"
}
