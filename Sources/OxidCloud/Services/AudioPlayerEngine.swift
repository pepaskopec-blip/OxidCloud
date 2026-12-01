import AppKit
@preconcurrency import AVFoundation
import Foundation
import MediaPlayer
import SwiftUI

@MainActor
@Observable
public final class AudioPlayerEngine {
    // Playback state
    public private(set) var currentTrack: SCTrack?
    public private(set) var currentTrackSource: String = "Discover"
    public private(set) var isPlaying = false
    public private(set) var isBuffering = false
    public private(set) var isUsingDSPEngine = false
    public private(set) var isPlayingOfflineFile = false
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var playbackError: String?
    public private(set) var isCrossfading = false

    // Metadata for active track
    public private(set) var currentWaveform: SCWaveform?
    public private(set) var currentComments: [SCComment] = []
    public private(set) var currentLyrics: TrackLyrics?
    public private(set) var isLoadingLyrics = false
    public private(set) var relatedTracks: [SCTrack] = []
    public private(set) var dominantArtworkColor: Color = Color(red: 1.0, green: 0.42, blue: 0.17)

    // Queue state with source attribution
    public private(set) var queue: [QueuedTrack] = []
    public private(set) var previousTracks: [QueuedTrack] = []
    public var isShuffleEnabled = false
    public var repeatMode: RepeatMode = .off

    // Audio controls
    public var volume: Double = 0.85 {
        didSet {
            let clamped = max(0, min(1, volume))
            if clamped != volume { volume = clamped; return }
            if !isMuted { applyVolume() }
        }
    }
    public var isMuted = false {
        didSet { applyVolume() }
    }
    public var playbackRate: Float = 1.0 {
        didSet {
            dspEngine.setPlaybackRate(playbackRate, vinylPitch: vinylPitchMode)
            if isPlaying && !isUsingDSPEngine {
                activePlayer?.rate = playbackRate
            }
            updateNowPlayingInfo()
        }
    }
    public var vinylPitchMode = false {
        didSet {
            dspEngine.setPlaybackRate(playbackRate, vinylPitch: vinylPitchMode)
            applyPitchAlgorithm(to: activePlayer?.currentItem)
        }
    }

    // A-B Loop (also used by Moments 30s preview!)
    public private(set) var loopStart: TimeInterval?
    public private(set) var loopEnd: TimeInterval?
    public private(set) var isMomentPreviewActive = false

    // Sleep Timer
    public private(set) var sleepTimerRemaining: TimeInterval?
    public private(set) var sleepAtEndOfTrack = false

    // Dependencies
    private let settings: SettingsStore
    private let library: LocalLibraryStore
    private let offline: OfflineDownloadService

    // Dual-Deck AVPlayers + CoreAudio DSP Engine
    private let dspEngine = CoreAudioDSPEngine()
    private var activePlayer: AVPlayer?
    private var fadingOutPlayer: AVPlayer?
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var crossfadeTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var metadataTask: Task<Void, Never>?
    private var dspSwitchTask: Task<Void, Never>?
    private var triggeredCrossfadeForTrackID: Int?
    private var lastObservedTime: TimeInterval = 0
    private var remoteCommandsConfigured = false

    public init(settings: SettingsStore, library: LocalLibraryStore, offline: OfflineDownloadService) {
        self.settings = settings
        self.library = library
        self.offline = offline

        dspEngine.onTimeUpdate = { [weak self] time, dur in
            guard let self, let track = self.currentTrack else { return }
            if dur > 1 { self.duration = dur }
            self.handlePeriodicTick(seconds: time, track: track)
        }
        dspEngine.onTrackFinished = { [weak self] in
            guard let self else { return }
            if self.sleepAtEndOfTrack {
                self.sleepAtEndOfTrack = false
                self.pause()
                return
            }
            self.nextTrack(fromAutoAdvance: true)
        }

        configureRemoteCommands()
        dspEngine.applyDSP(settings.dsp)
        Task { await DiscordRPCService.shared.setEnabled(settings.discordRPCEnabled) }
    }

