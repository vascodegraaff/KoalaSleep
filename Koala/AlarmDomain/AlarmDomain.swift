import Foundation

// MARK: - Stable identifiers

struct AlarmID: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: UUID

    init() {
        rawValue = UUID()
    }

    init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    init(_ rawValue: UUID) {
        self.rawValue = rawValue
    }
}

struct WakeRunID: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: UUID

    init() {
        rawValue = UUID()
    }

    init(rawValue: UUID) {
        self.rawValue = rawValue
    }

    init(_ rawValue: UUID) {
        self.rawValue = rawValue
    }
}

struct AlarmSoundID: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}

// MARK: - Alarm schedule

enum AlarmDomainError: Error, Hashable, Codable, Sendable {
    case invalidHour(Int)
    case invalidMinute(Int)
    case emptyRepeatingWeekdays
    case emptyObjectHuntPool
    case targetOutsideObjectHuntPool(ObjectHuntTarget)
    case emptyWakeMissionSelection
    case wakeMissionPoolRequiresMultipleMissions
    case duplicateWakeMission(String)
    case nestedWakeMissionPool
    case duplicateAlarmID(AlarmID)
    case alarmNotFound(AlarmID)
    case alarmIsDisabled(AlarmID)
    case duplicateWakeRunID(WakeRunID)
    case wakeRunNotFound(WakeRunID)
    case invalidWakeRunTransition(from: WakeRunState, to: WakeRunState)
    case unsupportedSchemaVersion(Int)
}

struct AlarmLocalTime: Hashable, Codable, Sendable {
    let hour: Int
    let minute: Int

    init(hour: Int, minute: Int) throws {
        guard (0...23).contains(hour) else {
            throw AlarmDomainError.invalidHour(hour)
        }
        guard (0...59).contains(minute) else {
            throw AlarmDomainError.invalidMinute(minute)
        }

        self.hour = hour
        self.minute = minute
    }

    private enum CodingKeys: String, CodingKey {
        case hour
        case minute
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let hour = try container.decode(Int.self, forKey: .hour)
        let minute = try container.decode(Int.self, forKey: .minute)

        do {
            try self.init(hour: hour, minute: minute)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Alarm time must contain an hour from 0 through 23 and a minute from 0 through 59.",
                    underlyingError: error
                )
            )
        }
    }
}

enum AlarmWeekday: Int, CaseIterable, Codable, Hashable, Sendable {
    // The raw values intentionally match Calendar.Component.weekday.
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
}

struct OneTimeAlarmSchedule: Hashable, Codable, Sendable {
    let fireDate: Date

    init(fireDate: Date) {
        self.fireDate = fireDate
    }
}

struct RepeatingAlarmSchedule: Hashable, Codable, Sendable {
    let time: AlarmLocalTime
    let weekdays: Set<AlarmWeekday>

    init(time: AlarmLocalTime, weekdays: Set<AlarmWeekday>) throws {
        guard !weekdays.isEmpty else {
            throw AlarmDomainError.emptyRepeatingWeekdays
        }

        self.time = time
        self.weekdays = weekdays
    }

    private enum CodingKeys: String, CodingKey {
        case time
        case weekdays
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let time = try container.decode(AlarmLocalTime.self, forKey: .time)
        let weekdays = try container.decode(Set<AlarmWeekday>.self, forKey: .weekdays)

        do {
            try self.init(time: time, weekdays: weekdays)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "A repeating alarm must include at least one weekday.",
                    underlyingError: error
                )
            )
        }
    }
}

enum AlarmSchedule: Hashable, Codable, Sendable {
    case oneTime(OneTimeAlarmSchedule)
    case repeating(RepeatingAlarmSchedule)
}

// MARK: - Independent sound and mission choices

struct AlarmSoundSelection: Identifiable, Hashable, Codable, Sendable {
    var id: AlarmSoundID { soundID }

    let soundID: AlarmSoundID

    init(soundID: AlarmSoundID) {
        self.soundID = soundID
    }
}

