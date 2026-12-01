import AppKit
import SwiftUI
import WebKit

public struct SignInSheetView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    public let palette: OxidPalette

    @State private var selectedMode = 0
    @State private var manualToken = ""
    @State private var reloadTrigger = UUID()
    @State private var statusText: String?

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect SoundCloud Account")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Text("Unlocks Following Stream, Synced Likes, Playlists & Timed Comments")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
                if selectedMode == 0 {
                    Button {
                        reloadTrigger = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
                    .help("Reload Sign-In Page")
                }
                Button("Close") { dismiss() }
                    .buttonStyle(OxidSecondaryButtonStyle(palette: palette))
            }
            .padding(16)
            .background(palette.surface)

            Picker("Method", selection: $selectedMode) {
                Text("Web Sign-In").tag(0)
                Text("Paste OAuth Token").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(palette.surface)

            if appState.auth.isCheckingSession {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Verifying SoundCloud session…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.accentSecondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(palette.accent.opacity(0.12))
            } else if let statusText {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(palette.accentSecondary)
                    Text(statusText)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.textSecondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(palette.surfaceElevated)
            }

            if let error = appState.auth.lastAuthError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
            }

            if selectedMode == 0 {
                SoundCloudWebLoginView(
                    reloadTrigger: reloadTrigger,
                    onStatusChange: { msg in
                        statusText = msg
                    },
                    onTokenCaptured: { capturedToken in
                        Task {
                            await appState.auth.authenticate(with: capturedToken)
                            if appState.auth.isAuthenticated {
                                appState.showToast(
                                    icon: "checkmark.circle.fill",
                                    text: "Signed in as \(appState.auth.currentUser?.displayName ?? "SoundCloud User")"
                                )
                                dismiss()
                            }
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textMuted)
                    Text("Popup windows are enabled for Apple / Google / Facebook login. If Google blocks embedded login, use Email sign-in or Paste OAuth Token.")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.textMuted)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(palette.surface)
            } else {
                manualTokenTab
            }
        }
        .frame(width: 600, height: 740)
    }

    private var manualTokenTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Manual OAuth Token")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(palette.textPrimary)

            Text("Works with any login method (including Google/Apple 2FA) and stores the token securely in your macOS Keychain:")
                .font(.system(size: 12.5))
                .foregroundStyle(palette.textSecondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("1. Sign in to soundcloud.com in Safari or Chrome.")
                Text("2. Open Web Inspector / DevTools → Storage (or Application) → Cookies → soundcloud.com.")
                Text("3. Copy the value of the `oauth_token` cookie and paste it below.")
            }
            .font(.system(size: 12))
            .foregroundStyle(palette.textSecondary)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))

            Button {
                if let url = URL(string: "https://soundcloud.com/signin") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("Open soundcloud.com in Browser", systemImage: "safari")
            }
            .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

            SecureField("Paste oauth_token value…", text: $manualToken)
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .monospaced))
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))

            HStack {
                Spacer()
                Button {
                    Task {
                        await appState.auth.authenticate(with: manualToken)
                        if appState.auth.isAuthenticated {
                            appState.showToast(
                                icon: "checkmark.circle.fill",
                                text: "Signed in as \(appState.auth.currentUser?.displayName ?? "SoundCloud User")"
                            )
                            dismiss()
                        }
                    }
                } label: {
                    if appState.auth.isCheckingSession {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Connect Account")
                    }
                }
                .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                .disabled(manualToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || appState.auth.isCheckingSession)
            }

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }
}

