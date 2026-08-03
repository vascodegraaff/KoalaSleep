import Foundation

enum WakeAlarmAuthorizationStatus: String, Codable, Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
}

enum WakeAlarmWeekday: Int, CaseIterable, Codable, Hashable, Sendable {
    case sunday = 1
    case monday
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday
}

struct WakeAlarmTime: Codable, Equatable, Hashable, Sendable {
    let hour: Int
    let minute: Int

    init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }
}

enum WakeAlarmRecurrence: Codable, Equatable, Hashable, Sendable {
    /// A relative alarm that alerts at the next matching local time, then ends.
    case never

    /// A local-time alarm that repeats on the selected weekdays.
    case weekly([WakeAlarmWeekday])
}

enum WakeAlarmSchedule: Codable, Equatable, Hashable, Sendable {
    /// An absolute, one-time fire date that does not move with timezone changes.
    case fixed(Date)

    /// A time-of-day schedule that follows the device's local timezone.
    case relative(time: WakeAlarmTime, recurrence: WakeAlarmRecurrence)
}

/// The sound choice remains separate from the mission choice throughout the alarm stack.
/// `resourceName` is the filename supplied to AlarmKit. A nil resource uses the system sound.
struct WakeAlarmSoundSelection: Codable, Equatable, Hashable, Sendable {
    let id: String
    let resourceName: String?

    init(id: String, resourceName: String? = nil) {
        self.id = id
        self.resourceName = resourceName
    }

    static let systemDefault = WakeAlarmSoundSelection(id: "system-default")
}

/// An enabled alarm the app wants registered with the system.
/// Disabled alarms should be omitted from `resync(desired:)` or explicitly cancelled.
struct WakeAlarmRequest: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    var label: String
    var schedule: WakeAlarmSchedule
    var missionID: String
    var sound: WakeAlarmSoundSelection
    var isSnoozeEnabled: Bool

    init(
        id: UUID = UUID(),
        label: String = "Time to wake up",
        schedule: WakeAlarmSchedule,
        missionID: String,
        sound: WakeAlarmSoundSelection = .systemDefault,
        isSnoozeEnabled: Bool = true
    ) {
        self.id = id
        self.label = label
        self.schedule = schedule
        self.missionID = missionID
        self.sound = sound
        self.isSnoozeEnabled = isSnoozeEnabled
    }

    func validate(now: Date = Date()) throws {
        guard !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.emptyLabel
        }
        guard !missionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.missingMissionID
        }
        guard !sound.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.missingSoundID
        }

        if let resourceName = sound.resourceName,
           resourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw WakeAlarmServiceError.emptySoundResourceName
        }

        switch schedule {
        case .fixed(let date):
            guard date > now else {
                throw WakeAlarmServiceError.fixedDateIsNotInFuture(date)
            }

        case .relative(let time, let recurrence):
            guard (0...23).contains(time.hour), (0...59).contains(time.minute) else {
                throw WakeAlarmServiceError.invalidTime(hour: time.hour, minute: time.minute)
            }
            if case .weekly(let weekdays) = recurrence, weekdays.isEmpty {
                throw WakeAlarmServiceError.emptyWeeklyRecurrence
            }
        }
    }
}

enum WakeAlarmSnoozePolicy {
    static let duration: TimeInterval = 5 * 60
    static let maximumCount = 3
}

/// A fixed AlarmKit registration created by the background snooze action.
///
/// Koala uses a fresh one-time alarm instead of AlarmKit countdown mode so snooze
/// remains reliable without requiring an otherwise-unused countdown widget target.
/// `snoozesRemaining` is the number of additional snoozes offered when this alarm fires.
struct WakeAlarmSnoozeRequest: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let sourceAlarmID: UUID
    let fireDate: Date
    let label: String
    let missionID: String
    let sound: WakeAlarmSoundSelection
    let snoozesRemaining: Int

    init(
        id: UUID = UUID(),
        sourceAlarmID: UUID,
        fireDate: Date,
        label: String,
        missionID: String,
        sound: WakeAlarmSoundSelection,
        snoozesRemaining: Int
    ) {
        self.id = id
        self.sourceAlarmID = sourceAlarmID
        self.fireDate = fireDate
        self.label = label
        self.missionID = missionID
        self.sound = sound
        self.snoozesRemaining = snoozesRemaining
    }

    func validate(now: Date = Date()) throws {
        guard id != sourceAlarmID else {
            throw WakeAlarmServiceError.snoozeReusesSourceAlarmID
        }
        guard fireDate > now else {
            throw WakeAlarmServiceError.fixedDateIsNotInFuture(fireDate)
        }
        guard !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.emptyLabel
        }
        guard !missionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.missingMissionID
        }
        guard !sound.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.missingSoundID
        }
        guard (0..<WakeAlarmSnoozePolicy.maximumCount).contains(snoozesRemaining) else {
            throw WakeAlarmServiceError.invalidSnoozeCount(snoozesRemaining)
        }
        if let resourceName = sound.resourceName,
           resourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw WakeAlarmServiceError.emptySoundResourceName
        }
    }
}

