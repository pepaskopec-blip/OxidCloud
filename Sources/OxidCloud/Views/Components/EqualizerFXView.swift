import SwiftUI

/// Real-time CoreAudio 10-Band Parametric Equalizer & Audio FX Suite
/// (Slowed + Reverb, Nightcore, 8D Spatial Audio, Bass Boost, Hall Reverb).
public struct EqualizerFXView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    public let palette: OxidPalette

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        @Bindable var settings = appState.settings
        let dsp = settings.dsp

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Oxid Studio EQ & FX")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(palette.textPrimary)

                        Text(dsp.requiresDSPGraph ? "COREAUDIO DSP ACTIVE" : "BYPASSED")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(dsp.requiresDSPGraph ? Color(hex: "#10B981") : palette.textMuted)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(dsp.requiresDSPGraph ? Color(hex: "#10B981").opacity(0.16) : palette.surfaceElevated))
                    }
                    Text("Real-time 10-band parametric equalizer, Slowed + Reverb, Nightcore, 8D Spatial & Bass Boost")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                }

                Spacer()

                Button("Reset All") {
                    settings.dsp = AudioDSPSettings()
                    appState.player.notifyDSPSettingsChanged()
                }
                .buttonStyle(OxidSecondaryButtonStyle(palette: palette))

                Button("Done") { dismiss() }
                    .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
            }

            // One-Click Audio FX Modes
            VStack(alignment: .leading, spacing: 10) {
                Text("REAL-TIME AUDIO EFFECTS")
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(palette.textMuted)

                HStack(spacing: 10) {
                    fxToggleTile(
                        title: "Slowed + Reverb",
                        subtitle: "0.84× tape pitch + hall",
                        icon: "tortoise.fill",
                        isOn: settings.dsp.isSlowedReverbEnabled
                    ) {
                        settings.dsp.isNightcoreEnabled = false
                        settings.dsp.isSlowedReverbEnabled.toggle()
                        appState.player.notifyDSPSettingsChanged()
                    }

                    fxToggleTile(
                        title: "Nightcore",
                        subtitle: "1.22× bright energy",
                        icon: "hare.fill",
                        isOn: settings.dsp.isNightcoreEnabled
                    ) {
                        settings.dsp.isSlowedReverbEnabled = false
                        settings.dsp.isNightcoreEnabled.toggle()
                        appState.player.notifyDSPSettingsChanged()
                    }

                    fxToggleTile(
                        title: "8D Spatial Audio",
                        subtitle: "360° stereo orbit + room",
                        icon: "headphones.circle.fill",
                        isOn: settings.dsp.is8DSpatialEnabled
                    ) {
                        settings.dsp.is8DSpatialEnabled.toggle()
                        appState.player.notifyDSPSettingsChanged()
                    }
                }

                // Bass Boost & Reverb Sliders
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label("Bass Boost", systemImage: "speaker.wave.3.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Text(String(format: "+%.1f dB", settings.dsp.bassBoostDB))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.accent)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(settings.dsp.bassBoostDB) },
                                set: {
                                    settings.dsp.bassBoostDB = Float($0)
                                    appState.player.notifyDSPSettingsChanged()
                                }
                            ),
                            in: 0...12
                        )
                        .tint(palette.accent)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label("Hall Reverb", systemImage: "dot.radiowaves.left.and.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Spacer()
                            Text(String(format: "%.0f%%", settings.dsp.reverbMix))
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.accentSecondary)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(settings.dsp.reverbMix) },
                                set: {
                                    settings.dsp.reverbMix = Float($0)
                                    appState.player.notifyDSPSettingsChanged()
                                }
                            ),
                            in: 0...80
                        )
                        .tint(palette.accentSecondary)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceElevated))
                }
            }

            Divider().overlay(palette.border)

            // 10-Band Parametric Equalizer
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Toggle(isOn: Binding(
                        get: { settings.dsp.isEQEnabled },
                        set: {
                            settings.dsp.isEQEnabled = $0
                            appState.player.notifyDSPSettingsChanged()
                        }
                    )) {
                        Text("10-Band Parametric Equalizer")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(palette.textPrimary)
                    }
                    .toggleStyle(.switch)
                    .tint(palette.accent)

                    Spacer()

                    // Presets
                    Menu {
                        ForEach(AudioDSPSettings.presets, id: \.name) { preset in
                            Button(preset.name) {
                                settings.dsp.isEQEnabled = preset.name != "Flat"
                                settings.dsp.presetName = preset.name
                                settings.dsp.bandGains = preset.gains
                                appState.player.notifyDSPSettingsChanged()
                            }
                        }
                    } label: {
                        Label("Preset: \(settings.dsp.presetName)", systemImage: "slider.vertical.3")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(palette.surfaceElevated))
                    }
                    .menuStyle(.borderlessButton)
                }

                // 10 Vertical EQ Band Sliders
                HStack(spacing: 10) {
                    ForEach(0..<10, id: \.self) { idx in
                        eqBandColumn(index: idx, settings: settings)
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(palette.surfaceElevated.opacity(0.75))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.border, lineWidth: 1))
                )
                .opacity(settings.dsp.isEQEnabled ? 1.0 : 0.45)
            }
        }
        .padding(22)
        .frame(width: 660)
        .background(palette.surface)
    }

    private func fxToggleTile(title: String, subtitle: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 15))
                        .foregroundStyle(isOn ? .white : palette.accent)
                    Spacer()
                    Text(isOn ? "ON" : "OFF")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(isOn ? .white : palette.textMuted)
                }
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isOn ? .white : palette.textPrimary)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(isOn ? .white.opacity(0.85) : palette.textMuted)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(palette.accentGradient) : AnyShapeStyle(palette.surfaceElevated))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(isOn ? Color.clear : palette.border, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func eqBandColumn(index: Int, settings: SettingsStore) -> some View {
        let gain = index < settings.dsp.bandGains.count ? settings.dsp.bandGains[index] : 0

        return VStack(spacing: 6) {
            Text(String(format: "%+.0f", gain))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(abs(gain) > 0.2 ? palette.accent : palette.textMuted)
                .frame(height: 14)

            GeometryReader { geo in
                let h = max(1, geo.size.height)
                let normalized = CGFloat((gain + 12.0) / 24.0) // 0...1
                let thumbY = h * (1.0 - normalized)
                let midY = h * 0.5

                ZStack {
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 5)

                    // Center 0 dB tick
                    Rectangle()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 14, height: 1)

                    // Active fill from 0 dB center to gain
                    RoundedRectangle(cornerRadius: 3)
                        .fill(palette.accentGradient)
                        .frame(width: 5, height: max(2, abs(thumbY - midY)))
                        .position(x: geo.size.width / 2, y: (thumbY + midY) / 2)

                    Circle()
                        .fill(.white)
                        .frame(width: 13, height: 13)
                        .shadow(color: .black.opacity(0.5), radius: 3)
                        .position(x: geo.size.width / 2, y: thumbY)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = 1.0 - max(0, min(1, value.location.y / h))
                            let newGain = Float(ratio * 24.0 - 12.0)
                            settings.dsp.isEQEnabled = true
                            settings.dsp.presetName = "Custom"
                            if settings.dsp.bandGains.count == 10 {
                                settings.dsp.bandGains[index] = (newGain * 2).rounded() / 2
                            }
                            appState.player.notifyDSPSettingsChanged()
                        }
                )
            }
            .frame(height: 145)

            Text(AudioDSPSettings.bandLabels[index])
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}
