import Foundation
import SwiftUI

extension Locale {
    /// Preserves the user's language/region while forcing a 00–23 hour cycle.
    var koala24HourClock: Locale {
        let separator = identifier.contains("@") ? ";" : "@"
        return Locale(identifier: "\(identifier)\(separator)hours=h23")
    }
}

extension Date {
    /// Koala uses one explicit 24-hour clock across sleep, alarm, and onboarding UI.
    func koalaTimeLabel(
        locale: Locale = .current,
        includesSeconds: Bool = false
    ) -> String {
        let style = Date.FormatStyle()
            .hour(.twoDigits(amPM: .omitted))
            .minute(.twoDigits)

        if includesSeconds {
            return formatted(style.second(.twoDigits).locale(locale.koala24HourClock))
        }
        return formatted(style.locale(locale.koala24HourClock))
    }
}

enum SleepSource: String, CaseIterable, Codable, Identifiable {
    case manual
    case phone
    case wearable

    var id: String { rawValue }

    var label: String {
        switch self {
        case .manual: "Manual"
        case .phone: "Phone"
        case .wearable: "Wearable"
        }
    }

    var symbol: String {
        switch self {
        case .manual: "pencil.line"
        case .phone: "iphone"
        case .wearable: "applewatch"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = SleepSource(rawValue: rawValue) ?? .phone
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum SleepPhaseKind: String, CaseIterable, Codable, Identifiable {
    case awake
    case rem
    case core
    case deep

    var id: String { rawValue }

    var label: String {
        switch self {
        case .awake: "Awake"
        case .rem: "REM"
        case .core: "Light/Core"
        case .deep: "Deep"
        }
    }

    var shortLabel: String {
        switch self {
        case .awake: "Awake"
        case .rem: "REM"
        case .core: "Core"
        case .deep: "Deep"
        }
    }

    var symbol: String {
        switch self {
        case .awake: "eye.fill"
        case .rem: "sparkles"
        case .core: "moon.fill"
        case .deep: "moon.zzz.fill"
        }
    }

    var tint: Color {
        switch self {
        case .awake: KoalaTheme.amber
        case .rem: KoalaTheme.lavender
        case .core: KoalaTheme.teal
        case .deep: KoalaTheme.plum
        }
    }
}

enum SleepPhaseSource: String, Codable, Identifiable {
    case koalaAudioEstimate
    case sleepWindowEstimate
    case manualEstimate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .koalaAudioEstimate: "Koala audio estimate"
        case .sleepWindowEstimate: "Sleep-window estimate"
        case .manualEstimate: "Manual estimate"
        }
    }

    var detail: String {
        switch self {
        case .koalaAudioEstimate: "Estimated from the sleep window plus local microphone metrics. Sleep recordings are saved locally for playback when tracking is enabled, and stage labels are not clinical measurements."
        case .sleepWindowEstimate: "Estimated from the recorded sleep window, rest score, and wake-ups because microphone feature samples were not available."
        case .manualEstimate: "Estimated from a manual sleep window, rest score, and wake-ups without microphone feature samples."
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        switch rawValue {
        case Self.koalaAudioEstimate.rawValue:
            self = .koalaAudioEstimate
        case Self.sleepWindowEstimate.rawValue, "estimated":
            self = .sleepWindowEstimate
        case Self.manualEstimate.rawValue:
            self = .manualEstimate
        default:
            self = .sleepWindowEstimate
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

enum SleepAudioEventKind: String, Codable, Identifiable {
    case quiet
    case steadyNoise
    case soundSpike
    case likelySnoring
    case likelyTalking
    case restlessMovement
    case likelyAwake
    case poorSignal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .quiet: "Quiet"
        case .steadyNoise: "Steady noise"
        case .soundSpike: "Sound spike"
        case .likelySnoring: "Likely snoring"
        case .likelyTalking: "Likely talking"
        case .restlessMovement: "Restless"
        case .likelyAwake: "Likely awake"
        case .poorSignal: "Poor signal"
        }
    }
}

enum SleepSoundEventKind: String, CaseIterable, Codable, Identifiable {
    case snoring
    case talking

    var id: String { rawValue }

    var label: String {
        switch self {
        case .snoring: "Snoring"
        case .talking: "Talking"
        }
    }

    var shortLabel: String {
        switch self {
        case .snoring: "Snore"
        case .talking: "Talk"
        }
    }

    var symbol: String {
        switch self {
        case .snoring: "waveform"
        case .talking: "quote.bubble.fill"
        }
    }

    var tint: Color {
        switch self {
        case .snoring: KoalaTheme.amber
        case .talking: KoalaTheme.lavender
        }
    }
}

struct SleepSoundEventSegment: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: SleepSoundEventKind
    var startDate: Date
    var endDate: Date
    var confidence: Double
    var sampleCount: Int

    var duration: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    var confidenceLabel: String {
        switch confidence {
        case 0.70...1.0: "Stronger estimate"
        case 0.52..<0.70: "Moderate estimate"
        default: "Limited estimate"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id
        case kind
        case startDate
        case endDate
        case confidence
        case sampleCount
    }

    init(
        id: UUID = UUID(),
        kind: SleepSoundEventKind,
        startDate: Date,
        endDate: Date,
        confidence: Double,
        sampleCount: Int
    ) {
        self.id = id
        self.kind = kind
        self.startDate = startDate
        self.endDate = endDate
        self.confidence = min(max(confidence.isFinite ? confidence : 0, 0), 1)
        self.sampleCount = max(0, sampleCount)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            kind: try container.decode(SleepSoundEventKind.self, forKey: .kind),
            startDate: try container.decode(Date.self, forKey: .startDate),
            endDate: try container.decode(Date.self, forKey: .endDate),
            confidence: try container.decodeIfPresent(Double.self, forKey: .confidence) ?? 0.4,
            sampleCount: try container.decodeIfPresent(Int.self, forKey: .sampleCount) ?? 0
        )
    }
}

struct SleepSoundSummary: Equatable {
    var snoringDuration: TimeInterval = 0
    var talkingDuration: TimeInterval = 0
    var snoringCount = 0
    var talkingCount = 0
    var averageConfidence: Double = 0

    init(events: [SleepSoundEventSegment]) {
        guard !events.isEmpty else { return }

        var confidenceTotal = 0.0
        for event in events {
            confidenceTotal += event.confidence
            switch event.kind {
            case .snoring:
                snoringDuration += event.duration
                snoringCount += 1
            case .talking:
                talkingDuration += event.duration
                talkingCount += 1
            }
        }
        averageConfidence = confidenceTotal / Double(events.count)
    }

    var hasEvents: Bool {
        snoringCount > 0 || talkingCount > 0
    }

    func duration(for kind: SleepSoundEventKind) -> TimeInterval {
        switch kind {
        case .snoring: snoringDuration
        case .talking: talkingDuration
        }
    }

}

struct SleepAudioRecording: Identifiable, Codable, Equatable {
    var id = UUID()
    var fileName: String
    var startedAt: Date
    var endedAt: Date
    var duration: TimeInterval
    var fileSizeBytes: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case fileName
        case startedAt
        case endedAt
        case duration
        case fileSizeBytes
    }

    init(
        id: UUID = UUID(),
        fileName: String,
        startedAt: Date,
        endedAt: Date,
        duration: TimeInterval,
        fileSizeBytes: Int64
    ) {
        self.id = id
        self.fileName = fileName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.duration = max(0, duration)
        self.fileSizeBytes = max(0, fileSizeBytes)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            fileName: try container.decode(String.self, forKey: .fileName),
            startedAt: try container.decode(Date.self, forKey: .startedAt),
            endedAt: try container.decode(Date.self, forKey: .endedAt),
            duration: try container.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? 0,
            fileSizeBytes: try container.decodeIfPresent(Int64.self, forKey: .fileSizeBytes) ?? 0
        )
    }

