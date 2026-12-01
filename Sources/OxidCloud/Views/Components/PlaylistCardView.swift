import SwiftUI

public struct PlaylistCardView: View {
    @Environment(AppState.self) private var appState

    public let playlist: SCPlaylist
    public let palette: OxidPalette
    public var width: CGFloat = 176

    @State private var isHovered = false
    @State private var isQuickPlaying = false

    public init(playlist: SCPlaylist, palette: OxidPalette, width: CGFloat = 176) {
        self.playlist = playlist
        self.palette = palette
        self.width = width
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .bottomTrailing) {
                ArtworkView(url: playlist.artwork(size: .t500), cornerRadius: 12, fallbackIcon: "music.note.list")
                    .frame(width: width, height: width)
                    .shadow(color: .black.opacity(isHovered ? 0.45 : 0.25), radius: isHovered ? 14 : 6, y: 6)

                Button {
                    quickPlayPlaylist()
                } label: {
                    ZStack {
                        Circle()
                            .fill(palette.accentGradient)
                            .frame(width: 40, height: 40)
                            .shadow(color: palette.accent.opacity(0.45), radius: 10, y: 4)
                        if isQuickPlaying {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(x: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(10)
                .opacity(isHovered || isQuickPlaying ? 1 : 0)
                .scaleEffect(isHovered ? 1.0 : 0.85)
                .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isHovered)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(playlist.subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)

                    if playlist.effectiveTrackCount > 0 {
                        Text("· \(playlist.effectiveTrackCount) tracks")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textMuted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(width: width, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isHovered ? palette.surfaceElevated : palette.surface.opacity(0.75))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(isHovered ? palette.accent.opacity(0.28) : palette.border, lineWidth: 1)
                )
        )
        .scaleEffect(isHovered ? 1.015 : 1.0)
        .animation(.easeOut(duration: 0.16), value: isHovered)
        .onHover { isHovered = $0 }
        .onTapGesture {
            appState.openPlaylist(playlist)
        }
    }

    private func quickPlayPlaylist() {
        guard !isQuickPlaying else { return }
        isQuickPlaying = true
        Task {
            defer { isQuickPlaying = false }
            do {
                let (_, tracks) = try await SoundCloudAPI.shared.fetchFullPlaylist(playlist)
                guard !tracks.isEmpty else {
                    appState.showToast(icon: "exclamationmark.circle", text: "Playlist has no playable tracks", isError: true)
                    return
                }
                appState.player.playCollection(tracks)
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }
}