/// A disposable system-owned alarm that re-engages an unfinished wake quest.
///
/// Unlike a user's recurring alarm, this registration is replaced every time its
/// alert action runs. That produces a durable chain: stopping one guard opens the
/// quest and arms the next guard before the app can be backgrounded or terminated.
struct WakeMissionGuardRequest: Equatable, Hashable, Identifiable, Sendable {
    let id: UUID
    let sourceAlarmID: UUID
    let fireDate: Date
    let missionID: String
    let sound: WakeAlarmSoundSelection

    init(
        id: UUID = UUID(),
        sourceAlarmID: UUID,
        fireDate: Date,
        missionID: String,
        sound: WakeAlarmSoundSelection
    ) {
        self.id = id
        self.sourceAlarmID = sourceAlarmID
        self.fireDate = fireDate
        self.missionID = missionID
        self.sound = sound
    }

    func validate(now: Date = Date()) throws {
        guard id != sourceAlarmID else {
            throw WakeAlarmServiceError.guardReusesSourceAlarmID
        }
        guard fireDate > now else {
            throw WakeAlarmServiceError.fixedDateIsNotInFuture(fireDate)
        }
        guard !missionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.missingMissionID
        }
        guard !sound.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WakeAlarmServiceError.missingSoundID
        }
        if let resourceName = sound.resourceName,
           resourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw WakeAlarmServiceError.emptySoundResourceName
        }
    }
}

enum SystemWakeAlarmState: String, Codable, Equatable, Sendable {
    case scheduled
    case countdown
    case paused
    case alerting
    case unknown
}

struct SystemWakeAlarmSnapshot: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let schedule: WakeAlarmSchedule?
    let state: SystemWakeAlarmState
}

enum WakeAlarmOperation: String, Codable, Equatable, Sendable {
    case authorize
    case list
    case schedule
    case update
    case stop
    case cancel
    case resync
}

enum WakeAlarmServiceError: Error, Equatable, Sendable {
    case authorizationRequired(WakeAlarmAuthorizationStatus)
    case emptyLabel
    case missingMissionID
    case missingSoundID
    case emptySoundResourceName
    case invalidTime(hour: Int, minute: Int)
    case emptyWeeklyRecurrence
    case fixedDateIsNotInFuture(Date)
    case soundResourceUnavailable(String)
    case duplicateAlarmID(UUID)
    case alarmNotFound(UUID)
    case guardReusesSourceAlarmID
    case snoozeReusesSourceAlarmID
    case invalidSnoozeCount(Int)
    case maximumSystemAlarmLimitReached
    case invalidSystemAlarmConfiguration(WakeAlarmOperation)
    case systemFailure(operation: WakeAlarmOperation, reason: String)
}