enum ObjectHuntTarget: String, CaseIterable, Codable, Hashable, Sendable {
    case toothbrush
    case runningFaucet = "running_faucet"
    case shoes
    case fridge
    case keys
    case mug
    case mirror
    case waterBottle = "water_bottle"
    case dustpan
    case toilet
    case book
    case lamp
    case tvRemote = "tv_remote"
    case frontDoor = "front_door"
    case stove
    case lotionBottle = "lotion_bottle"
    case soap
    case plant
    case plate
    case towel
    case backpack
    case headphones
    case shower
    case tape
    case madeBed = "made_bed"

    /// Targets eligible for the random Object Hunt quest. `madeBed` uses the
    /// same camera verifier but is intentionally offered as its own quest.
    static let objectHuntCases = allCases.filter { $0 != .madeBed }
}

struct ObjectHuntConfiguration: Hashable, Codable, Sendable {
    let targetPool: Set<ObjectHuntTarget>

    static let allV1Targets = ObjectHuntConfiguration(
        validatedTargetPool: Set(ObjectHuntTarget.objectHuntCases)
    )

    init(targetPool: Set<ObjectHuntTarget>) throws {
        guard !targetPool.isEmpty else {
            throw AlarmDomainError.emptyObjectHuntPool
        }

        self.targetPool = targetPool
    }

    private init(validatedTargetPool: Set<ObjectHuntTarget>) {
        targetPool = validatedTargetPool
    }

    func randomTarget() -> ObjectHuntTarget {
        var generator = SystemRandomNumberGenerator()
        return randomTarget(using: &generator)
    }

    func randomTarget<Generator: RandomNumberGenerator>(
        using generator: inout Generator
    ) -> ObjectHuntTarget {
        randomTarget(avoiding: nil, using: &generator)
    }

    func randomTarget<Generator: RandomNumberGenerator>(
        avoiding previousTarget: ObjectHuntTarget?,
        using generator: inout Generator
    ) -> ObjectHuntTarget {
        var eligibleTargets = targetPool
        if targetPool.count > 1, let previousTarget {
            eligibleTargets.remove(previousTarget)
        }

        let orderedTargets = eligibleTargets.sorted { $0.rawValue < $1.rawValue }
        let index = Int.random(in: orderedTargets.indices, using: &generator)
        return orderedTargets[index]
    }

    private enum CodingKeys: String, CodingKey {
        case targetPool
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let targetPool = try container.decode(Set<ObjectHuntTarget>.self, forKey: .targetPool)

        do {
            try self.init(targetPool: targetPool)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "An Object Hunt quest must include at least one target.",
                    underlyingError: error
                )
            )
        }
    }
}

enum WakeMissionIdentifier: String, Hashable, Codable, Sendable {
    case objectHunt = "object-hunt"
    case makeBed = "make-bed"
    case handstand
}

struct WakeMissionPool: Hashable, Codable, Sendable {
    let missions: [WakeMissionSelection]

    init(missions: [WakeMissionSelection]) throws {
        guard missions.count >= 2 else {
            throw AlarmDomainError.wakeMissionPoolRequiresMultipleMissions
        }
        guard missions.allSatisfy({ !$0.isMissionPool }) else {
            throw AlarmDomainError.nestedWakeMissionPool
        }

        var identifiers = Set<WakeMissionIdentifier>()
        for mission in missions {
            guard let identifier = mission.singleMissionIdentifier else {
                throw AlarmDomainError.nestedWakeMissionPool
            }
            guard identifiers.insert(identifier).inserted else {
                throw AlarmDomainError.duplicateWakeMission(identifier.rawValue)
            }
        }

        self.missions = missions
    }

    private enum CodingKeys: String, CodingKey {
        case missions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let missions = try container.decode(
            [WakeMissionSelection].self,
            forKey: .missions
        )

        do {
            try self.init(missions: missions)
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "A wake mission pool must contain at least two unique, concrete missions.",
                    underlyingError: error
                )
            )
        }
    }
}

enum WakeMissionSelection: Hashable, Codable, Sendable {
    case objectHunt(ObjectHuntConfiguration)
    case makeBed
    case handstand(HandstandMissionConfiguration)
    case pool(WakeMissionPool)

    static func combining(_ missions: [WakeMissionSelection]) throws -> WakeMissionSelection {
        guard let first = missions.first else {
            throw AlarmDomainError.emptyWakeMissionSelection
        }
        if missions.count == 1 {
            return first
        }
        return .pool(try WakeMissionPool(missions: missions))
    }

