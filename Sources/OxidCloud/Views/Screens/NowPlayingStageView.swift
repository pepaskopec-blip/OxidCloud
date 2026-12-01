import SwiftUI

/// Immersive full-window "Oxid Stage" ambient Now Playing experience with dynamic artwork lighting,
/// large interactive SoundCloud waveform, reactive frequency visualizer, timed comments, and related radio.
public struct NowPlayingStageView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var showLyricsPanel = false

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        let player = appState.player

        ZStack {
            // Dynamic artwork-reactive studio lighting backdrop
            LinearGradient(
                colors: [
                    player.dominantArtworkColor.opacity(0.45),
                    palette.canvas.opacity(0.94),
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [player.dominantArtworkColor.opacity(0.32), .clear],
                center: .top,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                // Top Stage Bar
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(palette.accentSecondary)
                        Text("OXID STAGE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.6)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                            appState.showStageOverlay = false
                        }
                    } label: {
                        Label("Exit Stage", systemImage: "chevron.down")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 28)
                .padding(.top, 20)

                if let track = player.currentTrack {
                    HStack(alignment: .center, spacing: 36) {
                        // Left: Hero Artwork + Ambient Reactive Spectrum
                        VStack(spacing: 18) {
                            ArtworkView(url: track.artwork(size: .t500), cornerRadius: 22)
                                .frame(width: 280, height: 280)
                                .shadow(color: player.dominantArtworkColor.opacity(0.55), radius: 38, y: 16)
                                .scaleEffect(player.isPlaying ? 1.0 : 0.94)
                                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: player.isPlaying)

                            StageSpectrumBar(
                                waveform: player.currentWaveform,
                                progress: player.duration > 0 ? player.currentTime / player.duration : 0,
                                isPlaying: player.isPlaying,
                                color: palette.accent,
                                secondary: palette.accentSecondary
                            )
                            .frame(width: 280, height: 32)
                        }

                        // Right: Track Title, Artist, Giant Waveform, Active Timed Comment & Cues
                        VStack(alignment: .leading, spacing: 18) {
                            VStack(alignment: .leading, spacing: 6) {
                                if let genre = track.genre, !genre.isEmpty {
                                    Text(genre.uppercased())
                                        .font(.system(size: 10.5, weight: .bold))
                                        .tracking(1.3)
                                        .foregroundStyle(palette.accentSecondary)
                                }

                                Text(track.title)
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)

                                Button {
                                    appState.openArtist(track.user)
                                } label: {
                                    HStack(spacing: 6) {
                                        ArtworkView(url: track.user.avatar(size: .large), cornerRadius: 12, fallbackIcon: "person.fill")
                                            .frame(width: 24, height: 24)
                                        Text(track.user.displayName)
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                }
                                .buttonStyle(.plain)
                            }

                            // Giant Interactive Waveform
                            VStack(spacing: 8) {
                                WaveformView(
                                    waveform: player.currentWaveform,
                                    currentTime: player.currentTime,
                                    duration: player.duration,
                                    palette: palette,
                                    comments: player.currentComments,
                                    cuePoints: appState.library.cuePoints(for: track.id),
                                    loopStart: player.loopStart,
                                    loopEnd: player.loopEnd,
                                    showComments: true,
                                    compact: false,
                                    onSeek: { player.seek(to: $0) }
                                )
                                .frame(height: 82)

                                HStack {
                                    Text(formatTimeInterval(player.currentTime))
                                    Spacer()
                                    Text(formatTimeInterval(player.duration))
                                }
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.7))
                            }

                            // Live Synced Timed Comment Spotlight
                            if let liveComment = activeComment(in: player.currentComments, at: player.currentTime) {
                                HStack(spacing: 10) {
                                    ArtworkView(url: liveComment.user.avatar(size: .large), cornerRadius: 16, fallbackIcon: "person.fill")
                                        .frame(width: 32, height: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(liveComment.user.displayName)
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(palette.accentSecondary)
                                            if let ts = liveComment.timestampSeconds {
                                                Text("at \(formatTimeInterval(ts))")
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .foregroundStyle(.white.opacity(0.55))
                                            }
                                        }
                                        Text(liveComment.body)
                                            .font(.system(size: 13))
                                            .foregroundStyle(.white.opacity(0.92))
                                            .lineLimit(2)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08)))
                                .transition(.opacity)
                            }

                            // Action Bar
                            HStack(spacing: 12) {
                                Button {
                                    appState.toggleLike(for: track)
                                } label: {
                                    let liked = appState.isTrackLiked(track.id)
                                    Label(liked ? "Liked" : "Like", systemImage: liked ? "heart.fill" : "heart")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                                Button {
                                    appState.toggleSuperlike(for: track)
                                } label: {
                                    let sl = appState.isTrackSuperliked(track.id)
                                    Label(sl ? "Superliked" : "Superlike", systemImage: sl ? "star.fill" : "star")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                                Button {
                                    appState.toggleRepost(for: track)
                                } label: {
                                    let rp = appState.isTrackReposted(track.id)
                                    Label(rp ? "Reposted" : "Repost", systemImage: "arrow.2.squarepath")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                                ShareMenuButton(
                                    title: track.title,
                                    urlString: track.permalinkURL,
                                    currentTimestamp: player.currentTime,
                                    palette: palette,
                                    pillStyle: true
                                )

                                Button {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                        showLyricsPanel.toggle()
                                    }
                                } label: {
                                    Label(showLyricsPanel ? "Hide Lyrics" : "Synced Lyrics", systemImage: "text.quote")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                                Button {
                                    appState.showEQSheet = true
                                } label: {
                                    Label("EQ & FX", systemImage: "slider.vertical.3")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                                Button {
                                    appState.addCueAtCurrentPosition()
                                } label: {
                                    Label("Pin Cue", systemImage: "bookmark.fill")
                                }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                            }

                            if showLyricsPanel {
                                stageLyricsOverlay(player: player)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 44)

                    // Related Radio Quick Strip
                    if !player.relatedTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("NEXT ON OXID RADIO")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(.white.opacity(0.6))
                                .padding(.horizontal, 44)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(player.relatedTracks.prefix(10)) { rel in
                                        Button {
                                            player.play(track: rel, contextQueue: player.relatedTracks)
                                        } label: {
                                            HStack(spacing: 9) {
                                                ArtworkView(url: rel.artwork(size: .t200), cornerRadius: 8)
                                                    .frame(width: 40, height: 40)
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(rel.title)
                                                        .font(.system(size: 12, weight: .semibold))
                                                        .foregroundStyle(.white)
                                                        .lineLimit(1)
                                                    Text(rel.user.displayName)
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.white.opacity(0.65))
                                                        .lineLimit(1)
                                                }
                                            }
                                            .padding(8)
                                            .frame(width: 210, alignment: .leading)
                                            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08)))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 44)
                            }
                        }
                    }
                }

                Spacer(minLength: 20)
            }
        }
    }

    private func activeComment(in comments: [SCComment], at time: TimeInterval) -> SCComment? {
        let timed = comments.filter { $0.timestampSeconds != nil }
        guard !timed.isEmpty else { return nil }
        return timed.last(where: { ($0.timestampSeconds ?? 0) <= time + 1.0 }) ?? timed.first
    }

    @ViewBuilder
    private func stageLyricsOverlay(player: AudioPlayerEngine) -> some View {
        if let lyrics = player.currentLyrics, !lyrics.lines.isEmpty {
            let activeID = lyrics.isSynced ? lyrics.lines.last(where: { ($0.time ?? .infinity) <= player.currentTime + 0.25 })?.id : nil
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(lyrics.lines) { line in
                            let isActive = line.id == activeID
                            Button {
                                if let t = line.time { player.seek(to: t) }
                            } label: {
                                Text(line.text)
                                    .font(.system(size: isActive ? 17 : 13.5, weight: isActive ? .bold : .medium))
                                    .foregroundStyle(isActive ? palette.accentSecondary : .white.opacity(0.62))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .id(line.id)
                        }
                    }
                    .padding(14)
                }
                .frame(height: 150)
                .background(RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.38)))
                .onChange(of: activeID) { _, newID in
                    if let newID {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }
        } else {
            Text(player.isLoadingLyrics ? "Loading synced lyrics…" : "No synced lyrics found for this track yet — open Inspector → Lyrics to search or paste your own.")
                .font(.system(size: 12.5))
                .foregroundStyle(.white.opacity(0.65))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08)))
        }
    }
}

private struct StageSpectrumBar: View {
    let waveform: SCWaveform?
    let progress: Double
    let isPlaying: Bool
    let color: Color
    let secondary: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let localEnergy: Double = {
                guard let waveform, !waveform.samples.isEmpty else { return 0.65 }
                let idx = max(0, min(waveform.samples.count - 1, Int(progress * Double(waveform.samples.count))))
                return max(0.25, Double(waveform.samples[idx]) / Double(max(1, waveform.height)))
            }()

            HStack(alignment: .center, spacing: 4) {
                ForEach(0..<32, id: \.self) { i in
                    let wave = abs(sin(t * 4.5 + Double(i) * 0.42)) * 0.6 + abs(cos(t * 2.7 - Double(i) * 0.25)) * 0.4
                    let centerEnvelope = 1.0 - abs((Double(i) / 31.0) - 0.5) * 0.9
                    let height = isPlaying ? max(4, 30 * wave * localEnergy * centerEnvelope) : 4
                    Capsule()
                        .fill(LinearGradient(colors: [color, secondary], startPoint: .bottom, endPoint: .top))
                        .frame(width: 4.5, height: height)
                }
            }
        }
    }
}
