import Foundation

/// Thread-safe, token-sanitizing diagnostic logger writing to `~/Library/Logs/OxidCloud/oxidcloud.log`.
public actor DiagnosticsLogger {
    public static let shared = DiagnosticsLogger()

    public let logDirectoryURL: URL
    public let logFileURL: URL

    private let formatter: ISO8601DateFormatter

    public init() {
        let libraryLogs = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Logs/OxidCloud", isDirectory: true)
            ?? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("OxidCloudLogs", isDirectory: true)
        try? FileManager.default.createDirectory(at: libraryLogs, withIntermediateDirectories: true)
        self.logDirectoryURL = libraryLogs
        self.logFileURL = libraryLogs.appendingPathComponent("oxidcloud.log")

        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.formatter = fmt
    }

    public func log(_ message: String, category: String = "APP", level: String = "INFO") {
        let sanitized = sanitize(message)
        let line = "[\(formatter.string(from: Date()))] [\(level)] [\(category)] \(sanitized)\n"
        guard let data = line.data(using: .utf8) else { return }

        if FileManager.default.fileExists(atPath: logFileURL.path) {
            if let handle = try? FileHandle(forWritingTo: logFileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        } else {
            try? data.write(to: logFileURL, options: .atomic)
        }
    }

    public func readRecentLogs(maxBytes: Int = 32_768) -> String {
        guard let data = try? Data(contentsOf: logFileURL) else { return "No logs recorded yet." }
        let slice = data.count > maxBytes ? data.suffix(maxBytes) : data
        return String(data: slice, encoding: .utf8) ?? ""
    }

    public func clearLogs() {
        try? "".write(to: logFileURL, atomically: true, encoding: .utf8)
    }

    private func sanitize(_ raw: String) -> String {
        var out = raw
        let patterns = [
            #"oauth_token=[^&\s]+"#,
            #"OAuth\s+[A-Za-z0-9\-_]+"#,
            #"session_id=[^&\s]+"#,
            #"Signature=[^&\s]+"#
        ]
        for p in patterns {
            if let regex = try? NSRegularExpression(pattern: p, options: .caseInsensitive) {
                let range = NSRange(out.startIndex..., in: out)
                out = regex.stringByReplacingMatches(in: out, range: range, withTemplate: "[REDACTED]")
            }
        }
        return out
    }
}
