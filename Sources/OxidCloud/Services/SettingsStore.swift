import Foundation

@MainActor
@Observable
public final class SettingsStore {
    public var selectedTheme: OxidThemeID {
        didSet { defaults.set(selectedTheme.rawValue, forKey: Keys.theme) }
    }
    public var audioQuality: AudioQualityPreference {
        didSet { defaults.set(audioQuality.rawValue, forKey: Keys.quality) }
    }
    public var crossfadeSeconds: Double {
        didSet { defaults.set(crossfadeSeconds, forKey: Keys.crossfade) }
    }
    public var autoplayRelatedRadio: Bool {
        didSet { defaults.set(autoplayRelatedRadio, forKey: Keys.autoplayRadio) }
    }
    public var showTimedCommentsOnWaveform: Bool {
        didSet { defaults.set(showTimedCommentsOnWaveform, forKey: Keys.waveformComments) }
    }
    public var ambientArtworkGlow: Bool {
        didSet { defaults.set(ambientArtworkGlow, forKey: Keys.ambientGlow) }
    }
    public var showMenuBarPlayer: Bool {
        didSet { defaults.set(showMenuBarPlayer, forKey: Keys.menuBarPlayer) }
    }
    public var skipSnippedPreviews: Bool {
        didSet { defaults.set(skipSnippedPreviews, forKey: Keys.skipSnipped) }
    }
    public var discordRPCEnabled: Bool {
        didSet { defaults.set(discordRPCEnabled, forKey: Keys.discordRPC) }
    }
    public var customWallpaperPath: String {
        didSet { defaults.set(customWallpaperPath, forKey: Keys.wallpaperPath) }
    }
    public var wallpaperOpacity: Double {
        didSet { defaults.set(wallpaperOpacity, forKey: Keys.wallpaperOpacity) }
    }
    public var wallpaperBlur: Double {
        didSet { defaults.set(wallpaperBlur, forKey: Keys.wallpaperBlur) }
    }
    public var dsp: AudioDSPSettings {
        didSet {
            if let data = try? JSONEncoder().encode(dsp) {
                defaults.set(data, forKey: Keys.dsp)
            }
        }
    }

    // Customizable Player Bar buttons
    public var showDockEQButton: Bool {
        didSet { defaults.set(showDockEQButton, forKey: Keys.dockEQ) }
    }
    public var showDockSuperlikeButton: Bool {
        didSet { defaults.set(showDockSuperlikeButton, forKey: Keys.dockSuperlike) }
    }
    public var showDockOfflineButton: Bool {
        didSet { defaults.set(showDockOfflineButton, forKey: Keys.dockOffline) }
    }
    public var showDockLyricsButton: Bool {
        didSet { defaults.set(showDockLyricsButton, forKey: Keys.dockLyrics) }
    }
    public var showDockVoiceButton: Bool {
        didSet { defaults.set(showDockVoiceButton, forKey: Keys.dockVoice) }
    }
    public var showDockCueButton: Bool {
        didSet { defaults.set(showDockCueButton, forKey: Keys.dockCue) }
    }
    public var showDockSleepButton: Bool {
        didSet { defaults.set(showDockSleepButton, forKey: Keys.dockSleep) }
    }

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let theme = "oxid.theme"
        static let quality = "oxid.quality"
        static let crossfade = "oxid.crossfadeSeconds"
        static let autoplayRadio = "oxid.autoplayRadio"
        static let waveformComments = "oxid.waveformComments"
        static let ambientGlow = "oxid.ambientGlow"
        static let menuBarPlayer = "oxid.menuBarPlayer"
        static let skipSnipped = "oxid.skipSnipped"
        static let discordRPC = "oxid.discordRPC"
        static let wallpaperPath = "oxid.wallpaperPath"
        static let wallpaperOpacity = "oxid.wallpaperOpacity"
        static let wallpaperBlur = "oxid.wallpaperBlur"
        static let dsp = "oxid.dspSettings"
        static let dockEQ = "oxid.dock.eq"
        static let dockSuperlike = "oxid.dock.superlike"
        static let dockOffline = "oxid.dock.offline"
        static let dockLyrics = "oxid.dock.lyrics"
        static let dockVoice = "oxid.dock.voice"
        static let dockCue = "oxid.dock.cue"
        static let dockSleep = "oxid.dock.sleep"
    }

    public init() {
        self.selectedTheme = defaults.string(forKey: Keys.theme).flatMap(OxidThemeID.init(rawValue:)) ?? .oxidAmber
        self.audioQuality = defaults.string(forKey: Keys.quality).flatMap(AudioQualityPreference.init(rawValue:)) ?? .high
        self.crossfadeSeconds = defaults.object(forKey: Keys.crossfade) != nil ? defaults.double(forKey: Keys.crossfade) : 3.0
        self.autoplayRelatedRadio = defaults.object(forKey: Keys.autoplayRadio) != nil ? defaults.bool(forKey: Keys.autoplayRadio) : true
        self.showTimedCommentsOnWaveform = defaults.object(forKey: Keys.waveformComments) != nil ? defaults.bool(forKey: Keys.waveformComments) : true
        self.ambientArtworkGlow = defaults.object(forKey: Keys.ambientGlow) != nil ? defaults.bool(forKey: Keys.ambientGlow) : true
        self.showMenuBarPlayer = defaults.object(forKey: Keys.menuBarPlayer) != nil ? defaults.bool(forKey: Keys.menuBarPlayer) : true
        self.skipSnippedPreviews = defaults.object(forKey: Keys.skipSnipped) != nil ? defaults.bool(forKey: Keys.skipSnipped) : false
        self.discordRPCEnabled = defaults.object(forKey: Keys.discordRPC) != nil ? defaults.bool(forKey: Keys.discordRPC) : true
        self.customWallpaperPath = defaults.string(forKey: Keys.wallpaperPath) ?? ""
        self.wallpaperOpacity = defaults.object(forKey: Keys.wallpaperOpacity) != nil ? defaults.double(forKey: Keys.wallpaperOpacity) : 0.22
        self.wallpaperBlur = defaults.object(forKey: Keys.wallpaperBlur) != nil ? defaults.double(forKey: Keys.wallpaperBlur) : 14.0

        if let data = defaults.data(forKey: Keys.dsp),
           let decoded = try? JSONDecoder().decode(AudioDSPSettings.self, from: data) {
            self.dsp = decoded
        } else {
            self.dsp = AudioDSPSettings()
        }

        self.showDockEQButton = defaults.object(forKey: Keys.dockEQ) != nil ? defaults.bool(forKey: Keys.dockEQ) : true
        self.showDockSuperlikeButton = defaults.object(forKey: Keys.dockSuperlike) != nil ? defaults.bool(forKey: Keys.dockSuperlike) : true
        self.showDockOfflineButton = defaults.object(forKey: Keys.dockOffline) != nil ? defaults.bool(forKey: Keys.dockOffline) : true
        self.showDockLyricsButton = defaults.object(forKey: Keys.dockLyrics) != nil ? defaults.bool(forKey: Keys.dockLyrics) : true
        self.showDockVoiceButton = defaults.object(forKey: Keys.dockVoice) != nil ? defaults.bool(forKey: Keys.dockVoice) : true
        self.showDockCueButton = defaults.object(forKey: Keys.dockCue) != nil ? defaults.bool(forKey: Keys.dockCue) : true
        self.showDockSleepButton = defaults.object(forKey: Keys.dockSleep) != nil ? defaults.bool(forKey: Keys.dockSleep) : true
    }
}