    var missionIdentifiers: [WakeMissionIdentifier] {
        switch self {
        case .objectHunt:
            [.objectHunt]
        case .makeBed:
            [.makeBed]
        case .handstand:
            [.handstand]
        case let .pool(pool):
            pool.missions.compactMap(\.singleMissionIdentifier)
        }
    }

    fileprivate func makeOccurrence<Generator: RandomNumberGenerator>(
        avoiding previousMission: WakeMissionIdentifier?,
        avoiding previousTarget: ObjectHuntTarget?,
        using generator: inout Generator
    ) -> WakeMissionOccurrence {
        switch self {
        case let .objectHunt(configuration):
            return .objectHunt(
                ObjectHuntOccurrence(
                    validatedConfiguration: configuration,
                    selectedTarget: configuration.randomTarget(
                        avoiding: previousTarget,
                        using: &generator
                    )
                )
            )
        case .makeBed:
            return .makeBed
        case let .handstand(configuration):
            return .handstand(configuration)
        case let .pool(pool):
            let alternatives = pool.missions.filter {
                $0.singleMissionIdentifier != previousMission
            }
            let candidates = alternatives.isEmpty ? pool.missions : alternatives
            let selected = candidates[
                Int.random(in: candidates.indices, using: &generator)
            ]
            return selected.makeOccurrence(
                avoiding: previousMission,
                avoiding: previousMission == .objectHunt ? previousTarget : nil,
                using: &generator
            )
        }
    }

    fileprivate var singleMissionIdentifier: WakeMissionIdentifier? {
        switch self {
        case .objectHunt:
            .objectHunt
        case .makeBed:
            .makeBed
        case .handstand:
            .handstand
        case .pool:
            nil
        }
    }

    fileprivate var isMissionPool: Bool {
        if case .pool = self {
            return true
        }
        return false
    }
}

struct ObjectHuntOccurrence: Hashable, Codable, Sendable {
    let configuration: ObjectHuntConfiguration
    let selectedTarget: ObjectHuntTarget

    init(
        configuration: ObjectHuntConfiguration,
        selectedTarget: ObjectHuntTarget
    ) throws {
        guard configuration.targetPool.contains(selectedTarget) else {
            throw AlarmDomainError.targetOutsideObjectHuntPool(selectedTarget)
        }

        self.configuration = configuration
        self.selectedTarget = selectedTarget
    }

    fileprivate init(
        validatedConfiguration configuration: ObjectHuntConfiguration,
        selectedTarget: ObjectHuntTarget
    ) {
        self.configuration = configuration
        self.selectedTarget = selectedTarget
    }

    private enum CodingKeys: String, CodingKey {
        case configuration
        case selectedTarget
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let configuration = try container.decode(
            ObjectHuntConfiguration.self,
            forKey: .configuration
        )
        let selectedTarget = try container.decode(
            ObjectHuntTarget.self,
            forKey: .selectedTarget
        )

        do {
            try self.init(
                configuration: configuration,
                selectedTarget: selectedTarget
            )
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "The Object Hunt target must belong to its configured pool.",
                    underlyingError: error
                )
            )
        }
    }
}

enum WakeMissionOccurrence: Hashable, Codable, Sendable {
    case objectHunt(ObjectHuntOccurrence)
    case makeBed
    case handstand(HandstandMissionConfiguration)
}

enum WakeCheckDelay: Int, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case fiveMinutes = 5
    case tenMinutes = 10
    case fifteenMinutes = 15

    var id: Int { rawValue }

    var duration: TimeInterval {
        TimeInterval(rawValue * 60)
    }

    var title: String {
        "\(rawValue) min"
    }

    var alarmEditorSummary: String {
        "\(rawValue) min after quest"
    }
}

// MARK: - Alarm definition

struct WakeAlarm: Identifiable, Hashable, Codable, Sendable {
    let id: AlarmID
    var label: String
    var isEnabled: Bool
    var schedule: AlarmSchedule
    var sound: AlarmSoundSelection
    var wakeMission: WakeMissionSelection
    var wakeCheckDelay: WakeCheckDelay?
    var isSnoozeEnabled: Bool
    var isSleepTrackingEnabled: Bool

