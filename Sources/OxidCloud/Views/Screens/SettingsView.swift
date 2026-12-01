import AppKit
import SwiftUI
import UniformTypeIdentifiers

public struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var logPreview = ""

    public init() {}

    public var body: some View {
        @Bindable var settings = appState.settings
        let palette = OxidPalette.forTheme(settings.selectedTheme)

        TabView {
            // Appearance & Wallpapers
            Form {
                Section("Oxid Theme Catalog (8 Themes)") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 8)], spacing: 8) {
                        ForEach(OxidThemeID.allCases) { theme in
                            let p = OxidPalette.forTheme(theme)
                            let selected = settings.selectedTheme == theme
                            Button {
                                settings.selectedTheme = theme
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 5) {
                                        Circle().fill(p.accent).frame(width: 12, height: 12)
                                        Circle().fill(p.accentSecondary).frame(width: 12, height: 12)
                                        Circle().fill(p.surfaceElevated).frame(width: 12, height: 12)
                                    }
                                    Text(theme.rawValue)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(p.textPrimary)
                                        .lineLimit(1)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill(p.canvas)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9)
                                                .stroke(selected ? p.accent : p.border, lineWidth: selected ? 2 : 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Custom Wallpaper") {
                    HStack {
                        Text(settings.customWallpaperPath.isEmpty ? "No custom wallpaper selected" : URL(fileURLWithPath: settings.customWallpaperPath).lastPathComponent)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button("Choose Image…") { pickWallpaper() }
                        if !settings.customWallpaperPath.isEmpty {
                            Button("Clear", role: .destructive) {
                                settings.customWallpaperPath = ""
                            }
                        }
                    }

                    if !settings.customWallpaperPath.isEmpty {
                        Slider(value: $settings.wallpaperOpacity, in: 0.05...0.6) {
                            Text("Wallpaper Opacity (\(Int(settings.wallpaperOpacity * 100))%)")
                        }
                        Slider(value: $settings.wallpaperBlur, in: 0...40) {
                            Text("Wallpaper Blur (\(Int(settings.wallpaperBlur))px)")
                        }
                    }
                }

                Section("Visual Polish") {
                    Toggle("Ambient Artwork Glow in Player Bar", isOn: $settings.ambientArtworkGlow)
                    Toggle("Show Timed Comment Markers on Waveform", isOn: $settings.showTimedCommentsOnWaveform)
                    Toggle("Show Menu Bar Mini-Player", isOn: $settings.showMenuBarPlayer)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("Appearance", systemImage: "paintbrush.fill")
            }

            // Player Bar Customization
            Form {
                Section("Your Player Bar — Show or Hide Quick Buttons") {
                    Toggle("Oxid Voice Assistant Microphone", isOn: $settings.showDockVoiceButton)
                    Toggle("Synced Lyrics Button", isOn: $settings.showDockLyricsButton)
                    Toggle("10-Band EQ & Audio FX Studio", isOn: $settings.showDockEQButton)
                    Toggle("Superlike Star (3× Wave Weight)", isOn: $settings.showDockSuperlikeButton)
                    Toggle("Offline Download Button", isOn: $settings.showDockOfflineButton)
                    Toggle("Pin Cue Point Button", isOn: $settings.showDockCueButton)
                    Toggle("Sleep Timer Button", isOn: $settings.showDockSleepButton)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("Player Bar", systemImage: "menubar.dock.rectangle")
            }

            // Audio & Integrations
            Form {
                Section("Streaming & CoreAudio DSP") {
                    Picker("Preferred Stream Quality", selection: $settings.audioQuality) {
                        ForEach(AudioQualityPreference.allCases) { q in
                            Text(q.rawValue).tag(q)
                        }
                    }
                    Toggle("Autoplay Related Tracks Radio when queue ends", isOn: $settings.autoplayRelatedRadio)
                    Toggle("Auto-skip Go+ 30-second previews in queue", isOn: $settings.skipSnippedPreviews)

                    HStack {
                        Text("10-Band EQ & Audio FX (Slowed, Reverb, 8D, Bass)")
                        Spacer()
                        Button("Open Studio EQ…") {
                            appState.showEQSheet = true
                        }
                    }
                }

                Section("Dual-Deck Transitions") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Equal-Power Crossfade Duration")
                            Spacer()
                            Text(settings.crossfadeSeconds < 0.5 ? "Off" : String(format: "%.0f seconds", settings.crossfadeSeconds))
                                .monospacedDigit()
                                .foregroundStyle(palette.accent)
                        }
                        Slider(value: $settings.crossfadeSeconds, in: 0...12, step: 1)
                    }
                }

                Section("Discord Rich Presence") {
                    Toggle("Broadcast Now Playing to Discord (Native IPC)", isOn: $settings.discordRPCEnabled)
                        .onChange(of: settings.discordRPCEnabled) { _, _ in
                            appState.player.syncDiscordPresence()
                        }
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("Audio & RPC", systemImage: "waveform")
            }

            // Account, Storage & Diagnostics
            Form {
                Section("SoundCloud Account") {
                    if let user = appState.auth.currentUser {
                        HStack(spacing: 12) {
                            ArtworkView(url: user.avatar(size: .large), cornerRadius: 20, fallbackIcon: "person.fill")
                                .frame(width: 40, height: 40)
                            VStack(alignment: .leading) {
                                Text(user.displayName).font(.headline)
                                Text("Connected via Keychain OAuth").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Sign Out", role: .destructive) {
                                Task { await appState.auth.signOut() }
                            }
                        }
                    } else {
                        HStack {
                            Text("Not signed in (using public browsing + local library)")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Sign In…") { appState.showSignInSheet = true }
                        }
                    }
                }

                Section("Offline Storage & Caches") {
                    HStack {
                        Text("Offline Library (\(appState.offline.offlineTracks.count) tracks)")
                        Spacer()
                        Text(appState.offline.formattedTotalOfflineSize)
                            .foregroundStyle(.secondary)
                        if !appState.offline.offlineTracks.isEmpty {
                            Button("Clear Offline", role: .destructive) {
                                appState.offline.clearAllOffline()
                            }
                        }
                    }

                    Button("Clear DSP Audio & Artwork Caches") {
                        ArtworkCache.shared.clearAll()
                        appState.offline.clearDSPCache()
                        appState.showToast(icon: "trash", text: "Cleared temporary caches")
                    }
                }

                Section("Diagnostics & Logs") {
                    HStack {
                        Text("Sanitized log file (tokens automatically redacted)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Logs Folder") {
                            let dir = DiagnosticsLogger.shared.logDirectoryURL
                            NSWorkspace.shared.open(dir)
                        }
                        Button("Refresh Preview") {
                            Task { logPreview = await DiagnosticsLogger.shared.readRecentLogs(maxBytes: 4096) }
                        }
                    }
                    if !logPreview.isEmpty {
                        ScrollView {
                            Text(logPreview)
                                .font(.system(size: 10.5, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(height: 85)
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("Account & Logs", systemImage: "wrench.and.screwdriver")
            }
        }
        .frame(width: 580, height: 470)
    }

    private func pickWallpaper() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            appState.settings.customWallpaperPath = url.path
        }
    }
}