extension WakeAlarmServiceError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .authorizationRequired(.notDetermined):
            "Alarm permission has not been requested yet."
        case .authorizationRequired(.denied):
            "Alarm permission is disabled in Settings."
        case .authorizationRequired(.authorized):
            "Alarm authorization could not be confirmed."
        case .emptyLabel:
            "Give the alarm a label before saving it."
        case .missingMissionID:
            "Choose a Morning Quest before saving the alarm."
        case .missingSoundID:
            "Choose an alarm sound before saving the alarm."
        case .emptySoundResourceName:
            "The selected alarm sound has an empty filename."
        case .invalidTime(let hour, let minute):
            "The alarm time \(hour):\(minute) is invalid."
        case .emptyWeeklyRecurrence:
            "Choose at least one weekday for a repeating alarm."
        case .fixedDateIsNotInFuture:
            "A one-time alarm must be scheduled in the future."
        case .soundResourceUnavailable(let name):
            "The alarm sound \(name) is not available in the app bundle or Library/Sounds."
        case .duplicateAlarmID:
            "Two alarms have the same identifier."
        case .alarmNotFound:
            "The alarm is no longer registered with the system."
        case .guardReusesSourceAlarmID:
            "The wake-up backup alarm could not be created safely."
        case .snoozeReusesSourceAlarmID:
            "The snoozed alarm could not be created safely."
        case .invalidSnoozeCount:
            "The snooze limit could not be applied."
        case .maximumSystemAlarmLimitReached:
            "The system alarm limit has been reached."
        case .invalidSystemAlarmConfiguration:
            "iOS rejected this alarm configuration. Koala left the previous alarm unchanged; please try again."
        case .systemFailure(_, let reason):
            reason
        }
    }
}

struct WakeAlarmResyncFailure: Equatable, Sendable {
    let alarmID: UUID
    let operation: WakeAlarmOperation
    let error: WakeAlarmServiceError
}

struct WakeAlarmResyncReport: Equatable, Sendable {
    let retainedAlarmIDs: [UUID]
    let scheduledAlarmIDs: [UUID]
    let cancelledAlarmIDs: [UUID]
    let failures: [WakeAlarmResyncFailure]

    var isComplete: Bool {
        failures.isEmpty
    }
}