    var fileSizeLabel: String {
        ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }
}

struct SleepAudioCapture {
    var samples: [SleepAudioSample]
    var recording: SleepAudioRecording?
}

struct SleepAudioSample: Identifiable, Codable, Equatable {
    var id = UUID()
    var timestamp: Date
    var averagePower: Double
    var peakPower: Double
    var noiseFloorPower: Double
    var signalToNoiseRatio: Double
    var loudnessVariation: Double
    var transientScore: Double
    var sampleQuality: Double
    var restlessnessScore: Double
    var eventKind: SleepAudioEventKind

    enum CodingKeys: String, CodingKey {
        case id
        case timestamp
        case averagePower
        case peakPower
        case noiseFloorPower
        case signalToNoiseRatio
        case loudnessVariation
        case transientScore
        case sampleQuality
        case restlessnessScore
        case eventKind
    }

    init(
        id: UUID = UUID(),
        timestamp: Date,
        averagePower: Double,
        peakPower: Double,
        noiseFloorPower: Double = -60,
        signalToNoiseRatio: Double? = nil,
        loudnessVariation: Double = 0,
        transientScore: Double = 0,
        sampleQuality: Double = 0.5,
        restlessnessScore: Double,
        eventKind: SleepAudioEventKind? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.averagePower = averagePower
        self.peakPower = peakPower
        self.noiseFloorPower = noiseFloorPower
        self.signalToNoiseRatio = signalToNoiseRatio ?? max(0, averagePower - noiseFloorPower)
        self.loudnessVariation = loudnessVariation
        self.transientScore = transientScore
        self.sampleQuality = sampleQuality
        self.restlessnessScore = restlessnessScore
        self.eventKind = eventKind ?? Self.inferredEventKind(
            restlessnessScore: restlessnessScore,
            transientScore: transientScore,
            sampleQuality: sampleQuality
        )
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        timestamp = try container.decode(Date.self, forKey: .timestamp)
        averagePower = try container.decode(Double.self, forKey: .averagePower)
        peakPower = try container.decode(Double.self, forKey: .peakPower)
        noiseFloorPower = try container.decodeIfPresent(Double.self, forKey: .noiseFloorPower) ?? min(averagePower, -60)
        signalToNoiseRatio = try container.decodeIfPresent(Double.self, forKey: .signalToNoiseRatio) ?? max(0, averagePower - noiseFloorPower)
        loudnessVariation = try container.decodeIfPresent(Double.self, forKey: .loudnessVariation) ?? 0
        transientScore = try container.decodeIfPresent(Double.self, forKey: .transientScore) ?? 0
        sampleQuality = try container.decodeIfPresent(Double.self, forKey: .sampleQuality) ?? 0.45
        restlessnessScore = try container.decode(Double.self, forKey: .restlessnessScore)
        eventKind = try container.decodeIfPresent(SleepAudioEventKind.self, forKey: .eventKind) ?? Self.inferredEventKind(
            restlessnessScore: restlessnessScore,
            transientScore: transientScore,
            sampleQuality: sampleQuality
        )
    }

    private static func inferredEventKind(
        restlessnessScore: Double,
        transientScore: Double,
        sampleQuality: Double
    ) -> SleepAudioEventKind {
        if sampleQuality < 0.3 {
            return .poorSignal
        }
        if transientScore >= 0.65 && restlessnessScore < 0.78 {
            return .soundSpike
        }
        if restlessnessScore >= 0.78 {
            return .likelyAwake
        }
        if restlessnessScore >= 0.55 {
            return .restlessMovement
        }
        return .quiet
    }
}

struct SleepStageProbabilities: Codable, Equatable {
    var wake: Double
    var core: Double
    var deep: Double
    var rem: Double
    var unknown: Double

    init(wake: Double, core: Double, deep: Double, rem: Double, unknown: Double) {
        let clampedWake = Self.clamped(wake)
        let clampedCore = Self.clamped(core)
        let clampedDeep = Self.clamped(deep)
        let clampedREM = Self.clamped(rem)
        let clampedUnknown = Self.clamped(unknown)
        let total = clampedWake + clampedCore + clampedDeep + clampedREM + clampedUnknown

        guard total > 0 else {
            self.wake = 0.15
            self.core = 0.45
            self.deep = 0.15
            self.rem = 0.15
            self.unknown = 0.10
            return
        }

        self.wake = clampedWake / total
        self.core = clampedCore / total
        self.deep = clampedDeep / total
        self.rem = clampedREM / total
        self.unknown = clampedUnknown / total
    }

    var dominantKnownPhase: SleepPhaseKind {
        let candidates: [(SleepPhaseKind, Double)] = [
            (.awake, wake),
            (.core, core),
            (.deep, deep),
            (.rem, rem)
        ]
        return candidates.max { $0.1 < $1.1 }?.0 ?? .core
    }

    var dominantLabel: String {
        let knownProbability = max(wake, core, deep, rem)
        if unknown > knownProbability {
            return "Unknown/noisy"
        }
        return dominantKnownPhase.shortLabel
    }

    private static func clamped(_ value: Double) -> Double {
        min(max(value.isFinite ? value : 0, 0), 1)
    }
}

struct SleepEpochFeatureSummary: Codable, Equatable {
    var quietScore: Double
    var breathRegularity: Double
    var signalQuality: Double
    var snoreSeconds: Double
    var movementSeconds: Double
    var speechSeconds: Double
    var noiseSeconds: Double

    init(
        quietScore: Double = 0,
        breathRegularity: Double = 0,
        signalQuality: Double = 0,
        snoreSeconds: Double = 0,
        movementSeconds: Double = 0,
        speechSeconds: Double = 0,
        noiseSeconds: Double = 0
    ) {
        self.quietScore = Self.clamped(quietScore)
        self.breathRegularity = Self.clamped(breathRegularity)
        self.signalQuality = Self.clamped(signalQuality)
        self.snoreSeconds = Self.seconds(snoreSeconds)
        self.movementSeconds = Self.seconds(movementSeconds)
        self.speechSeconds = Self.seconds(speechSeconds)
        self.noiseSeconds = Self.seconds(noiseSeconds)
    }

