import AppKit
import SwiftUI

public struct ArtworkView: View {
    public let url: URL?
    public let cornerRadius: CGFloat
    public let fallbackIcon: String

    @State private var image: NSImage?

    public init(url: URL?, cornerRadius: CGFloat = 10, fallbackIcon: String = "waveform") {
        self.url = url
        self.cornerRadius = cornerRadius
        self.fallbackIcon = fallbackIcon
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#231E1B"), Color(hex: "#151210")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .transition(.opacity.animation(.easeIn(duration: 0.18)))
                } else {
                    Image(systemName: fallbackIcon)
                        .font(.system(size: min(geo.size.width, geo.size.height) * 0.34, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.24))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
            )
        }
        .task(id: url) {
            guard let url else {
                self.image = nil
                return
            }
            if let cached = ArtworkCache.shared.cachedImage(for: url) {
                self.image = cached
                return
            }
            self.image = nil
            let loaded = await ArtworkCache.shared.loadImage(from: url)
            self.image = loaded
        }
    }
}