protocol WakeAlarmScheduling: Sendable {
    func authorizationStatus() async -> WakeAlarmAuthorizationStatus
    func requestAuthorization() async throws -> WakeAlarmAuthorizationStatus
    func scheduledAlarms() async throws -> [SystemWakeAlarmSnapshot]
    func schedule(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot
    func scheduleTest(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot
    func scheduleSnooze(_ request: WakeAlarmSnoozeRequest) async throws -> SystemWakeAlarmSnapshot
    func scheduleMissionGuard(_ request: WakeMissionGuardRequest) async throws -> SystemWakeAlarmSnapshot
    func update(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot
    func stop(id: UUID) async throws
    func cancel(id: UUID) async throws
    func resync(
        desired requests: [WakeAlarmRequest],
        preserving alarmIDs: Set<UUID>
    ) async throws -> WakeAlarmResyncReport
}

extension WakeAlarmScheduling {
    func resync(desired requests: [WakeAlarmRequest]) async throws -> WakeAlarmResyncReport {
        try await resync(desired: requests, preserving: [])
    }
}

/// Serializes and persists the backup AlarmKit registrations for each source alarm.
/// A replacement is registered before its predecessor is cancelled, so suspension
/// during a scene transition cannot leave an unfinished quest without a system guard.
/// The registry is deliberately independent from SwiftUI and the wake-run payload so
/// an App Intent can replace a fired guard before opening the app.
actor WakeMissionGuardController {
    static let shared = WakeMissionGuardController()
    static let defaultRearmDelay: TimeInterval = 90
    static let dismissalRearmDelay: TimeInterval = 5
    static let foregroundLeaseDuration: TimeInterval = 12
    static let foregroundLeaseRenewalInterval: TimeInterval = 6
    private static let minimumRearmDelay: TimeInterval = 5

    private let scheduler: any WakeAlarmScheduling
    private let defaults: UserDefaults
    private let storageKey: String
    private let now: @Sendable () -> Date
    private let rearmDelay: TimeInterval
    private var isOperationActive = false
    private var operationWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        scheduler: any WakeAlarmScheduling = AlarmKitWakeAlarmAdapter(),
        storageKey: String = "koala.wake-mission-guards.v1",
        rearmDelay: TimeInterval = WakeMissionGuardController.defaultRearmDelay,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.scheduler = scheduler
        self.defaults = .standard
        self.storageKey = storageKey
        self.rearmDelay = max(Self.minimumRearmDelay, rearmDelay)
        self.now = now
    }

    /// Suite-name initializer keeps the non-Sendable defaults instance owned by the
    /// actor and supports strict-concurrency tests without crossing isolation domains.
    init(
        scheduler: any WakeAlarmScheduling,
        userDefaultsSuiteName suiteName: String,
        storageKey: String = "koala.wake-mission-guards.v1",
        rearmDelay: TimeInterval = WakeMissionGuardController.defaultRearmDelay,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create UserDefaults suite \(suiteName)")
        }
        self.scheduler = scheduler
        self.defaults = defaults
        self.storageKey = storageKey
        self.rearmDelay = max(Self.minimumRearmDelay, rearmDelay)
        self.now = now
    }

    /// Returns an already-armed guard for direct app activation. When invoked by a
    /// guard's own alarm action, `replacingGuardAlarmID` forces the next link in the
    /// chain to be registered before the intent opens Koala.
    @discardableResult
    func arm(
        sourceAlarmID: UUID,
        missionID: String,
        sound: WakeAlarmSoundSelection,
        replacingGuardAlarmID: UUID? = nil,
        replacingCurrentGuard: Bool = false,
        delay: TimeInterval? = nil
    ) async throws -> UUID {
        await beginOperation()
        defer { endOperation() }

        let snapshots = try await scheduler.scheduledAlarms()
        let liveAlarmIDs = Set(snapshots.map(\.id))
        var registry = loadRegistry()
        var registeredGuardIDs = registry[sourceAlarmID, default: []]
            .filter(liveAlarmIDs.contains)

        if registeredGuardIDs != registry[sourceAlarmID, default: []] {
            if registeredGuardIDs.isEmpty {
                registry.removeValue(forKey: sourceAlarmID)
            } else {
                registry[sourceAlarmID] = registeredGuardIDs
            }
            persist(registry)
        }

        if let replacingGuardAlarmID,
           let firedGuardIndex = registeredGuardIDs.firstIndex(
               of: replacingGuardAlarmID
           ),
           firedGuardIndex < registeredGuardIDs.index(before: registeredGuardIDs.endIndex) {
            // Only reuse a registration appended after the fired guard. An older
            // predecessor may still be tracked after a cancellation failure, but it
            // must never be mistaken for the next link in the chain.
            return registeredGuardIDs.last!
        }

        let shouldReplace = replacingGuardAlarmID != nil || replacingCurrentGuard
        if !shouldReplace, let currentGuardID = registeredGuardIDs.last {
            return currentGuardID
        }

        let guardID = UUID()
        let request = WakeMissionGuardRequest(
            id: guardID,
            sourceAlarmID: sourceAlarmID,
            fireDate: now().addingTimeInterval(
                max(Self.minimumRearmDelay, delay ?? rearmDelay)
            ),
            missionID: missionID,
            sound: sound
        )

        // Keep every predecessor registered and tracked until AlarmKit confirms the
        // replacement. A crash anywhere before that confirmation still leaves the old
        // guard capable of waking the user.
        registeredGuardIDs.append(guardID)
        registry[sourceAlarmID] = registeredGuardIDs
        persist(registry)

        do {
            _ = try await scheduler.scheduleMissionGuard(request)
        } catch {
            var latestRegistry = loadRegistry()
            var latestGuardIDs = latestRegistry[sourceAlarmID, default: []]
            latestGuardIDs.removeAll { $0 == guardID }
            if latestGuardIDs.isEmpty {
                latestRegistry.removeValue(forKey: sourceAlarmID)
            } else {
                latestRegistry[sourceAlarmID] = latestGuardIDs
            }
            persist(latestRegistry)
            throw error
        }

        guard shouldReplace else { return guardID }

        let guardIDsToCancel = registeredGuardIDs.filter { $0 != guardID }
        for oldGuardID in guardIDsToCancel {
            do {
                try await scheduler.cancel(id: oldGuardID)
                registeredGuardIDs.removeAll { $0 == oldGuardID }
            } catch {
                // The new guard is already live. Keep a failed predecessor tracked so
                // verified completion can retry cancelling every outstanding guard.
            }
        }

        registry = loadRegistry()
        var latestGuardIDs = registry[sourceAlarmID, default: []]
        latestGuardIDs.removeAll {
            guardIDsToCancel.contains($0) && !registeredGuardIDs.contains($0)
        }
        if !latestGuardIDs.contains(guardID) {
            latestGuardIDs.append(guardID)
        }
        if latestGuardIDs.isEmpty {
            registry.removeValue(forKey: sourceAlarmID)
        } else {
            registry[sourceAlarmID] = latestGuardIDs
        }
        persist(registry)
        return guardID
    }

    func cancelGuard(for sourceAlarmID: UUID) async throws {
        await beginOperation()
        defer { endOperation() }

        var registry = loadRegistry()
        let guardIDs = registry[sourceAlarmID, default: []]
        guard !guardIDs.isEmpty else { return }

        let snapshots = try await scheduler.scheduledAlarms()
        let scheduledAlarmIDs = Set(snapshots.map(\.id))
        var remainingGuardIDs: [UUID] = []
        var firstCancellationError: Error?

        for guardID in guardIDs where scheduledAlarmIDs.contains(guardID) {
            do {
                try await scheduler.cancel(id: guardID)
            } catch {
                remainingGuardIDs.append(guardID)
                if firstCancellationError == nil {
                    firstCancellationError = error
                }
            }
        }

        if remainingGuardIDs.isEmpty {
            registry.removeValue(forKey: sourceAlarmID)
        } else {
            registry[sourceAlarmID] = remainingGuardIDs
        }
        persist(registry)

        if let firstCancellationError {
            throw firstCancellationError
        }
    }

    func registeredGuardAlarmIDs() -> Set<UUID> {
        Set(loadRegistry().values.flatMap { $0 })
    }

    func guardAlarmID(for sourceAlarmID: UUID) -> UUID? {
        loadRegistry()[sourceAlarmID]?.last
    }

    private func loadRegistry() -> [UUID: [UUID]] {
        guard let data = defaults.data(forKey: storageKey) else { return [:] }

        if let stored = try? JSONDecoder().decode([String: [String]].self, from: data) {
            return stored.reduce(into: [:]) { result, pair in
                guard let sourceID = UUID(uuidString: pair.key) else { return }
                let guardIDs = pair.value.compactMap(UUID.init(uuidString:))
                let uniqueGuardIDs = guardIDs.reduce(into: [UUID]()) { ids, id in
                    if !ids.contains(id) {
                        ids.append(id)
                    }
                }
                if !uniqueGuardIDs.isEmpty {
                    result[sourceID] = uniqueGuardIDs
                }
            }
        }

        if let legacyStored = try? JSONDecoder().decode([String: String].self, from: data) {
            let migratedRegistry = legacyStored.reduce(into: [UUID: [UUID]]()) {
                result,
                pair in
                guard let sourceID = UUID(uuidString: pair.key),
                      let guardID = UUID(uuidString: pair.value)
                else {
                    return
                }
                result[sourceID] = [guardID]
            }
            persist(migratedRegistry)
            return migratedRegistry
        }

        defaults.set(data, forKey: "\(storageKey).corrupt-backup")
        defaults.removeObject(forKey: storageKey)
        return [:]
    }

    private func persist(_ registry: [UUID: [UUID]]) {
        guard !registry.isEmpty else {
            defaults.removeObject(forKey: storageKey)
            return
        }
        let stored = Dictionary(
            uniqueKeysWithValues: registry.map {
                ($0.key.uuidString, $0.value.map(\.uuidString))
            }
        )
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private func beginOperation() async {
        guard isOperationActive else {
            isOperationActive = true
            return
        }
        await withCheckedContinuation { continuation in
            operationWaiters.append(continuation)
        }
    }

    private func endOperation() {
        guard !operationWaiters.isEmpty else {
            isOperationActive = false
            return
        }
        operationWaiters.removeFirst().resume()
    }
}

/// Persists the one active snoozed registration for each source alarm.
///
/// Scheduling the next alarm happens before stopping the current alert, so process
/// suspension cannot leave the user without a wake-up. Repeated intent delivery reuses
/// the already-scheduled alarm instead of creating duplicate snoozes.
actor WakeAlarmSnoozeController {
    static let shared = WakeAlarmSnoozeController()

    private let scheduler: any WakeAlarmScheduling
    private let defaults: UserDefaults
    private let storageKey: String
    private let now: @Sendable () -> Date
    private let duration: TimeInterval
    private var isOperationActive = false
    private var operationWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        scheduler: any WakeAlarmScheduling = AlarmKitWakeAlarmAdapter(),
        storageKey: String = "koala.wake-alarm-snoozes.v1",
        duration: TimeInterval = WakeAlarmSnoozePolicy.duration,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.scheduler = scheduler
        self.defaults = .standard
        self.storageKey = storageKey
        self.duration = max(5, duration)
        self.now = now
    }

    init(
        scheduler: any WakeAlarmScheduling,
        userDefaultsSuiteName suiteName: String,
        storageKey: String = "koala.wake-alarm-snoozes.v1",
        duration: TimeInterval = WakeAlarmSnoozePolicy.duration,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create UserDefaults suite \(suiteName)")
        }
        self.scheduler = scheduler
        self.defaults = defaults
        self.storageKey = storageKey
        self.duration = max(5, duration)
        self.now = now
    }

