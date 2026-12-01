import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Imports playlists from Spotify public playlist URLs, `.m3u` / `.txt` files,
/// or pasted tracklists (`Artist - Track`), matching every song automatically on SoundCloud!
public struct PlaylistImportView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    public let palette: OxidPalette

    @State private var playlistName = "Imported Playlist"
    @State private var spotifyURL = ""
    @State private var rawTracklist = ""
    @State private var isImporting = false
    @State private var progress: Double = 0
    @State private var statusMessage = ""
    @State private var matchedCount = 0
    @State private var totalQueries = 0
    @State private var errorMessage: String?

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Import Playlist to OxidCloud")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.textPrimary)
                    Text("Import from Spotify playlist URLs, M3U files, or pasted Artist – Track lists")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Target Oxid Playlist Name")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                TextField("My Imported Mix", text: $playlistName)
                    .textFieldStyle(.plain)
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))
            }

            // Spotify URL Extractor
            VStack(alignment: .leading, spacing: 6) {
                Text("Spotify Playlist URL (optional)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.textSecondary)
                HStack(spacing: 8) {
                    TextField("https://open.spotify.com/playlist/…", text: $spotifyURL)
                        .textFieldStyle(.plain)
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))
                    Button("Fetch Tracks") {
                        Task { await fetchSpotifyEmbedTracks() }
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .disabled(spotifyURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImporting)
                }
            }

            // Manual / M3U Tracklist
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Tracks (one per line: Artist - Title)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.textSecondary)
                    Spacer()
                    Button {
                        pickFile()
                    } label: {
                        Label("Load .m3u / .txt", systemImage: "doc.text")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.accent)
                }

                TextEditor(text: $rawTracklist)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                    .frame(height: 175)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange)
            }

            if isImporting || !statusMessage.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if isImporting {
                        ProgressView(value: progress)
                            .tint(palette.accent)
                    }
                    Text(statusMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                }
            }

            HStack {
                Spacer()
                Button {
                    Task { await runSoundCloudMatchAndImport() }
                } label: {
                    if isImporting {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(.white)
                            Text("Matching \(matchedCount)/\(totalQueries)…")
                        }
                    } else {
                        Label("Match on SoundCloud & Create Playlist", systemImage: "square.and.arrow.down")
                    }
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(rawTracklist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImporting)
            }
        }
        .padding(22)
        .frame(width: 560)
        .background(palette.surface)
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .text]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url,
           let content = try? String(contentsOf: url, encoding: .utf8) {
            let parsed = Self.parseTrackLines(from: content)
            rawTracklist = parsed.joined(separator: "\n")
            if playlistName == "Imported Playlist" {
                playlistName = url.deletingPathExtension().lastPathComponent
            }
            statusMessage = "Loaded \(parsed.count) lines from \(url.lastPathComponent)"
        }
    }

    private func fetchSpotifyEmbedTracks() async {
        errorMessage = nil
        let raw = spotifyURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let idRange = raw.range(of: #"playlist/([a-zA-Z0-9]+)"#, options: .regularExpression) else {
            errorMessage = "Enter a valid Spotify playlist URL (e.g. https://open.spotify.com/playlist/…)"
            return
        }
        let playlistID = String(raw[idRange]).replacingOccurrences(of: "playlist/", with: "")
        guard let embedURL = URL(string: "https://open.spotify.com/embed/playlist/\(playlistID)") else { return }

        statusMessage = "Fetching public Spotify playlist metadata…"
        do {
            var req = URLRequest(url: embedURL)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let html = String(data: data, encoding: .utf8) else {
                errorMessage = "Could not read Spotify playlist page."
                return
            }

            // Spotify embed embeds __NEXT_DATA__ JSON with trackList [{title, subtitle}]
            guard let start = html.range(of: #"<script id="__NEXT_DATA__" type="application/json">"#)?.upperBound,
                  let end = html[start...].range(of: "</script>")?.lowerBound,
                  let jsonData = String(html[start..<end]).data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                  let props = root["props"] as? [String: Any],
                  let pageProps = props["pageProps"] as? [String: Any],
                  let state = pageProps["state"] as? [String: Any],
                  let stateData = state["data"] as? [String: Any],
                  let entity = stateData["entity"] as? [String: Any],
                  let trackList = entity["trackList"] as? [[String: Any]] else {
                errorMessage = "Could not extract tracks from that Spotify playlist (make sure it is public)."
                return
            }

            if let name = entity["name"] as? String, !name.isEmpty {
                playlistName = name
            }

            let lines: [String] = trackList.compactMap { item in
                let title = (item["title"] as? String) ?? ""
                let subtitle = (item["subtitle"] as? String) ?? ""
                guard !title.isEmpty else { return nil }
                return subtitle.isEmpty ? title : "\(subtitle) - \(title)"
            }

            rawTracklist = lines.joined(separator: "\n")
            statusMessage = "Fetched \(lines.count) tracks from Spotify! Click Match & Create below."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func runSoundCloudMatchAndImport() async {
        let queries = Self.parseTrackLines(from: rawTracklist)
        guard !queries.isEmpty else { return }

        isImporting = true
        errorMessage = nil
        matchedCount = 0
        totalQueries = queries.count
        progress = 0

        var matchedTracks: [SCTrack] = []
        var seen = Set<Int>()

        for (idx, query) in queries.enumerated() {
            statusMessage = "Matching (\(idx + 1)/\(queries.count)): \(query)"
            if let res = try? await SoundCloudAPI.shared.searchTracks(query: query, limit: 3),
               let best = res.collection.first(where: { !$0.isPreviewOnly }) ?? res.collection.first,
               seen.insert(best.id).inserted {
                matchedTracks.append(best)
                matchedCount = matchedTracks.count
            }
            progress = Double(idx + 1) / Double(queries.count)
        }

        isImporting = false

        guard !matchedTracks.isEmpty else {
            errorMessage = "No matching tracks were found on SoundCloud."
            return
        }

        let created = appState.library.createPlaylist(
            name: playlistName,
            description: "Imported \(matchedTracks.count) of \(queries.count) tracks",
            initialTracks: matchedTracks
        )
        appState.openLocalPlaylist(created.id)
        appState.showToast(icon: "checkmark.circle.fill", text: "Imported \(matchedTracks.count) tracks into \"\(created.name)\"")
        dismiss()
    }

    nonisolated public static func parseTrackLines(from raw: String) -> [String] {
        raw.components(separatedBy: .newlines).compactMap { line in
            var trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return nil }
            if trimmed.hasPrefix("#EXTINF:") {
                if let comma = trimmed.firstIndex(of: ",") {
                    trimmed = String(trimmed[trimmed.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
                } else {
                    return nil
                }
            } else if trimmed.hasPrefix("#") || trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") || trimmed.hasPrefix("/") {
                return nil
            }
            return trimmed.isEmpty ? nil : trimmed
        }
    }
}
