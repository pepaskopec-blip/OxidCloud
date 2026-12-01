import SwiftUI

/// Oxid Wave — smart personalized infinite radio powered by your Superlikes (3× weight),
/// Likes, Vibe, Genre, Freshness, and Discovery balance.
public struct WaveView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    private let genres = [
        "All", "Electronic", "Techno", "Hip-Hop", "Lo-Fi",
        "Drum & Bass", "House", "Phonk", "Ambient", "Indie", "Synthwave", "Pop"
    ]

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        @Bindable var state = appState
        let isWaveActive = appState.player.currentTrackSource.hasPrefix("Oxid Wave")

        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // Hero Wave Orb Launcher
                HStack(spacing: 28) {
                    waveOrbButton(isWaveActive: isWaveActive)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "water.waves")
                                .foregroundStyle(palette.accent)
                            Text("OXID WAVE ENGINE")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.3)
                                .foregroundStyle(palette.accentSecondary)
                        }

                        Text("Your Personal SoundCloud Wave")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)

                        Text("Blends your Superlikes (3× influence) and Likes with SoundCloud related-track graphs, genre filters, and vibe targeting.")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 12) {
                            Button {
                                Task { await appState.startOxidWave() }
                            } label: {
                                if appState.isGeneratingWave {
                                    HStack(spacing: 8) {
                                        ProgressView().controlSize(.small).tint(.white)
                                        Text("Tuning Wave…")
                                    }
                                } else {
                                    Label(isWaveActive ? "Regenerate Wave" : "Launch Wave", systemImage: "play.fill")
                                }
                            }
                            .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                            .disabled(appState.isGeneratingWave)

                            HStack(spacing: 5) {
                                Image(systemName: "star.fill")
                                    .foregroundStyle(Color(hex: "#FBBF24"))
                                Text("\(appState.library.superlikedTracks.count) Superlikes boosting Wave 3×")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(palette.textSecondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(palette.surfaceElevated))
                        }
                        .padding(.top, 4)
                    }
                    Spacer()
                }
                .padding(24)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [palette.accent.opacity(0.22), palette.surfaceElevated, palette.surface],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(palette.accent.opacity(0.28), lineWidth: 1))
                )

                // Vibe Selector
                VStack(alignment: .leading, spacing: 12) {
                    Text("Vibe")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.textPrimary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 10)], spacing: 10) {
                        ForEach(WaveVibe.allCases) { vibe in
                            let selected = state.waveVibe == vibe
                            Button {
                                state.waveVibe = vibe
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: vibe.icon)
                                        .font(.system(size: 13))
                                        .foregroundStyle(selected ? .white : palette.accent)
                                    Text(vibe.rawValue)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(selected ? .white : palette.textPrimary)
                                    Spacer()
                                }
                                .padding(.horizontal, 13)
                                .padding(.vertical, 11)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(selected ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surface))
                                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? Color.clear : palette.border, lineWidth: 1))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Genre Selector
                VStack(alignment: .leading, spacing: 12) {
                    Text("Genre Focus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.textPrimary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                        ForEach(genres, id: \.self) { genre in
                            let selected = state.waveGenre == genre
                            Button {
                                state.waveGenre = genre
                            } label: {
                                Text(genre)
                                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? .white : palette.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(selected ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surface))
                                            .overlay(Capsule().stroke(selected ? Color.clear : palette.border, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Discovery Balance & Freshness
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Discovery Balance")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                        Picker("Discovery", selection: $state.waveDiscovery) {
                            ForEach(WaveDiscoveryMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))

                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(isOn: $state.waveFreshOnly) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Fresh Drops Only")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(palette.textPrimary)
                                Text("Prioritize newer releases & recent uploads")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.textMuted)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(palette.accent)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                }

                // Active Wave Queue Preview
                if isWaveActive && !appState.player.queue.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Up Next in Your Wave")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(palette.textPrimary)

                        let upcomingTracks = appState.player.queue.prefix(10).map(\.track)
                        VStack(spacing: 2) {
                            ForEach(Array(upcomingTracks.enumerated()), id: \.element.id) { idx, track in
                                TrackRowView(track: track, index: idx, contextTracks: upcomingTracks, palette: palette, sourceLabel: appState.player.currentTrackSource)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 28)
        }
        .background(palette.canvas)
    }

    private func waveOrbButton(isWaveActive: Bool) -> some View {
        Button {
            Task { await appState.startOxidWave() }
        } label: {
            TimelineView(.animation(minimumInterval: 0.05, paused: !(isWaveActive && appState.player.isPlaying))) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let pulse = (isWaveActive && appState.player.isPlaying) ? (1.0 + 0.055 * sin(t * 3.0)) : 1.0
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [palette.accentSecondary.opacity(0.65), palette.accent.opacity(0.28), .clear],
                                center: .center,
                                startRadius: 15,
                                endRadius: 72
                            )
                        )
                        .frame(width: 144, height: 144)
                        .scaleEffect(pulse)

                    Circle()
                        .fill(palette.accentGradient)
                        .frame(width: 96, height: 96)
                        .shadow(color: palette.accent.opacity(0.55), radius: 22, y: 8)

                    Image(systemName: appState.isGeneratingWave ? "waveform" : (isWaveActive && appState.player.isPlaying ? "waveform" : "play.fill"))
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: isWaveActive && appState.player.isPlaying ? 0 : 2)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
