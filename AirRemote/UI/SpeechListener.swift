import AVFoundation
import Observation
import Speech

/// Turns speech into text while the voice screen is open.
@MainActor @Observable
final class SpeechListener {
    enum State: Equatable { case idle, listening, denied, unavailable }

    private(set) var state = State.idle
    /// What was heard so far.
    private(set) var transcript = ""

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?

    func start() async {
        guard state != .listening else { return }
        transcript = ""
        guard await Self.requestSpeechPermission(), await AVAudioApplication.requestRecordPermission() else {
            state = .denied
            return
        }
        guard !Task.isCancelled else { return }
        // Not every language can be recognized. English commands are always understood.
        guard let recognizer = SFSpeechRecognizer() ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable
        else {
            state = .unavailable
            return
        }
        do {
            try listen(with: recognizer)
            state = .listening
        } catch {
            stop()
            state = .unavailable
        }
    }

    func stop() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        request = nil
        recognition = nil
        if state == .listening { state = .idle }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func listen(with recognizer: SFSpeechRecognizer) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .search
        self.request = request

        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw CocoaError(.featureUnsupported) }
        // Called on an audio thread. The request accepts buffers from anywhere.
        nonisolated(unsafe) let buffers = request
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { @Sendable buffer, _ in
            buffers.append(buffer)
        }
        engine.prepare()
        try engine.start()

        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isOver = error != nil || result?.isFinal == true
            Task { @MainActor in self?.heard(text, isOver: isOver, by: request) }
        }
    }

    private func heard(_ text: String?, isOver: Bool, by source: SFSpeechAudioBufferRecognitionRequest) {
        guard request === source else { return }
        if let text, !text.isEmpty { transcript = text }
        if isOver { stop() }
    }

    // The system calls back on a queue of its own, so this must not belong to the main actor.
    private nonisolated static func requestSpeechPermission() async -> Bool {
        await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
    }
}