    @discardableResult
    func snooze(
        sourceAlarmID: UUID,
        alertAlarmID: UUID,
        label: String,
        missionID: String,
        sound: WakeAlarmSoundSelection,
        snoozesRemaining: Int
    ) async throws -> UUID {
        await beginOperation()
        defer { endOperation() }

        guard (1...WakeAlarmSnoozePolicy.maximumCount).contains(snoozesRemaining) else {
            throw WakeAlarmServiceError.invalidSnoozeCount(snoozesRemaining)
        }

        let snapshots = try await scheduler.scheduledAlarms()
        let liveAlarmIDs = Set(snapshots.map(\.id))
        var registry = loadRegistry()

        if let registeredID = registry[sourceAlarmID],
           registeredID != alertAlarmID,
           liveAlarmIDs.contains(registeredID) {
            try await stopIfAlerting(alertAlarmID)
            return registeredID
        }

        if let registeredID = registry[sourceAlarmID],
           !liveAlarmIDs.contains(registeredID) {
            registry.removeValue(forKey: sourceAlarmID)
            persist(registry)
        }

        let snoozeID = UUID()
        let request = WakeAlarmSnoozeRequest(
            id: snoozeID,
            sourceAlarmID: sourceAlarmID,
            fireDate: now().addingTimeInterval(duration),
            label: label,
            missionID: missionID,
            sound: sound,
            snoozesRemaining: snoozesRemaining - 1
        )

        _ = try await scheduler.scheduleSnooze(request)
        registry = loadRegistry()
        registry[sourceAlarmID] = snoozeID
        persist(registry)

        do {
            try await stopIfAlerting(alertAlarmID)
        } catch {
            do {
                try await scheduler.cancel(id: snoozeID)
                registry = loadRegistry()
                if registry[sourceAlarmID] == snoozeID {
                    registry.removeValue(forKey: sourceAlarmID)
                    persist(registry)
                }
            } catch {
                // Keep the successfully scheduled snooze registered if rollback fails.
            }
            throw error
        }

        return snoozeID
    }

