import SwiftUI

public struct PlayerDockView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var showAudioToolsPopover = false
    @State private var showSleepPopover = false

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        let player = appState.player
        let track = player.currentTrack

        VStack(spacing: 0) {
            if let error = player.playbackError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Button("Retry") {
                        if let track { player.play(track: track, source: player.currentTrackSource) }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Color.orange.opacity(0.14))
            }

            HStack(spacing: 16) {
                // LEFT: Track artwork + info + Superlike + Repost + Like + Share
                leftTrackSection(track: track)
                    .frame(width: 288, alignment: .leading)

                // CENTER: Transport + Status pills + High-Res Waveform Scrubber
                VStack(spacing: 5) {
                    HStack(spacing: 12) {
                        transportControls(player: player)
                        Spacer(minLength: 8)
                        statusIndicators(player: player)
                    }

                    HStack(spacing: 10) {
                        Text(formatTimeInterval(player.currentTime))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.textSecondary)
                            .frame(width: 40, alignment: .trailing)

                        WaveformView(
                            waveform: player.currentWaveform,
                            currentTime: player.currentTime,
                            duration: player.duration,
                            palette: palette,
                            comments: player.currentComments,
                            cuePoints: track.map { appState.library.cuePoints(for: $0.id) } ?? [],
                            loopStart: player.loopStart,
                            loopEnd: player.loopEnd,
                            showComments: appState.settings.showTimedCommentsOnWaveform,
                            compact: false,
                            onSeek: { player.seek(to: $0) }
                        )
                        .frame(height: 32)

                        Text(formatTimeInterval(player.duration))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.textMuted)
                            .frame(width: 40, alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity)

                // RIGHT: Customizable Pro Controls (EQ/FX, Offline, Lyrics, Voice, Cue, Deck, Sleep, Volume, Inspector)
                rightControlsSection(player: player, track: track)
                    .frame(minWidth: 270, alignment: .trailing)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
        }
        .background(
            ZStack {
                palette.surface
                if appState.settings.ambientArtworkGlow, track != nil {
                    LinearGradient(
                        colors: [player.dominantArtworkColor.opacity(0.16), .clear, palette.accent.opacity(0.08)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            }
        )
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.border)
                .frame(height: 1)
        }
    }

    // MARK: - Left Track Info

    @ViewBuilder
    private func leftTrackSection(track: SCTrack?) -> some View {
        HStack(spacing: 10) {
            Button {
                if track != nil {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        appState.showStageOverlay.toggle()
                    }
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    ArtworkView(url: track?.artwork(size: .t200), cornerRadius: 10)
                        .frame(width: 48, height: 48)
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)

                    if track != nil {
                        Image(systemName: appState.showStageOverlay ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3)
                            .background(Circle().fill(Color.black.opacity(0.65)))
                            .padding(3)
                    }
                }
            }
            .buttonStyle(.plain)
            .help("Toggle Oxid Stage Fullscreen Visualizer (⌘E)")

            if let track {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(1)

                    Button {
                        appState.openArtist(track.user)
                    } label: {
                        Text(track.user.displayName)
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 4)

                if appState.settings.showDockSuperlikeButton {
                    Button {
                        appState.toggleSuperlike(for: track)
                    } label: {
                        let superliked = appState.isTrackSuperliked(track.id)
                        Image(systemName: superliked ? "star.fill" : "star")
                            .font(.system(size: 13.5))
                            .foregroundStyle(superliked ? Color(hex: "#FBBF24") : palette.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Superlike (3× Oxid Wave weight)")
                }

                Button {
                    appState.toggleRepost(for: track)
                } label: {
                    let reposted = appState.isTrackReposted(track.id)
                    Image(systemName: "arrow.2.squarepath")
                        .font(.system(size: 13))
                        .foregroundStyle(reposted ? Color(hex: "#10B981") : palette.textMuted)
                }
                .buttonStyle(.plain)
                .help("Repost on SoundCloud")

                Button {
                    appState.toggleLike(for: track)
                } label: {
                    let liked = appState.isTrackLiked(track.id)
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.system(size: 14))
                        .foregroundStyle(liked ? palette.accent : palette.textMuted)
                }
                .buttonStyle(.plain)
                .help("Like Track (⌘L)")

                ShareMenuButton(
                    title: track.title,
                    urlString: track.permalinkURL,
                    currentTimestamp: appState.player.currentTime,
                    palette: palette
                )
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("OxidCloud")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.textSecondary)
                    Text("Pick a track or press ⌘K")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textMuted)
                }
            }
        }
    }

    // MARK: - Transport Controls

    @ViewBuilder
    private func transportControls(player: AudioPlayerEngine) -> some View {
        HStack(spacing: 14) {
            Button {
                player.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(player.isShuffleEnabled ? palette.accent : palette.textMuted)
            }
            .buttonStyle(.plain)
            .help("Shuffle Queue")

            Button {
                player.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.textPrimary)
            }
            .buttonStyle(.plain)
            .help("Previous Track (⌘←)")

            Button {
                player.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(palette.accentGradient)
                        .frame(width: 34, height: 34)
                        .shadow(color: palette.accent.opacity(0.4), radius: 8, y: 2)
                    if player.isBuffering {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: player.isPlaying ? 0 : 1)
                    }
                }
            }
            .buttonStyle(.plain)
            .help("Play / Pause (Space)")

            Button {
                player.nextTrack(fromAutoAdvance: false)
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(palette.textPrimary)
            }
            .buttonStyle(.plain)
            .help("Next Track (⌘→)")

            Button {
                player.cycleRepeatMode()
            } label: {
                Image(systemName: player.repeatMode.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(player.repeatMode != .off ? palette.accent : palette.textMuted)
            }
            .buttonStyle(.plain)
            .help("Repeat: \(player.repeatMode.rawValue)")
        }
    }

    // MARK: - Status Pills

    @ViewBuilder
    private func statusIndicators(player: AudioPlayerEngine) -> some View {
        let dsp = appState.settings.dsp
        HStack(spacing: 5) {
            if player.isPlayingOfflineFile {
                pillBadge(icon: "arrow.down.circle.fill", text: "OFFLINE", color: Color(hex: "#10B981"))
            }
            if dsp.isSlowedReverbEnabled {
                pillBadge(icon: "tortoise.fill", text: "SLOWED", color: Color(hex: "#A855F7"))
            }
            if dsp.isNightcoreEnabled {
                pillBadge(icon: "hare.fill", text: "NIGHTCORE", color: Color(hex: "#EC4899"))
            }
            if dsp.is8DSpatialEnabled {
                pillBadge(icon: "headphones", text: "8D", color: Color(hex: "#38BDF8"))
            }
            if dsp.isEQEnabled {
                pillBadge(icon: "slider.vertical.3", text: "EQ", color: palette.accent)
            }
            if player.isCrossfading {
                pillBadge(icon: "waveform.path.ecg", text: "XFADE", color: palette.accent)
            }
            if player.isABLoopActive {
                Button { player.clearABLoop() } label: {
                    pillBadge(icon: "repeat", text: player.isMomentPreviewActive ? "30S" : "A–B", color: palette.accentSecondary)
                }
                .buttonStyle(.plain)
                .help("Click to clear Loop")
            }
            if abs(player.playbackRate - 1.0) > 0.01 && !dsp.isSlowedReverbEnabled && !dsp.isNightcoreEnabled {
                pillBadge(
                    icon: player.vinylPitchMode ? "opticaldisc" : "gauge.with.needle",
                    text: String(format: "%.2gx", player.playbackRate),
                    color: palette.accentSecondary
                )
            }
            if let sleep = player.sleepTimerRemaining {
                pillBadge(icon: "moon.zzz.fill", text: formatTimeInterval(sleep), color: Color(hex: "#38BDF8"))
            } else if player.sleepAtEndOfTrack {
                pillBadge(icon: "moon.zzz.fill", text: "END", color: Color(hex: "#38BDF8"))
            }
        }
    }

    private func pillBadge(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .bold))
            Text(text)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 5.5)
        .padding(.vertical, 2)
        .background(Capsule().fill(color.opacity(0.16)))
    }

    // MARK: - Right Customizable Controls

    @ViewBuilder
    private func rightControlsSection(player: AudioPlayerEngine, track: SCTrack?) -> some View {
        @Bindable var bindablePlayer = player
        @Bindable var state = appState
        let settings = appState.settings

        HStack(spacing: 9) {
            if settings.showDockVoiceButton {
                Button {
                    state.showVoicePopover.toggle()
                } label: {
                    Image(systemName: appState.voice.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 13))
                        .foregroundStyle(appState.voice.isListening ? .red : palette.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Oxid Voice Assistant (⇧⌘V)")
                .popover(isPresented: $state.showVoicePopover, arrowEdge: .top) {
                    VoiceAssistantPopoverView(palette: palette)
                        .environment(appState)
                }
            }

            if settings.showDockLyricsButton {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        if state.showInspector && state.inspectorTab == .lyrics {
                            state.showInspector = false
                        } else {
                            state.inspectorTab = .lyrics
                            state.showInspector = true
                        }
                    }
                } label: {
                    Image(systemName: "text.quote")
                        .font(.system(size: 13))
                        .foregroundStyle(state.showInspector && state.inspectorTab == .lyrics ? palette.accent : palette.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Synced Lyrics (⌘Y)")
            }

            if settings.showDockEQButton {
                Button {
                    state.showEQSheet = true
                } label: {
                    Image(systemName: "slider.vertical.3")
                        .font(.system(size: 13))
                        .foregroundStyle(settings.dsp.requiresDSPGraph ? palette.accent : palette.textSecondary)
                }
                .buttonStyle(.plain)
                .help("10-Band EQ & Audio FX Studio (⇧⌘E)")
            }

            if settings.showDockOfflineButton {
                Button {
                    if let track { appState.downloadTrackOffline(track) }
                } label: {
                    let saved = track.map { appState.offline.isDownloaded($0.id) } ?? false
                    Image(systemName: saved ? "checkmark.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(saved ? Color(hex: "#10B981") : (track == nil ? palette.textMuted.opacity(0.4) : palette.textSecondary))
                }
                .buttonStyle(.plain)
                .disabled(track == nil)
                .help("Save Track Offline")
            }

            if settings.showDockCueButton {
                Button {
                    appState.addCueAtCurrentPosition()
                } label: {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(track == nil ? palette.textMuted.opacity(0.4) : palette.textSecondary)
                }
                .buttonStyle(.plain)
                .disabled(track == nil)
                .help("Pin Cue Point (⇧⌘B)")
            }

            // Speed, Crossfade & A-B Loop Deck Popover
            Button {
                showAudioToolsPopover.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13))
                    .foregroundStyle(
                        (abs(player.playbackRate - 1.0) > 0.01 || player.isABLoopActive)
                        ? palette.accent : palette.textSecondary
                    )
            }
            .buttonStyle(.plain)
            .help("Speed, Vinyl Pitch, Crossfade & A–B Loop")
            .popover(isPresented: $showAudioToolsPopover, arrowEdge: .top) {
                audioToolsPopover(player: player)
            }

            if settings.showDockSleepButton {
                Button {
                    showSleepPopover.toggle()
                } label: {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 13))
                        .foregroundStyle(
                            (player.sleepTimerRemaining != nil || player.sleepAtEndOfTrack)
                            ? Color(hex: "#38BDF8") : palette.textSecondary
                        )
                }
                .buttonStyle(.plain)
                .help("Sleep Timer")
                .popover(isPresented: $showSleepPopover, arrowEdge: .top) {
                    sleepTimerPopover(player: player)
                }
            }

            // Volume
            HStack(spacing: 5) {
                Button {
                    player.isMuted.toggle()
                } label: {
                    Image(systemName: volumeIcon(volume: player.volume, muted: player.isMuted))
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textSecondary)
                        .frame(width: 16)
                }
                .buttonStyle(.plain)
                .help("Mute / Unmute")

                Slider(value: $bindablePlayer.volume, in: 0...1)
                    .tint(palette.accent)
                    .controlSize(.mini)
                    .frame(width: 68)
            }

            // Native macOS AirPlay / Audio Output Device Picker
            AirPlayRoutePickerView(tintColor: palette.accent)
                .frame(width: 22, height: 22)
                .help("AirPlay & Audio Output Device")

            // Inspector Drawer
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    appState.showInspector.toggle()
                }
            } label: {
                Image(systemName: "sidebar.right")
                    .font(.system(size: 14))
                    .foregroundStyle(appState.showInspector ? palette.accent : palette.textSecondary)
            }
            .buttonStyle(.plain)
            .help("Toggle Queue, Lyrics & Comments (⌘I)")
        }
    }

    private func volumeIcon(volume: Double, muted: Bool) -> String {
        if muted || volume <= 0.01 { return "speaker.slash.fill" }
        if volume < 0.35 { return "speaker.wave.1.fill" }
        if volume < 0.72 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    @ViewBuilder
    private func audioToolsPopover(player: AudioPlayerEngine) -> some View {
        @Bindable var bindablePlayer = player
        @Bindable var bindableSettings = appState.settings

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Oxid Audio Deck")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Button("Open 10-Band EQ →") {
                    showAudioToolsPopover = false
                    appState.showEQSheet = true
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accent)
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Playback Speed")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                    Spacer()
                    Text(String(format: "%.2gx", player.playbackRate))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accent)
                }
                HStack(spacing: 6) {
                    ForEach([Float(0.5), 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        Button {
                            player.playbackRate = rate
                        } label: {
                            Text(String(format: "%g×", rate))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(abs(player.playbackRate - rate) < 0.01 ? .white : palette.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(abs(player.playbackRate - rate) < 0.01 ? palette.accent : palette.surfaceElevated)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Toggle(isOn: $bindablePlayer.vinylPitchMode) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("DJ Vinyl Pitch Mode")
                        .font(.system(size: 12, weight: .medium))
                    Text("Shifts pitch naturally with speed (varispeed)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textMuted)
                }
            }
            .toggleStyle(.switch)
            .tint(palette.accent)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Dual-Deck Crossfade")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.textSecondary)
                    Spacer()
                    Text(bindableSettings.crossfadeSeconds < 0.5 ? "Off" : String(format: "%.0fs", bindableSettings.crossfadeSeconds))
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.accent)
                }
                Slider(value: $bindableSettings.crossfadeSeconds, in: 0...12, step: 1)
                    .tint(palette.accent)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("A–B Section Loop")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.textSecondary)

                HStack(spacing: 8) {
                    Button {
                        player.setLoopPointA()
                    } label: {
                        Text(player.loopStart.map { "A: \(formatTimeInterval($0))" } ?? "Set A")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(player.loopStart != nil ? palette.accent.opacity(0.25) : palette.surfaceElevated))
                    }
                    .buttonStyle(.plain)

                    Button {
                        player.setLoopPointB()
                    } label: {
                        Text(player.loopEnd.map { "B: \(formatTimeInterval($0))" } ?? "Set B")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(player.loopEnd != nil ? palette.accent.opacity(0.25) : palette.surfaceElevated))
                    }
                    .buttonStyle(.plain)

                    if player.loopStart != nil {
                        Button("Clear") { player.clearABLoop() }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.red)
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 290)
    }

    @ViewBuilder
    private func sleepTimerPopover(player: AudioPlayerEngine) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sleep Timer")
                .font(.system(size: 13, weight: .bold))

            ForEach([15, 30, 45, 60], id: \.self) { mins in
                Button {
                    player.startSleepTimer(minutes: mins)
                    showSleepPopover = false
                    appState.showToast(icon: "moon.zzz.fill", text: "Sleep timer set for \(mins) min")
                } label: {
                    HStack {
                        Text("\(mins) minutes")
                        Spacer()
                        Image(systemName: "clock").foregroundStyle(palette.textMuted)
                    }
                    .font(.system(size: 12.5))
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Button {
                player.setSleepAtEndOfTrack()
                showSleepPopover = false
                appState.showToast(icon: "moon.zzz.fill", text: "Pausing after current track")
            } label: {
                HStack {
                    Text("End of current track")
                    Spacer()
                    Image(systemName: "stop.circle").foregroundStyle(palette.textMuted)
                }
                .font(.system(size: 12.5))
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if player.sleepTimerRemaining != nil || player.sleepAtEndOfTrack {
                Divider()
                Button("Cancel Sleep Timer") {
                    player.cancelSleepTimer()
                    showSleepPopover = false
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.red)
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: 210)
    }
}
