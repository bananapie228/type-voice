import AVFAudio
import Speech

/// Records the microphone and transcribes it on device with Apple's dictation model.
@MainActor
final class Recognizer {
    enum Failure: LocalizedError {
        case noAudioFormat, noConverter
        var errorDescription: String? { "The microphone format isn't supported" }
    }

    /// Microphone loudness, 0...1, while recording.
    var onLevel: ((Float) -> Void)?

    private let engine = AVAudioEngine()
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var analyzer: SpeechAnalyzer?
    private var transcript: Task<String, Error>?

    static func module(_ language: DictationLanguage) -> DictationTranscriber {
        DictationTranscriber(locale: language.locale, contentHints: [.shortForm], transcriptionOptions: [.punctuation],
                             reportingOptions: [], attributeOptions: [])
    }

    static func isInstalled(_ language: DictationLanguage) async -> Bool {
        await AssetInventory.status(forModules: [module(language)]) == .installed
    }

    /// Asks macOS to download the language's speech model. The system keeps it; nothing is stored in the app.
    static func install(_ language: DictationLanguage, progress: (Progress) -> Void) async throws {
        // Apple's asset flow: a language model is only fetched for a locale the app has reserved.
        _ = try await AssetInventory.reserve(locale: language.locale)
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [module(language)]) else { return }
        progress(request.progress)
        try await request.downloadAndInstall()
    }

    func start(_ language: DictationLanguage) async throws {
        let transcriber = Self.module(language)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        else { throw Failure.noAudioFormat }
        let mic = engine.inputNode.outputFormat(forBus: 0)
        guard let converter = AVAudioConverter(from: mic, to: format) else { throw Failure.noConverter }

        let (stream, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.input = input
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: mic) { [weak self] buffer, _ in
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / mic.sampleRate) + 1
            guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            var consumed = false
            converter.convert(to: converted, error: nil) { _, status in
                if consumed { status.pointee = .noDataNow; return nil }
                consumed = true
                status.pointee = .haveData
                return buffer
            }
            input.yield(AnalyzerInput(buffer: converted))
            let level = Self.level(buffer)
            DispatchQueue.main.async { self?.onLevel?(level) }
        }
        engine.prepare()
        try engine.start()  // audio buffers in the stream until the analyzer is ready, so no words are lost

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        transcript = Task {
            var text = ""
            for try await result in transcriber.results { text += String(result.text.characters) }
            return text
        }
        try await analyzer.start(inputSequence: stream)
    }

    /// Stops recording and returns everything that was said.
    func finish() async throws -> String {
        stopAudio()
        try await analyzer?.finalizeAndFinishThroughEndOfInput()
        let text = try await transcript?.value ?? ""
        analyzer = nil
        transcript = nil
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func cancel() async {
        stopAudio()
        await analyzer?.cancelAndFinishNow()
        transcript?.cancel()
        analyzer = nil
        transcript = nil
    }

    private func stopAudio() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        input?.finish()
        input = nil
    }

    /// Root mean square of the first channel, scaled so normal speech fills most of the meter.
    nonisolated private static func level(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
        return min(1, (sum / Float(buffer.frameLength)).squareRoot() * 8)
    }
}
