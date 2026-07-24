import Foundation

enum SleepSessionEndReason: Equatable {
    case expected
    case userEnded
}

enum SleepSessionSignalQuality: Equatable {
    case unavailable
    case poor
    case usable
}

struct SleepSessionCompletion: Equatable {
    let earnedXP: Int
    let outcome: SleepSessionOutcome
}

enum SleepSessionOutcome: String, CaseIterable, Equatable, Identifiable {
    case usableRecording
    case windowEstimateOnly
    case poorSignal
    case incompleteData
    case microphoneDenied
    case manuallyEnded

    var id: String { rawValue }

    var title: String {
        switch self {
        case .usableRecording:
            "Recording ready"
        case .windowEstimateOnly:
            "Sleep window saved"
        case .poorSignal:
            "Limited audio detail"
        case .incompleteData:
            "Not enough data yet"
        case .microphoneDenied:
            "Microphone access is off"
        case .manuallyEnded:
            "Session ended by you"
        }
    }

    var message: String {
        switch self {
        case .usableRecording:
            "Your local recording and sleep-window estimates are ready."
        case .windowEstimateOnly:
            "No local audio recording was saved. Koala can still show an estimate from the time you tracked."
        case .poorSignal:
            "The microphone signal was too limited for detailed audio insights. Your sleep-window estimate is still available."
        case .incompleteData:
            "This session was too short to create useful sleep details. The time you tracked is still saved."
        case .microphoneDenied:
            "No audio was recorded. Koala can still estimate from your sleep window. Enable Microphone in Settings for local audio next time."
        case .manuallyEnded:
            "Koala saved the sleep window and usable audio captured before you ended tracking."
        }
    }

    var systemImage: String {
        switch self {
        case .usableRecording:
            "checkmark.circle.fill"
        case .windowEstimateOnly:
            "moon.stars.fill"
        case .poorSignal:
            "waveform.slash"
        case .incompleteData:
            "clock.fill"
        case .microphoneDenied:
            "mic.slash.fill"
        case .manuallyEnded:
            "hand.raised.fill"
        }
    }

    var hasUsableAudioInsights: Bool {
        self == .usableRecording || self == .manuallyEnded
    }
}

struct SleepSessionOutcomeContext {
    var sessionStart: Date
    var sessionEnd: Date
    /// Capture this before calling `SleepAudioRecorder.stopCapture()`, which resets
    /// an active recorder from `.recording` to `.idle`.
    var recorderStateAtEnd: SleepAudioRecorderState
    var samples: [SleepAudioSample]
    var recording: SleepAudioRecording?
    var endReason: SleepSessionEndReason

    var duration: TimeInterval {
        max(0, sessionEnd.timeIntervalSince(sessionStart))
    }
}

enum SleepSessionOutcomeClassifier {
    /// Short test sessions are retained, but are not presented as a complete night.
    static let minimumUsableSessionDuration: TimeInterval = 30 * 60
    static let minimumSamplesForSignalAssessment = 4
    static let minimumUsableSampleQuality = 0.3
    static let minimumUsableSampleRatio = 0.5

    static func classify(_ context: SleepSessionOutcomeContext) -> SleepSessionOutcome {
        // Permission is actionable and should not be obscured by the resulting lack of audio.
        if context.recorderStateAtEnd == .denied {
            return .microphoneDenied
        }

        if context.duration < minimumUsableSessionDuration {
            return .incompleteData
        }

        // `.unavailable` includes the Simulator fallback. A valid sleep window still
        // produces an estimate, so it is deliberately not classified as a fatal failure.
        guard
            let recording = context.recording,
            recording.duration > 0,
            recording.fileSizeBytes > 0
        else {
            return .windowEstimateOnly
        }

        if signalQuality(for: context.samples) != .usable {
            return .poorSignal
        }

        if context.endReason == .userEnded {
            return .manuallyEnded
        }

        return .usableRecording
    }

    static func signalQuality(for samples: [SleepAudioSample]) -> SleepSessionSignalQuality {
        guard !samples.isEmpty else {
            return .unavailable
        }
        guard samples.count >= minimumSamplesForSignalAssessment else {
            return .poor
        }

        let usableSampleCount = samples.reduce(into: 0) { count, sample in
            if sample.sampleQuality >= minimumUsableSampleQuality,
               sample.eventKind != .poorSignal {
                count += 1
            }
        }
        let usableRatio = Double(usableSampleCount) / Double(samples.count)
        return usableRatio >= minimumUsableSampleRatio ? .usable : .poor
    }
}
