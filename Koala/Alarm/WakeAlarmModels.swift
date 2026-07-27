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

    init(
        id: UUID = UUID(),
        label: String = "Time to wake up",
        schedule: WakeAlarmSchedule,
        missionID: String,
        sound: WakeAlarmSoundSelection = .systemDefault
    ) {
        self.id = id
        self.label = label
        self.schedule = schedule
        self.missionID = missionID
        self.sound = sound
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
            "Choose a wake-up quest before saving the alarm."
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
