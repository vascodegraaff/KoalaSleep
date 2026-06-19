import Foundation
import SwiftUI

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
        case .koalaAudioEstimate: "Estimated from the sleep window plus local microphone feature metrics. Raw audio is not saved, and stage labels are not clinical measurements."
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
    case restlessMovement
    case likelyAwake
    case poorSignal

    var id: String { rawValue }

    var label: String {
        switch self {
        case .quiet: "Quiet"
        case .steadyNoise: "Steady noise"
        case .soundSpike: "Sound spike"
        case .restlessMovement: "Restless"
        case .likelyAwake: "Likely awake"
        case .poorSignal: "Poor signal"
        }
    }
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

    func probability(for phase: SleepPhaseKind) -> Double {
        switch phase {
        case .awake: wake
        case .core: core
        case .deep: deep
        case .rem: rem
        }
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
        audioSamples: [SleepAudioSample] = []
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
    }

    var duration: TimeInterval {
        max(0, wakeTime.timeIntervalSince(bedtime))
    }

    var hours: Double {
        duration / 3_600
    }

    var sleepWindow: String {
        "\(bedtime.formatted(date: .omitted, time: .shortened)) - \(wakeTime.formatted(date: .omitted, time: .shortened))"
    }

    var phaseSummary: SleepPhaseSummary {
        SleepPhaseSummary(segments: phaseSegments)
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

    var phaseSourceDetail: String {
        let sources = Set(phaseSegments.map(\.source))
        if sources == [.koalaAudioEstimate] {
            return SleepPhaseSource.koalaAudioEstimate.detail
        }
        if sources == [.manualEstimate] {
            return SleepPhaseSource.manualEstimate.detail
        }
        if sources == [.sleepWindowEstimate] {
            return SleepPhaseSource.sleepWindowEstimate.detail
        }
        if !phaseSegments.isEmpty {
            return "Estimated from available Koala sleep inputs. These are not clinical sleep-stage measurements."
        }
        return "Save a sleep session or manual log to see an estimated phase breakdown."
    }

    var audioSampleSummary: String {
        if audioSamples.isEmpty {
            return "No microphone samples"
        }
        let eventCount = audioSamples.filter {
            $0.eventKind == .likelyAwake || $0.eventKind == .restlessMovement || $0.eventKind == .soundSpike
        }.count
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

    mutating func toggleToday(calendar: Calendar = .current) {
        let today = Date()
        if let existing = checkIns.firstIndex(where: { calendar.isDate($0, inSameDayAs: today) }) {
            checkIns.remove(at: existing)
            streak = max(0, streak - 1)
        } else {
            checkIns.append(today)
            streak += 1
        }
    }
}

struct AlarmSettings: Codable, Equatable {
    var isEnabled = true
    var wakeHour = 7
    var wakeMinute = 15
    var smartWindowMinutes = 25
    var soundName = "Soft chimes"
    var mascotName = "Kobi"
    var sleepGoalHours = 8.0

    enum CodingKeys: String, CodingKey {
        case isEnabled
        case wakeHour
        case wakeMinute
        case smartWindowMinutes
        case soundName
        case mascotName
        case sleepGoalHours
    }

    init(
        isEnabled: Bool = true,
        wakeHour: Int = 7,
        wakeMinute: Int = 15,
        smartWindowMinutes: Int = 25,
        soundName: String = "Soft chimes",
        mascotName: String = "Kobi",
        sleepGoalHours: Double = 8.0
    ) {
        self.isEnabled = isEnabled
        self.wakeHour = wakeHour
        self.wakeMinute = wakeMinute
        self.smartWindowMinutes = smartWindowMinutes
        self.soundName = soundName
        self.mascotName = mascotName
        self.sleepGoalHours = sleepGoalHours
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        wakeHour = try container.decodeIfPresent(Int.self, forKey: .wakeHour) ?? 7
        wakeMinute = try container.decodeIfPresent(Int.self, forKey: .wakeMinute) ?? 15
        smartWindowMinutes = try container.decodeIfPresent(Int.self, forKey: .smartWindowMinutes) ?? 25
        soundName = try container.decodeIfPresent(String.self, forKey: .soundName) ?? "Soft chimes"
        mascotName = try container.decodeIfPresent(String.self, forKey: .mascotName) ?? "Kobi"
        sleepGoalHours = try container.decodeIfPresent(Double.self, forKey: .sleepGoalHours) ?? 8.0
    }

    var wakeDate: Date {
        Calendar.current.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: Date()) ?? Date()
    }

    var formattedWakeTime: String {
        wakeDate.formatted(date: .omitted, time: .shortened)
    }

    /// Target bedtime derived from the wake target minus the sleep goal, so editing
    /// either wake time or goal moves the next bedtime shown on the Home screen.
    var nextBedtimeDate: Date {
        wakeDate.addingTimeInterval(-sleepGoalHours * 3_600)
    }

    var formattedNextBedtime: String {
        nextBedtimeDate.formatted(date: .omitted, time: .shortened)
    }

    mutating func setWakeTime(from date: Date, calendar: Calendar = .current) {
        wakeHour = calendar.component(.hour, from: date)
        wakeMinute = calendar.component(.minute, from: date)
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
    static var nights: [SleepNight] {
        let calendar = Calendar.current
        return (0..<9).compactMap { offset in
            guard
                let day = calendar.date(byAdding: .day, value: -offset, to: Date())
            else {
                return nil
            }

            let bedReferenceDay = bedtimeHours[offset] >= 18 ? calendar.date(byAdding: .day, value: -1, to: day) ?? day : day
            guard
                let bedtime = calendar.date(bySettingHour: bedtimeHours[offset], minute: bedtimeMinutes[offset], second: 0, of: bedReferenceDay),
                let wake = calendar.date(bySettingHour: wakeHours[offset], minute: wakeMinutes[offset], second: 0, of: day)
            else {
                return nil
            }

            return SleepNight(
                date: day,
                bedtime: bedtime,
                wakeTime: wake,
                quality: quality[offset],
                disturbances: disturbances[offset],
                factors: factorSets[offset],
                note: notes[offset],
                source: offset % 3 == 0 ? .phone : .manual
            )
        }
        .sorted { $0.date < $1.date }
    }

    static var habits: [RoutineHabit] {
        [
            RoutineHabit(
                title: "Same wake time",
                detail: "Keep the alarm within a 30 minute window.",
                symbol: "alarm.fill",
                tintName: "sky",
                streak: 5,
                checkIns: recentCheckIns(count: 5)
            ),
            RoutineHabit(
                title: "Screen-free wind-down",
                detail: "Put bright screens away before bed.",
                symbol: "moon.zzz.fill",
                tintName: "lavender",
                streak: 3,
                checkIns: recentCheckIns(count: 3)
            ),
            RoutineHabit(
                title: "Morning light",
                detail: "Get outside or near a bright window.",
                symbol: "sun.max.fill",
                tintName: "amber",
                streak: 6,
                checkIns: recentCheckIns(count: 6)
            ),
            RoutineHabit(
                title: "No late caffeine",
                detail: "Stop caffeine after lunch.",
                symbol: "cup.and.saucer.fill",
                tintName: "moss",
                streak: 4,
                checkIns: recentCheckIns(count: 4)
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
    static let freeSoundscapeIDs: Set<String> = [freeSoundscapeID, noSoundscapeID]

    private static let bedtimeHours = [23, 22, 23, 0, 22, 23, 23, 22, 0]
    private static let bedtimeMinutes = [18, 54, 36, 10, 48, 5, 42, 50, 4]
    private static let wakeHours = [7, 6, 7, 7, 6, 7, 8, 6, 7]
    private static let wakeMinutes = [12, 58, 26, 40, 52, 30, 2, 45, 38]
    private static let quality = [84, 78, 72, 66, 88, 74, 69, 82, 63]
    private static let disturbances = [1, 2, 3, 4, 0, 2, 3, 1, 5]
    private static let factorSets: [[SleepFactor]] = [
        [.sunlight, .exercise],
        [.screenTime],
        [.stress, .caffeine],
        [.lateMeal, .screenTime],
        [.sunlight],
        [.travel],
        [.stress],
        [.exercise, .sunlight],
        [.lateMeal, .alcohol]
    ]
    private static let notes = [
        "Calm wind-down and an easy wake.",
        "A little restless after late messages.",
        "Busy day, took longer to settle.",
        "Late dinner pushed bedtime back.",
        "Best night this week.",
        "Travel day, still kept the wake target.",
        "Woke up once around 4 AM.",
        "Good morning light helped.",
        "Felt heavy after dinner."
    ]

    /// Notes carried by the demo/seed nights. Used by a one-time migration to purge
    /// leftover demo data from installs created before demo data was removed, without
    /// touching real tracked nights (which use "Tracked …" notes or the user's own text).
    static let demoNoteSet = Set(notes)

    private static func recentCheckIns(count: Int) -> [Date] {
        let calendar = Calendar.current
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: -$0, to: Date()) }
    }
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