    // MARK: - DSP / EQ Live Updates

    public func notifyDSPSettingsChanged() {
        let dsp = settings.dsp
        dspEngine.applyDSP(dsp)
        dspEngine.setPlaybackRate(playbackRate, vinylPitch: vinylPitchMode)

        // If user just enabled EQ/FX while streaming on AVPlayer, seamlessly hand off to CoreAudio DSP!
        if dsp.requiresDSPGraph, !isUsingDSPEngine, let track = currentTrack {
            handoffCurrentTrackToDSP(track: track)
        }
    }

    private func handoffCurrentTrackToDSP(track: SCTrack) {
        dspSwitchTask?.cancel()
        let quality = settings.audioQuality
        let resumePlay = isPlaying

        dspSwitchTask = Task { [weak self] in
            guard let self else { return }
            do {
                let fileURL = try await self.offline.ensureLocalAudioFileForDSP(track: track, quality: quality)
                guard !Task.isCancelled, self.currentTrack?.id == track.id else { return }
                let resumeTime = self.currentTime
                self.stopAVPlayers()
                self.isUsingDSPEngine = true
                self.dspEngine.setVolume(self.isMuted ? 0 : Float(self.volume))
                self.dspEngine.applyDSP(self.settings.dsp)
                self.dspEngine.setPlaybackRate(self.playbackRate, vinylPitch: self.vinylPitchMode)
                try self.dspEngine.load(fileURL: fileURL, startAt: resumeTime, autoPlay: resumePlay)
                self.isPlaying = resumePlay
                self.updateNowPlayingInfo()
                await DiagnosticsLogger.shared.log("Switched track \(track.id) to CoreAudio DSP at \(Int(resumeTime))s", category: "DSP")
            } catch {
                await DiagnosticsLogger.shared.log("DSP handoff failed: \(error.localizedDescription)", category: "DSP", level: "ERROR")
            }
        }
    }

    // MARK: - Playback API

    public func play(track: SCTrack, contextQueue: [SCTrack]? = nil, source: String = "Discover") {
        isMomentPreviewActive = false
        if let contextQueue {
            let wrapped: [QueuedTrack]
            if let idx = contextQueue.firstIndex(where: { $0.id == track.id }) {
                wrapped = contextQueue[(idx + 1)...].map { QueuedTrack(track: $0, source: source) }
            } else {
                wrapped = contextQueue.map { QueuedTrack(track: $0, source: source) }
            }
            self.queue = isShuffleEnabled ? wrapped.shuffled() : wrapped
        }
        if let previous = currentTrack, previous.id != track.id {
            previousTracks.append(QueuedTrack(track: previous, source: currentTrackSource))
            if previousTracks.count > 100 { previousTracks.removeFirst() }
        }
        currentTrackSource = source
        startTrack(track, startAt: 0, useCrossfade: false)
    }

    public func playCollection(_ tracks: [SCTrack], startingAt index: Int = 0, shuffled: Bool = false, source: String = "Playlist") {
        guard !tracks.isEmpty else { return }
        isMomentPreviewActive = false
        if shuffled {
            isShuffleEnabled = true
            var pool = tracks.shuffled()
            let first = pool.removeFirst()
            self.queue = pool.map { QueuedTrack(track: $0, source: source) }
            self.currentTrackSource = source
            startTrack(first, startAt: 0, useCrossfade: false)
        } else {
            let safeIndex = max(0, min(index, tracks.count - 1))
            let target = tracks[safeIndex]
            self.queue = tracks[(safeIndex + 1)...].map { QueuedTrack(track: $0, source: source) }
            self.currentTrackSource = source
            startTrack(target, startAt: 0, useCrossfade: false)
        }
    }

