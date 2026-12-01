import AppKit
import SwiftUI

/// Native macOS sharing utilities: `NSSharingServicePicker` (AirDrop, Messages, Mail, Notes, etc.),
/// clipboard copy, and SoundCloud timestamped links (`#t=1:23`).
@MainActor
public enum OxidShareHelper {
    public static func timestampedURL(baseString: String?, seconds: TimeInterval?) -> URL? {
        guard let baseString, !baseString.isEmpty else { return nil }
        if let seconds, seconds >= 1 {
            let formatted = formatTimeInterval(seconds)
            return URL(string: "\(baseString)#t=\(formatted)") ?? URL(string: baseString)
        }
        return URL(string: baseString)
    }

    public static func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    public static func presentNativeSharePicker(items: [Any]) {
        guard !items.isEmpty,
              let window = NSApp.keyWindow ?? NSApp.mainWindow,
              let contentView = window.contentView else {
            return
        }
        let mouseInWindow = window.mouseLocationOutsideOfEventStream
        let point = contentView.convert(mouseInWindow, from: nil)
        let rect = NSRect(x: point.x, y: point.y, width: 1, height: 1)
        let picker = NSSharingServicePicker(items: items)
        picker.show(relativeTo: rect, of: contentView, preferredEdge: .minY)
    }
}

/// Reusable Share menu button with macOS native Share Sheet, Copy Link, optional Copy at Current Time, and Open in Browser.
public struct ShareMenuButton: View {
    @Environment(AppState.self) private var appState

    public let title: String
    public let urlString: String?
    public let currentTimestamp: TimeInterval?
    public let palette: OxidPalette
    public var pillStyle: Bool = false

    public init(
        title: String,
        urlString: String?,
        currentTimestamp: TimeInterval? = nil,
        palette: OxidPalette,
        pillStyle: Bool = false
    ) {
        self.title = title
        self.urlString = urlString
        self.currentTimestamp = currentTimestamp
        self.palette = palette
        self.pillStyle = pillStyle
    }

    public var body: some View {
        Menu {
            if let urlString, let url = URL(string: urlString) {
                Button {
                    OxidShareHelper.presentNativeSharePicker(items: [url])
                } label: {
                    Label("Share via macOS (AirDrop, Messages…)", systemImage: "square.and.arrow.up")
                }

                Button {
                    OxidShareHelper.copyToClipboard(urlString)
                    appState.showToast(icon: "doc.on.doc", text: "Copied link for \"\(title)\"")
                } label: {
                    Label("Copy Link", systemImage: "link")
                }

                if let ts = currentTimestamp, ts >= 1,
                   let tsURL = OxidShareHelper.timestampedURL(baseString: urlString, seconds: ts) {
                    Button {
                        OxidShareHelper.copyToClipboard(tsURL.absoluteString)
                        appState.showToast(icon: "clock.badge.checkmark", text: "Copied link at \(formatTimeInterval(ts))")
                    } label: {
                        Label("Copy Link at \(formatTimeInterval(ts))", systemImage: "clock")
                    }

                    Button {
                        OxidShareHelper.presentNativeSharePicker(items: [tsURL])
                    } label: {
                        Label("Share at \(formatTimeInterval(ts)) via macOS…", systemImage: "paperplane")
                    }
                }

                Divider()

                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Open on SoundCloud", systemImage: "safari")
                }
            }
        } label: {
            if pillStyle {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        Capsule()
                            .fill(palette.surfaceElevated)
                            .overlay(Capsule().stroke(palette.border, lineWidth: 1))
                    )
            } else {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 13))
                    .foregroundStyle(urlString == nil ? palette.textMuted.opacity(0.4) : palette.textSecondary)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(urlString == nil)
        .help("Share")
    }
}
