@preconcurrency import AVFoundation
import Observation
import Speech

/// Turns speech into text on the device. Audio is never written to disk.
@MainActor
@Observable
final class VoiceRecorder {
    enum Phase: Equatable { case idle, preparing, recording, finishing }

    private(set) var phase: Phase = .idle
    private(set) var level: Float = 0
    private(set) var error: VoiceError?
    private(set) var failureMessage: String?
    private var finalText = ""
    private var volatileText = ""

    var transcript: String { (finalText + volatileText).trimmed }
    var isActive: Bool { phase != .idle }

    @ObservationIgnored private let microphone = MicrophoneStream()
    @ObservationIgnored private var analyzer: SpeechAnalyzer?
    @ObservationIgnored private var resultsTask: Task<Void, Never>?
    @ObservationIgnored private var interruptionTasks: [Task<Void, Never>] = []
    /// Changes on every start and cancel, so a slow start that was cancelled can tell.
    @ObservationIgnored private var attempt = 0

    func start() async {
        guard phase == .idle else { return }
        attempt += 1
        let current = attempt
        phase = .preparing
        finalText = ""
        volatileText = ""
        error = nil
        failureMessage = nil

        do {
            guard await AVAudioApplication.requestRecordPermission() else { throw VoiceError.microphoneDenied }
            let transcriber = try await Transcriber.make()
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber.module]) {
                try await request.downloadAndInstall()
            }
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber.module])
            else { throw VoiceError.transcriptionUnavailable }
            let analyzer = SpeechAnalyzer(modules: [transcriber.module])
            try await analyzer.prepareToAnalyze(in: format)
            guard current == attempt else { return }

            self.analyzer = analyzer
            let input = try microphone.start(format: format) { [weak self] level in
                Task { @MainActor in self?.level = level }
            }
            resultsTask = Task { [weak self] in
                do {
                    for try await (text, isFinal) in transcriber.results {
                        self?.receive(text, isFinal: isFinal)
                    }
                } catch {
                    self?.analysisFailed(attempt: current)
                }
            }
            try await analyzer.start(inputSequence: input)
            guard current == attempt else { return }
            phase = .recording
            watchForInterruptions()
        } catch {
            guard current == attempt else { return }
            await tearDown()
            self.error = error as? VoiceError
            failureMessage = (error as? VoiceError)?.errorDescription
                ?? String(localized: "Voice recording couldn’t start. Check your connection and try again.")
            phase = .idle
        }
    }

    /// Stops listening and waits for the last words to be transcribed.
    func stop() async {
        switch phase {
        case .idle:
            return
        case .preparing:
            await cancel()
        case .finishing:
            await resultsTask?.value
        case .recording:
            phase = .finishing
            microphone.stop()
            try? await analyzer?.finalizeAndFinishThroughEndOfInput()
            await resultsTask?.value
            finalText += volatileText
            volatileText = ""
            await tearDown()
            phase = .idle
        }
    }

    func cancel() async {
        attempt += 1
        await tearDown()
        phase = .idle
    }

    private func receive(_ text: String, isFinal: Bool) {
        if isFinal {
            finalText += text
            volatileText = ""
        } else {
            volatileText = text
        }
    }

    private func analysisFailed(attempt failed: Int) {
        guard failed == attempt, phase == .recording else { return }
        failureMessage = String(localized: "Recording stopped. What you said so far is kept.")
        Task { await stop() }
    }

    private func tearDown() async {
        microphone.stop()
        interruptionTasks.forEach { $0.cancel() }
        interruptionTasks = []
        await analyzer?.cancelAndFinishNow()
        analyzer = nil
        resultsTask = nil
        level = 0
    }

    /// A call, or a headset being unplugged, ends the recording but keeps the text.
    private func watchForInterruptions() {
        let names = [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange]
        interruptionTasks = names.map { name in
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) {
                    guard let self else { return }
                    // A separate task, because stopping cancels this one.
                    Task { await self.stop() }
                    return
                }
            }
        }
    }
}

/// Uses the newer transcriber where the device supports it, and the dictation
/// one everywhere else.
private struct Transcriber: Sendable {
    let module: any SpeechModule
    let results: AsyncThrowingStream<(String, Bool), any Error>

    static func make(locale: Locale = .current) async throws -> Transcriber {
        if SpeechTranscriber.isAvailable, let match = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            let module = SpeechTranscriber(
                locale: match, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: []
            )
            return Transcriber(module: module, results: stream(module.results) { (String($0.text.characters), $0.isFinal) })
        }
        guard let match = await DictationTranscriber.supportedLocale(equivalentTo: locale) else {
            throw VoiceError.languageUnavailable
        }
        let module = DictationTranscriber(locale: match, preset: .progressiveLongDictation)
        return Transcriber(module: module, results: stream(module.results) { (String($0.text.characters), $0.isFinal) })
    }

    private static func stream<S: AsyncSequence & Sendable>(
        _ source: S, transform: @escaping @Sendable (S.Element) -> (String, Bool)
    ) -> AsyncThrowingStream<(String, Bool), any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await element in source { continuation.yield(transform(element)) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