    func cancelSnooze(for sourceAlarmID: UUID) async throws {
        await beginOperation()
        defer { endOperation() }

        var registry = loadRegistry()
        guard let snoozeID = registry[sourceAlarmID] else { return }

        let liveAlarmIDs = Set(try await scheduler.scheduledAlarms().map(\.id))
        if liveAlarmIDs.contains(snoozeID) {
            try await scheduler.cancel(id: snoozeID)
        }
        registry.removeValue(forKey: sourceAlarmID)
        persist(registry)
    }

    func clearSnooze(for sourceAlarmID: UUID, alertAlarmID: UUID?) {
        var registry = loadRegistry()
        guard let registeredID = registry[sourceAlarmID] else { return }
        guard alertAlarmID == nil || registeredID == alertAlarmID else { return }
        registry.removeValue(forKey: sourceAlarmID)
        persist(registry)
    }

    func registeredSnoozeAlarmIDs() -> Set<UUID> {
        Set(loadRegistry().values)
    }

    func snoozeAlarmID(for sourceAlarmID: UUID) -> UUID? {
        loadRegistry()[sourceAlarmID]
    }

    private func stopIfAlerting(_ alarmID: UUID) async throws {
        guard let snapshot = try await scheduler.scheduledAlarms()
            .first(where: { $0.id == alarmID }),
              snapshot.state == .alerting
        else {
            return
        }
        try await scheduler.stop(id: alarmID)
    }

