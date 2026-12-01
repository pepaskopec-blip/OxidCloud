@preconcurrency import AVFoundation
import Foundation

/// Studio-grade CoreAudio DSP playback engine supporting real-time 10-band Parametric EQ,
/// Bass Boost, Lush Hall Reverb, Slowed + Reverb, Nightcore, and 8D Spatial Panning.
@MainActor
public final class CoreAudioDSPEngine {
    public var onTimeUpdate: ((TimeInterval, TimeInterval) -> Void)?
    public var onTrackFinished: (() -> Void)?

    public private(set) var isLoaded = false
    public private(set) var isPlaying = false
    public private(set) var duration: TimeInterval = 0
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var loadedFileURL: URL?

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 11) // 10 parametric + 1 low-shelf bass boost
    private let reverbNode = AVAudioUnitReverb()

    private var audioFile: AVAudioFile?
    private var sampleRate: Double = 44100
    private var totalFrames: AVAudioFramePosition = 0
    private var startFrameOffset: AVAudioFramePosition = 0
    private var scheduleToken = UUID()

    private var tickTask: Task<Void, Never>?
    private var spatialPhase: Double = 0
    private var dspSettings = AudioDSPSettings()
    private var userPlaybackRate: Float = 1.0
    private var userVinylPitch = false
    private var targetVolume: Float = 0.85

    public init() {
        setupGraph()
    }

    private func setupGraph() {
        engine.attach(playerNode)
        engine.attach(timePitch)
        engine.attach(eqNode)
        engine.attach(reverbNode)

        // Configure 10 parametric EQ bands
        for idx in 0..<10 {
            let band = eqNode.bands[idx]
            band.filterType = .parametric
            band.frequency = AudioDSPSettings.bandFrequencies[idx]
            band.bandwidth = 1.0
            band.gain = 0
            band.bypass = false
        }
        // Band 10: dedicated Bass Boost low-shelf at 75 Hz
        let bassBand = eqNode.bands[10]
        bassBand.filterType = .lowShelf
        bassBand.frequency = 75
        bassBand.gain = 0
        bassBand.bypass = false

        reverbNode.loadFactoryPreset(.largeHall2)
        reverbNode.wetDryMix = 0

        let format = engine.outputNode.outputFormat(forBus: 0)
        engine.connect(playerNode, to: timePitch, format: nil)
        engine.connect(timePitch, to: eqNode, format: nil)
        engine.connect(eqNode, to: reverbNode, format: nil)
        engine.connect(reverbNode, to: engine.mainMixerNode, format: format.channelCount > 0 ? format : nil)
    }

    public func load(fileURL: URL, startAt: TimeInterval = 0, autoPlay: Bool = true) throws {
        stop(clearFile: false)

        let file = try AVAudioFile(forReading: fileURL)
        self.audioFile = file
        self.loadedFileURL = fileURL
        self.sampleRate = file.processingFormat.sampleRate
        self.totalFrames = file.length
        self.duration = sampleRate > 0 ? Double(totalFrames) / sampleRate : 0
        self.isLoaded = true

        // Reconnect with file's processing format for clean sample-rate matching
        engine.disconnectNodeOutput(playerNode)
        engine.disconnectNodeOutput(timePitch)
        engine.disconnectNodeOutput(eqNode)
        engine.disconnectNodeOutput(reverbNode)

        let fmt = file.processingFormat
        engine.connect(playerNode, to: timePitch, format: fmt)
        engine.connect(timePitch, to: eqNode, format: fmt)
        engine.connect(eqNode, to: reverbNode, format: fmt)
        engine.connect(reverbNode, to: engine.mainMixerNode, format: fmt)

        if !engine.isRunning {
            try engine.start()
        }

        applyAllDSPParameters()
        scheduleSegment(startingAt: startAt)
        if autoPlay {
            playerNode.play()
            isPlaying = true
            startTicker()
        }
    }

    public func play() {
        guard isLoaded else { return }
        if !engine.isRunning {
            try? engine.start()
        }
        playerNode.play()
        isPlaying = true
        startTicker()
    }

    public func pause() {
        guard isLoaded else { return }
        // Snapshot exact current time before pausing
        currentTime = computeCurrentTime()
        playerNode.pause()
        isPlaying = false
    }

    public func stop(clearFile: Bool = true) {
        tickTask?.cancel()
        tickTask = nil
        scheduleToken = UUID()
        playerNode.stop()
        isPlaying = false
        if clearFile {
            audioFile = nil
            loadedFileURL = nil
            isLoaded = false
            duration = 0
            currentTime = 0
        }
    }

    public func seek(to seconds: TimeInterval) {
        guard isLoaded else { return }
        let clamped = max(0, min(seconds, max(0, duration - 0.05)))
        let wasPlaying = isPlaying
        playerNode.stop()
        scheduleSegment(startingAt: clamped)
        if wasPlaying {
            playerNode.play()
            isPlaying = true
            startTicker()
        }
        onTimeUpdate?(currentTime, duration)
    }

    public func setVolume(_ volume: Float) {
        targetVolume = max(0, min(1, volume))
        engine.mainMixerNode.outputVolume = targetVolume
    }

    public func setPlaybackRate(_ rate: Float, vinylPitch: Bool) {
        userPlaybackRate = rate
        userVinylPitch = vinylPitch
        applyAllDSPParameters()
    }

    public func applyDSP(_ settings: AudioDSPSettings) {
        self.dspSettings = settings
        applyAllDSPParameters()
    }

    private func applyAllDSPParameters() {
        // Effective speed & pitch (Slowed+Reverb / Nightcore presets override smoothly)
        if dspSettings.isSlowedReverbEnabled {
            timePitch.rate = 0.84
            timePitch.pitch = -260 // ~ -2.6 semitones natural tape slowdown
        } else if dspSettings.isNightcoreEnabled {
            timePitch.rate = 1.22
            timePitch.pitch = 320  // +3.2 semitones nightcore lift
        } else {
            timePitch.rate = max(0.5, min(2.0, userPlaybackRate))
            if userVinylPitch {
                // Varispeed pitch shift in cents: 1200 * log2(rate)
                timePitch.pitch = Float(1200.0 * log2(Double(max(0.5, userPlaybackRate))))
            } else {
                timePitch.pitch = 0
            }
        }

        // 10-band Parametric EQ
        for idx in 0..<10 {
            let gain = dspSettings.isEQEnabled && idx < dspSettings.bandGains.count ? dspSettings.bandGains[idx] : 0
            eqNode.bands[idx].gain = max(-12, min(12, gain))
        }

        // Dedicated Bass Boost low-shelf
        let extraBass: Float = dspSettings.isSlowedReverbEnabled ? 2.5 : 0
        eqNode.bands[10].gain = max(0, min(14, dspSettings.bassBoostDB + extraBass))

        // Reverb wet/dry mix
        var wet = dspSettings.reverbMix
        if dspSettings.isSlowedReverbEnabled { wet = max(wet, 36) }
        if dspSettings.is8DSpatialEnabled { wet = max(wet, 24) }
        reverbNode.wetDryMix = max(0, min(85, wet))

        // Reset stereo pan when 8D is off
        if !dspSettings.is8DSpatialEnabled {
            playerNode.pan = 0
        }

        engine.mainMixerNode.outputVolume = targetVolume
    }

    private func scheduleSegment(startingAt seconds: TimeInterval) {
        guard let file = audioFile else { return }
        let startFrame = AVAudioFramePosition(max(0, seconds) * sampleRate)
        let clampedStart = min(max(0, startFrame), max(0, totalFrames - 1))
        let remaining = AVAudioFrameCount(max(1, totalFrames - clampedStart))

        startFrameOffset = clampedStart
        currentTime = Double(clampedStart) / max(1, sampleRate)
        let token = UUID()
        scheduleToken = token

        playerNode.scheduleSegment(
            file,
            startingFrame: clampedStart,
            frameCount: remaining,
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.scheduleToken == token, self.isPlaying else { return }
                self.isPlaying = false
                self.onTrackFinished?()
            }
        }
    }

    private func computeCurrentTime() -> TimeInterval {
        guard isLoaded,
              let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return currentTime
        }
        let playedFrames = startFrameOffset + playerTime.sampleTime
        let secs = Double(playedFrames) / max(1, sampleRate)
        return max(0, min(duration, secs))
    }

    private func startTicker() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self, !Task.isCancelled else { break }
                guard self.isPlaying else { continue }

                self.currentTime = self.computeCurrentTime()
                self.onTimeUpdate?(self.currentTime, self.duration)

                // Smooth 8D Spatial Audio L <-> R orbit (~9 second full rotation)
                if self.dspSettings.is8DSpatialEnabled {
                    self.spatialPhase += 0.035
                    self.playerNode.pan = Float(sin(self.spatialPhase)) * 0.92
                }
            }
        }
    }
}