private struct SoundCloudWebLoginView: NSViewRepresentable {
    let reloadTrigger: UUID
    let onStatusChange: @MainActor (String?) -> Void
    let onTokenCaptured: @MainActor (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onStatusChange: onStatusChange, onTokenCaptured: onTokenCaptured)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        // Center SoundCloud's .webAuthContainerWrapper & 450px secure.soundcloud.com auth iframe dead-center
        let centerSignInScript = WKUserScript(
            source: Self.signInCenteringJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(centerSignInScript)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15"

        context.coordinator.attach(to: webView)
        context.coordinator.lastReloadTrigger = reloadTrigger

        if let url = URL(string: "https://soundcloud.com/signin") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    private static let signInCenteringJS = """
    (function() {
        function injectOxidCenterCSS() {
            const host = location.hostname || '';
            if (!host.endsWith('soundcloud.com')) return;
            if (document.getElementById('oxidcloud-signin-style')) return;
            const style = document.createElement('style');
            style.id = 'oxidcloud-signin-style';
            style.textContent = `
                html, body {
                    margin: 0 !important;
                    padding: 0 !important;
                    min-width: 0 !important;
                    width: 100% !important;
                    max-width: 100vw !important;
                    overflow-x: hidden !important;
                    background: #121212 !important;
                }
                header, [role="banner"], .header, .l-footer, .announcements {
                    display: none !important;
                }
                .webAuthContainerWrapper {
                    position: fixed !important;
                    inset: 0 !important;
                    width: 100vw !important;
                    height: 100vh !important;
                    min-width: 0 !important;
                    max-width: 100vw !important;
                    margin: 0 !important;
                    padding: 0 !important;
                    left: 0 !important;
                    top: 0 !important;
                    right: 0 !important;
                    bottom: 0 !important;
                    transform: none !important;
                    display: flex !important;
                    justify-content: center !important;
                    align-items: flex-start !important;
                    background: #121212 !important;
                    z-index: 2147483647 !important;
                }
                .webAuthContainerWrapper > iframe,
                iframe[src*="secure.soundcloud.com"] {
                    position: relative !important;
                    width: 450px !important;
                    max-width: 100vw !important;
                    height: 100vh !important;
                    margin: 0 auto !important;
                    left: auto !important;
                    right: auto !important;
                    top: auto !important;
                    transform: none !important;
                    border: none !important;
                    display: block !important;
                }
            `;
            (document.head || document.documentElement).appendChild(style);
            window.scrollTo(0, 0);
        }
        injectOxidCenterCSS();
        new MutationObserver(injectOxidCenterCSS).observe(document.documentElement, { childList: true, subtree: true });
    })();
    """

    func updateNSView(_ nsView: WKWebView, context: Context) {
        if context.coordinator.lastReloadTrigger != reloadTrigger {
            context.coordinator.lastReloadTrigger = reloadTrigger
            if let url = URL(string: "https://soundcloud.com/signin") {
                nsView.load(URLRequest(url: url))
            }
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKHTTPCookieStoreObserver {
        let onStatusChange: @MainActor (String?) -> Void
        let onTokenCaptured: @MainActor (String) -> Void
        var lastReloadTrigger = UUID()

        private weak var mainWebView: WKWebView?
        private var popupWindows: [ObjectIdentifier: NSWindow] = [:]
        private var pollTask: Task<Void, Never>?
        private var lastCapturedToken: String?

        init(
            onStatusChange: @escaping @MainActor (String?) -> Void,
            onTokenCaptured: @escaping @MainActor (String) -> Void
        ) {
            self.onStatusChange = onStatusChange
            self.onTokenCaptured = onTokenCaptured
        }

        func attach(to webView: WKWebView) {
            self.mainWebView = webView
            webView.configuration.websiteDataStore.httpCookieStore.add(self)

            // Periodically inspect cookie store in case SPA sets oauth_token asynchronously after popup closes
            pollTask?.cancel()
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(800))
                    guard let self, !Task.isCancelled, let wv = self.mainWebView else { break }
                    self.checkForOAuthCookie(in: wv.configuration.websiteDataStore.httpCookieStore)
                }
            }
        }

        func teardown() {
            pollTask?.cancel()
            pollTask = nil
            if let store = mainWebView?.configuration.websiteDataStore.httpCookieStore {
                store.remove(self)
            }
            closeAllPopups()
        }

        // MARK: - WKUIDelegate (Enables OAuth Popup Windows for Apple / Google / Facebook)

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
            configuration.defaultWebpagePreferences.allowsContentJavaScript = true

            let popupWebView = WKWebView(frame: .zero, configuration: configuration)
            popupWebView.navigationDelegate = self
            popupWebView.uiDelegate = self
            popupWebView.customUserAgent = webView.customUserAgent

            let width = max(460, CGFloat(windowFeatures.width?.doubleValue ?? 520))
            let height = max(560, CGFloat(windowFeatures.height?.doubleValue ?? 660))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Sign In — OxidCloud"
            window.isReleasedWhenClosed = false
            window.contentView = popupWebView
            window.center()
            window.makeKeyAndOrderFront(nil)

            popupWindows[ObjectIdentifier(popupWebView)] = window
            onStatusChange("Complete sign-in in the popup window…")

            return popupWebView
        }

        func webViewDidClose(_ webView: WKWebView) {
            let key = ObjectIdentifier(webView)
            if let window = popupWindows.removeValue(forKey: key) {
                window.close()
            }
            onStatusChange(nil)
            if let store = mainWebView?.configuration.websiteDataStore.httpCookieStore {
                checkForOAuthCookie(in: store)
            }
        }

        // MARK: - WKNavigationDelegate

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            checkForOAuthCookie(in: webView.configuration.websiteDataStore.httpCookieStore)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            checkForOAuthCookie(in: webView.configuration.websiteDataStore.httpCookieStore)
            return .allow
        }

        // MARK: - WKHTTPCookieStoreObserver

        func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            checkForOAuthCookie(in: cookieStore)
        }

        private func checkForOAuthCookie(in cookieStore: WKHTTPCookieStore) {
            cookieStore.getAllCookies { [weak self] cookies in
                guard let self else { return }
                if let tokenCookie = cookies.first(where: {
                    $0.name == "oauth_token"
                    && $0.domain.contains("soundcloud")
                    && !$0.value.isEmpty
                }) {
                    let token = tokenCookie.value
                    Task { @MainActor in
                        guard self.lastCapturedToken != token else { return }
                        self.lastCapturedToken = token
                        self.closeAllPopups()
                        self.onStatusChange("Captured SoundCloud session, signing in…")
                        self.onTokenCaptured(token)
                    }
                }
            }
        }

        private func closeAllPopups() {
            for window in popupWindows.values {
                window.close()
            }
            popupWindows.removeAll()
        }
    }
}
