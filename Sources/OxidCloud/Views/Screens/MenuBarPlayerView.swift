import AppKit
import SwiftUI

/// Native macOS MenuBarExtra mini-player (Cumulus reimagined natively inside OxidCloud).
public struct MenuBarPlayerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    public init() {}

    public var body: some View {
        let palette = OxidPalette.forTheme(appState.settings.selectedTheme)
        let player = appState.player
        @Bindable var bindablePlayer = player

        VStack(spacing: 14) {
            if let track = player.currentTrack {
                HStack(spacing: 12) {
                    ArtworkView(url: track.artwork(size: .t200), cornerRadius: 10)
                        .frame(width: 54, height: 54)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        Text(track.user.displayName)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(formatTimeInterval(player.currentTime))
                            Text("/")
                            Text(formatTimeInterval(player.duration))
                        }
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.textMuted)
                    }

                    Spacer()

                    Button {
                        appState.toggleLike(for: track)
                    } label: {
                        let liked = appState.isTrackLiked(track.id)
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: 15))
                            .foregroundStyle(liked ? palette.accent : palette.textMuted)
                    }
                    .buttonStyle(.plain)
                }

                WaveformView(
                    waveform: player.currentWaveform,
                    currentTime: player.currentTime,
                    duration: player.duration,
                    palette: palette,
                    cuePoints: appState.library.cuePoints(for: track.id),
                    showComments: false,
                    compact: true,
                    onSeek: { player.seek(to: $0) }
                )
                .frame(height: 30)

                HStack(spacing: 22) {
                    Button { player.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(palette.textPrimary)
                    }
                    .buttonStyle(.plain)

                    Button { player.togglePlayPause() } label: {
                        ZStack {
                            Circle()
                                .fill(palette.accentGradient)
                                .frame(width: 38, height: 38)
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(x: player.isPlaying ? 0 : 1)
                        }
                    }
                    .buttonStyle(.plain)

                    Button { player.nextTrack(fromAutoAdvance: false) } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(palette.textPrimary)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Image(systemName: "speaker.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textMuted)
                    Slider(value: $bindablePlayer.volume, in: 0...1)
                        .tint(palette.accent)
                        .controlSize(.mini)
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.textMuted)
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .font(.system(size: 26))
                        .foregroundStyle(palette.accent)
                    Text("OxidCloud Ready")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                    Text("Open OxidCloud to start streaming ad-free.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textMuted)
                }
                .padding(.vertical, 12)
            }

            Divider().overlay(palette.border)

            HStack {
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                } label: {
                    Label("Open OxidCloud", systemImage: "macwindow")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.accentSecondary)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .font(.system(size: 12))
                .foregroundStyle(palette.textMuted)
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(width: 310)
        .background(palette.surface)
    }
}
