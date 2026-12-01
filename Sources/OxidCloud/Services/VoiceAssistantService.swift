@preconcurrency import AVFoundation
import Foundation
@preconcurrency import Speech

/// On-device macOS Voice Assistant ("Oxid Voice") supporting spoken AND typed natural commands
/// (e.g. "Play Psychosis", "Next", "Louder", "Skip 30 seconds", "Slowed", "Start Wave", "Superlike").
@MainActor
@Observable
public final class VoiceAssistantService {
    public private(set) var isListening = false
    public private(set) var liveTranscript = ""
    public private(set) var lastResponse = ""
    public private(set) var statusError: String?

    private var speechRecognizer: SFSpeechRecognizer?
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let synthesizer = AVSpeechSynthesizer()
    private var silenceCommitTask: Task<Void, Never>?

    public init() {}

    public func toggleListening(onCommand: @escaping @MainActor (String) -> Void) {
        if isListening {
            stopListening(commitCurrent: true, onCommand: onCommand)
        } else {
            Task { await startListening(onCommand: onCommand) }
        }
    }

    public func stopListening(commitCurrent: Bool = false, onCommand: (@MainActor (String) -> Void)? = nil) {
        silenceCommitTask?.cancel()
        silenceCommitTask = nil
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        audioEngine = nil
        isListening = false

        let captured = liveTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        if commitCurrent, !captured.isEmpty, let onCommand {
            onCommand(captured)
        }
    }

    private func startListening(onCommand: @escaping @MainActor (String) -> Void) async {
        statusError = nil
        liveTranscript = ""

        let authStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        guard authStatus == .authorized else {
            statusError = "Microphone / Speech Recognition permission denied. You can still type voice commands below."
            return
        }

        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) ?? SFSpeechRecognizer()
        guard let recognizer, recognizer.isAvailable else {
            statusError = "On-device Speech Recognition is not available right now."
            return
        }
        self.speechRecognizer = recognizer

        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        do {
            engine.prepare()
            try engine.start()
            self.audioEngine = engine
            self.recognitionRequest = request
            self.isListening = true
        } catch {
            statusError = "Could not start microphone: \(error.localizedDescription)"
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let hasError = error != nil

            Task { @MainActor [weak self] in
                guard let self else { return }
                if let text, !text.isEmpty {
                    self.liveTranscript = text
                    self.scheduleAutoCommit(onCommand: onCommand)
                }
                if isFinal || hasError {
                    self.stopListening(commitCurrent: isFinal, onCommand: onCommand)
                }
            }
        }
    }

    private func scheduleAutoCommit(onCommand: @escaping @MainActor (String) -> Void) {
        silenceCommitTask?.cancel()
        silenceCommitTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1350))
            guard let self, !Task.isCancelled, self.isListening else { return }
            self.stopListening(commitCurrent: true, onCommand: onCommand)
        }
    }

    public func speak(_ text: String) {
        lastResponse = text
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.52
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }

    public func setResponse(_ text: String) {
        lastResponse = text
    }
}
