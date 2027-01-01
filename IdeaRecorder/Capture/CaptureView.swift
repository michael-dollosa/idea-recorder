import SwiftData
import SwiftUI

struct CaptureView: View {
    let mode: CaptureMode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(AppRouter.self) private var router
    @Environment(IdeaProcessor.self) private var processor

    @State private var recorder = VoiceRecorder()
    @State private var text = ""
    /// What was in the editor when recording started; speech is added after it.
    @State private var textBeforeVoice = ""
    @State private var usedVoice = false
    @State private var isSaving = false
    @State private var confirmsDiscard = false
    @FocusState private var isEditing: Bool

    private var hasText: Bool { !text.trimmed.isEmpty }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .focused($isEditing)
                .disabled(recorder.isActive || isSaving)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(.horizontal)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(recorder.isActive ? "Say your idea…" : "What’s your idea?")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 21)
                            .padding(.top, 8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Idea")
                .accessibilityIdentifier("ideaText")
                .safeAreaInset(edge: .bottom) { voiceControls }
                .navigationTitle("New Idea")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark", role: .cancel) {
                            if hasText { confirmsDiscard = true } else { dismiss() }
                        }
                        .confirmationDialog("Discard this idea?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                            Button("Discard Idea", role: .destructive) { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", systemImage: "checkmark", role: .confirm) { save() }
                            .disabled(!hasText || isSaving)
                            .accessibilityIdentifier("saveIdea")
                    }
                }
        }
        .interactiveDismissDisabled(hasText || recorder.isActive)
        .onChange(of: recorder.transcript) { _, spoken in
            guard !spoken.isEmpty else { return }
            text = adding(spoken)
            usedVoice = true
        }
        .task {
            if mode == .voice { startRecording() } else { isEditing = true }
        }
        .onDisappear { Task { await recorder.cancel() } }
        .sensoryFeedback(trigger: recorder.phase) { old, new in
            if new == .recording { return .start }
            return old == .recording ? .stop : nil
        }
    }

    private var voiceControls: some View {
        VStack(spacing: 12) {
            if let message = recorder.failureMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if recorder.error == .microphoneDenied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .font(.footnote)
                }
            }
            switch recorder.phase {
            case .idle:
                Button("Record", systemImage: "mic.fill", action: startRecording)
                    .buttonStyle(.glassProminent)
            case .preparing:
                ProgressView("Getting ready…")
            case .recording:
                LevelMeter(level: recorder.level)
                Button("Stop", systemImage: "stop.fill") { Task { await recorder.stop() } }
                    .buttonStyle(.glassProminent)
                    .tint(.red)
            case .finishing:
                ProgressView("Finishing…")
            }
        }
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .padding()
    }

    private func startRecording() {
        isEditing = false
        textBeforeVoice = text.trimmed
        Task { await recorder.start() }
    }

    private func adding(_ spoken: String) -> String {
        textBeforeVoice.isEmpty ? spoken : textBeforeVoice + " " + spoken
    }

    private func save() {
        isSaving = true
        Task {
            let wasRecording = recorder.isActive
            await recorder.stop() // Waits for the last spoken words.
            // Read those words from the recorder: the editor may not have them yet.
            let spoken = wasRecording ? recorder.transcript : ""
            let idea = Idea(text: spoken.isEmpty ? text : adding(spoken),
                            source: usedVoice || !spoken.isEmpty ? .voice : .text)
            context.insert(idea)
            try? context.save()
            router.show(idea)
            await processor.process(idea)
        }
    }
}

private struct LevelMeter: View {
    let level: Float
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let weights: [CGFloat] = [0.4, 0.7, 1, 0.7, 0.4]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule()
                    .frame(width: 4, height: 6 + 26 * weights[i] * CGFloat(level))
            }
        }
        .foregroundStyle(.red)
        .frame(height: 32)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: level)
        .accessibilityElement()
        .accessibilityLabel("Listening")
    }
}