    /// Plays the peak 30-second hook window for Moments discovery feed.
    public func playMoment(_ moment: MomentItem) {
        isMomentPreviewActive = true
        currentTrackSource = "Moments"
        let start = moment.hookStartSeconds
        let end = min(moment.track.durationSeconds, start + moment.hookDurationSeconds)
        startTrack(moment.track, startAt: start, useCrossfade: false, presetLoop: (start, end))
    }

    /// Seamlessly transitions from a 30s Moment preview into full-track playback from the exact current second!
    public func continueFullTrackFromMoment() {
        isMomentPreviewActive = false
        clearABLoop()
        currentTrackSource = "Moments · Full Track"
        if !isPlaying {
            togglePlayPause()
        }
    }

    public func togglePlayPause() {
        if isUsingDSPEngine {
            if isPlaying {
                dspEngine.pause()
                isPlaying = false
            } else {
                dspEngine.play()
                isPlaying = true
            }
            updateNowPlayingInfo()
            syncDiscordPresence()
            return
        }

        guard let player = activePlayer else {
            if let track = currentTrack {
                startTrack(track, startAt: 0, useCrossfade: false)
            }
            return
        }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            player.rate = playbackRate
            isPlaying = true
        }
        updateNowPlayingInfo()
        syncDiscordPresence()
    }

    public func pause() {
        if isUsingDSPEngine {
            dspEngine.pause()
        } else {
            activePlayer?.pause()
        }
        isPlaying = false
        updateNowPlayingInfo()
        syncDiscordPresence()
    }

    public func nextTrack(fromAutoAdvance: Bool = false) {
        if repeatMode == .one && fromAutoAdvance, currentTrack != nil {
            seek(to: 0)
            if !isPlaying { togglePlayPause() }
            return
        }

        if let next = popNextFromQueue() {
            if let current = currentTrack {
                previousTracks.append(QueuedTrack(track: current, source: currentTrackSource))
            }
            currentTrackSource = next.source
            let shouldCrossfade = fromAutoAdvance && settings.crossfadeSeconds > 0.25 && !settings.dsp.requiresDSPGraph
            startTrack(next.track, startAt: 0, useCrossfade: shouldCrossfade)
        } else if settings.autoplayRelatedRadio, !relatedTracks.isEmpty {
            let candidate = relatedTracks.first { rel in
                rel.id != currentTrack?.id && !previousTracks.suffix(12).contains(where: { $0.track.id == rel.id })
            } ?? relatedTracks[0]
            if let current = currentTrack {
                previousTracks.append(QueuedTrack(track: current, source: currentTrackSource))
            }
            let remaining = relatedTracks.filter { $0.id != candidate.id }
            queue.append(contentsOf: remaining.prefix(8).map { QueuedTrack(track: $0, source: "Related Radio") })
            currentTrackSource = "Related Radio"
            startTrack(candidate, startAt: 0, useCrossfade: fromAutoAdvance && settings.crossfadeSeconds > 0.25 && !settings.dsp.requiresDSPGraph)
        } else if repeatMode == .all, !previousTracks.isEmpty {
            var recycled = previousTracks
            if let current = currentTrack {
                recycled.append(QueuedTrack(track: current, source: currentTrackSource))
            }
            previousTracks.removeAll()
            let first = recycled.removeFirst()
            queue = recycled
            currentTrackSource = first.source
            startTrack(first.track, startAt: 0, useCrossfade: false)
        } else {
            pause()
            seek(to: 0)
        }
    }

    public func previousTrack() {
        if currentTime > 3.5 {
            seek(to: 0)
            return
        }
        guard let prev = previousTracks.popLast() else {
            seek(to: 0)
            return
        }
        if let current = currentTrack {
            queue.insert(QueuedTrack(track: current, source: currentTrackSource), at: 0)
        }
        currentTrackSource = prev.source
        startTrack(prev.track, startAt: 0, useCrossfade: false)
    }

    public func seek(to seconds: TimeInterval) {
        let upper = duration > 0 ? duration : (currentTrack?.durationSeconds ?? 0)
        let clamped = max(0, min(seconds, upper))
        currentTime = clamped
        lastObservedTime = clamped

        if isUsingDSPEngine {
            dspEngine.seek(to: clamped)
        } else {
            let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
            activePlayer?.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        updateNowPlayingInfo()
        syncDiscordPresence()
    }

    public func seekRelative(_ delta: TimeInterval) {
        seek(to: currentTime + delta)
    }

    // MARK: - Queue Management

    public func playNext(_ track: SCTrack, source: String = "Added Manually") {
        queue.removeAll { $0.track.id == track.id }
        queue.insert(QueuedTrack(track: track, source: source), at: 0)
    }

    public func addToQueue(_ track: SCTrack, source: String = "Added Manually") {
        queue.append(QueuedTrack(track: track, source: source))
    }

    public func playQueuedItem(at index: Int) {
        guard queue.indices.contains(index) else { return }
        let selected = queue[index]
        let remaining = Array(queue.dropFirst(index + 1))
        if let current = currentTrack {
            previousTracks.append(QueuedTrack(track: current, source: currentTrackSource))
        }
        queue = remaining
        currentTrackSource = selected.source
        startTrack(selected.track, startAt: 0, useCrossfade: false)
    }

    public func removeFromQueue(at offsets: IndexSet) {
        queue.remove(atOffsets: offsets)
    }

    public func removeFromQueue(id: UUID) {
        queue.removeAll { $0.id == id }
    }

    public func moveQueueItem(from source: IndexSet, to destination: Int) {
        queue.move(fromOffsets: source, toOffset: destination)
    }

    public func clearQueue() {
        queue.removeAll()
    }

    public func toggleShuffle() {
        isShuffleEnabled.toggle()
        if isShuffleEnabled {
            queue.shuffle()
        }
    }

    public func cycleRepeatMode() {
        repeatMode = repeatMode.next
    }

    private func popNextFromQueue() -> QueuedTrack? {
        guard !queue.isEmpty else { return nil }
        if settings.skipSnippedPreviews {
            if let idx = queue.firstIndex(where: { !$0.track.isPreviewOnly }) {
                return queue.remove(at: idx)
            }
        }
        return queue.removeFirst()
    }

    // MARK: - A-B Loop

    public func setLoopPointA() {
        loopStart = currentTime
        if let end = loopEnd, end <= currentTime { loopEnd = nil }
    }

    public func setLoopPointB() {
        guard let start = loopStart else {
            loopStart = max(0, currentTime - 8)
            loopEnd = currentTime
            return
        }
        if currentTime > start + 0.5 {
            loopEnd = currentTime
            seek(to: start)
        }
    }

    public func clearABLoop() {
        loopStart = nil
        loopEnd = nil
    }

    public var isABLoopActive: Bool {
        loopStart != nil && loopEnd != nil
    }

    // MARK: - Sleep Timer

    public func startSleepTimer(minutes: Int) {
        cancelSleepTimer()
        sleepAtEndOfTrack = false
        let total = TimeInterval(minutes * 60)
        sleepTimerRemaining = total

        sleepTimerTask = Task { [weak self] in
            var remaining = total
            while remaining > 0 && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                remaining -= 1
                self.sleepTimerRemaining = remaining

                if remaining <= 5 && remaining > 0 && !self.isMuted {
                    let scaled = Float(self.volume * (remaining / 5.0))
                    if self.isUsingDSPEngine {
                        self.dspEngine.setVolume(scaled)
                    } else {
                        self.activePlayer?.volume = scaled
                    }
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.pause()
            self.applyVolume()
            self.sleepTimerRemaining = nil
        }
    }

    public func setSleepAtEndOfTrack() {
        cancelSleepTimer()
        sleepAtEndOfTrack = true
    }

    public func cancelSleepTimer() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerRemaining = nil
        sleepAtEndOfTrack = false
        applyVolume()
    }

    // MARK: - Lyrics Overrides

    public func setLyricsForCurrentTrack(_ lyrics: TrackLyrics) {
        currentLyrics = lyrics
        library.saveCustomLyrics(lyrics)
    }

    // MARK: - Internal Track Loading (Offline + CoreAudio DSP + Dual-Deck AVPlayer)

    private func startTrack(
        _ track: SCTrack,
        startAt: TimeInterval,
        useCrossfade: Bool,
        presetLoop: (TimeInterval, TimeInterval)? = nil
    ) {
        loadTask?.cancel()
        metadataTask?.cancel()
        dspSwitchTask?.cancel()

        if let presetLoop {
            loopStart = presetLoop.0
            loopEnd = presetLoop.1
        } else {
            clearABLoop()
        }

        currentTrack = track
        duration = track.durationSeconds
        currentTime = startAt
        lastObservedTime = startAt
        playbackError = nil
        isBuffering = true
        triggeredCrossfadeForTrackID = nil
        currentWaveform = nil
        currentComments = []
        currentLyrics = library.customLyrics(for: track.id)
        isLoadingLyrics = currentLyrics == nil
        library.recordPlay(track: track)

        metadataTask = Task { [weak self] in
            await self?.loadTrackMetadata(for: track)
        }

        let targetQuality = settings.audioQuality
        let fadeDuration = useCrossfade ? settings.crossfadeSeconds : 0
        let localOfflineFile = offline.localOfflineURL(for: track.id)
        let wantsDSP = settings.dsp.requiresDSPGraph || localOfflineFile != nil

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                if wantsDSP {
                    let fileURL: URL
                    if let localOfflineFile {
                        fileURL = localOfflineFile
                        self.isPlayingOfflineFile = true
                    } else {
                        self.isPlayingOfflineFile = false
                        fileURL = try await self.offline.ensureLocalAudioFileForDSP(track: track, quality: targetQuality)
                    }
                    guard !Task.isCancelled else { return }
                    self.stopAVPlayers()
                    self.isUsingDSPEngine = true
                    self.dspEngine.setVolume(self.isMuted ? 0 : Float(self.volume))
                    self.dspEngine.applyDSP(self.settings.dsp)
                    self.dspEngine.setPlaybackRate(self.playbackRate, vinylPitch: self.vinylPitchMode)
                    try self.dspEngine.load(fileURL: fileURL, startAt: startAt, autoPlay: true)
                    self.isPlaying = true
                    self.isBuffering = false
                    self.updateNowPlayingInfo()
                    self.syncDiscordPresence()
                    await DiagnosticsLogger.shared.log("Playing track \(track.id) via CoreAudio DSP (offline=\(self.isPlayingOfflineFile))", category: "AUDIO")
                } else {
                    self.isPlayingOfflineFile = false
                    let streamURL = try await SoundCloudAPI.shared.resolveStreamURL(for: track, quality: targetQuality)
                    guard !Task.isCancelled else { return }
                    self.dspEngine.stop()
                    self.isUsingDSPEngine = false
                    self.beginDeckPlayback(url: streamURL, track: track, startAt: startAt, crossfadeDuration: fadeDuration)
                    await DiagnosticsLogger.shared.log("Streaming track \(track.id) via Dual-Deck AVPlayer", category: "AUDIO")
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isBuffering = false
                self.isPlaying = false
                self.playbackError = error.localizedDescription
                await DiagnosticsLogger.shared.log("Playback failed for track \(track.id): \(error.localizedDescription)", category: "AUDIO", level: "ERROR")
            }
        }
    }

    private func stopAVPlayers() {
        crossfadeTask?.cancel()
        removeObserversFromActivePlayer()
        activePlayer?.pause()
        activePlayer = nil
        fadingOutPlayer?.pause()
        fadingOutPlayer = nil
        isCrossfading = false
    }

    private func beginDeckPlayback(url: URL, track: SCTrack, startAt: TimeInterval, crossfadeDuration: Double) {
        removeObserversFromActivePlayer()

        let outgoing = activePlayer
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        applyPitchAlgorithm(to: item)

        let incoming = AVPlayer(playerItem: item)
        incoming.automaticallyWaitsToMinimizeStalling = true

        let targetVolume = isMuted ? Float(0) : Float(volume)
        incoming.volume = crossfadeDuration > 0.2 && outgoing != nil ? 0.0 : targetVolume

        activePlayer = incoming
        attachObservers(to: incoming, item: item, track: track)

        if startAt > 0.2 {
            let cm = CMTime(seconds: startAt, preferredTimescale: 600)
            incoming.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
        }

        incoming.play()
        incoming.rate = playbackRate
        isPlaying = true
        isBuffering = false
        updateNowPlayingInfo()
        syncDiscordPresence()

        if crossfadeDuration > 0.2, let outgoing {
            runEqualPowerCrossfade(outgoing: outgoing, incoming: incoming, duration: crossfadeDuration)
        } else {
            crossfadeTask?.cancel()
            outgoing?.pause()
            fadingOutPlayer?.pause()
            fadingOutPlayer = nil
            isCrossfading = false
        }
    }

    private func runEqualPowerCrossfade(outgoing: AVPlayer, incoming: AVPlayer, duration: Double) {
        crossfadeTask?.cancel()
        fadingOutPlayer?.pause()
        fadingOutPlayer = outgoing
        isCrossfading = true

        let steps = max(12, Int(duration * 25))
        let stepNs = UInt64((duration / Double(steps)) * 1_000_000_000)

        crossfadeTask = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(nanoseconds: stepNs)
                guard let self, !Task.isCancelled else { return }
                let progress = Double(step) / Double(steps)
                let baseVol = self.isMuted ? 0.0 : self.volume
                let outGain = cos(progress * .pi * 0.5)
                let inGain = sin(progress * .pi * 0.5)
                outgoing.volume = Float(baseVol * outGain)
                incoming.volume = Float(baseVol * inGain)
            }
            guard let self, !Task.isCancelled else { return }
            outgoing.pause()
            self.fadingOutPlayer = nil
            self.isCrossfading = false
            self.applyVolume()
        }
    }

    private func attachObservers(to player: AVPlayer, item: AVPlayerItem, track: SCTrack) {
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let secs = time.seconds
            Task { @MainActor [weak self] in
                self?.handlePeriodicTick(seconds: secs, track: track)
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.sleepAtEndOfTrack {
                    self.sleepAtEndOfTrack = false
                    self.pause()
                    return
                }
                if self.triggeredCrossfadeForTrackID != track.id {
                    self.nextTrack(fromAutoAdvance: true)
                }
            }
        }
    }

    private func removeObserversFromActivePlayer() {
        if let token = timeObserverToken, let player = activePlayer {
            player.removeTimeObserver(token)
        }
        timeObserverToken = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
    }

    private func handlePeriodicTick(seconds: TimeInterval, track: SCTrack) {
        guard seconds.isFinite, seconds >= 0 else { return }
        if !isUsingDSPEngine,
           let itemDuration = activePlayer?.currentItem?.duration.seconds,
           itemDuration.isFinite, itemDuration > 1 {
            duration = itemDuration
        }

        let delta = seconds - lastObservedTime
        if isPlaying && delta > 0 && delta < 1.5 {
            library.accumulateListeningTime(trackID: track.id, deltaSeconds: delta)
        }
        lastObservedTime = seconds
        currentTime = seconds

        if let start = loopStart, let end = loopEnd, seconds >= end {
            seek(to: start)
            return
        }

        let fadeWindow = settings.crossfadeSeconds
        if !isUsingDSPEngine,
           fadeWindow > 0.5,
           duration > fadeWindow + 6,
           seconds >= duration - fadeWindow,
           !sleepAtEndOfTrack,
           repeatMode != .one,
           !isMomentPreviewActive,
           triggeredCrossfadeForTrackID != track.id,
           (!queue.isEmpty || (settings.autoplayRelatedRadio && !relatedTracks.isEmpty)) {
            triggeredCrossfadeForTrackID = track.id
            nextTrack(fromAutoAdvance: true)
        }
    }

    private func loadTrackMetadata(for track: SCTrack) async {
        async let waveformTask: SCWaveform? = {
            guard let url = track.waveformURL else { return nil }
            return try? await SoundCloudAPI.shared.fetchWaveform(urlString: url)
        }()
        async let commentsTask: [SCComment] = (try? await SoundCloudAPI.shared.fetchComments(trackID: track.id, limit: 80)) ?? []
        async let relatedTask: [SCTrack] = (try? await SoundCloudAPI.shared.fetchRelatedTracks(trackID: track.id, limit: 15)) ?? []
        async let colorTask: Color? = {
            guard let artURL = track.artwork(size: .t300) else { return nil }
            return await ArtworkCache.shared.dominantColor(for: artURL)
        }()
        async let lyricsTask: TrackLyrics? = {
            if let custom = await MainActor.run(body: { self.library.customLyrics(for: track.id) }) {
                return custom
            }
            return await LyricsService.shared.fetchLyrics(for: track)
        }()

        let (waveform, comments, related, color, lyrics) = await (waveformTask, commentsTask, relatedTask, colorTask, lyricsTask)
        guard currentTrack?.id == track.id else { return }
        self.currentWaveform = waveform
        self.currentComments = comments
        self.relatedTracks = related
        self.currentLyrics = lyrics
        self.isLoadingLyrics = false
        if let color {
            self.dominantArtworkColor = color
        }
        updateNowPlayingInfo()
    }

    public func appendPostedComment(_ comment: SCComment) {
        currentComments.append(comment)
        currentComments.sort { ($0.timestamp ?? Int.max) < ($1.timestamp ?? Int.max) }
    }

    public func removeComment(id: Int) {
        currentComments.removeAll { $0.id == id }
    }

    private func applyVolume() {
        let effective = isMuted ? Float(0) : Float(volume)
        dspEngine.setVolume(effective)
        if !isCrossfading {
            activePlayer?.volume = effective
        }
    }

    private func applyPitchAlgorithm(to item: AVPlayerItem?) {
        item?.audioTimePitchAlgorithm = vinylPitchMode ? .varispeed : .timeDomain
    }

    public func syncDiscordPresence() {
        let track = currentTrack
        let playing = isPlaying
        let time = currentTime
        let dur = duration
        let enabled = settings.discordRPCEnabled
        Task {
            await DiscordRPCService.shared.setEnabled(enabled)
            await DiscordRPCService.shared.updatePresence(track: track, isPlaying: playing, currentTime: time, duration: dur)
        }
    }

    // MARK: - macOS Media Keys & Control Center Now Playing

    private func configureRemoteCommands() {
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPlaying == false { self?.togglePlayPause() }
            }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPlaying == true { self?.togglePlayPause() }
            }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextTrack(fromAutoAdvance: false) }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousTrack() }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let target = posEvent.positionTime
            Task { @MainActor in self?.seek(to: target) }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        let infoCenter = MPNowPlayingInfoCenter.default()
        guard let track = currentTrack else {
            infoCenter.nowPlayingInfo = nil
            infoCenter.playbackState = .stopped
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.user.displayName,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : track.durationSeconds,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0
        ]
        if let genre = track.genre {
            info[MPMediaItemPropertyGenre] = genre
        }
        if let artURL = track.artwork(size: .t500),
           let nsImage = ArtworkCache.shared.cachedImage(for: artURL) {
            let artwork = MPMediaItemArtwork(boundsSize: nsImage.size) { _ in nsImage }
            info[MPMediaItemPropertyArtwork] = artwork
        }
        infoCenter.nowPlayingInfo = info
        infoCenter.playbackState = isPlaying ? .playing : .paused
    }
}
