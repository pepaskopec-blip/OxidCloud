import Foundation
import Security
import WebKit

@MainActor
@Observable
public final class AuthService {
    public private(set) var currentUser: SCUser?
    public private(set) var isCheckingSession = false
    public private(set) var lastAuthError: String?
    public private(set) var remoteLikedTrackIDs: Set<Int> = []
    public private(set) var remoteLikedTracks: [SCTrack] = []
    public private(set) var remoteRepostedTrackIDs: Set<Int> = []
    public private(set) var remoteFollowingUserIDs: Set<Int> = []
    public private(set) var remotePlaylists: [SCPlaylist] = []
    public private(set) var remoteLikedPlaylistIDs: Set<Int> = []
    public private(set) var cloudPlayHistory: [SCTrack] = []

    public var ownedCloudPlaylists: [SCPlaylist] {
        guard let myID = currentUser?.id else { return [] }
        return remotePlaylists.filter { $0.user?.id == myID && $0.id.intValue != nil }
    }

    public var isAuthenticated: Bool {
        currentUser != nil
    }

    private let keychainService = "com.oxidcloud.soundcloud"
    private let keychainAccount = "oauth_token"

    public init() {}

    public func restoreSessionIfAvailable() async {
        guard let token = loadTokenFromKeychain(), !token.isEmpty else { return }
        await authenticate(with: token, saveToKeychain: false)
    }