    enum CodingKeys: String, CodingKey {
        case quietScore
        case breathRegularity
        case signalQuality
        case snoreSeconds
        case movementSeconds
        case speechSeconds
        case noiseSeconds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            quietScore: try container.decodeIfPresent(Double.self, forKey: .quietScore) ?? 0,
            breathRegularity: try container.decodeIfPresent(Double.self, forKey: .breathRegularity) ?? 0,
            signalQuality: try container.decodeIfPresent(Double.self, forKey: .signalQuality) ?? 0,
            snoreSeconds: try container.decodeIfPresent(Double.self, forKey: .snoreSeconds) ?? 0,
            movementSeconds: try container.decodeIfPresent(Double.self, forKey: .movementSeconds) ?? 0,
            speechSeconds: try container.decodeIfPresent(Double.self, forKey: .speechSeconds) ?? 0,
            noiseSeconds: try container.decodeIfPresent(Double.self, forKey: .noiseSeconds) ?? 0
        )
    }

    private static func clamped(_ value: Double) -> Double {
        min(max(value.isFinite ? value : 0, 0), 1)
    }

    private static func seconds(_ value: Double) -> Double {
        min(max(value.isFinite ? value : 0, 0), 30)
    }
}

struct SleepEpochEstimate: Identifiable, Codable, Equatable {
    var id = UUID()
    var startDate: Date
    var endDate: Date
    var features: SleepEpochFeatureSummary
    var probabilities: SleepStageProbabilities
    var confidence: Double
    var sourceEventKind: SleepAudioEventKind?

    var duration: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    var phaseForSegments: SleepPhaseKind {
        if probabilities.unknown >= 0.55 && confidence < 0.34 {
            return .core
        }
        return probabilities.dominantKnownPhase
    }

    enum CodingKeys: String, CodingKey {
        case id
        case startDate
        case endDate
        case features
        case probabilities
        case confidence
        case sourceEventKind
    }

    init(
        id: UUID = UUID(),
        startDate: Date,
        endDate: Date,
        features: SleepEpochFeatureSummary,
        probabilities: SleepStageProbabilities,
        confidence: Double,
        sourceEventKind: SleepAudioEventKind? = nil
    ) {
        self.id = id
        self.startDate = startDate
        self.endDate = endDate
        self.features = features
        self.probabilities = probabilities
        self.confidence = min(max(confidence.isFinite ? confidence : 0, 0), 1)
        self.sourceEventKind = sourceEventKind
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            startDate: try container.decode(Date.self, forKey: .startDate),
            endDate: try container.decode(Date.self, forKey: .endDate),
            features: try container.decodeIfPresent(SleepEpochFeatureSummary.self, forKey: .features) ?? SleepEpochFeatureSummary(),
            probabilities: try container.decodeIfPresent(SleepStageProbabilities.self, forKey: .probabilities)
                ?? SleepStageProbabilities(wake: 0.15, core: 0.45, deep: 0.15, rem: 0.15, unknown: 0.10),
            confidence: try container.decodeIfPresent(Double.self, forKey: .confidence) ?? 0.25,
            sourceEventKind: try container.decodeIfPresent(SleepAudioEventKind.self, forKey: .sourceEventKind)
        )
    }
}

struct SleepPhaseAnalysis: Equatable {
    var epochs: [SleepEpochEstimate]
    var phaseSegments: [SleepPhaseSegment]
}

struct SleepPhaseSegment: Identifiable, Codable, Equatable {
    var id = UUID()
    var phase: SleepPhaseKind
    var startDate: Date
    var endDate: Date
    var source: SleepPhaseSource
    var confidence: Double

    var duration: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }

    var durationLabel: String {
        duration.koalaDurationLabel
    }

    var confidenceLabel: String {
        switch confidence {
        case 0.65...1.0: "Stronger estimate"
        case 0.45..<0.65: "Moderate estimate"
        default: "Limited estimate"
        }
    }
}

struct SleepPhaseSummary: Equatable {
    var awake: TimeInterval = 0
    var rem: TimeInterval = 0
    var core: TimeInterval = 0
    var deep: TimeInterval = 0

    init(segments: [SleepPhaseSegment]) {
        for segment in segments {
            switch segment.phase {
            case .awake: awake += segment.duration
            case .rem: rem += segment.duration
            case .core: core += segment.duration
            case .deep: deep += segment.duration
            }
        }
    }

    init(nights: [SleepNight]) {
        self.init(segments: nights.flatMap(\.phaseSegments))
    }

    var total: TimeInterval {
        awake + rem + core + deep
    }

    func duration(for phase: SleepPhaseKind) -> TimeInterval {
        switch phase {
        case .awake: awake
        case .rem: rem
        case .core: core
        case .deep: deep
        }
    }

    func percentage(for phase: SleepPhaseKind) -> Double {
        guard total > 0 else { return 0 }
        return duration(for: phase) / total
    }

    var primaryStages: [SleepPhaseKind] {
        [.rem, .deep, .core, .awake]
    }

    var compactLabel: String {
        let visible = primaryStages
            .filter { duration(for: $0) > 0 }
            .map { "\($0.shortLabel) \(duration(for: $0).koalaDurationLabel)" }
        return visible.isEmpty ? "No phases yet" : visible.joined(separator: " · ")
    }
}

enum SleepFactor: String, CaseIterable, Codable, Identifiable {
    case caffeine
    case exercise
    case lateMeal
    case stress
    case screenTime
    case alcohol
    case travel
    case sunlight

    var id: String { rawValue }

    var label: String {
        switch self {
        case .caffeine: "Caffeine"
        case .exercise: "Exercise"
        case .lateMeal: "Late meal"
        case .stress: "Stress"
        case .screenTime: "Screens"
        case .alcohol: "Alcohol"
        case .travel: "Travel"
        case .sunlight: "Sunlight"
        }
    }

    var symbol: String {
        switch self {
        case .caffeine: "cup.and.saucer.fill"
        case .exercise: "figure.run"
        case .lateMeal: "fork.knife"
        case .stress: "bolt.heart"
        case .screenTime: "display"
        case .alcohol: "wineglass"
        case .travel: "airplane"
        case .sunlight: "sun.max.fill"
        }
    }

    var tint: Color {
        switch self {
        case .caffeine: KoalaTheme.amber
        case .exercise: KoalaTheme.moss
        case .lateMeal: KoalaTheme.coral
        case .stress: KoalaTheme.rose
        case .screenTime: KoalaTheme.lavender
        case .alcohol: KoalaTheme.plum
        case .travel: KoalaTheme.sky
        case .sunlight: KoalaTheme.gold
        }
    }
}