    private func loadRegistry() -> [UUID: UUID] {
        guard let data = defaults.data(forKey: storageKey) else { return [:] }
        guard let stored = try? JSONDecoder().decode([String: String].self, from: data) else {
            defaults.set(data, forKey: "\(storageKey).corrupt-backup")
            defaults.removeObject(forKey: storageKey)
            return [:]
        }
        return stored.reduce(into: [:]) { result, pair in
            guard let sourceID = UUID(uuidString: pair.key),
                  let snoozeID = UUID(uuidString: pair.value)
            else {
                return
            }
            result[sourceID] = snoozeID
        }
    }

    private func persist(_ registry: [UUID: UUID]) {
        guard !registry.isEmpty else {
            defaults.removeObject(forKey: storageKey)
            return
        }
        let stored = Dictionary(
            uniqueKeysWithValues: registry.map {
                ($0.key.uuidString, $0.value.uuidString)
            }
        )
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private func beginOperation() async {
        guard isOperationActive else {
            isOperationActive = true
            return
        }
        await withCheckedContinuation { continuation in
            operationWaiters.append(continuation)
        }
    }

    private func endOperation() {
        guard !operationWaiters.isEmpty else {
            isOperationActive = false
            return
        }
        operationWaiters.removeFirst().resume()
    }
}

enum WakeCheckRoute {
    private static let missionPrefix = "wake-check:"

    static func missionID(for runID: WakeRunID) -> String {
        "\(missionPrefix)\(runID.rawValue.uuidString)"
    }

    static func runID(from missionID: String) -> WakeRunID? {
        guard missionID.hasPrefix(missionPrefix) else { return nil }
        let rawID = String(missionID.dropFirst(missionPrefix.count))
        guard let uuid = UUID(uuidString: rawID) else { return nil }
        return WakeRunID(uuid)
    }
}

struct AlertingWakeCheckRegistration: Equatable, Sendable {
    let runID: WakeRunID
    let systemAlarmID: UUID
}

/// Owns the one disposable AlarmKit registration linked to a completed wake run.
///
/// The registry is separate from snooze state because a recurring source alarm can
/// remain registered while its post-quest Wake Check is waiting to fire. Persisting
/// the mapping also prevents foreground alarm reconciliation from deleting the check.
actor WakeCheckAlarmController {
    static let shared = WakeCheckAlarmController()

    private let scheduler: any WakeAlarmScheduling
    private let defaults: UserDefaults
    private let storageKey: String
    private var isOperationActive = false
    private var operationWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        scheduler: any WakeAlarmScheduling = AlarmKitWakeAlarmAdapter(),
        storageKey: String = "koala.wake-check-alarms.v1"
    ) {
        self.scheduler = scheduler
        self.defaults = .standard
        self.storageKey = storageKey
    }

