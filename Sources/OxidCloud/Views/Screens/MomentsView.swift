import SwiftUI

/// Moments — "30 seconds to fall for it".
/// Analyzes each track's 1800-sample SoundCloud waveform to locate its peak-energy 30-second hook,
/// loops it automatically, and lets you seamlessly jump into the full track from that exact second!
public struct MomentsView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var moments: [MomentItem] = []
    @State private var currentIndex = 0
    @State private var isLoading = false

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var activeMoment: MomentItem? {
        guard moments.indices.contains(currentIndex) else { return nil }
        return moments[currentIndex]
    }

    public var body: some View {
        ZStack {
            // Dynamic blurred ambient backdrop matching active moment
            if activeMoment != nil {
                LinearGradient(
                    colors: [
                        appState.player.dominantArtworkColor.opacity(0.36),
                        palette.canvas,
                        palette.canvas
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            } else {
                palette.canvas.ignoresSafeArea()
            }

            VStack(spacing: 18) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.heart.fill")
                                .foregroundStyle(palette.accent)
                            Text("MOMENTS")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(1.4)
                                .foregroundStyle(palette.accentSecondary)
                        }
                        Text("Best 30 seconds of every track")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)
                    }

                    Spacer()

                    Button {
                        Task { await loadMoments(force: true) }
                    } label: {
                        Label("Fresh Feed", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                }
                .padding(.horizontal, 28)
                .padding(.top, 20)

                if isLoading && moments.isEmpty {
                    Spacer()
                    ProgressView("Finding peak 30-second hooks…")
                    Spacer()
                } else if let moment = activeMoment {
                    Spacer(minLength: 6)

                    // Center Moment Card
                    momentCard(moment)

                    // Prev / Next Feed Controls
                    HStack(spacing: 14) {
                        Button {
                            goToIndex(currentIndex - 1)
                        } label: {
                            Label("Previous", systemImage: "arrow.up")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                        .disabled(currentIndex == 0)

                        Text("\(currentIndex + 1) / \(moments.count)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.textMuted)
                            .frame(width: 64)

                        Button {
                            goToIndex(currentIndex + 1)
                        } label: {
                            Label("Next Moment", systemImage: "arrow.down")
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                        .disabled(currentIndex >= moments.count - 1)
                    }

                    Spacer(minLength: 14)
                } else {
                    Spacer()
                    ContentUnavailableView("No Moments Available", systemImage: "bolt.heart")
                    Spacer()
                }
            }
        }
        .task {
            if moments.isEmpty {
                await loadMoments(force: false)
            }
        }
    }

    private func momentCard(_ moment: MomentItem) -> some View {
        let track = moment.track
        let player = appState.player
        let isPlayingThis = player.currentTrack?.id == track.id
        let isLiked = appState.isTrackLiked(track.id)
        let isSuperliked = appState.isTrackSuperliked(track.id)
        let hookEnd = min(track.durationSeconds, moment.hookStartSeconds + moment.hookDurationSeconds)
        let hookProgress: Double = {
            guard isPlayingThis, moment.hookDurationSeconds > 0 else { return 0 }
            return max(0, min(1, (player.currentTime - moment.hookStartSeconds) / moment.hookDurationSeconds))
        }()

        return HStack(spacing: 28) {
            // Artwork + Live Hook Ring
            ZStack(alignment: .bottomLeading) {
                ArtworkView(url: track.artwork(size: .t500), cornerRadius: 20)
                    .frame(width: 260, height: 260)
                    .shadow(color: .black.opacity(0.55), radius: 26, y: 12)

                HStack(spacing: 5) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 10))
                    Text("PEAK \(formatTimeInterval(moment.hookStartSeconds))–\(formatTimeInterval(hookEnd))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.75)))
                .padding(12)
            }

            // Right details & hook controls
            VStack(alignment: .leading, spacing: 14) {
                if let genre = track.genre, !genre.isEmpty {
                    Text(genre.uppercased())
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(palette.accentSecondary)
                }

                Text(track.title)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(2)

                Button {
                    appState.openArtist(track.user)
                } label: {
                    HStack(spacing: 7) {
                        ArtworkView(url: track.user.avatar(size: .large), cornerRadius: 12, fallbackIcon: "person.fill")
                            .frame(width: 24, height: 24)
                        Text(track.user.displayName)
                            .font(.system(size: 14.5, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                // 30-Second Hook Progress Bar
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.surfaceElevated)
                            Capsule()
                                .fill(palette.accentGradient)
                                .frame(width: geo.size.width * hookProgress)
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        Text(isPlayingThis ? "Looping 30s peak highlight" : "Tap Play Hook to preview")
                        Spacer()
                        Text("\(formatCompactNumber(track.playbackCount)) plays")
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textMuted)
                }

                // Primary Actions
                HStack(spacing: 10) {
                    Button {
                        if isPlayingThis && player.isMomentPreviewActive {
                            player.continueFullTrackFromMoment()
                            appState.showToast(icon: "play.circle.fill", text: "Continuing full track from \(formatTimeInterval(player.currentTime))")
                        } else {
                            player.playMoment(moment)
                        }
                    } label: {
                        Label(
                            isPlayingThis && player.isMomentPreviewActive ? "Play Full Track From Here" : "Play 30s Hook",
                            systemImage: isPlayingThis && player.isMomentPreviewActive ? "play.circle.fill" : "bolt.fill"
                        )
                    }
                    .buttonStyle(OxidPrimaryButtonStyle(palette: palette))

                    if !isPlayingThis {
                        Button {
                            player.play(track: track, source: "Moments · Full Track")
                        } label: {
                            Text("Full Track")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }
                }

                // Reaction Buttons: Like, Superlike (3×), Queue, Offline
                HStack(spacing: 10) {
                    Button {
                        appState.toggleLike(for: track)
                    } label: {
                        Label(isLiked ? "Liked" : "Like", systemImage: isLiked ? "heart.fill" : "heart")
                            .foregroundStyle(isLiked ? palette.accent : palette.textPrimary)
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                    Button {
                        appState.toggleSuperlike(for: track)
                    } label: {
                        Label(isSuperliked ? "Superliked" : "Superlike", systemImage: isSuperliked ? "star.fill" : "star")
                            .foregroundStyle(isSuperliked ? Color(hex: "#FBBF24") : palette.textPrimary)
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                    Button {
                        appState.toggleRepost(for: track)
                    } label: {
                        let reposted = appState.isTrackReposted(track.id)
                        Image(systemName: "arrow.2.squarepath")
                            .foregroundStyle(reposted ? Color(hex: "#10B981") : palette.textPrimary)
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .help("Repost on SoundCloud")

                    Button {
                        appState.downloadTrackOffline(track)
                    } label: {
                        let saved = appState.offline.isDownloaded(track.id)
                        Image(systemName: saved ? "checkmark.icloud.fill" : "arrow.down.circle")
                            .foregroundStyle(saved ? Color(hex: "#10B981") : palette.textPrimary)
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .help("Save for Offline")

                    ShareMenuButton(
                        title: track.title,
                        urlString: track.permalinkURL,
                        currentTimestamp: moment.hookStartSeconds,
                        palette: palette,
                        pillStyle: true
                    )
                }
            }
            .frame(maxWidth: 420, alignment: .leading)
        }
        .padding(28)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(palette.surface.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(palette.accent.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 30, y: 12)
        )
        .padding(.horizontal, 28)
    }

    private func goToIndex(_ idx: Int) {
        guard moments.indices.contains(idx) else { return }
        currentIndex = idx
        appState.player.playMoment(moments[idx])
    }

    private func loadMoments(force: Bool) async {
        isLoading = true
        defer { isLoading = false }

        var sourceTracks: [SCTrack] = []
        if !force, !appState.featuredTracks.isEmpty {
            sourceTracks.append(contentsOf: appState.featuredTracks)
        }

        // Mix in related tracks from superlikes/likes or fresh discovery
        if let seed = (appState.library.superlikedTracks.first ?? appState.allLikedTracks.first),
           let related = try? await SoundCloudAPI.shared.fetchRelatedTracks(trackID: seed.id, limit: 14) {
            sourceTracks.append(contentsOf: related)
        }

        let queries = ["electronic", "phonk", "techno", "lofi", "hip hop", "drum and bass"]
        let q = queries.randomElement() ?? "electronic"
        if let search = try? await SoundCloudAPI.shared.searchTracks(query: q, limit: 14) {
            sourceTracks.append(contentsOf: search.collection)
        }

        var seen = Set<Int>()
        let candidates = sourceTracks.filter { t in
            seen.insert(t.id).inserted && t.durationSeconds >= 45 && !t.isPreviewOnly
        }.shuffled().prefix(16)

        var built: [MomentItem] = []
        for track in candidates {
            let hookStart = await computePeakHookStart(for: track)
            built.append(MomentItem(track: track, hookStartSeconds: hookStart, hookDurationSeconds: 30))
        }

        self.moments = built
        self.currentIndex = 0
        if let first = built.first {
            appState.player.playMoment(first)
        }
    }

    /// Scans the track's 1800-sample waveform for the highest-energy 30-second sliding window (the drop / chorus!).
    private func computePeakHookStart(for track: SCTrack) async -> TimeInterval {
        let totalDur = track.durationSeconds
        guard totalDur > 40 else { return 0 }
        let fallback = min(totalDur - 30, max(12, totalDur * 0.34))

        guard let waveURL = track.waveformURL,
              let wf = try? await SoundCloudAPI.shared.fetchWaveform(urlString: waveURL),
              wf.samples.count >= 60 else {
            return fallback
        }

        let count = wf.samples.count
        let windowSamples = max(10, Int((30.0 / totalDur) * Double(count)))
        let minIdx = Int(Double(count) * 0.14) // skip quiet intros
        let maxIdx = max(minIdx + 1, count - windowSamples - Int(Double(count) * 0.08))
        guard maxIdx > minIdx else { return fallback }

        var windowSum = 0
        for i in minIdx..<min(count, minIdx + windowSamples) {
            windowSum += wf.samples[i]
        }
        var bestSum = windowSum
        var bestStart = minIdx

        for i in (minIdx + 1)..<maxIdx {
            windowSum -= wf.samples[i - 1]
            windowSum += wf.samples[i + windowSamples - 1]
            if windowSum > bestSum {
                bestSum = windowSum
                bestStart = i
            }
        }

        return (Double(bestStart) / Double(count)) * totalDur
    }
}
