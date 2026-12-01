import SwiftUI

/// Official-app-style Activity Notifications Feed & Direct Messages (DM) Inbox.
public struct ActivityInboxView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var selectedTab = 0 // 0 = Activity, 1 = Direct Messages
    @State private var activities: [SCActivityItem] = []
    @State private var conversations: [SCConversation] = []
    @State private var selectedConversation: SCConversation?
    @State private var messages: [SCMessage] = []
    @State private var replyText = ""

    @State private var isLoadingActivities = false
    @State private var isLoadingConversations = false
    @State private var isLoadingMessages = false
    @State private var isSendingMessage = false

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        Group {
            if !appState.auth.isAuthenticated {
                signedOutView
            } else {
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Activity & Inbox")
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(palette.textPrimary)
                            Text("Notifications, new followers, comments, and direct messages")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.textSecondary)
                        }

                        Spacer()

                        Picker("Mode", selection: $selectedTab) {
                            Text("Notifications").tag(0)
                            Text("Messages (\(conversations.count))").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 250)

                        Button {
                            Task { await refreshAll() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 20)
                    .padding(.bottom, 14)

                    Divider().overlay(palette.border)

                    if selectedTab == 0 {
                        activityFeedView
                    } else {
                        directMessagesView
                    }
                }
            }
        }
        .background(palette.canvas)
        .task(id: appState.auth.currentUser?.id) {
            if appState.auth.isAuthenticated {
                await refreshAll()
            }
        }
    }

    private var signedOutView: some View {
        VStack(spacing: 16) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 38))
                .foregroundStyle(palette.accent)
            Text("Sign In for Activity & Direct Messages")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(palette.textPrimary)
            Text("Connect your SoundCloud account to view notifications (followers, likes, reposts, replies) and chat via Direct Messages.")
                .font(.system(size: 13))
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Sign In to SoundCloud") {
                appState.showSignInSheet = true
            }
            .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Activity Notifications Feed

    private var activityFeedView: some View {
        ScrollView {
            VStack(spacing: 8) {
                if isLoadingActivities && activities.isEmpty {
                    ProgressView("Loading notifications…")
                        .padding(.top, 60)
                } else if activities.isEmpty {
                    ContentUnavailableView(
                        "All Caught Up",
                        systemImage: "bell.slash",
                        description: Text("New followers, likes, reposts, and comment replies will appear here.")
                    )
                    .padding(.top, 60)
                } else {
                    ForEach(activities) { item in
                        HStack(spacing: 12) {
                            ZStack(alignment: .bottomTrailing) {
                                Button {
                                    if let u = item.user { appState.openArtist(u) }
                                } label: {
                                    ArtworkView(url: item.user?.avatar(size: .t200), cornerRadius: 21, fallbackIcon: "person.fill")
                                        .frame(width: 42, height: 42)
                                }
                                .buttonStyle(.plain)

                                Image(systemName: item.symbolName)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(4)
                                    .background(Circle().fill(palette.accent))
                                    .offset(x: 3, y: 3)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    if let user = item.user {
                                        Button {
                                            appState.openArtist(user)
                                        } label: {
                                            Text(user.displayName)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundStyle(palette.textPrimary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Text(item.summaryText)
                                        .font(.system(size: 13))
                                        .foregroundStyle(palette.textSecondary)
                                }

                                if let comment = item.comment {
                                    Text("\"\(comment.body)\"")
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.textPrimary.opacity(0.9))
                                        .lineLimit(2)
                                }

                                if let track = item.track {
                                    Button {
                                        appState.player.play(track: track, source: "Notifications")
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "play.circle.fill")
                                                .foregroundStyle(palette.accent)
                                            Text(track.title)
                                                .font(.system(size: 12, weight: .medium))
                                                .foregroundStyle(palette.accentSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            Spacer()

                            if let track = item.track {
                                Button {
                                    appState.player.play(track: track, source: "Notifications")
                                } label: {
                                    ArtworkView(url: track.artwork(size: .t200), cornerRadius: 7)
                                        .frame(width: 40, height: 40)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(palette.surface)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.border, lineWidth: 1))
                        )
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 18)
        }
    }

    // MARK: - Direct Messages Split View

    private var directMessagesView: some View {
        let myID = appState.auth.currentUser?.id

        return HStack(spacing: 0) {
            // Left: Conversation List
            ScrollView {
                VStack(spacing: 6) {
                    if isLoadingConversations && conversations.isEmpty {
                        ProgressView().padding(.top, 40)
                    } else if conversations.isEmpty {
                        ContentUnavailableView(
                            "No Messages Yet",
                            systemImage: "envelope",
                            description: Text("Visit any artist's profile and click Message to start a conversation.")
                        )
                        .padding(.top, 40)
                    } else {
                        ForEach(conversations) { conv in
                            let other = conv.otherUser(myUserID: myID)
                            let isSelected = selectedConversation?.id == conv.id
                            Button {
                                selectedConversation = conv
                                Task { await loadMessages(for: conv) }
                            } label: {
                                HStack(spacing: 10) {
                                    ArtworkView(url: other?.avatar(size: .t200), cornerRadius: 20, fallbackIcon: "person.fill")
                                        .frame(width: 40, height: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(other?.displayName ?? "SoundCloud User")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(palette.textPrimary)
                                                .lineLimit(1)
                                            Spacer()
                                            if conv.read == false {
                                                Circle().fill(palette.accent).frame(width: 7, height: 7)
                                            }
                                        }
                                        Text(conv.lastMessage?.content ?? conv.summary ?? "Open conversation")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(palette.textMuted)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(isSelected ? palette.accent.opacity(0.16) : palette.surface)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
            }
            .frame(width: 280)
            .background(palette.surface.opacity(0.6))

            Divider().overlay(palette.border)

            // Right: Active Thread
            if let conv = selectedConversation {
                let other = conv.otherUser(myUserID: myID)
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        if let other {
                            Button {
                                appState.openArtist(other)
                            } label: {
                                HStack(spacing: 10) {
                                    ArtworkView(url: other.avatar(size: .t200), cornerRadius: 16, fallbackIcon: "person.fill")
                                        .frame(width: 32, height: 32)
                                    Text(other.displayName)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(palette.textPrimary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(palette.surface)

                    Divider().overlay(palette.border)

                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if isLoadingMessages && messages.isEmpty {
                                ProgressView().padding(.top, 40)
                            } else {
                                ForEach(messages, id: \.stableID) { msg in
                                    let isMine = (msg.sender?.id ?? msg.senderID) == myID
                                    HStack {
                                        if isMine { Spacer(minLength: 60) }
                                        Text(msg.content ?? "")
                                            .font(.system(size: 13))
                                            .foregroundStyle(isMine ? .white : palette.textPrimary)
                                            .padding(.horizontal, 13)
                                            .padding(.vertical, 9)
                                            .background(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .fill(isMine ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surfaceElevated))
                                            )
                                            .textSelection(.enabled)
                                        if !isMine { Spacer(minLength: 60) }
                                    }
                                }
                            }
                        }
                        .padding(18)
                    }

                    Divider().overlay(palette.border)

                    HStack(spacing: 10) {
                        TextField("Write a message…", text: $replyText)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                            .onSubmit { sendMessage(to: other, in: conv) }

                        Button {
                            sendMessage(to: other, in: conv)
                        } label: {
                            if isSendingMessage {
                                ProgressView().controlSize(.small)
                            } else {
                                Label("Send", systemImage: "paperplane.fill")
                            }
                        }
                        .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                        .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSendingMessage || other == nil)
                    }
                    .padding(14)
                    .background(palette.surface)
                }
            } else {
                ContentUnavailableView("Select a Conversation", systemImage: "bubble.left.and.bubble.right")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func refreshAll() async {
        guard let myID = appState.auth.currentUser?.id else { return }
        isLoadingActivities = true
        isLoadingConversations = true
        async let acts = try? SoundCloudAPI.shared.fetchActivities(limit: 40)
        async let convs = try? SoundCloudAPI.shared.fetchConversations(userID: myID, limit: 30)
        self.activities = await acts ?? []
        self.conversations = await convs ?? []
        isLoadingActivities = false
        isLoadingConversations = false

        if selectedConversation == nil, let first = conversations.first {
            selectedConversation = first
            await loadMessages(for: first)
        }
    }

    private func loadMessages(for conv: SCConversation) async {
        guard let myID = appState.auth.currentUser?.id else { return }
        isLoadingMessages = true
        self.messages = (try? await SoundCloudAPI.shared.fetchConversationMessages(userID: myID, conversationID: conv.id, limit: 50)) ?? []
        isLoadingMessages = false
    }

    private func sendMessage(to recipient: SCUser?, in conv: SCConversation) {
        guard let myID = appState.auth.currentUser?.id, let recipient else { return }
        let body = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        isSendingMessage = true
        Task {
            defer { isSendingMessage = false }
            do {
                try await SoundCloudAPI.shared.sendDirectMessage(fromUserID: myID, toUserID: recipient.id, content: body)
                replyText = ""
                await loadMessages(for: conv)
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }
}

// MARK: - Quick Direct Message Compose Sheet (from any Artist Profile)

public struct DirectMessageComposeSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    public let recipient: SCUser
    public let palette: OxidPalette

    @State private var messageBody = ""
    @State private var isSending = false

    public init(recipient: SCUser, palette: OxidPalette) {
        self.recipient = recipient
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ArtworkView(url: recipient.avatar(size: .t200), cornerRadius: 18, fallbackIcon: "person.fill")
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Message \(recipient.displayName)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Text("Direct message on SoundCloud")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textMuted)
                }
                Spacer()
            }

            TextEditor(text: $messageBody)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
                .frame(height: 130)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                Button {
                    send()
                } label: {
                    if isSending { ProgressView().controlSize(.small) } else { Label("Send Message", systemImage: "paperplane.fill") }
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(messageBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
            }
        }
        .padding(20)
        .frame(width: 430)
        .background(palette.surface)
    }

    private func send() {
        guard let myID = appState.auth.currentUser?.id else { return }
        let content = messageBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await SoundCloudAPI.shared.sendDirectMessage(fromUserID: myID, toUserID: recipient.id, content: content)
                appState.showToast(icon: "paperplane.fill", text: "Message sent to \(recipient.displayName)")
                dismiss()
            } catch {
                appState.showToast(icon: "exclamationmark.triangle", text: error.localizedDescription, isError: true)
            }
        }
    }
}