struct SleepNight: Identifiable, Codable, Equatable {
    var id = UUID()
    var date: Date
    var bedtime: Date
    var wakeTime: Date
    var quality: Int
    var disturbances: Int
    var factors: [SleepFactor]
    var note: String
    var source: SleepSource
    var phaseSegments: [SleepPhaseSegment]
    var sleepEpochs: [SleepEpochEstimate]
    var audioSamples: [SleepAudioSample]
    var soundEvents: [SleepSoundEventSegment]
    var audioRecording: SleepAudioRecording?

    init(
        id: UUID = UUID(),
        date: Date,
        bedtime: Date,
        wakeTime: Date,
        quality: Int,
        disturbances: Int,
        factors: [SleepFactor],
        note: String,
        source: SleepSource,
        phaseSegments: [SleepPhaseSegment] = [],
        sleepEpochs: [SleepEpochEstimate] = [],
        audioSamples: [SleepAudioSample] = [],
        soundEvents: [SleepSoundEventSegment] = [],
        audioRecording: SleepAudioRecording? = nil
    ) {
        self.id = id
        self.date = date
        self.bedtime = bedtime
        self.wakeTime = wakeTime
        self.quality = quality
        self.disturbances = disturbances
        self.factors = factors
        self.note = note
        self.source = source
        self.phaseSegments = phaseSegments
        self.sleepEpochs = sleepEpochs
        self.audioSamples = audioSamples
        self.soundEvents = soundEvents
        self.audioRecording = audioRecording
    }

    /// Calendar day that owns this record. A sleep night belongs to the morning
    /// it ends on, so today contains last night's sleep.
    func sleepDay(calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: wakeTime)
    }

    func withDateNormalizedToSleepDay(calendar: Calendar = .current) -> SleepNight {
        var normalized = self
        normalized.date = sleepDay(calendar: calendar)
        return normalized
    }

    enum CodingKeys: String, CodingKey {
        case id
        case date
        case bedtime
        case wakeTime
        case quality
        case disturbances
        case factors
        case note
        case source
        case phaseSegments
        case sleepEpochs
        case audioSamples
        case soundEvents
        case audioRecording
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try container.decode(Date.self, forKey: .date)
        bedtime = try container.decode(Date.self, forKey: .bedtime)
        wakeTime = try container.decode(Date.self, forKey: .wakeTime)
        quality = try container.decode(Int.self, forKey: .quality)
        disturbances = try container.decode(Int.self, forKey: .disturbances)
        factors = try container.decode([SleepFactor].self, forKey: .factors)
        note = try container.decode(String.self, forKey: .note)
        source = try container.decode(SleepSource.self, forKey: .source)
        phaseSegments = try container.decodeIfPresent([SleepPhaseSegment].self, forKey: .phaseSegments) ?? []
        sleepEpochs = try container.decodeIfPresent([SleepEpochEstimate].self, forKey: .sleepEpochs) ?? []
        audioSamples = try container.decodeIfPresent([SleepAudioSample].self, forKey: .audioSamples) ?? []
        soundEvents = try container.decodeIfPresent([SleepSoundEventSegment].self, forKey: .soundEvents) ?? []
        audioRecording = try container.decodeIfPresent(SleepAudioRecording.self, forKey: .audioRecording)
    }

    var duration: TimeInterval {
        max(0, wakeTime.timeIntervalSince(bedtime))
    }

    var hours: Double {
        duration / 3_600
    }

    var sleepWindow: String {
        "\(bedtime.koalaTimeLabel()) - \(wakeTime.koalaTimeLabel())"
    }

    var phaseSummary: SleepPhaseSummary {
        SleepPhaseSummary(segments: phaseSegments)
    }

    var soundSummary: SleepSoundSummary {
        SleepSoundSummary(events: soundEvents)
    }

    var phaseSourceLabel: String {
        let sources = Set(phaseSegments.map(\.source))
        if sources == [.koalaAudioEstimate] {
            return "Koala audio estimate"
        }
        if sources == [.manualEstimate] {
            return "Manual estimate"
        }
        if sources == [.sleepWindowEstimate] {
            return "Sleep-window estimate"
        }
        if !phaseSegments.isEmpty {
            return "Mixed phase estimates"
        }
        return "No phases"
    }

    var audioSampleSummary: String {
        if audioSamples.isEmpty {
            if audioRecording != nil {
                return "Local audio recording saved"
            }
            return "No microphone samples"
        }
        let eventCount = audioSamples.filter {
            $0.eventKind == .likelyAwake
                || $0.eventKind == .restlessMovement
                || $0.eventKind == .soundSpike
                || $0.eventKind == .likelySnoring
                || $0.eventKind == .likelyTalking
        }.count
        let soundSummary = soundSummary
        let soundEventCount = soundSummary.snoringCount + soundSummary.talkingCount
        if soundEventCount > 0 {
            return "\(audioSamples.count) microphone samples, \(soundEventCount) sound events"
        }
        if eventCount > 0 {
            return "\(audioSamples.count) microphone feature samples, \(eventCount) events"
        }
        return "\(audioSamples.count) microphone feature samples"
    }
}

struct RoutineHabit: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var detail: String
    var symbol: String
    var tintName: String
    var streak: Int
    var checkIns: [Date]

    var tint: Color {
        switch tintName {
        case "moss": KoalaTheme.moss
        case "amber": KoalaTheme.amber
        case "coral": KoalaTheme.coral
        case "sky": KoalaTheme.sky
        default: KoalaTheme.lavender
        }
    }

    func isDone(on date: Date = Date(), calendar: Calendar = .current) -> Bool {
        checkIns.contains { calendar.isDate($0, inSameDayAs: date) }
    }

    func consecutiveCheckInStreak(calendar: Calendar = .current) -> Int {
        let days = Set(checkIns.map { calendar.startOfDay(for: $0) })
        guard var cursor = days.max() else { return 0 }

        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return count
    }

    func longestCheckInStreak(calendar: Calendar = .current) -> Int {
        let days = Set(checkIns.map { calendar.startOfDay(for: $0) }).sorted()
        guard !days.isEmpty else { return 0 }

        var best = 1
        var run = 1
        for index in 1..<days.count {
            if let expected = calendar.date(byAdding: .day, value: 1, to: days[index - 1]), expected == days[index] {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
        }
        return best
    }

    mutating func toggleToday(calendar: Calendar = .current) {
        let today = Date()
        if let existing = checkIns.firstIndex(where: { calendar.isDate($0, inSameDayAs: today) }) {
            checkIns.remove(at: existing)
        } else {
            checkIns.append(today)
        }
        streak = consecutiveCheckInStreak(calendar: calendar)
    }
}