    init(
        id: AlarmID = AlarmID(),
        label: String,
        isEnabled: Bool = true,
        schedule: AlarmSchedule,
        sound: AlarmSoundSelection,
        wakeMission: WakeMissionSelection,
        wakeCheckDelay: WakeCheckDelay? = nil,
        isSnoozeEnabled: Bool = true,
        isSleepTrackingEnabled: Bool = false
    ) {
        self.id = id
        self.label = label
        self.isEnabled = isEnabled
        self.schedule = schedule
        self.sound = sound
        self.wakeMission = wakeMission
        self.wakeCheckDelay = wakeCheckDelay
        self.isSnoozeEnabled = isSnoozeEnabled
        self.isSleepTrackingEnabled = isSleepTrackingEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case label
        case isEnabled
        case schedule
        case sound
        case wakeMission
        case wakeCheckDelay
        case isSnoozeEnabled
        case isSleepTrackingEnabled
    }

    /// Alarm-domain v1 originally relied on synthesized decoding. Keep additive alarm
    /// configuration changes tolerant so a saved alarm is not discarded merely because
    /// it predates mission selection or the optional post-wake tracking behavior.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(AlarmID.self, forKey: .id)
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? "Wake up"
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        schedule = try container.decode(AlarmSchedule.self, forKey: .schedule)
        sound = try container.decode(AlarmSoundSelection.self, forKey: .sound)
        wakeMission = try container.decodeIfPresent(
            WakeMissionSelection.self,
            forKey: .wakeMission
        ) ?? .objectHunt(.allV1Targets)
        wakeCheckDelay = try container.decodeIfPresent(
            WakeCheckDelay.self,
            forKey: .wakeCheckDelay
        )
        isSnoozeEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .isSnoozeEnabled
        ) ?? true
        isSleepTrackingEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .isSleepTrackingEnabled
        ) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(label, forKey: .label)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(schedule, forKey: .schedule)
        try container.encode(sound, forKey: .sound)
        try container.encode(wakeMission, forKey: .wakeMission)
        try container.encodeIfPresent(wakeCheckDelay, forKey: .wakeCheckDelay)
        try container.encode(isSnoozeEnabled, forKey: .isSnoozeEnabled)
        try container.encode(isSleepTrackingEnabled, forKey: .isSleepTrackingEnabled)
    }
}

// MARK: - Persisted wake-run state machine

enum WakeRunState: String, CaseIterable, Codable, Hashable, Sendable {
    case scheduled
    case ringing
    case mission
    case complete
    case emergency

    var isTerminal: Bool {
        self == .complete || self == .emergency
    }
}

enum WakeRunTransitionOutcome: String, Codable, Hashable, Sendable {
    case transitioned
    case alreadyInState
}

enum WakeQuestVerificationOutcome: String, Codable, Hashable, Sendable {
    case verifiedOnline
    case bypassedUnavailable
    case manualAttestation

    var awardsQuestXP: Bool {
        self == .verifiedOnline
    }
}

struct WakeRun: Identifiable, Hashable, Codable, Sendable {
    let id: WakeRunID
    let alarmID: AlarmID
    let scheduledFor: Date
    let sound: AlarmSoundSelection
    let wakeMission: WakeMissionOccurrence
    let wakeCheckDelay: WakeCheckDelay?
    let isSleepTrackingEnabled: Bool
    let createdAt: Date

    private(set) var state: WakeRunState
    private(set) var stateChangedAt: Date
    private(set) var ringingStartedAt: Date?
    private(set) var missionStartedAt: Date?
    private(set) var finishedAt: Date?
    /// Nil is retained for runs created by older builds and is treated as a normally
    /// verified completion so existing earned XP is never removed during migration.
    private(set) var questVerificationOutcome: WakeQuestVerificationOutcome?

    var awardsQuestXP: Bool {
        guard state == .complete else { return false }
        return questVerificationOutcome?.awardsQuestXP ?? true
    }

