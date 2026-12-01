import Foundation

/// Pure-Swift SoundCloud HLS fMP4 & progressive audio downloader powering both
/// true Offline Mode (saved tracks play without internet) and local file caching for CoreAudio DSP (EQ/FX).
@MainActor
@Observable
public final class OfflineDownloadService {
    public private(set) var offlineTracks: [OfflineTrackRecord] = []
    public private(set) var downloadingProgress: [Int: Double] = [:]
    public private(set) var lastDownloadError: String?

    private let offlineDir: URL
    private let dspCacheDir: URL
    private let indexURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())

        self.offlineDir = appSupport.appendingPathComponent("OxidCloud/Offline", isDirectory: true)
        self.dspCacheDir = caches.appendingPathComponent("OxidCloud/DSPCache", isDirectory: true)
        self.indexURL = appSupport.appendingPathComponent("OxidCloud/offline_index.json")

        try? FileManager.default.createDirectory(at: offlineDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: dspCacheDir, withIntermediateDirectories: true)

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        loadIndex()
    }

    public func isDownloaded(_ trackID: Int) -> Bool {
        localOfflineURL(for: trackID) != nil
    }

    public func isDownloading(_ trackID: Int) -> Bool {
        downloadingProgress[trackID] != nil
    }

    public func localOfflineURL(for trackID: Int) -> URL? {
        guard let record = offlineTracks.first(where: { $0.track.id == trackID }) else { return nil }
        let url = offlineDir.appendingPathComponent(record.fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public var totalOfflineBytes: Int64 {
        offlineTracks.reduce(0) { $0 + $1.fileSizeBytes }
    }

    public var formattedTotalOfflineSize: String {
        ByteCountFormatter.string(fromByteCount: totalOfflineBytes, countStyle: .file)
    }

    /// Downloads a track permanently for Offline Mode.
    public func downloadTrack(_ track: SCTrack, quality: AudioQualityPreference = .high) async throws -> URL {
        if let existing = localOfflineURL(for: track.id) {
            return existing
        }
        downloadingProgress[track.id] = 0.05
        lastDownloadError = nil

        do {
            let streamURL = try await SoundCloudAPI.shared.resolveStreamURL(for: track, quality: quality)
            let targetFileName = "track_\(track.id).m4a"
            let destination = offlineDir.appendingPathComponent(targetFileName)

            let byteCount = try await Self.fetchAudioFile(from: streamURL, to: destination) { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.downloadingProgress[track.id] = progress
                }
            }

            let record = OfflineTrackRecord(track: track, fileName: targetFileName, fileSizeBytes: byteCount)
            offlineTracks.removeAll { $0.track.id == track.id }
            offlineTracks.insert(record, at: 0)
            downloadingProgress.removeValue(forKey: track.id)
            saveIndex()
            await DiagnosticsLogger.shared.log("Downloaded offline track \(track.id) (\(byteCount) bytes)", category: "OFFLINE")
            return destination
        } catch {
            downloadingProgress.removeValue(forKey: track.id)
            lastDownloadError = error.localizedDescription
            await DiagnosticsLogger.shared.log("Offline download failed for \(track.id): \(error.localizedDescription)", category: "OFFLINE", level: "ERROR")
            throw error
        }
    }

    /// Fetches a track into temporary DSP cache (or returns its offline file if already saved)
    /// so CoreAudio `AVAudioEngine` can apply real-time 10-band EQ, Reverb, Bass Boost, and 8D Spatial Audio.
    public func ensureLocalAudioFileForDSP(track: SCTrack, quality: AudioQualityPreference = .high) async throws -> URL {
        if let offline = localOfflineURL(for: track.id) {
            return offline
        }
        let cachedURL = dspCacheDir.appendingPathComponent("dsp_\(track.id).m4a")
        if FileManager.default.fileExists(atPath: cachedURL.path),
           let attrs = try? FileManager.default.attributesOfItem(atPath: cachedURL.path),
           let size = attrs[.size] as? Int64, size > 10_000 {
            return cachedURL
        }
        let streamURL = try await SoundCloudAPI.shared.resolveStreamURL(for: track, quality: quality)
        _ = try await Self.fetchAudioFile(from: streamURL, to: cachedURL, onProgress: nil)
        pruneDSPCacheIfNeeded()
        return cachedURL
    }

    public func removeOfflineTrack(trackID: Int) {
        if let record = offlineTracks.first(where: { $0.track.id == trackID }) {
            let fileURL = offlineDir.appendingPathComponent(record.fileName)
            try? FileManager.default.removeItem(at: fileURL)
        }
        offlineTracks.removeAll { $0.track.id == trackID }
        saveIndex()
    }

    public func clearAllOffline() {
        for record in offlineTracks {
            try? FileManager.default.removeItem(at: offlineDir.appendingPathComponent(record.fileName))
        }
        offlineTracks.removeAll()
        saveIndex()
    }

    public func clearDSPCache() {
        if let items = try? FileManager.default.contentsOfDirectory(at: dspCacheDir, includingPropertiesForKeys: nil) {
            for item in items {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }

    // MARK: - HLS fMP4 & Progressive Fetcher (Zero External Dependencies)

    private nonisolated static func fetchAudioFile(
        from streamURL: URL,
        to destination: URL,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> Int64 {
        let session = URLSession.shared
        let (initialData, response) = try await session.data(from: streamURL)
        let mime = (response as? HTTPURLResponse)?.mimeType?.lowercased() ?? ""
        let pathLower = streamURL.path.lowercased()

        // Direct progressive audio file
        if !pathLower.contains(".m3u8") && !mime.contains("mpegurl") {
            let temp = destination.appendingPathExtension("part")
            try initialData.write(to: temp, options: .atomic)
            if FileManager.default.fileExists(atPath: destination.path) {
                try? FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: temp, to: destination)
            onProgress?(1.0)
            return Int64(initialData.count)
        }

        // Parse M3U8 playlist (fMP4 init.mp4 + dataXXX.m4s segments OR MPEG-TS/MP3 segments)
        guard let playlistText = String(data: initialData, encoding: .utf8) else {
            throw SoundCloudAPIError.noPlayableStream
        }

        var segmentURLs: [URL] = []
        for rawLine in playlistText.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("#EXT-X-MAP:"), let uriRange = line.range(of: "URI=\"") {
                let after = line[uriRange.upperBound...]
                if let endQuote = after.firstIndex(of: "\"") {
                    let uriStr = String(after[..<endQuote])
                    if let url = URL(string: uriStr, relativeTo: streamURL) {
                        segmentURLs.insert(url, at: 0)
                    }
                }
            } else if !line.isEmpty && !line.hasPrefix("#") {
                if let url = URL(string: line, relativeTo: streamURL) {
                    segmentURLs.append(url)
                }
            }
        }

        guard !segmentURLs.isEmpty else {
            throw SoundCloudAPIError.noPlayableStream
        }

        // Download segments concurrently (bounded to 6 parallel workers) preserving exact order
        let total = segmentURLs.count
        var orderedData = Array<Data?>(repeating: nil, count: total)
        let batchSize = 6
        var completed = 0

        for batchStart in stride(from: 0, to: total, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, total)
            try await withThrowingTaskGroup(of: (Int, Data).self) { group in
                for idx in batchStart..<batchEnd {
                    let segURL = segmentURLs[idx]
                    group.addTask {
                        let (data, _) = try await session.data(from: segURL)
                        return (idx, data)
                    }
                }
                for try await (idx, data) in group {
                    orderedData[idx] = data
                    completed += 1
                    onProgress?(0.08 + 0.88 * (Double(completed) / Double(total)))
                }
            }
        }

        var combined = Data()
        let totalEstimate = orderedData.reduce(0) { $0 + ($1?.count ?? 0) }
        combined.reserveCapacity(totalEstimate)
        for chunk in orderedData {
            if let chunk { combined.append(chunk) }
        }

        let temp = destination.appendingPathExtension("part")
        try combined.write(to: temp, options: .atomic)
        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: temp, to: destination)
        onProgress?(1.0)
        return Int64(combined.count)
    }

    private func pruneDSPCacheIfNeeded() {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dspCacheDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ), items.count > 25 else { return }

        let sorted = items.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        for stale in sorted.prefix(items.count - 20) {
            try? FileManager.default.removeItem(at: stale)
        }
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? decoder.decode([OfflineTrackRecord].self, from: data) else {
            return
        }
        self.offlineTracks = decoded.filter {
            FileManager.default.fileExists(atPath: offlineDir.appendingPathComponent($0.fileName).path)
        }
    }

    private func saveIndex() {
        if let data = try? encoder.encode(offlineTracks) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}