    public func authenticate(with token: String, saveToKeychain: Bool = true) async {
        var cleaned = token.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        if cleaned.lowercased().hasPrefix("oauth ") {
            cleaned = String(cleaned.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !cleaned.isEmpty else {
            lastAuthError = "OAuth token is empty."
            return
        }

        isCheckingSession = true
        lastAuthError = nil
        await SoundCloudAPI.shared.setOAuthToken(cleaned)

        do {
            let user = try await SoundCloudAPI.shared.fetchMe()
            self.currentUser = user
            if saveToKeychain {
                saveTokenToKeychain(cleaned)
            }
            await refreshRemoteLibrary()
        } catch {
            self.currentUser = nil
            await SoundCloudAPI.shared.setOAuthToken(nil)
            self.lastAuthError = error.localizedDescription
        }

        isCheckingSession = false
    }

    public func refreshRemoteLibrary() async {
        guard let user = currentUser else { return }
        async let likesTask = try? SoundCloudAPI.shared.fetchLikedTracks(userID: user.id, limit: 80)
        async let playlistsTask = try? SoundCloudAPI.shared.fetchUserLikedAndOwnedPlaylists(userID: user.id, limit: 40)
        async let repostsTask = try? SoundCloudAPI.shared.fetchUserReposts(userID: user.id, limit: 60)
        async let followingsTask = try? SoundCloudAPI.shared.fetchUserFollowings(userID: user.id, limit: 100)

        if let likesResult = await likesTask {
            self.remoteLikedTracks = likesResult.tracks
            self.remoteLikedTrackIDs = Set(likesResult.tracks.map(\.id))
        }
        if let playlists = await playlistsTask {
            self.remotePlaylists = playlists
            let myID = user.id
            self.remoteLikedPlaylistIDs = Set(playlists.compactMap { pl in
                guard pl.user?.id != myID else { return nil }
                return pl.id.intValue
            })
        }
        if let reposts = await repostsTask {
            self.remoteRepostedTrackIDs = Set(reposts.compactMap { $0.track?.id })
        }
        if let followings = await followingsTask {
            self.remoteFollowingUserIDs = Set(followings.map(\.id))
        }
        if let cloudHistory = try? await SoundCloudAPI.shared.fetchCloudPlayHistory(limit: 50) {
            self.cloudPlayHistory = cloudHistory
        }
    }

    public func refreshCloudHistory() async {
        guard currentUser != nil else { return }
        if let history = try? await SoundCloudAPI.shared.fetchCloudPlayHistory(limit: 50) {
            self.cloudPlayHistory = history
        }
    }

    public func syncPlaylistLike(playlist: SCPlaylist, liked: Bool) async {
        guard let user = currentUser, let pid = playlist.id.intValue else { return }
        if liked {
            remoteLikedPlaylistIDs.insert(pid)
            if !remotePlaylists.contains(where: { $0.id == playlist.id }) {
                remotePlaylists.insert(playlist, at: 0)
            }
        } else {
            remoteLikedPlaylistIDs.remove(pid)
            remotePlaylists.removeAll { $0.id == playlist.id && $0.user?.id != user.id }
        }
        try? await SoundCloudAPI.shared.setPlaylistLiked(userID: user.id, playlistID: pid, liked: liked)
    }

    public func createCloudPlaylist(title: String, description: String, isPublic: Bool, trackIDs: [Int]) async throws -> SCPlaylist {
        let created = try await SoundCloudAPI.shared.createCloudPlaylist(
            title: title,
            description: description,
            isPublic: isPublic,
            trackIDs: trackIDs
        )
        remotePlaylists.insert(created, at: 0)
        return created
    }

    public func addTrack(_ track: SCTrack, toCloudPlaylist playlist: SCPlaylist) async throws {
        guard let pid = playlist.id.intValue else { return }
        let full = try await SoundCloudAPI.shared.fetchFullPlaylist(playlist)
        var ids = full.tracks.map(\.id)
        if !ids.contains(track.id) {
            ids.append(track.id)
        }
        let updated = try await SoundCloudAPI.shared.updateCloudPlaylist(playlistID: pid, trackIDs: ids)
        if let idx = remotePlaylists.firstIndex(where: { $0.id == playlist.id }) {
            remotePlaylists[idx] = updated
        }
    }

    public func removeTrack(trackID: Int, fromCloudPlaylist playlist: SCPlaylist) async throws -> [SCTrack] {
        guard let pid = playlist.id.intValue else { return [] }
        let full = try await SoundCloudAPI.shared.fetchFullPlaylist(playlist)
        let remaining = full.tracks.filter { $0.id != trackID }
        let updated = try await SoundCloudAPI.shared.updateCloudPlaylist(playlistID: pid, trackIDs: remaining.map(\.id))
        if let idx = remotePlaylists.firstIndex(where: { $0.id == playlist.id }) {
            remotePlaylists[idx] = updated
        }
        return remaining
    }

    public func deleteCloudPlaylist(_ playlist: SCPlaylist) async throws {
        guard let pid = playlist.id.intValue else { return }
        try await SoundCloudAPI.shared.deleteCloudPlaylist(playlistID: pid)
        remotePlaylists.removeAll { $0.id == playlist.id }
    }

    public func syncRepost(track: SCTrack, reposted: Bool) async {
        guard let user = currentUser else { return }
        if reposted {
            remoteRepostedTrackIDs.insert(track.id)
        } else {
            remoteRepostedTrackIDs.remove(track.id)
        }
        try? await SoundCloudAPI.shared.setTrackReposted(userID: user.id, trackID: track.id, reposted: reposted)
    }

    public func syncFollow(userID: Int, followed: Bool) async {
        guard currentUser != nil else { return }
        if followed {
            remoteFollowingUserIDs.insert(userID)
        } else {
            remoteFollowingUserIDs.remove(userID)
        }
        try? await SoundCloudAPI.shared.setUserFollowed(userID: userID, followed: followed)
    }

    public func syncLike(track: SCTrack, liked: Bool) async {
        guard let user = currentUser else { return }
        if liked {
            remoteLikedTrackIDs.insert(track.id)
            if !remoteLikedTracks.contains(where: { $0.id == track.id }) {
                remoteLikedTracks.insert(track, at: 0)
            }
        } else {
            remoteLikedTrackIDs.remove(track.id)
            remoteLikedTracks.removeAll { $0.id == track.id }
        }
        try? await SoundCloudAPI.shared.setTrackLiked(userID: user.id, trackID: track.id, liked: liked)
    }

    public func signOut() async {
        currentUser = nil
        remoteLikedTrackIDs.removeAll()
        remoteLikedTracks.removeAll()
        remoteRepostedTrackIDs.removeAll()
        remoteFollowingUserIDs.removeAll()
        remotePlaylists.removeAll()
        remoteLikedPlaylistIDs.removeAll()
        cloudPlayHistory.removeAll()
        lastAuthError = nil
        deleteTokenFromKeychain()
        await SoundCloudAPI.shared.setOAuthToken(nil)

        // Clear SoundCloud cookies in default WKWebsiteDataStore
        let dataStore = WKWebsiteDataStore.default()
        let cookies = await dataStore.httpCookieStore.allCookies()
        for cookie in cookies where cookie.domain.contains("soundcloud") {
            await dataStore.httpCookieStore.deleteCookie(cookie)
        }
    }

    // MARK: - Keychain

    private func saveTokenToKeychain(_ token: String) {
        guard let data = token.data(using: .utf8) else { return }
        deleteTokenFromKeychain()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private func loadTokenFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func deleteTokenFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