enum SmartWakeSensitivity: String, CaseIterable, Codable, Identifiable {
    case gentle
    case balanced
    case responsive

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gentle: "Gentle"
        case .balanced: "Balanced"
        case .responsive: "Responsive"
        }
    }

    var detail: String {
        switch self {
        case .gentle:
            return "Wake early only when Koala has a stronger light-sleep or awake signal."
        case .balanced:
            return "Wake early on a moderate light-sleep signal."
        case .responsive:
            return "Wake earlier with a lower signal threshold inside the window."
        }
    }

    var wakeProbabilityThreshold: Double {
        switch self {
        case .gentle: 0.44
        case .balanced: 0.36
        case .responsive: 0.28
        }
    }

    var coreProbabilityThreshold: Double {
        switch self {
        case .gentle: 0.54
        case .balanced: 0.46
        case .responsive: 0.38
        }
    }

    var minimumConfidence: Double {
        switch self {
        case .gentle: 0.34
        case .balanced: 0.26
        case .responsive: 0.18
        }
    }

    var deepSleepCeiling: Double {
        switch self {
        case .gentle: 0.20
        case .balanced: 0.28
        case .responsive: 0.36
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = SmartWakeSensitivity(rawValue: rawValue) ?? .balanced
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct AlarmSound: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    let fileName: String
    let aliases: [String]

    static let defaultID = "soft-chimes"

    static let options: [AlarmSound] = [
        AlarmSound(
            id: "soft-chimes",
            title: "Morning chimes",
            detail: "Soft glass tones with a slow, rounded rise.",
            symbol: "bell.fill",
            tint: KoalaTheme.amber,
            fileName: "koala-alarm-morning-chimes-v3.wav",
            aliases: ["Soft chimes"]
        ),
        AlarmSound(
            id: "sunrise-bells",
            title: "Gentle rise",
            detail: "A warm arpeggio that builds without sharp beeps.",
            symbol: "sunrise.fill",
            tint: KoalaTheme.gold,
            fileName: "koala-alarm-gentle-rise-v3.wav",
            aliases: ["Sunrise bells"]
        ),
        AlarmSound(
            id: "soft-marimba",
            title: "Soft marimba",
            detail: "A mellow plucked pattern with a clean wake cue.",
            symbol: "music.note",
            tint: KoalaTheme.teal,
            fileName: "koala-alarm-soft-marimba-v3.wav",
            aliases: []
        ),
        AlarmSound(
            id: "classic-beep",
            title: "Clear signal",
            detail: "Brighter and more direct, but still rounded.",
            symbol: "alarm.fill",
            tint: KoalaTheme.coral,
            fileName: "koala-alarm-clear-signal-v3.wav",
            aliases: ["Classic beep"]
        ),
        AlarmSound(
            id: "deep-pulse",
            title: "Low pulse",
            detail: "Steady lower tones for a less piercing alarm.",
            symbol: "waveform",
            tint: KoalaTheme.iris,
            fileName: "koala-alarm-low-pulse-v3.wav",
            aliases: ["Deep pulse"]
        )
    ]

    static var defaultSound: AlarmSound {
        option(for: defaultID)
    }

    static func option(for value: String) -> AlarmSound {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return options.first { sound in
            sound.id.lowercased() == normalized
                || sound.title.lowercased() == normalized
                || sound.fileName.lowercased() == normalized
                || sound.aliases.contains { $0.lowercased() == normalized }
        } ?? options[0]
    }
}

struct AlarmSettings: Codable, Equatable {
    var isEnabled = true
    var wakeHour = 7
    var wakeMinute = 15
    var smartWakeEnabled = true
    var smartWindowMinutes = 25
    var smartWakeSensitivity: SmartWakeSensitivity = .balanced
    var snoozeMinutes = 9
    var autoSnoozeMinutes = 2
    var hapticsEnabled = true
    var timeSensitiveNotificationsEnabled = true
    var windDownReminderEnabled = true
    var windDownMinutesBeforeBedtime = 30
    var soundName = AlarmSound.defaultID
    var mascotName = "Kobi"
    var sleepGoalHours = 8.0

    enum CodingKeys: String, CodingKey {
        case isEnabled
        case wakeHour
        case wakeMinute
        case smartWakeEnabled
        case smartWindowMinutes
        case smartWakeSensitivity
        case snoozeMinutes
        case autoSnoozeMinutes
        case hapticsEnabled
        case timeSensitiveNotificationsEnabled
        case windDownReminderEnabled
        case windDownMinutesBeforeBedtime
        case soundName
        case mascotName
        case sleepGoalHours
    }

    init(
        isEnabled: Bool = true,
        wakeHour: Int = 7,
        wakeMinute: Int = 15,
        smartWakeEnabled: Bool = true,
        smartWindowMinutes: Int = 25,
        smartWakeSensitivity: SmartWakeSensitivity = .balanced,
        snoozeMinutes: Int = 9,
        autoSnoozeMinutes: Int = 2,
        hapticsEnabled: Bool = true,
        timeSensitiveNotificationsEnabled: Bool = true,
        windDownReminderEnabled: Bool = true,
        windDownMinutesBeforeBedtime: Int = 30,
        soundName: String = AlarmSound.defaultID,
        mascotName: String = "Kobi",
        sleepGoalHours: Double = 8.0
    ) {
        self.isEnabled = isEnabled
        self.wakeHour = Self.clamped(wakeHour, lower: 0, upper: 23)
        self.wakeMinute = Self.clamped(wakeMinute, lower: 0, upper: 59)
        self.smartWakeEnabled = smartWakeEnabled
        self.smartWindowMinutes = Self.clamped(smartWindowMinutes, lower: 0, upper: 45)
        self.smartWakeSensitivity = smartWakeSensitivity
        self.snoozeMinutes = Self.clamped(snoozeMinutes, lower: 1, upper: 30)
        self.autoSnoozeMinutes = Self.clamped(autoSnoozeMinutes, lower: 0, upper: 10)
        self.hapticsEnabled = hapticsEnabled
        self.timeSensitiveNotificationsEnabled = timeSensitiveNotificationsEnabled
        self.windDownReminderEnabled = windDownReminderEnabled
        self.windDownMinutesBeforeBedtime = Self.clamped(windDownMinutesBeforeBedtime, lower: 0, upper: 120)
        self.soundName = AlarmSound.option(for: soundName).id
        self.mascotName = mascotName
        self.sleepGoalHours = min(max(sleepGoalHours, 5), 11)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        wakeHour = Self.clamped(try container.decodeIfPresent(Int.self, forKey: .wakeHour) ?? 7, lower: 0, upper: 23)
        wakeMinute = Self.clamped(try container.decodeIfPresent(Int.self, forKey: .wakeMinute) ?? 15, lower: 0, upper: 59)
        smartWakeEnabled = try container.decodeIfPresent(Bool.self, forKey: .smartWakeEnabled) ?? true
        smartWindowMinutes = Self.clamped(try container.decodeIfPresent(Int.self, forKey: .smartWindowMinutes) ?? 25, lower: 0, upper: 45)
        smartWakeSensitivity = try container.decodeIfPresent(SmartWakeSensitivity.self, forKey: .smartWakeSensitivity) ?? .balanced
        snoozeMinutes = Self.clamped(try container.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? 9, lower: 1, upper: 30)
        autoSnoozeMinutes = Self.clamped(try container.decodeIfPresent(Int.self, forKey: .autoSnoozeMinutes) ?? 2, lower: 0, upper: 10)
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        timeSensitiveNotificationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .timeSensitiveNotificationsEnabled) ?? true
        windDownReminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .windDownReminderEnabled) ?? true
        windDownMinutesBeforeBedtime = Self.clamped(
            try container.decodeIfPresent(Int.self, forKey: .windDownMinutesBeforeBedtime) ?? 30,
            lower: 0,
            upper: 120
        )
        soundName = AlarmSound.option(for: try container.decodeIfPresent(String.self, forKey: .soundName) ?? AlarmSound.defaultID).id
        mascotName = try container.decodeIfPresent(String.self, forKey: .mascotName) ?? "Kobi"
        sleepGoalHours = min(max(try container.decodeIfPresent(Double.self, forKey: .sleepGoalHours) ?? 8.0, 5), 11)
    }

    var wakeDate: Date {
        Calendar.current.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: Date()) ?? Date()
    }

    var formattedWakeTime: String {
        wakeDate.koalaTimeLabel()
    }

    /// Target bedtime derived from the wake target minus the sleep goal, so editing
    /// either wake time or goal moves the next bedtime shown on the Home screen.
    var nextBedtimeDate: Date {
        wakeDate.addingTimeInterval(-sleepGoalHours * 3_600)
    }

    var formattedNextBedtime: String {
        nextBedtimeDate.koalaTimeLabel()
    }

    var smartWakeSummary: String {
        guard isEnabled else { return "Off" }
        guard smartWakeEnabled, smartWindowMinutes > 0 else { return "On time" }
        return "\(smartWindowMinutes)m, \(smartWakeSensitivity.label)"
    }

    var alarmSound: AlarmSound {
        AlarmSound.option(for: soundName)
    }

    var snoozeDuration: TimeInterval {
        TimeInterval(snoozeMinutes * 60)
    }

    var autoSnoozeDuration: TimeInterval? {
        autoSnoozeMinutes > 0 ? TimeInterval(autoSnoozeMinutes * 60) : nil
    }

    var windDownLeadTimeLabel: String {
        windDownMinutesBeforeBedtime == 0 ? "At bedtime" : "\(windDownMinutesBeforeBedtime)m before"
    }

    mutating func setWakeTime(from date: Date, calendar: Calendar = .current) {
        wakeHour = calendar.component(.hour, from: date)
        wakeMinute = calendar.component(.minute, from: date)
    }

    private static func clamped(_ value: Int, lower: Int, upper: Int) -> Int {
        min(max(value, lower), upper)
    }
}

