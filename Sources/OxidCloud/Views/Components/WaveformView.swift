import SwiftUI

/// Interactive high-resolution SoundCloud waveform scrubber with mirrored reflection,
/// hover timestamp preview, A-B loop highlighting, cue point markers, and timed comments.
public struct WaveformView: View {
    public let waveform: SCWaveform?
    public let currentTime: TimeInterval
    public let duration: TimeInterval
    public let palette: OxidPalette
    public let comments: [SCComment]
    public let cuePoints: [CuePoint]
    public let loopStart: TimeInterval?
    public let loopEnd: TimeInterval?
    public let showComments: Bool
    public let compact: Bool
    public let onSeek: (TimeInterval) -> Void

    @State private var hoverRatio: Double?
    @State private var isDragging = false
    @State private var dragRatio: Double = 0
    @State private var hoveredComment: SCComment?

    public init(
        waveform: SCWaveform?,
        currentTime: TimeInterval,
        duration: TimeInterval,
        palette: OxidPalette,
        comments: [SCComment] = [],
        cuePoints: [CuePoint] = [],
        loopStart: TimeInterval? = nil,
        loopEnd: TimeInterval? = nil,
        showComments: Bool = true,
        compact: Bool = false,
        onSeek: @escaping (TimeInterval) -> Void
    ) {
        self.waveform = waveform
        self.currentTime = currentTime
        self.duration = duration
        self.palette = palette
        self.comments = comments
        self.cuePoints = cuePoints
        self.loopStart = loopStart
        self.loopEnd = loopEnd
        self.showComments = showComments
        self.compact = compact
        self.onSeek = onSeek
    }

    private var activeRatio: Double {
        if isDragging { return dragRatio }
        guard duration > 0 else { return 0 }
        return max(0, min(1, currentTime / duration))
    }

    public var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let height = max(1, geo.size.height)
            let barCount = max(36, min(160, Int(width / (compact ? 3.5 : 4.2))))
            let bars = computedBars(count: barCount)

            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let count = bars.count
                    guard count > 0 else { return }

                    let barStride = size.width / CGFloat(count)
                    let barWidth = max(1.5, barStride * 0.62)
                    let baselineY = size.height * (compact ? 0.72 : 0.68)
                    let upperMax = baselineY - 2
                    let lowerMax = size.height - baselineY - 2

                    // A-B Loop shaded region
                    if duration > 0, let loopStart {
                        let startX = CGFloat(max(0, min(1, loopStart / duration))) * size.width
                        let endX = CGFloat(max(0, min(1, (loopEnd ?? currentTime) / duration))) * size.width
                        let loopRect = CGRect(
                            x: min(startX, endX),
                            y: 0,
                            width: max(3, abs(endX - startX)),
                            height: size.height
                        )
                        context.fill(
                            Path(roundedRect: loopRect, cornerRadius: 4),
                            with: .color(palette.accent.opacity(0.16))
                        )
                        context.stroke(
                            Path(roundedRect: loopRect, cornerRadius: 4),
                            with: .color(palette.accent.opacity(0.55)),
                            lineWidth: 1
                        )
                    }

                    // Waveform bars
                    for idx in 0..<count {
                        let ratio = Double(idx) / Double(count)
                        let amp = bars[idx]
                        let x = CGFloat(idx) * barStride
                        let topH = max(2, upperMax * amp)
                        let botH = max(1.5, lowerMax * amp * 0.72)

                        let isPlayed = ratio <= activeRatio
                        let isHoverRegion: Bool = {
                            guard let hoverRatio else { return false }
                            return (ratio <= hoverRatio && ratio > activeRatio) || (ratio >= hoverRatio && ratio < activeRatio)
                        }()

                        let upperColor: Color
                        let lowerColor: Color
                        if isPlayed {
                            upperColor = palette.accent
                            lowerColor = palette.accentSecondary.opacity(0.36)
                        } else if isHoverRegion {
                            upperColor = palette.accentSecondary.opacity(0.65)
                            lowerColor = palette.accentSecondary.opacity(0.22)
                        } else {
                            upperColor = Color.white.opacity(0.26)
                            lowerColor = Color.white.opacity(0.10)
                        }

                        let topRect = CGRect(x: x, y: baselineY - topH - 0.5, width: barWidth, height: topH)
                        context.fill(Path(roundedRect: topRect, cornerRadius: barWidth * 0.45), with: .color(upperColor))

                        let botRect = CGRect(x: x, y: baselineY + 1.0, width: barWidth, height: botH)
                        context.fill(Path(roundedRect: botRect, cornerRadius: barWidth * 0.45), with: .color(lowerColor))
                    }