    fileprivate init<Generator: RandomNumberGenerator>(
        id: WakeRunID,
        alarm: WakeAlarm,
        scheduledFor: Date,
        createdAt: Date,
        previousMission: WakeMissionIdentifier?,
        previousObjectHuntTarget: ObjectHuntTarget?,
        using generator: inout Generator
    ) {
        self.id = id
        alarmID = alarm.id
        self.scheduledFor = scheduledFor
        sound = alarm.sound
        wakeMission = alarm.wakeMission.makeOccurrence(
            avoiding: previousMission,
            avoiding: previousObjectHuntTarget,
            using: &generator
        )
        wakeCheckDelay = alarm.wakeCheckDelay
        isSleepTrackingEnabled = alarm.isSleepTrackingEnabled
        self.createdAt = createdAt
        state = .scheduled
        stateChangedAt = createdAt
        ringingStartedAt = nil
        missionStartedAt = nil
        finishedAt = nil
        questVerificationOutcome = nil
    }

    @discardableResult
    mutating func transition(
        to nextState: WakeRunState,
        at date: Date
    ) throws -> WakeRunTransitionOutcome {
        guard nextState != state else {
            return .alreadyInState
        }

        guard Self.canTransition(from: state, to: nextState) else {
            throw AlarmDomainError.invalidWakeRunTransition(
                from: state,
                to: nextState
            )
        }

        state = nextState
        stateChangedAt = date

        switch nextState {
        case .ringing:
            ringingStartedAt = date
        case .mission:
            missionStartedAt = date
        case .complete, .emergency:
            finishedAt = date
        case .scheduled:
            break
        }

        return .transitioned
    }

    @discardableResult
    mutating func completeQuest(
        verificationOutcome: WakeQuestVerificationOutcome,
        at date: Date
    ) throws -> WakeRunTransitionOutcome {
        guard state != .complete else {
            // Completion callbacks are idempotent. Never let a later duplicate rewrite
            // the persisted XP eligibility decision from the original photo attempt.
            return .alreadyInState
        }
        let outcome = try transition(to: .complete, at: date)
        questVerificationOutcome = verificationOutcome
        return outcome
    }

    private static func canTransition(
        from currentState: WakeRunState,
        to nextState: WakeRunState
    ) -> Bool {
        switch (currentState, nextState) {
        case (.scheduled, .ringing),
             (.scheduled, .emergency),
             (.ringing, .mission),
             (.ringing, .emergency),
             (.mission, .complete),
             (.mission, .emergency):
            true
        default:
            false
        }
    }
}

// MARK: - Persistent aggregate

struct AlarmDomainState: Hashable, Codable, Sendable {
    static let currentSchemaVersion = 1

    private(set) var schemaVersion: Int
    private(set) var alarms: [WakeAlarm]
    private(set) var wakeRuns: [WakeRun]

    var pendingWakeRuns: [WakeRun] {
        wakeRuns.filter { !$0.state.isTerminal }
    }

    init() {
        schemaVersion = Self.currentSchemaVersion
        alarms = []
        wakeRuns = []
    }

    init(alarms: [WakeAlarm], wakeRuns: [WakeRun] = []) throws {
        try Self.validateUniqueIDs(alarms: alarms, wakeRuns: wakeRuns)
        schemaVersion = Self.currentSchemaVersion
        self.alarms = alarms
        self.wakeRuns = wakeRuns
    }

    func alarm(withID id: AlarmID) -> WakeAlarm? {
        alarms.first { $0.id == id }
    }

    func wakeRun(withID id: WakeRunID) -> WakeRun? {
        wakeRuns.first { $0.id == id }
    }

    mutating func addAlarm(_ alarm: WakeAlarm) throws {
        guard self.alarm(withID: alarm.id) == nil else {
            throw AlarmDomainError.duplicateAlarmID(alarm.id)
        }

        alarms.append(alarm)
    }

    mutating func updateAlarm(_ alarm: WakeAlarm) throws {
        guard let index = alarms.firstIndex(where: { $0.id == alarm.id }) else {
            throw AlarmDomainError.alarmNotFound(alarm.id)
        }

        alarms[index] = alarm
    }

    @discardableResult
    mutating func removeAlarm(withID id: AlarmID) -> WakeAlarm? {
        guard let index = alarms.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        return alarms.remove(at: index)
    }

