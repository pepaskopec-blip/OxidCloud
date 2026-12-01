import Darwin
import Foundation

/// Zero-dependency native macOS Discord Rich Presence client over local Unix domain socket (`discord-ipc-0..9`).
public actor DiscordRPCService {
    public static let shared = DiscordRPCService()

    // Public SoundCloud / OxidCloud Discord App ID (customizable)
    private let clientID = "1211329342913253437"
    private var socketFD: Int32 = -1
    private var isConnected = false
    private var isEnabled = true

    public init() {}

    public func setEnabled(_ enabled: Bool) {
        self.isEnabled = enabled
        if !enabled {
            clearPresence()
            disconnect()
        }
    }

    public func updatePresence(track: SCTrack?, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {
        guard isEnabled else { return }
        guard let track else {
            clearPresence()
            return
        }

        if !isConnected {
            connectIfDiscordRunning()
        }
        guard isConnected else { return }

        var activity: [String: Any] = [
            "type": 2, // Listening
            "details": String(track.title.prefix(120)),
            "state": "by \(String(track.user.displayName.prefix(100)))"
        ]

        var assets: [String: Any] = [
            "large_text": "OxidCloud — Native macOS SoundCloud"
        ]
        if let artURL = track.artwork(size: .t500)?.absoluteString {
            assets["large_image"] = artURL
        }
        activity["assets"] = assets

        if isPlaying && duration > 1 {
            let now = Date().timeIntervalSince1970
            let start = Int(now - currentTime)
            let end = Int(now + max(0, duration - currentTime))
            activity["timestamps"] = [
                "start": start,
                "end": end
            ]
        }

        if let permalink = track.permalinkURL, permalink.hasPrefix("https://") {
            activity["buttons"] = [
                ["label": "Listen on SoundCloud", "url": permalink]
            ]
        }

        let payload: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": Int(ProcessInfo.processInfo.processIdentifier),
                "activity": activity
            ],
            "nonce": UUID().uuidString
        ]
        sendFrame(opcode: 1, jsonObject: payload)
    }

    public func clearPresence() {
        guard isConnected else { return }
        let payload: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": Int(ProcessInfo.processInfo.processIdentifier)
            ],
            "nonce": UUID().uuidString
        ]
        sendFrame(opcode: 1, jsonObject: payload)
    }

    private func connectIfDiscordRunning() {
        disconnect()
        let baseDirs = [
            ProcessInfo.processInfo.environment["TMPDIR"],
            "/tmp"
        ].compactMap { $0 }

        for dir in baseDirs {
            for idx in 0..<10 {
                let path = (dir as NSString).appendingPathComponent("discord-ipc-\(idx)")
                if openUnixSocket(path: path) {
                    isConnected = true
                    let handshake: [String: Any] = [
                        "v": 1,
                        "client_id": clientID
                    ]
                    sendFrame(opcode: 0, jsonObject: handshake)
                    return
                }
            }
        }
    }

    private func openUnixSocket(path: String) -> Bool {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = path.utf8CString
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count <= maxLen else {
            close(fd)
            return false
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dst in
                for i in 0..<pathBytes.count {
                    dst[i] = pathBytes[i]
                }
            }
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, addrLen)
            }
        }

        if result == 0 {
            self.socketFD = fd
            return true
        } else {
            close(fd)
            return false
        }
    }

    private func sendFrame(opcode: UInt32, jsonObject: [String: Any]) {
        guard socketFD >= 0,
              let jsonData = try? JSONSerialization.data(withJSONObject: jsonObject) else {
            return
        }

        var packet = Data(capacity: 8 + jsonData.count)
        var op = opcode.littleEndian
        var len = UInt32(jsonData.count).littleEndian
        withUnsafeBytes(of: &op) { packet.append(contentsOf: $0) }
        withUnsafeBytes(of: &len) { packet.append(contentsOf: $0) }
        packet.append(jsonData)

        let written = packet.withUnsafeBytes { rawBuf -> Int in
            guard let base = rawBuf.baseAddress else { return -1 }
            return Darwin.send(socketFD, base, packet.count, 0)
        }
        if written < 0 {
            disconnect()
        }
    }

    private func disconnect() {
        if socketFD >= 0 {
            close(socketFD)
            socketFD = -1
        }
        isConnected = false
    }
}
