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
    /// Everything recognized so far, updated while you talk. Words near the end may still change.
    var onText: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var analyzer: SpeechAnalyzer?
    private var results: Task<String, Error>?
    private var heardAudio = false

    static func module(_ language: DictationLanguage) -> DictationTranscriber {
        DictationTranscriber(locale: language.locale, contentHints: [.shortForm], transcriptionOptions: [.punctuation],
                             reportingOptions: [.volatileResults], attributeOptions: [])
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
        heardAudio = false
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
            let level = Self.loudness(rms: Self.rms(buffer))
            DispatchQueue.main.async {
                self?.heardAudio = true
                self?.onLevel?(level)
            }
        }
        engine.prepare()
        try engine.start()  // audio buffers in the stream until the analyzer is ready, so no words are lost

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.analyzer = analyzer
        results = Task { [weak self] in
            var transcript = Transcript()
            for try await result in transcriber.results {
                transcript.update(start: result.range.start.seconds, end: result.range.end.seconds,
                                  text: String(result.text.characters))
                self?.onText?(transcript.text)
            }
            return transcript.text
        }
        try await analyzer.start(inputSequence: stream)
    }

    /// Stops recording and returns everything that was said.
    func finish() async throws -> String {
        stopAudio()
        // With no audio at all, the analyzer never ends its results (a very quick double press does this).
        guard heardAudio else {
            await cancel()
            return ""
        }
        try await analyzer?.finalizeAndFinishThroughEndOfInput()
        let text = try await results?.value ?? ""
        analyzer = nil
        results = nil
        return text
    }

    func cancel() async {
        stopAudio()
        await analyzer?.cancelAndFinishNow()
        results?.cancel()
        analyzer = nil
        results = nil
    }

    private func stopAudio() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        input?.finish()
        input = nil
    }

    /// Root mean square of the first channel.
    nonisolated private static func rms(_ buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
        return (sum / Float(buffer.frameLength)).squareRoot()
    }

    /// 0...1 for the meter, in decibels like hearing: -55 dB (a quiet room) is empty, -10 dB (shouting) is full.
    nonisolated static func loudness(rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        return min(1, max(0, (20 * log10(rms) + 55) / 45))
    }
}

/// The text so far, built from the recognizer's results. Each result covers a stretch of audio and is resent
/// as it grows or gets corrected, so a newer result replaces every older one it overlaps.
struct Transcript {
    private var parts: [(start: Double, end: Double, text: String)] = []

    mutating func update(start: Double, end: Double, text: String) {
        parts.removeAll { $0.start < end && start < $0.end || $0.start == start }
        parts.append((start, end, text))
        parts.sort { $0.start < $1.start }
    }

    var text: String {
        parts.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