enum SleepHelpGoal: String, CaseIterable, Codable, Identifiable {
    case fallAsleepFaster
    case wakeEasier
    case fixSchedule
    case understandQuality

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fallAsleepFaster: "Fall asleep faster"
        case .wakeEasier: "Wake up easier"
        case .fixSchedule: "Fix my schedule"
        case .understandQuality: "Understand sleep quality"
        }
    }

    var detail: String {
        switch self {
        case .fallAsleepFaster: "Wind down sooner and settle in calmly."
        case .wakeEasier: "Gentle alarms and a steadier wake time."
        case .fixSchedule: "Bedtime and wake time that stay consistent."
        case .understandQuality: "See what helps and what gets in the way."
        }
    }

    var symbol: String {
        switch self {
        case .fallAsleepFaster: "moon.zzz.fill"
        case .wakeEasier: "sunrise.fill"
        case .fixSchedule: "clock.arrow.circlepath"
        case .understandQuality: "chart.line.uptrend.xyaxis"
        }
    }

    var tint: Color {
        switch self {
        case .fallAsleepFaster: KoalaTheme.lavender
        case .wakeEasier: KoalaTheme.amber
        case .fixSchedule: KoalaTheme.teal
        case .understandQuality: KoalaTheme.sky
        }
    }
}

enum SleepBlocker: String, CaseIterable, Codable, Identifiable {
    case phoneInBed
    case stress
    case lateCaffeine
    case inconsistentBedtime
    case noise
    case noWindDownRoutine
    // Kept for persisted profiles created by the earlier onboarding questionnaire.
    case wakingOften

    var id: String { rawValue }

    static let onboardingCases: [SleepBlocker] = [
        .inconsistentBedtime,
        .phoneInBed,
        .stress,
        .lateCaffeine,
        .noise,
        .noWindDownRoutine
    ]

    var label: String {
        switch self {
        case .phoneInBed: "I use my phone in bed"
        case .stress: "Stress follows me to bed"
        case .lateCaffeine: "I have caffeine late in the day"
        case .inconsistentBedtime: "My bedtime changes night to night"
        case .noise: "Noise makes it hard to settle"
        case .noWindDownRoutine: "I don’t have a wind-down routine"
        case .wakingOften: "Waking up often"
        }
    }

    var detail: String {
        switch self {
        case .phoneInBed: "Scrolling or watching keeps me up."
        case .stress: "My mind stays busy when I lie down."
        case .lateCaffeine: "Coffee, tea, or energy drinks can run late."
        case .inconsistentBedtime: "It often shifts by more than an hour."
        case .noise: "Sounds or distractions interrupt my evening."
        case .noWindDownRoutine: "I usually go straight from my day to bed."
        case .wakingOften: "I wake during the night and struggle to settle."
        }
    }

    var recommendedHabitTitle: String {
        switch self {
        case .phoneInBed, .stress: "Screen-free wind-down"
        case .lateCaffeine: "No late caffeine"
        case .inconsistentBedtime, .wakingOften: "Same wake time"
        case .noise, .noWindDownRoutine: "Screen-free wind-down"
        }
    }

    fileprivate var recommendationPriority: Int {
        switch self {
        case .noWindDownRoutine: 0
        case .phoneInBed: 1
        case .lateCaffeine: 2
        case .inconsistentBedtime: 3
        case .stress: 4
        case .noise: 5
        case .wakingOften: 6
        }
    }
}

enum OnboardingAttributionSource: String, CaseIterable, Codable, Identifiable {
    case appStore = "app_store"
    case tiktok
    case instagram
    case youtube
    case friendOrReferral = "friend_or_referral"
    case search
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appStore: "App Store"
        case .tiktok: "TikTok"
        case .instagram: "Instagram"
        case .youtube: "YouTube"
        case .friendOrReferral: "A friend or referral"
        case .search: "Search"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .appStore: "app.badge.fill"
        case .tiktok: "play.rectangle.fill"
        case .instagram: "camera.fill"
        case .youtube: "play.rectangle.fill"
        case .friendOrReferral: "person.2.fill"
        case .search: "magnifyingglass"
        case .other: "ellipsis.circle.fill"
        }
    }
}

