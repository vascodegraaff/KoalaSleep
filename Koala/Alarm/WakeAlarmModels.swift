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
