import AppKit
import Foundation
import SwiftUI

@MainActor
public final class ArtworkCache {
    public static let shared = ArtworkCache()

    private let imageCache = NSCache<NSURL, NSImage>()
    private let colorCache = NSCache<NSURL, NSColor>()
    private var inflight: [URL: Task<NSImage?, Never>] = [:]

    private init() {
        imageCache.countLimit = 350
        imageCache.totalCostLimit = 120 * 1024 * 1024
        colorCache.countLimit = 350
    }

    public func cachedImage(for url: URL) -> NSImage? {
        imageCache.object(forKey: url as NSURL)
    }

    public func cachedDominantColor(for url: URL) -> Color? {
        colorCache.object(forKey: url as NSURL).map { Color(nsColor: $0) }
    }

    public func loadImage(from url: URL) async -> NSImage? {
        if let existing = imageCache.object(forKey: url as NSURL) {
            return existing
        }
        if let existingTask = inflight[url] {
            return await existingTask.value
        }

        let task = Task<NSImage?, Never> {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard let image = NSImage(data: data) else { return nil }
                return image
            } catch {
                return nil
            }
        }
        inflight[url] = task
        let image = await task.value
        inflight[url] = nil

        if let image {
            imageCache.setObject(image, forKey: url as NSURL)
            if let accent = extractDominantColor(from: image) {
                colorCache.setObject(accent, forKey: url as NSURL)
            }
        }
        return image
    }

    public func dominantColor(for url: URL) async -> Color? {
        if let cached = colorCache.object(forKey: url as NSURL) {
            return Color(nsColor: cached)
        }
        _ = await loadImage(from: url)
        return colorCache.object(forKey: url as NSURL).map { Color(nsColor: $0) }
    }

    public func clearAll() {
        imageCache.removeAllObjects()
        colorCache.removeAllObjects()
    }

    private func extractDominantColor(from image: NSImage) -> NSColor? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let width = 16
        let height = 16
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var rawData = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &rawData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var bestR: CGFloat = 0.9
        var bestG: CGFloat = 0.42
        var bestB: CGFloat = 0.18
        var totalWeight: CGFloat = 0
        var sumR: CGFloat = 0
        var sumG: CGFloat = 0
        var sumB: CGFloat = 0

        for idx in stride(from: 0, to: rawData.count, by: 4) {
            let r = CGFloat(rawData[idx]) / 255.0
            let g = CGFloat(rawData[idx + 1]) / 255.0
            let b = CGFloat(rawData[idx + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            if lum > 0.12 && lum < 0.88 {
                let weight = 0.2 + sat * 2.5
                sumR += r * weight
                sumG += g * weight
                sumB += b * weight
                totalWeight += weight
            }
        }

        if totalWeight > 0 {
            bestR = min(1.0, sumR / totalWeight)
            bestG = min(1.0, sumG / totalWeight)
            bestB = min(1.0, sumB / totalWeight)
        }
        return NSColor(calibratedRed: bestR, green: bestG, blue: bestB, alpha: 1.0)
    }
}