    @discardableResult
    mutating func scheduleWakeRun(
        for alarmID: AlarmID,
        id wakeRunID: WakeRunID = WakeRunID(),
        scheduledFor: Date,
        createdAt: Date
    ) throws -> WakeRun {
        var generator = SystemRandomNumberGenerator()
        return try scheduleWakeRun(
            for: alarmID,
            id: wakeRunID,
            scheduledFor: scheduledFor,
            createdAt: createdAt,
            using: &generator
        )
    }

    @discardableResult
    mutating func scheduleWakeRun<Generator: RandomNumberGenerator>(
        for alarmID: AlarmID,
        id wakeRunID: WakeRunID = WakeRunID(),
        scheduledFor: Date,
        createdAt: Date,
        using generator: inout Generator
    ) throws -> WakeRun {
        guard let alarm = alarm(withID: alarmID) else {
            throw AlarmDomainError.alarmNotFound(alarmID)
        }
        guard alarm.isEnabled else {
            throw AlarmDomainError.alarmIsDisabled(alarmID)
        }
        guard wakeRun(withID: wakeRunID) == nil else {
            throw AlarmDomainError.duplicateWakeRunID(wakeRunID)
        }

        let previousObjectHuntTarget = wakeRuns
            .last { $0.alarmID == alarmID }?
            .objectHuntTarget
        let previousMission = wakeRuns
            .last { $0.alarmID == alarmID }?
            .missionIdentifier

        let wakeRun = WakeRun(
            id: wakeRunID,
            alarm: alarm,
            scheduledFor: scheduledFor,
            createdAt: createdAt,
            previousMission: previousMission,
            previousObjectHuntTarget: previousObjectHuntTarget,
            using: &generator
        )
        wakeRuns.append(wakeRun)
        return wakeRun
    }

    @discardableResult
    mutating func transitionWakeRun(
        withID id: WakeRunID,
        to nextState: WakeRunState,
        at date: Date
    ) throws -> WakeRunTransitionOutcome {
        guard let index = wakeRuns.firstIndex(where: { $0.id == id }) else {
            throw AlarmDomainError.wakeRunNotFound(id)
        }

        return try wakeRuns[index].transition(to: nextState, at: date)
    }

    @discardableResult
    mutating func completeWakeRun(
        withID id: WakeRunID,
        verificationOutcome: WakeQuestVerificationOutcome,
        at date: Date
    ) throws -> WakeRunTransitionOutcome {
        guard let index = wakeRuns.firstIndex(where: { $0.id == id }) else {
            throw AlarmDomainError.wakeRunNotFound(id)
        }

        return try wakeRuns[index].completeQuest(
            verificationOutcome: verificationOutcome,
            at: date
        )
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case alarms
        case wakeRuns
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        guard schemaVersion == Self.currentSchemaVersion else {
            throw AlarmDomainError.unsupportedSchemaVersion(schemaVersion)
        }

        let alarms = try container.decode([WakeAlarm].self, forKey: .alarms)
        let wakeRuns = try container.decode([WakeRun].self, forKey: .wakeRuns)
        try Self.validateUniqueIDs(alarms: alarms, wakeRuns: wakeRuns)

        self.schemaVersion = schemaVersion
        self.alarms = alarms
        self.wakeRuns = wakeRuns
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(alarms, forKey: .alarms)
        try container.encode(wakeRuns, forKey: .wakeRuns)
    }

    private static func validateUniqueIDs(
        alarms: [WakeAlarm],
        wakeRuns: [WakeRun]
    ) throws {
        var alarmIDs = Set<AlarmID>()
        for alarm in alarms where !alarmIDs.insert(alarm.id).inserted {
            throw AlarmDomainError.duplicateAlarmID(alarm.id)
        }

        var wakeRunIDs = Set<WakeRunID>()
        for wakeRun in wakeRuns where !wakeRunIDs.insert(wakeRun.id).inserted {
            throw AlarmDomainError.duplicateWakeRunID(wakeRun.id)
        }
    }
}

private extension WakeRun {
    var missionIdentifier: WakeMissionIdentifier {
        switch wakeMission {
        case .objectHunt:
            .objectHunt
        case .makeBed:
            .makeBed
        case .handstand:
            .handstand
        }
    }

    var objectHuntTarget: ObjectHuntTarget? {
        switch wakeMission {
        case let .objectHunt(occurrence):
            occurrence.selectedTarget
        case .makeBed, .handstand:
            nil
        }
    }
}
