import SwiftUI

public struct InspectorDrawerView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var newCommentText = ""
    @State private var replyingToComment: SCComment?
    @State private var isPostingComment = false
    @State private var newCueLabel = ""

    // Lyrics manual search & custom editor state
    @State private var showLyricsSearch = false
    @State private var lyricsSearchQuery = ""
    @State private var lyricsSearchResults: [TrackLyrics] = []
    @State private var isSearchingLyrics = false
    @State private var showCustomLyricsEditor = false
    @State private var customLyricsDraft = ""

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            // Segmented Tabs: Queue / Lyrics / Comments / Cues & Info
            HStack(spacing: 3) {
                ForEach(InspectorTab.allCases, id: \.self) { tab in
                    Button {
                        state.inspectorTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: state.inspectorTab == tab ? .semibold : .medium))
                            .foregroundStyle(state.inspectorTab == tab ? .white : palette.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(state.inspectorTab == tab ? palette.accent : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 10)

            Divider().overlay(palette.border)

            switch state.inspectorTab {
            case .queue:
                queueTab
            case .lyrics:
                lyricsTab
            case .comments:
                commentsTab
            case .info:
                trackAndCuesTab
            }
        }
        .frame(width: 335)
        .background(palette.surface.opacity(0.96))
        .overlay(alignment: .leading) {
            Rectangle().fill(palette.border).frame(width: 1)
        }
    }

    // MARK: - Queue Tab (With Source Attribution!)

    private var queueTab: some View {
        let player = appState.player

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let current = player.currentTrack {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("NOW PLAYING")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textMuted)
                            Spacer()
                            sourcePill(player.currentTrackSource)
                        }
                        compactQueueRow(track: current, source: nil, isActive: true, onRemove: nil)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("UP NEXT (\(player.queue.count))")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.textMuted)
                        Spacer()
                        if !player.queue.isEmpty {
                            Button("Clear") {
                                player.clearQueue()
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.accent)
                            .buttonStyle(.plain)
                        }
                    }

                    if player.queue.isEmpty {
                        Text(appState.settings.autoplayRelatedRadio
                             ? "Queue is empty — Oxid Radio will seamlessly pick related tracks next."
                             : "Queue is empty. Right-click any track to add it to Up Next.")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textMuted)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(Array(player.queue.enumerated()), id: \.element.id) { idx, item in
                            compactQueueRow(track: item.track, source: item.source, isActive: false) {
                                player.removeFromQueue(id: item.id)
                            }
                            .onTapGesture {
                                player.playQueuedItem(at: idx)
                            }
                        }
                    }
                }

                if !player.relatedTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.accentSecondary)
                            Text("RELATED RADIO")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textMuted)
                        }

                        ForEach(player.relatedTracks.prefix(8)) { track in
                            compactQueueRow(track: track, source: "Related Radio", isActive: false, onRemove: nil)
                                .onTapGesture {
                                    player.play(track: track, source: "Related Radio")
                                }
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    private func sourcePill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(palette.accentSecondary)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.accent.opacity(0.14)))
    }

    private func compactQueueRow(track: SCTrack, source: String?, isActive: Bool, onRemove: (() -> Void)?) -> some View {
        HStack(spacing: 9) {
            ArtworkView(url: track.artwork(size: .t200), cornerRadius: 6)
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? palette.accent : palette.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(track.user.displayName)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                    if let source, !source.isEmpty {
                        Text("· \(source)")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.accentSecondary.opacity(0.85))
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.textMuted)
                }
                .buttonStyle(.plain)
            } else {
                Text(track.formattedDuration)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.textMuted)
            }
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isActive ? palette.accent.opacity(0.12) : palette.surfaceElevated.opacity(0.6))
        )
    }

    // MARK: - Synced Lyrics Tab (Follow the Vocal + Manual Search & Custom Editor)

    private var lyricsTab: some View {
        let player = appState.player

        return VStack(spacing: 0) {
            if let track = player.currentTrack {
                // Toolbar: source badge + Search + Paste Custom
                HStack(spacing: 8) {
                    if let lyrics = player.currentLyrics {
                        Text(lyrics.isSynced ? "SYNCED · \(lyrics.source)" : lyrics.source)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(lyrics.isSynced ? Color(hex: "#10B981") : palette.textMuted)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.surfaceElevated))
                    } else {
                        Text("LYRICS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.textMuted)
                    }

                    Spacer()

                    Button {
                        showCustomLyricsEditor = false
                        showLyricsSearch.toggle()
                        if lyricsSearchQuery.isEmpty {
                            lyricsSearchQuery = "\(track.user.displayName) \(track.title)"
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(showLyricsSearch ? palette.accent : palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Search LRCLIB Lyrics Manually")

                    Button {
                        showLyricsSearch = false
                        showCustomLyricsEditor.toggle()
                        customLyricsDraft = player.currentLyrics?.rawLRC ?? ""
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 11.5))
                            .foregroundStyle(showCustomLyricsEditor ? palette.accent : palette.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Paste or Edit Custom Lyrics / LRC")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                if showLyricsSearch {
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            TextField("Search song lyrics…", text: $lyricsSearchQuery)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                                .onSubmit { performManualLyricsSearch(trackID: track.id) }

                            Button("Find") { performManualLyricsSearch(trackID: track.id) }
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 8).fill(palette.accent))
                                .buttonStyle(.plain)
                        }

                        if isSearchingLyrics {
                            ProgressView().controlSize(.small)
                        } else if !lyricsSearchResults.isEmpty {
                            ScrollView {
                                VStack(spacing: 6) {
                                    ForEach(Array(lyricsSearchResults.enumerated()), id: \.offset) { _, candidate in
                                        Button {
                                            player.setLyricsForCurrentTrack(candidate)
                                            showLyricsSearch = false
                                            appState.showToast(icon: "text.quote", text: "Applied lyrics for \"\(candidate.title)\"")
                                        } label: {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(candidate.title.isEmpty ? track.title : candidate.title)
                                                        .font(.system(size: 12, weight: .semibold))
                                                        .foregroundStyle(palette.textPrimary)
                                                        .lineLimit(1)
                                                    Text(candidate.artist)
                                                        .font(.system(size: 10.5))
                                                        .foregroundStyle(palette.textMuted)
                                                        .lineLimit(1)
                                                }
                                                Spacer()
                                                if candidate.isSynced {
                                                    Text("SYNCED")
                                                        .font(.system(size: 9, weight: .bold))
                                                        .foregroundStyle(Color(hex: "#10B981"))
                                                }
                                            }
                                            .padding(8)
                                            .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .frame(maxHeight: 160)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }

                if showCustomLyricsEditor {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Paste plain text or `[mm:ss.xx]` synced LRC:")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.textMuted)
                        TextEditor(text: $customLyricsDraft)
                            .font(.system(size: 12, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                            .frame(height: 150)

                        HStack {
                            Spacer()
                            Button("Cancel") { showCustomLyricsEditor = false }
                                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                            Button("Save Lyrics") {
                                let parsed = LyricsService.parseCustomLyrics(rawText: customLyricsDraft, track: track)
                                player.setLyricsForCurrentTrack(parsed)
                                showCustomLyricsEditor = false
                                appState.showToast(icon: "text.quote", text: "Saved custom lyrics")
                            }
                            .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }

                Divider().overlay(palette.border)

                if player.isLoadingLyrics {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Fetching synced lyrics…")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let lyrics = player.currentLyrics, !lyrics.lines.isEmpty {
                    let activeID = activeLyricLineID(in: lyrics, at: player.currentTime)
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 10) {
                                ForEach(lyrics.lines) { line in
                                    let isActive = line.id == activeID
                                    Button {
                                        if let t = line.time {
                                            player.seek(to: t)
                                        }
                                    } label: {
                                        Text(line.text)
                                            .font(.system(size: isActive ? 15.5 : 13.5, weight: isActive ? .bold : .medium))
                                            .foregroundStyle(isActive ? palette.accentSecondary : (lyrics.isSynced ? palette.textSecondary.opacity(0.68) : palette.textPrimary))
                                            .multilineTextAlignment(.leading)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.vertical, 3)
                                            .animation(.easeOut(duration: 0.18), value: isActive)
                                    }
                                    .buttonStyle(.plain)
                                    .id(line.id)
                                }
                            }
                            .padding(16)
                        }
                        .onChange(of: activeID) { _, newID in
                            if let newID {
                                withAnimation(.easeInOut(duration: 0.35)) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "text.quote")
                            .font(.system(size: 28))
                            .foregroundStyle(palette.textMuted)
                        Text("No Lyrics Found Automatically")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Try searching manually or paste your own synced LRC lyrics.")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.textMuted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 18)
                        HStack(spacing: 8) {
                            Button("Search") {
                                showLyricsSearch = true
                                lyricsSearchQuery = "\(track.user.displayName) \(track.title)"
                                performManualLyricsSearch(trackID: track.id)
                            }
                            .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                            Button("Paste Own") {
                                showCustomLyricsEditor = true
                            }
                            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ContentUnavailableView("No Track Playing", systemImage: "text.quote", description: Text("Play a track to follow synced vocal lyrics."))
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private func activeLyricLineID(in lyrics: TrackLyrics, at time: TimeInterval) -> UUID? {
        guard lyrics.isSynced else { return nil }
        return lyrics.lines.last(where: { ($0.time ?? .infinity) <= time + 0.25 })?.id
    }

    private func performManualLyricsSearch(trackID: Int) {
        let q = lyricsSearchQuery
        isSearchingLyrics = true
        Task {
            let results = await LyricsService.shared.searchLyrics(query: q, forTrackID: trackID)
            self.lyricsSearchResults = results
            self.isSearchingLyrics = false
        }
    }

    // MARK: - Timed Comments Tab (Threaded Replies + Delete Own Comments)

    private var commentsTab: some View {
        let player = appState.player
        let myID = appState.auth.currentUser?.id
        let topLevel = player.currentComments.filter { $0.parentID == nil }
        let repliesByParent = Dictionary(grouping: player.currentComments.filter { $0.parentID != nil }) { $0.parentID! }

        return VStack(spacing: 0) {
            if player.currentComments.isEmpty {
                ContentUnavailableView(
                    "No Timed Comments",
                    systemImage: "bubble.left.and.bubble.right",
                    description: Text(player.currentTrack == nil ? "Play a track to see SoundCloud timed comments." : "No comments on this track yet.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(topLevel) { comment in
                            commentBubble(comment: comment, isReply: false, myID: myID, player: player)

                            if let children = repliesByParent[comment.id], !children.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(children) { reply in
                                        commentBubble(comment: reply, isReply: true, myID: myID, player: player)
                                    }
                                }
                                .padding(.leading, 18)
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(palette.border)
                                        .frame(width: 2)
                                        .padding(.leading, 8)
                                }
                            }
                        }
                    }
                    .padding(12)
                }
            }

            Divider().overlay(palette.border)
            if appState.auth.isAuthenticated, let track = player.currentTrack {
                VStack(spacing: 6) {
                    if let target = replyingToComment {
                        HStack(spacing: 6) {
                            Image(systemName: "arrowshape.turn.up.left.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.accent)
                            Text("Replying to \(target.user.displayName)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.accentSecondary)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                replyingToComment = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                    }

                    HStack(spacing: 8) {
                        TextField(
                            replyingToComment != nil
                                ? "Write a reply…"
                                : "Comment at \(formatTimeInterval(player.currentTime))…",
                            text: $newCommentText
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                        .onSubmit { postComment(for: track) }

                        Button {
                            postComment(for: track)
                        } label: {
                            if isPostingComment {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "paperplane.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white)
                                    .padding(7)
                                    .background(Circle().fill(palette.accent))
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(newCommentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPostingComment)
                    }
                    .padding(10)
                }
            } else {
                HStack {
                    Text("Sign in to post & reply to comments")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textMuted)
                    Spacer()
                    Button("Sign In") { appState.showSignInSheet = true }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .buttonStyle(.plain)
                }
                .padding(10)
            }
        }
    }

    private func commentBubble(comment: SCComment, isReply: Bool, myID: Int?, player: AudioPlayerEngine) -> some View {
        let isNearNow: Bool = {
            guard !isReply, let ts = comment.timestampSeconds else { return false }
            return abs(ts - player.currentTime) < 4.0
        }()
        let isMine = myID != nil && (comment.user.id == myID || comment.userID == myID)

        return HStack(alignment: .top, spacing: 8) {
            Button {
                appState.openArtist(comment.user)
            } label: {
                ArtworkView(url: comment.user.avatar(size: .large), cornerRadius: isReply ? 11 : 14, fallbackIcon: "person.fill")
                    .frame(width: isReply ? 22 : 28, height: isReply ? 22 : 28)
            }
            .buttonStyle(.plain)
            .help("View \(comment.user.displayName)'s Profile")

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Button {
                        appState.openArtist(comment.user)
                    } label: {
                        Text(comment.user.displayName)
                            .font(.system(size: isReply ? 11 : 11.5, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if let ts = comment.timestampSeconds, !isReply {
                        Button {
                            player.seek(to: ts)
                        } label: {
                            Text(formatTimeInterval(ts))
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(isNearNow ? palette.accent : palette.textMuted)
                        }
                        .buttonStyle(.plain)
                    }

                    if appState.auth.isAuthenticated && !isReply {
                        Button {
                            replyingToComment = comment
                        } label: {
                            Image(systemName: "arrowshape.turn.up.left")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.textMuted)
                        }
                        .buttonStyle(.plain)
                        .help("Reply")
                    }

                    if isMine {
                        Button {
                            deleteComment(comment)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                                .foregroundStyle(.red.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .help("Delete Your Comment")
                    }
                }

                Text(comment.body)
                    .font(.system(size: isReply ? 11.5 : 12))
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let ts = comment.timestampSeconds {
                            player.seek(to: ts)
                        }
                    }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isNearNow ? palette.accent.opacity(0.16) : palette.surfaceElevated.opacity(isReply ? 0.35 : 0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isNearNow ? palette.accent.opacity(0.4) : Color.clear, lineWidth: 1)
                )
        )
    }

    private func postComment(for track: SCTrack) {
        let body = newCommentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        let parent = replyingToComment
        let tsMs = parent?.timestamp ?? Int(appState.player.currentTime * 1000)
        isPostingComment = true
        Task {
            defer { isPostingComment = false }
            do {
                let posted = try await SoundCloudAPI.shared.postComment(
                    trackID: track.id,
                    body: body,
                    timestampMs: tsMs,
                    parentID: parent?.id
                )
                appState.player.appendPostedComment(posted)
                newCommentText = ""
                replyingToComment = nil
                appState.showToast(
                    icon: "bubble.left.fill",
                    text: parent != nil ? "Reply posted" : "Comment posted at \(formatTimeInterval(Double(tsMs) / 1000))"
                )
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }

    private func deleteComment(_ comment: SCComment) {
        Task {
            do {
                try await SoundCloudAPI.shared.deleteComment(commentID: comment.id)
                appState.player.removeComment(id: comment.id)
                appState.showToast(icon: "trash", text: "Deleted comment")
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Track Info & Cue Points Tab

    private var trackAndCuesTab: some View {
        let player = appState.player

        return ScrollView {
            if let track = player.currentTrack {
                let cues = appState.library.cuePoints(for: track.id)

                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SAVED CUE POINTS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.textMuted)

                        HStack(spacing: 6) {
                            TextField("Label (e.g. Drop, Vocals)…", text: $newCueLabel)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 7).fill(palette.surfaceElevated))

                            Button {
                                appState.addCueAtCurrentPosition(label: newCueLabel)
                                newCueLabel = ""
                            } label: {
                                Label("Pin", systemImage: "bookmark.fill")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(palette.accent))
                            }
                            .buttonStyle(.plain)
                        }

                        if cues.isEmpty {
                            Text("Pin timestamps to jump straight to favorite drops, intros, or sections.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.textMuted)
                        } else {
                            ForEach(cues) { cue in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(Color(hex: cue.colorHex))
                                        .frame(width: 8, height: 8)
                                    Text(cue.label)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(palette.textPrimary)
                                    Spacer()
                                    Text(formatTimeInterval(cue.timestamp))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.accentSecondary)
                                    Button {
                                        appState.library.removeCuePoint(trackID: track.id, cueID: cue.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(palette.textMuted)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                                .contentShape(Rectangle())
                                .onTapGesture { player.seek(to: cue.timestamp) }
                            }
                        }
                    }

                    Divider().overlay(palette.border)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("TRACK STATS")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(palette.textMuted)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            statMiniCard(title: "Plays", value: formatCompactNumber(track.playbackCount), icon: "play.fill")
                            statMiniCard(title: "Likes", value: formatCompactNumber(track.likesCount), icon: "heart.fill")
                            statMiniCard(title: "Reposts", value: formatCompactNumber(track.repostsCount), icon: "arrow.2.squarepath")
                            statMiniCard(title: "Comments", value: formatCompactNumber(track.commentCount), icon: "bubble.left.fill")
                        }
                    }

                    if !track.parsedTags.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("TAGS")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textMuted)
                            FlowTagWrap(tags: Array(track.parsedTags.prefix(12)), palette: palette) { tag in
                                appState.globalSearchQuery = tag
                                appState.selectedDestination = .search
                                appState.navigationPath.removeAll()
                            }
                        }
                    }

                    if let desc = track.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("DESCRIPTION")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.textMuted)
                            Text(desc)
                                .font(.system(size: 12))
                                .foregroundStyle(palette.textSecondary)
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(12)
            } else {
                ContentUnavailableView("No Track Playing", systemImage: "waveform", description: Text("Play a track to inspect metadata and pin cue points."))
                    .padding(.top, 40)
            }
        }
    }

    private func statMiniCard(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(palette.accent)
                Text(title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.textMuted)
            }
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(palette.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))
    }
}

private struct FlowTagWrap: View {
    let tags: [String]
    let palette: OxidPalette
    let onTap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(tags, id: \.self) { tag in
                Button {
                    onTap(tag)
                } label: {
                    Text("#\(tag)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accentSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accent.opacity(0.14)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