    init(
        scheduler: any WakeAlarmScheduling,
        userDefaultsSuiteName suiteName: String,
        storageKey: String = "koala.wake-check-alarms.v1"
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create UserDefaults suite \(suiteName)")
        }
        self.scheduler = scheduler
        self.defaults = defaults
        self.storageKey = storageKey
    }

    @discardableResult
    func schedule(
        runID: WakeRunID,
        sourceAlarmID: AlarmID,
        systemAlarmID: UUID,
        fireDate: Date,
        label: String,
        sound: WakeAlarmSoundSelection
    ) async throws -> UUID {
        await beginOperation()
        defer { endOperation() }

        let snapshots = try await scheduler.scheduledAlarms()
        let liveAlarmIDs = Set(snapshots.map(\.id))
        var registry = loadRegistry()

        if let registeredID = registry[runID],
           liveAlarmIDs.contains(registeredID) {
            return registeredID
        }

        registry.removeValue(forKey: runID)
        if liveAlarmIDs.contains(systemAlarmID) {
            registry[runID] = systemAlarmID
            persist(registry)
            return systemAlarmID
        }

        registry[runID] = systemAlarmID
        persist(registry)

        let request = WakeAlarmSnoozeRequest(
            id: systemAlarmID,
            sourceAlarmID: sourceAlarmID.rawValue,
            fireDate: fireDate,
            label: label,
            missionID: WakeCheckRoute.missionID(for: runID),
            sound: sound,
            snoozesRemaining: 0
        )

        do {
            _ = try await scheduler.scheduleSnooze(request)
            return systemAlarmID
        } catch {
            var latestRegistry = loadRegistry()
            if latestRegistry[runID] == systemAlarmID {
                latestRegistry.removeValue(forKey: runID)
                persist(latestRegistry)
            }
            throw error
        }
    }

    func cancel(for runID: WakeRunID) async throws {
        await beginOperation()
        defer { endOperation() }

        var registry = loadRegistry()
        guard let systemAlarmID = registry[runID] else { return }

        let liveAlarmIDs = Set(try await scheduler.scheduledAlarms().map(\.id))
        if liveAlarmIDs.contains(systemAlarmID) {
            try await scheduler.cancel(id: systemAlarmID)
        }
        registry.removeValue(forKey: runID)
        persist(registry)
    }

    func reconcile(keeping runIDs: Set<WakeRunID>) async throws {
        await beginOperation()
        defer { endOperation() }

        var registry = loadRegistry()
        let liveAlarmIDs = Set(try await scheduler.scheduledAlarms().map(\.id))

        for (runID, systemAlarmID) in Array(registry) where !runIDs.contains(runID) {
            if liveAlarmIDs.contains(systemAlarmID) {
                try await scheduler.cancel(id: systemAlarmID)
            }
            registry.removeValue(forKey: runID)
        }
        persist(registry)
    }

    func stopIfAlerting(for runID: WakeRunID) async throws {
        guard let systemAlarmID = loadRegistry()[runID],
              let snapshot = try await scheduler.scheduledAlarms()
                .first(where: { $0.id == systemAlarmID }),
              snapshot.state == .alerting
        else {
            return
        }
        try await scheduler.stop(id: systemAlarmID)
    }

    func alertingRegistrations() async throws -> [AlertingWakeCheckRegistration] {
        let alertingIDs = Set(
            try await scheduler.scheduledAlarms()
                .filter { $0.state == .alerting }
                .map(\.id)
        )
        return loadRegistry()
            .compactMap { runID, systemAlarmID in
                guard alertingIDs.contains(systemAlarmID) else { return nil }
                return AlertingWakeCheckRegistration(
                    runID: runID,
                    systemAlarmID: systemAlarmID
                )
            }
            .sorted { $0.runID.rawValue.uuidString < $1.runID.rawValue.uuidString }
    }

    func registeredWakeCheckAlarmIDs() -> Set<UUID> {
        Set(loadRegistry().values)
    }

    func systemAlarmID(for runID: WakeRunID) -> UUID? {
        loadRegistry()[runID]
    }

    private func loadRegistry() -> [WakeRunID: UUID] {
        guard let data = defaults.data(forKey: storageKey) else { return [:] }
        guard let stored = try? JSONDecoder().decode([String: String].self, from: data) else {
            defaults.set(data, forKey: "\(storageKey).corrupt-backup")
            defaults.removeObject(forKey: storageKey)
            return [:]
        }
        return stored.reduce(into: [:]) { result, pair in
            guard let runUUID = UUID(uuidString: pair.key),
                  let alarmUUID = UUID(uuidString: pair.value)
            else {
                return
            }
            result[WakeRunID(runUUID)] = alarmUUID
        }
    }

    private func persist(_ registry: [WakeRunID: UUID]) {
        guard !registry.isEmpty else {
            defaults.removeObject(forKey: storageKey)
            return
        }
        let stored = Dictionary(
            uniqueKeysWithValues: registry.map {
                ($0.key.rawValue.uuidString, $0.value.uuidString)
            }
        )
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private func beginOperation() async {
        guard isOperationActive else {
            isOperationActive = true
            return
        }
        await withCheckedContinuation { continuation in
            operationWaiters.append(continuation)
        }
    }

    private func endOperation() {
        guard !operationWaiters.isEmpty else {
            isOperationActive = false
            return
        }
        operationWaiters.removeFirst().resume()
    }
}
