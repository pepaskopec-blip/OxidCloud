import SwiftUI

/// Oxid Voice — On-Device macOS Speech & Natural Command Assistant.
public struct VoiceAssistantPopoverView: View {
    @Environment(AppState.self) private var appState
    public let palette: OxidPalette

    @State private var typedCommand = ""

    private let quickCommands = [
        "Start Wave", "Next", "Slowed", "8D", "Nightcore", "Normal", "Superlike", "Skip 30 seconds", "Lyrics"
    ]

    public init(palette: OxidPalette) {
        self.palette = palette
    }

    public var body: some View {
        let voice = appState.voice

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Oxid Voice Assistant")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(palette.textPrimary)
                    Text("On-device macOS speech · Audio never leaves your Mac")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.textMuted)
                }
                Spacer()
                Button {
                    voice.toggleListening { command in
                        appState.executeVoiceCommand(command, speakReply: true)
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(voice.isListening ? AnyShapeStyle(Color.red) : AnyShapeStyle(palette.accentGradient))
                            .frame(width: 38, height: 38)
                            .shadow(color: (voice.isListening ? Color.red : palette.accent).opacity(0.45), radius: 10)
                        Image(systemName: voice.isListening ? "stop.fill" : "mic.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .help(voice.isListening ? "Stop Listening" : "Speak Command")
            }

            if voice.isListening {
                HStack(spacing: 8) {
                    PlayingBarsView(color: .red, isAnimating: true)
                    Text(voice.liveTranscript.isEmpty ? "Listening… say \"Play …\", \"Next\", \"Slowed\", \"Louder\"" : voice.liveTranscript)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                        .lineLimit(2)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.14)))
            } else if !voice.lastResponse.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "waveform.circle.fill")
                        .foregroundStyle(palette.accent)
                    Text(voice.lastResponse)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.textSecondary)
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surfaceElevated))
            }

            if let err = voice.statusError {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }

            // Type any natural command
            HStack(spacing: 8) {
                TextField("Or type: \"Play Fred again\", \"Skip 30s\"…", text: $typedCommand)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.surfaceElevated))
                    .onSubmit { runTyped() }

                Button("Run") { runTyped() }
                    .buttonStyle(OxidPrimaryButtonStyle(palette: palette))
                    .disabled(typedCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            // One-tap chips
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 6)], spacing: 6) {
                ForEach(quickCommands, id: \.self) { chip in
                    Button {
                        appState.executeVoiceCommand(chip, speakReply: false)
                    } label: {
                        Text(chip)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(palette.surfaceElevated))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(width: 330)
    }

    private func runTyped() {
        let cmd = typedCommand
        typedCommand = ""
        appState.executeVoiceCommand(cmd, speakReply: false)
    }
}
