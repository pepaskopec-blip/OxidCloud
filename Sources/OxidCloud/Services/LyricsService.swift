import Foundation

/// Fetches time-synced LRC & plain lyrics from LRCLIB with SoundCloud title normalization,
/// manual search, and LRC parser for custom user-pasted lyrics.
public actor LyricsService {
    public static let shared = LyricsService()

    private struct LRCLibResult: Decodable {
        let id: Int?
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    private var cache: [Int: TrackLyrics] = [:]

    public init() {}

    public func fetchLyrics(for track: SCTrack) async -> TrackLyrics? {
        if let cached = cache[track.id] {
            return cached
        }

        let (guessedArtist, guessedTitle) = parseArtistAndTitle(from: track)
        var queries: [String] = []
        if !guessedArtist.isEmpty && !guessedTitle.isEmpty {
            queries.append("\(guessedArtist) \(guessedTitle)")
        }
        if !guessedTitle.isEmpty {
            queries.append(guessedTitle)
        }

        for query in queries {
            if let matches = try? await queryLRCLib(query: query), !matches.isEmpty {
                let best = pickBestMatch(from: matches, targetDuration: track.durationSeconds)
                if let parsed = convert(best, forTrackID: track.id) {
                    cache[track.id] = parsed
                    return parsed
                }
            }
        }
        return nil
    }

    public func searchLyrics(query: String, forTrackID trackID: Int) async -> [TrackLyrics] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard let matches = try? await queryLRCLib(query: trimmed) else { return [] }
        return matches.prefix(10).compactMap { convert($0, forTrackID: trackID) }
    }

    public nonisolated static func parseCustomLyrics(rawText: String, track: SCTrack) -> TrackLyrics {
        let parsed = parseLRC(rawText)
        let hasSynced = parsed.contains(where: { $0.time != nil })
        return TrackLyrics(
            trackID: track.id,
            title: track.title,
            artist: track.user.displayName,
            lines: parsed,
            isSynced: hasSynced,
            source: "Custom",
            rawLRC: rawText
        )
    }

    public nonisolated static func parseLRC(_ text: String) -> [LyricLine] {
        let rawLines = text.components(separatedBy: .newlines)
        let pattern = #"^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)$"#
        let regex = try? NSRegularExpression(pattern: pattern)

        var output: [LyricLine] = []
        for raw in rawLines {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            // Skip metadata headers like [ar:...], [ti:...]
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") && !trimmed.dropFirst().prefix(1).allSatisfy(\.isNumber) {
                continue
            }
            if let regex,
               let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
               match.numberOfRanges >= 5,
               let minR = Range(match.range(at: 1), in: trimmed),
               let secR = Range(match.range(at: 2), in: trimmed),
               let bodyR = Range(match.range(at: 4), in: trimmed) {
                let mins = Double(trimmed[minR]) ?? 0
                let secs = Double(trimmed[secR]) ?? 0
                var frac: Double = 0
                if match.range(at: 3).location != NSNotFound, let fracR = Range(match.range(at: 3), in: trimmed) {
                    let fracStr = String(trimmed[fracR])
                    let denom = pow(10.0, Double(fracStr.count))
                    frac = (Double(fracStr) ?? 0) / denom
                }
                let timestamp = mins * 60 + secs + frac
                let body = String(trimmed[bodyR]).trimmingCharacters(in: .whitespaces)
                if !body.isEmpty {
                    output.append(LyricLine(time: timestamp, text: body))
                }
            } else {
                output.append(LyricLine(time: nil, text: trimmed))
            }
        }
        return output
    }

    // MARK: - Internal Helpers

    private func queryLRCLib(query: String) async throws -> [LRCLibResult] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("OxidCloud/2.0 (macOS Native Swift Client)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode([LRCLibResult].self, from: data)
    }

    private func pickBestMatch(from results: [LRCLibResult], targetDuration: TimeInterval) -> LRCLibResult {
        let scored = results.sorted { a, b in
            let aSync = (a.syncedLyrics?.isEmpty == false) ? 200.0 : 0.0
            let bSync = (b.syncedLyrics?.isEmpty == false) ? 200.0 : 0.0
            let aDiff = abs((a.duration ?? targetDuration) - targetDuration)
            let bDiff = abs((b.duration ?? targetDuration) - targetDuration)
            return (aSync - aDiff) > (bSync - bDiff)
        }
        return scored[0]
    }

    private func convert(_ item: LRCLibResult, forTrackID trackID: Int) -> TrackLyrics? {
        if let synced = item.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = Self.parseLRC(synced)
            if !lines.isEmpty {
                return TrackLyrics(
                    trackID: trackID,
                    title: item.trackName ?? "",
                    artist: item.artistName ?? "",
                    lines: lines,
                    isSynced: true,
                    source: "LRCLIB Synced",
                    rawLRC: synced
                )
            }
        }
        if let plain = item.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = Self.parseLRC(plain)
            if !lines.isEmpty {
                return TrackLyrics(
                    trackID: trackID,
                    title: item.trackName ?? "",
                    artist: item.artistName ?? "",
                    lines: lines,
                    isSynced: false,
                    source: "LRCLIB",
                    rawLRC: plain
                )
            }
        }
        return nil
    }

    private func parseArtistAndTitle(from track: SCTrack) -> (artist: String, title: String) {
        var cleanTitle = track.title
        // Strip bracketed annotations like [prod. xyz], (Official Audio), (Slowed), etc.
        let noisePatterns = [
            #"\[[^\]]*\]"#,
            #"\((?i:official|audio|video|lyric|lyrics|hq|hd|prod\.|free|remix|edit|slowed|reverb|bass|extended)[^)]*\)"#,
            #"(?i)\b(feat\.|ft\.|prod\. by|prod\.)\b.*$"#
        ]
        for p in noisePatterns {
            if let regex = try? NSRegularExpression(pattern: p) {
                let range = NSRange(cleanTitle.startIndex..., in: cleanTitle)
                cleanTitle = regex.stringByReplacingMatches(in: cleanTitle, range: range, withTemplate: "")
            }
        }
        cleanTitle = cleanTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        // SoundCloud uploads often format titles as "Artist - Track Title"
        if let range = cleanTitle.range(of: " - ") {
            let left = String(cleanTitle[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(cleanTitle[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !left.isEmpty && !right.isEmpty {
                return (left, right)
            }
        }
        return (track.user.displayName, cleanTitle)
    }
}