enum MorningPersonIdentity: String, CaseIterable, Codable, Identifiable {
    case yes
    case notYet = "not_yet"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .yes: "Yes"
        case .notYet: "Not yet"
        }
    }

    var detail: String {
        switch self {
        case .yes: "Mornings usually feel natural to me."
        case .notYet: "I want mornings to feel easier."
        }
    }

    var symbol: String {
        switch self {
        case .yes: "sun.max.fill"
        case .notYet: "sunrise.fill"
        }
    }

    var tint: Color {
        switch self {
        case .yes: KoalaTheme.amber
        case .notYet: KoalaTheme.iris
        }
    }
}

enum OnboardingAgeRange: String, CaseIterable, Codable, Identifiable {
    case under18 = "under_18"
    case age18To24 = "18_24"
    case age25To34 = "25_34"
    case age35To44 = "35_44"
    case age45To54 = "45_54"
    case age55Plus = "55_plus"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .under18: "17 or younger"
        case .age18To24: "18–24"
        case .age25To34: "25–34"
        case .age35To44: "35–44"
        case .age45To54: "45–54"
        case .age55Plus: "55+"
        }
    }

    var symbol: String {
        switch self {
        case .under18: "figure.child"
        case .age18To24: "figure.walk"
        case .age25To34: "figure.run"
        case .age35To44: "figure.strengthtraining.traditional"
        case .age45To54: "figure.cooldown"
        case .age55Plus: "figure.mind.and.body"
        }
    }
}

enum OnboardingGender: String, CaseIterable, Codable, Identifiable {
    case man
    case woman
    case other

    var id: String { rawValue }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        switch try container.decode(String.self) {
        case "woman": self = .woman
        case "man": self = .man
        case "other", "non_binary", "another_identity", "prefer_not_to_say": self = .other
        default:
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown onboarding gender value"
            )
        }
    }

    var label: String {
        switch self {
        case .woman: "Woman"
        case .man: "Man"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .woman: "figure.stand.dress"
        case .man: "figure.stand"
        case .other: "person.2.fill"
        }
    }
}

enum AlarmFirstThought: String, CaseIterable, Codable, Identifiable {
    case ready
    case fiveMoreMinutes = "five_more_minutes"
    case anotherAlarm = "another_alarm"
    case whyDidIDoThis = "why_did_i_do_this"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ready: "I’m up"
        case .fiveMoreMinutes: "Just five more minutes"
        case .anotherAlarm: "I’ll set another alarm"
        case .whyDidIDoThis: "Why did I do this?"
        }
    }

    var symbol: String {
        switch self {
        case .ready: "bolt.fill"
        case .fiveMoreMinutes: "zzz"
        case .anotherAlarm: "alarm.waves.left.and.right.fill"
        case .whyDidIDoThis: "cloud.rain.fill"
        }
    }

    var tint: Color {
        switch self {
        case .ready: KoalaTheme.teal
        case .fiveMoreMinutes: KoalaTheme.lavender
        case .anotherAlarm: KoalaTheme.coral
        case .whyDidIDoThis: KoalaTheme.sky
        }
    }
}

enum MorningWakeFeeling: String, CaseIterable, Codable, Identifiable {
    case ready
    case groggy
    case anxiousOrStressed = "anxious_or_stressed"
    case neutral

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ready: "Ready to go"
        case .groggy: "Groggy"
        case .anxiousOrStressed: "Anxious or stressed"
        case .neutral: "Neutral"
        }
    }

    var symbol: String {
        switch self {
        case .ready: "sun.max.fill"
        case .groggy: "cloud.fog.fill"
        case .anxiousOrStressed: "brain.head.profile"
        case .neutral: "minus.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .ready: KoalaTheme.amber
        case .groggy: KoalaTheme.lavender
        case .anxiousOrStressed: KoalaTheme.coral
        case .neutral: KoalaTheme.sky
        }
    }
}

enum MorningWakeLatency: String, CaseIterable, Codable, Identifiable {
    case instantly
    case tenToFifteenMinutes = "10_15_minutes"
    case thirtyMinutesOrMore = "30_plus_minutes"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .instantly: "Instantly"
        case .tenToFifteenMinutes: "10–15 minutes"
        case .thirtyMinutesOrMore: "30 minutes or more"
        }
    }

    var detail: String {
        switch self {
        case .instantly: "I’m alert as soon as I’m out of bed."
        case .tenToFifteenMinutes: "I need a short transition."
        case .thirtyMinutesOrMore: "The groggy feeling tends to linger."
        }
    }

    var symbol: String {
        switch self {
        case .instantly: "bolt.fill"
        case .tenToFifteenMinutes: "timer"
        case .thirtyMinutesOrMore: "hourglass"
        }
    }

    var tint: Color {
        switch self {
        case .instantly: KoalaTheme.teal
        case .tenToFifteenMinutes: KoalaTheme.amber
        case .thirtyMinutesOrMore: KoalaTheme.iris
        }
    }
}

struct SleepProfile: Codable, Equatable {
    var morningPersonIdentity: MorningPersonIdentity?
    var ageRange: OnboardingAgeRange?
    var gender: OnboardingGender?
    var alarmFirstThought: AlarmFirstThought?
    var wakeFeeling: MorningWakeFeeling?
    var wakeLatency: MorningWakeLatency?
    var usualWakeTimeMinutesSinceMidnight: Int?
    var primaryGoal: SleepHelpGoal?
    var blockers: [SleepBlocker] = []
    /// Stored on-device only. Analytics receives the source category, never this detail.
    var attributionSource: OnboardingAttributionSource?
    var attributionOtherDetail: String?

    init(
        morningPersonIdentity: MorningPersonIdentity? = nil,
        ageRange: OnboardingAgeRange? = nil,
        gender: OnboardingGender? = nil,
        alarmFirstThought: AlarmFirstThought? = nil,
        wakeFeeling: MorningWakeFeeling? = nil,
        wakeLatency: MorningWakeLatency? = nil,
        usualWakeTimeMinutesSinceMidnight: Int? = nil,
        primaryGoal: SleepHelpGoal? = nil,
        blockers: [SleepBlocker] = [],
        attributionSource: OnboardingAttributionSource? = nil,
        attributionOtherDetail: String? = nil
    ) {
        self.morningPersonIdentity = morningPersonIdentity
        self.ageRange = ageRange
        self.gender = gender
        self.alarmFirstThought = alarmFirstThought
        self.wakeFeeling = wakeFeeling
        self.wakeLatency = wakeLatency
        self.usualWakeTimeMinutesSinceMidnight = Self.normalizedMinutesSinceMidnight(
            usualWakeTimeMinutesSinceMidnight
        )
        self.primaryGoal = primaryGoal
        self.blockers = Self.sortedBlockers(blockers)
        self.attributionSource = attributionSource
        self.attributionOtherDetail = Self.normalizedOtherDetail(attributionOtherDetail, source: attributionSource)
    }

