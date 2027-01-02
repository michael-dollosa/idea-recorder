@preconcurrency import AVFoundation
import Speech

enum VoiceError: LocalizedError {
    case microphoneDenied
    case noMicrophone
    case languageUnavailable
    /// The language is supported, but this device has no speech model for it.
    case transcriptionUnavailable

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            String(localized: "Microphone access is off. Turn it on in Settings to record ideas with your voice.")
        case .noMicrophone:
            String(localized: "No microphone is available right now.")
        case .languageUnavailable:
            String(localized: "Voice recording isn’t available in your language yet. You can still type your idea.")
        case .transcriptionUnavailable:
            String(localized: "Voice recording isn’t available on this device right now. You can still type your idea.")
        }
    }
}

/// Feeds converted microphone audio to the speech analyzer.
///
/// `start` and `stop` are called from one place (`VoiceRecorder`), and the tap
/// closure only touches values it captured, so sharing this type is safe.
final class MicrophoneStream: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var continuation: AsyncStream<AnalyzerInput>.Continuation?

    func start(
        format: AVAudioFormat,
        onLevel: @escaping @Sendable (Float) -> Void
    ) throws -> AsyncStream<AnalyzerInput> {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0,
              let converter = BufferConverter(from: inputFormat, to: format)
        else { throw VoiceError.noMicrophone }

        let (stream, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.continuation = continuation
        // The tap runs on an audio thread, so this closure must not be main-actor isolated.
        input.installTap(onBus: 0, bufferSize: 4_096, format: inputFormat) { @Sendable buffer, _ in
            onLevel(buffer.loudness)
            if let converted = converter.convert(buffer) {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
        engine.prepare()
        try engine.start()
        return stream
    }

    func stop() {
        guard let continuation else { return }
        self.continuation = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation.finish()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Only used from the audio tap, which calls it one buffer at a time.
private final class BufferConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let output: AVAudioFormat

    init?(from input: AVAudioFormat, to output: AVAudioFormat) {
        guard let converter = AVAudioConverter(from: input, to: output) else { return nil }
        converter.primeMethod = .none
        self.converter = converter
        self.output = output
    }

    /// Always returns a new buffer, because the engine reuses the one it hands out.
    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let ratio = output.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let result = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: capacity) else { return nil }

        nonisolated(unsafe) var isConsumed = false
        nonisolated(unsafe) let source = buffer
        var error: NSError?
        let status = converter.convert(to: result, error: &error) { _, inputStatus in
            if isConsumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            isConsumed = true
            inputStatus.pointee = .haveData
            return source
        }
        return status == .error || result.frameLength == 0 ? nil : result
    }
}

private extension AVAudioPCMBuffer {
    /// Loudness from 0 (quiet) to 1, for the level meter.
    var loudness: Float {
        guard let samples = floatChannelData?[0], frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(frameLength) { sum += samples[i] * samples[i] }
        let decibels = 20 * log10(max(sqrt(sum / Float(frameLength)), 0.000_01))
        return min(max((decibels + 50) / 40, 0), 1)
    }
}