                    // Playhead needle
                    let playX = CGFloat(activeRatio) * size.width
                    let needle = Path(CGRect(x: playX - 0.75, y: 1, width: 1.5, height: size.height - 2))
                    context.fill(needle, with: .color(Color.white.opacity(0.9)))

                    // Hover needle
                    if let hoverRatio, !isDragging {
                        let hx = CGFloat(hoverRatio) * size.width
                        let hoverLine = Path(CGRect(x: hx - 0.5, y: 0, width: 1, height: size.height))
                        context.fill(hoverLine, with: .color(Color.white.opacity(0.45)))
                    }
                }

                // Cue point pins
                if duration > 0 && !cuePoints.isEmpty {
                    ForEach(cuePoints) { cue in
                        let x = CGFloat(max(0, min(1, cue.timestamp / duration))) * width
                        Button {
                            onSeek(cue.timestamp)
                        } label: {
                            VStack(spacing: 1) {
                                Circle()
                                    .fill(Color(hex: cue.colorHex))
                                    .frame(width: 7, height: 7)
                                    .overlay(Circle().stroke(.white, lineWidth: 1))
                                Rectangle()
                                    .fill(Color(hex: cue.colorHex).opacity(0.8))
                                    .frame(width: 1.5, height: max(6, height - 12))
                            }
                        }
                        .buttonStyle(.plain)
                        .help("\(cue.label) (\(formatTimeInterval(cue.timestamp)))")
                        .position(x: max(4, min(width - 4, x)), y: height * 0.5)
                    }
                }

                // Timed comment pins along bottom rail
                if showComments && !compact && duration > 0 {
                    let timed = timedCommentMarkers(maxCount: 22)
                    ForEach(timed) { comment in
                        if let ts = comment.timestampSeconds {
                            let x = CGFloat(max(0.01, min(0.99, ts / duration))) * width
                            Circle()
                                .fill(hoveredComment?.id == comment.id ? palette.accentSecondary : Color.white.opacity(0.75))
                                .frame(width: hoveredComment?.id == comment.id ? 8 : 5, height: hoveredComment?.id == comment.id ? 8 : 5)
                                .shadow(color: .black.opacity(0.6), radius: 2)
                                .position(x: x, y: height - 4)
                                .onHover { hovering in
                                    hoveredComment = hovering ? comment : (hoveredComment?.id == comment.id ? nil : hoveredComment)
                                }
                                .onTapGesture {
                                    onSeek(ts)
                                }
                        }
                    }
                }

                // Hover timestamp / comment tooltip
                if let hoveredComment, let ts = hoveredComment.timestampSeconds {
                    let x = CGFloat(max(0.08, min(0.92, ts / max(1, duration)))) * width
                    HStack(spacing: 6) {
                        Text(hoveredComment.user.displayName)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.accentSecondary)
                        Text(hoveredComment.body)
                            .font(.system(size: 10))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.86)).overlay(Capsule().stroke(palette.border, lineWidth: 0.75)))
                    .frame(maxWidth: 260)
                    .position(x: x, y: -12)
                    .allowsHitTesting(false)
                } else if let previewRatio = isDragging ? dragRatio : hoverRatio, duration > 0 {
                    let x = max(24, min(width - 24, CGFloat(previewRatio) * width))
                    Text(formatTimeInterval(previewRatio * duration))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .position(x: x, y: -10)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    hoverRatio = max(0, min(1, Double(loc.x / width)))
                case .ended:
                    hoverRatio = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        dragRatio = max(0, min(1, Double(value.location.x / width)))
                    }
                    .onEnded { value in
                        let finalRatio = max(0, min(1, Double(value.location.x / width)))
                        isDragging = false
                        if duration > 0 {
                            onSeek(finalRatio * duration)
                        }
                    }
            )
        }
    }

    private func computedBars(count: Int) -> [Double] {
        if let waveform {
            let bars = waveform.normalizedBars(count: count)
            if !bars.isEmpty { return bars }
        }
        // Subtle deterministic placeholder waveform while loading
        return (0..<count).map { i in
            let x = Double(i) / Double(max(1, count))
            return 0.18 + 0.34 * abs(sin(x * .pi * 7.5)) * (0.55 + 0.45 * cos(x * .pi * 2.3))
        }
    }

    private func timedCommentMarkers(maxCount: Int) -> [SCComment] {
        let valid = comments.filter { ($0.timestamp ?? -1) > 0 }
        guard valid.count > maxCount else { return valid }
        let step = Double(valid.count) / Double(maxCount)
        return (0..<maxCount).map { idx in valid[Int(Double(idx) * step)] }
    }
}
