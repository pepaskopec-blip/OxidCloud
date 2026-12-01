import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Creator Studio — Upload audio tracks from your Mac and edit/manage your SoundCloud uploads.
public struct CreatorStudioView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var myTracks: [SCTrack] = []
    @State private var isLoading = false

    // Upload form state
    @State private var selectedFileURL: URL?
    @State private var uploadTitle = ""
    @State private var uploadGenre = ""
    @State private var uploadTags = ""
    @State private var uploadDescription = ""
    @State private var uploadIsPublic = true
    @State private var isUploading = false
    @State private var uploadError: String?

    // Edit Track Metadata sheet
    @State private var editingTrack: SCTrack?

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    private var totalPlays: Int { myTracks.reduce(0) { $0 + ($1.playbackCount ?? 0) } }
    private var totalLikes: Int { myTracks.reduce(0) { $0 + ($1.likesCount ?? 0) } }
    private var totalReposts: Int { myTracks.reduce(0) { $0 + ($1.repostsCount ?? 0) } }

    public var body: some View {
        Group {
            if !appState.auth.isAuthenticated {
                VStack(spacing: 16) {
                    Image(systemName: "square.and.arrow.up.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(palette.accent)
                    Text("Sign In to Open Creator Studio")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("Upload tracks from your Mac, track your plays/likes, and edit track metadata directly on your SoundCloud profile.")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    Button("Sign In to SoundCloud") { appState.showSignInSheet = true }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Image(systemName: "waveform.badge.plus")
                                        .foregroundStyle(palette.accent)
                                    Text("CREATOR STUDIO")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .tracking(1.3)
                                        .foregroundStyle(palette.accentSecondary)
                                }
                                Text("Upload & Manage Your Tracks")
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                    .foregroundStyle(palette.textPrimary)
                            }
                            Spacer()
                            Button {
                                if let url = URL(string: "https://soundcloud.com/upload") {
                                    NSWorkspace.shared.open(url)
                                }
                            } label: {
                                Label("Web Uploader", systemImage: "safari")
                            }
                            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                            Button {
                                Task { await loadMyTracks() }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                        }

                        // Creator KPIs
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                            creatorKPI("Uploaded Tracks", value: "\(myTracks.count)", icon: "waveform")
                            creatorKPI("Total Plays", value: formatCompactNumber(totalPlays), icon: "play.fill")
                            creatorKPI("Total Likes", value: formatCompactNumber(totalLikes), icon: "heart.fill")
                            creatorKPI("Total Reposts", value: formatCompactNumber(totalReposts), icon: "arrow.2.squarepath")
                        }

                        // Upload Card
                        uploadCard

                        // Your Uploaded Tracks Manager
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Your SoundCloud Uploads")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(palette.textPrimary)

                            if isLoading && myTracks.isEmpty {
                                ProgressView("Loading your uploads…")
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 36)
                            } else if myTracks.isEmpty {
                                ContentUnavailableView(
                                    "No Uploaded Tracks Yet",
                                    systemImage: "music.mic",
                                    description: Text("Drop an audio file above to publish your first track to SoundCloud.")
                                )
                                .padding(.vertical, 24)
                            } else {
                                VStack(spacing: 6) {
                                    ForEach(myTracks) { track in
                                        HStack(spacing: 12) {
                                            ArtworkView(url: track.artwork(size: .t200), cornerRadius: 8)
                                                .frame(width: 46, height: 46)
                                                .onTapGesture {
                                                    appState.player.play(track: track, contextQueue: myTracks, source: "Creator Studio")
                                                }

                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(track.title)
                                                    .font(.system(size: 13.5, weight: .semibold))
                                                    .foregroundStyle(palette.textPrimary)
                                                    .lineLimit(1)
                                                HStack(spacing: 10) {
                                                    Label(formatCompactNumber(track.playbackCount), systemImage: "play.fill")
                                                    Label(formatCompactNumber(track.likesCount), systemImage: "heart.fill")
                                                    Label(formatCompactNumber(track.repostsCount), systemImage: "arrow.2.squarepath")
                                                    if let genre = track.genre, !genre.isEmpty {
                                                        Text("· \(genre)")
                                                    }
                                                }
                                                .font(.system(size: 11))
                                                .foregroundStyle(palette.textMuted)
                                            }

                                            Spacer()

                                            Button("Edit") {
                                                editingTrack = track
                                            }
                                            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                                            Button(role: .destructive) {
                                                deleteUploadedTrack(track)
                                            } label: {
                                                Image(systemName: "trash")
                                                    .foregroundStyle(.red.opacity(0.85))
                                            }
                                            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                                            .help("Delete Track from SoundCloud")
                                        }
                                        .padding(10)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated.opacity(0.6)))
                                    }
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 16).fill(palette.surface))
                            }
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 20)
                    .padding(.bottom, 28)
                }
            }
        }
        .background(palette.canvas)
        .task(id: appState.auth.currentUser?.id) {
            if appState.auth.isAuthenticated {
                await loadMyTracks()
            }
        }
        .sheet(item: $editingTrack) { track in
            EditTrackMetadataSheet(track: track, palette: palette) { updated in
                if let idx = myTracks.firstIndex(where: { $0.id == updated.id }) {
                    myTracks[idx] = updated
                }
            }
            .environment(appState)
        }
    }

    private var uploadCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Upload New Audio Track")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Button {
                    pickAudioFile()
                } label: {
                    Label(selectedFileURL?.lastPathComponent ?? "Choose Audio File (MP3 / WAV / FLAC / M4A)…", systemImage: "folder")
                }
                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
            }

            HStack(spacing: 12) {
                TextField("Track title…", text: $uploadTitle)
                    .textFieldStyle(.plain)
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))

                TextField("Genre (e.g. Electronic, Hip-Hop)…", text: $uploadGenre)
                    .textFieldStyle(.plain)
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))
                    .frame(width: 220)
            }

            HStack(spacing: 12) {
                TextField("Tags (space-separated)…", text: $uploadTags)
                    .textFieldStyle(.plain)
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))

                Toggle("Public", isOn: $uploadIsPublic)
                    .toggleStyle(.switch)
                    .tint(palette.accent)
                    .frame(width: 110)
            }

            TextField("Description (optional)…", text: $uploadDescription)
                .textFieldStyle(.plain)
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 9).fill(palette.surfaceElevated))

            if let uploadError {
                HStack {
                    Text(uploadError)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Open Web Uploader") {
                        if let url = URL(string: "https://soundcloud.com/upload") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                }
            }

            HStack {
                Spacer()
                Button {
                    Task { await performUpload() }
                } label: {
                    if isUploading {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(.white)
                            Text("Uploading…")
                        }
                    } else {
                        Label("Upload to SoundCloud", systemImage: "arrow.up.circle.fill")
                    }
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(selectedFileURL == nil || uploadTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isUploading)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(palette.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.border, lineWidth: 1))
        )
    }

    private func creatorKPI(_ label: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(palette.accent)
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textPrimary)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
    }

    private func pickAudioFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .mp3, .wav, .mpeg4Audio, .aiff]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            selectedFileURL = url
            if uploadTitle.isEmpty {
                uploadTitle = url.deletingPathExtension().lastPathComponent
            }
        }
    }

    private func performUpload() async {
        guard let fileURL = selectedFileURL else { return }
        isUploading = true
        uploadError = nil
        do {
            let created = try await SoundCloudAPI.shared.uploadTrack(
                fileURL: fileURL,
                title: uploadTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                description: uploadDescription,
                genre: uploadGenre,
                tagList: uploadTags,
                isPublic: uploadIsPublic
            )
            myTracks.insert(created, at: 0)
            selectedFileURL = nil
            uploadTitle = ""
            uploadGenre = ""
            uploadTags = ""
            uploadDescription = ""
            appState.showToast(icon: "checkmark.circle.fill", text: "Uploaded \"\(created.title)\" to SoundCloud!")
        } catch {
            uploadError = "SoundCloud upload returned: \(error.localizedDescription). If SoundCloud requires web verification, click Open Web Uploader."
        }
        isUploading = false
    }

    private func loadMyTracks() async {
        guard let myID = appState.auth.currentUser?.id else { return }
        isLoading = true
        self.myTracks = (try? await SoundCloudAPI.shared.fetchUserTracks(userID: myID, limit: 50)) ?? []
        isLoading = false
    }

    private func deleteUploadedTrack(_ track: SCTrack) {
        Task {
            do {
                try await SoundCloudAPI.shared.deleteTrack(trackID: track.id)
                myTracks.removeAll { $0.id == track.id }
                appState.showToast(icon: "trash", text: "Deleted \"\(track.title)\" from SoundCloud")
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }
}

private struct EditTrackMetadataSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let track: SCTrack
    let palette: OxidPalette
    let onSaved: (SCTrack) -> Void

    @State private var title: String
    @State private var genre: String
    @State private var tags: String
    @State private var description: String
    @State private var isPublic = true
    @State private var isSaving = false

    init(track: SCTrack, palette: OxidPalette, onSaved: @escaping (SCTrack) -> Void) {
        self.track = track
        self.palette = palette
        self.onSaved = onSaved
        _title = State(initialValue: track.title)
        _genre = State(initialValue: track.genre ?? "")
        _tags = State(initialValue: track.tagList ?? "")
        _description = State(initialValue: track.description ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit Track Metadata")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(palette.textPrimary)

            TextField("Title", text: $title).textFieldStyle(.roundedBorder)
            TextField("Genre", text: $genre).textFieldStyle(.roundedBorder)
            TextField("Tags", text: $tags).textFieldStyle(.roundedBorder)
            TextField("Description", text: $description).textFieldStyle(.roundedBorder)
            Toggle("Public", isOn: $isPublic).toggleStyle(.switch).tint(palette.accent)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                Button {
                    save()
                } label: {
                    if isSaving { ProgressView().controlSize(.small) } else { Text("Save Changes") }
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
            }
        }
        .padding(22)
        .frame(width: 440)
        .background(palette.surface)
    }

    private func save() {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let updated = try await SoundCloudAPI.shared.updateTrackMetadata(
                    trackID: track.id,
                    title: title,
                    description: description,
                    genre: genre,
                    tagList: tags,
                    isPublic: isPublic
                )
                onSaved(updated)
                appState.showToast(icon: "checkmark.circle.fill", text: "Updated \"\(updated.title)\"")
                dismiss()
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }
}