    var primaryBlocker: SleepBlocker? {
        Self.sortedBlockers(blockers).first
    }

    var recommendedHabitTitle: String? {
        guard let blocker = primaryBlocker else { return nil }
        return blocker.recommendedHabitTitle
    }

    private enum CodingKeys: String, CodingKey {
        case morningPersonIdentity
        case ageRange
        case gender
        case alarmFirstThought
        case wakeFeeling
        case wakeLatency
        case usualWakeTimeMinutesSinceMidnight
        case primaryGoal
        case blockers
        case attributionSource
        case attributionOtherDetail
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        morningPersonIdentity = try container.decodeIfPresent(MorningPersonIdentity.self, forKey: .morningPersonIdentity)
        ageRange = try container.decodeIfPresent(OnboardingAgeRange.self, forKey: .ageRange)
        gender = try container.decodeIfPresent(OnboardingGender.self, forKey: .gender)
        alarmFirstThought = try container.decodeIfPresent(AlarmFirstThought.self, forKey: .alarmFirstThought)
        wakeFeeling = try container.decodeIfPresent(MorningWakeFeeling.self, forKey: .wakeFeeling)
        wakeLatency = try container.decodeIfPresent(MorningWakeLatency.self, forKey: .wakeLatency)
        usualWakeTimeMinutesSinceMidnight = Self.normalizedMinutesSinceMidnight(
            try container.decodeIfPresent(Int.self, forKey: .usualWakeTimeMinutesSinceMidnight)
        )
        primaryGoal = try container.decodeIfPresent(SleepHelpGoal.self, forKey: .primaryGoal)
        blockers = Self.sortedBlockers(
            try container.decodeIfPresent([SleepBlocker].self, forKey: .blockers) ?? []
        )
        attributionSource = try container.decodeIfPresent(OnboardingAttributionSource.self, forKey: .attributionSource)
        attributionOtherDetail = Self.normalizedOtherDetail(
            try container.decodeIfPresent(String.self, forKey: .attributionOtherDetail),
            source: attributionSource
        )
    }

    private static func normalizedMinutesSinceMidnight(_ minutes: Int?) -> Int? {
        guard let minutes else { return nil }
        return min(max(minutes, 0), (24 * 60) - 1)
    }

    private static func sortedBlockers(_ blockers: [SleepBlocker]) -> [SleepBlocker] {
        Array(Set(blockers)).sorted {
            if $0.recommendationPriority == $1.recommendationPriority {
                return $0.rawValue < $1.rawValue
            }
            return $0.recommendationPriority < $1.recommendationPriority
        }
    }

    private static func normalizedOtherDetail(_ detail: String?, source: OnboardingAttributionSource?) -> String? {
        guard source == .other else { return nil }
        let trimmed = detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : String(trimmed.prefix(120))
    }
}

struct WakeTimeGain: Equatable {
    let dailyMinutes: Int

    init(usualWakeTimeMinutes: Int, targetWakeTimeMinutes: Int) {
        let usual = min(max(usualWakeTimeMinutes, 0), (24 * 60) - 1)
        let target = min(max(targetWakeTimeMinutes, 0), (24 * 60) - 1)
        let earlierShift = (usual - target + (24 * 60)) % (24 * 60)
        dailyMinutes = earlierShift <= (12 * 60) ? earlierShift : 0
    }

    func weeklyMinutes(activeDays: Int) -> Int {
        dailyMinutes * min(max(activeDays, 0), 7)
    }
}

struct ActiveSleepSession: Codable, Equatable {
    var startDate: Date
}

struct Soundscape: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    let minutes: Int
}

struct SleepInsights: Equatable {
    let averageHours: Double
    let averageQuality: Double
    let consistencyMinutes: Int
    let bestFactor: SleepFactor?
    let completedHabitsToday: Int
    let totalHabits: Int

    var averageDurationLabel: String {
        TimeInterval(averageHours * 3_600).koalaDurationLabel
    }

    var consistencyLabel: String {
        if consistencyMinutes == 0 {
            return "No drift"
        }
        return "\(consistencyMinutes)m drift"
    }
}

enum KoalaSeedData {
    static var habits: [RoutineHabit] {
        [
            RoutineHabit(
                title: "Same wake time",
                detail: "Keep the alarm within a 30 minute window.",
                symbol: "alarm.fill",
                tintName: "sky",
                streak: 0,
                checkIns: []
            ),
            RoutineHabit(
                title: "Screen-free wind-down",
                detail: "Put bright screens away before bed.",
                symbol: "moon.zzz.fill",
                tintName: "lavender",
                streak: 0,
                checkIns: []
            ),
            RoutineHabit(
                title: "Morning light",
                detail: "Get outside or near a bright window.",
                symbol: "sun.max.fill",
                tintName: "amber",
                streak: 0,
                checkIns: []
            ),
            RoutineHabit(
                title: "No late caffeine",
                detail: "Stop caffeine after lunch.",
                symbol: "cup.and.saucer.fill",
                tintName: "moss",
                streak: 0,
                checkIns: []
            )
        ]
    }

    static let noSoundscapeID = "none"
    static let noSoundscape = Soundscape(
        id: noSoundscapeID,
        title: "No sound",
        detail: "Track silently without a sleep aid.",
        symbol: "speaker.slash.fill",
        tint: KoalaTheme.mutedText,
        minutes: 0
    )

    static let soundscapes = [
        Soundscape(id: "rain", title: "Rain on Leaves", detail: "Soft, steady rain for a quiet room.", symbol: "cloud.rain.fill", tint: KoalaTheme.sky, minutes: 45),
        Soundscape(id: "brown-noise", title: "Warm Brown Noise", detail: "Low, even masking for busy streets.", symbol: "waveform", tint: KoalaTheme.amber, minutes: 60),
        Soundscape(id: "ocean", title: "Slow Ocean", detail: "Long waves with a gentle fade.", symbol: "water.waves", tint: KoalaTheme.teal, minutes: 50),
        Soundscape(id: "forest", title: "Night Forest", detail: "Soft air, distant leaves, no sharp loops.", symbol: "leaf.fill", tint: KoalaTheme.moss, minutes: 40),
        noSoundscape
    ]

    static let freeSoundscapeID = "rain"
}

extension TimeInterval {
    var koalaDurationLabel: String {
        let totalMinutes = Int((self / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 {
            return "\(minutes)m"
        }
        if minutes == 0 {
            return "\(hours)h"
        }
        return "\(hours)h \(minutes)m"
    }
}
