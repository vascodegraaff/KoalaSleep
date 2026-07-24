import Foundation
import SwiftUI

/// Owns Koala's alarm definitions and in-progress wake missions independently from
/// the legacy sleep-tracking blob. Every successful mutation is persisted before it
/// is published so a terminated app can resume the same mission without awarding XP
/// twice or selecting a different Object Hunt target.
@MainActor
final class WakeAlarmStore: ObservableObject {
    @Published private(set) var state: AlarmDomainState

    private let defaults: UserDefaults
    private let storageKey: String
    private let migrationKey: String
    private let calendar: Calendar

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "koala.wake-alarm-domain.v1",
        migrationKey: String = "koala.wake-alarm-domain.did-migrate-legacy.v1",
        calendar: Calendar = .current
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.migrationKey = migrationKey
        self.calendar = calendar

        guard let data = defaults.data(forKey: storageKey) else {
            state = AlarmDomainState()
            return
        }

        if let decoded = try? JSONDecoder().decode(AlarmDomainState.self, from: data) {
            state = decoded
        } else {
            // Keep the raw schedule/run state available for recovery instead of
            // silently overwriting it on the next mutation or legacy migration.
            defaults.set(data, forKey: "\(storageKey).corrupt-backup")
            state = AlarmDomainState()
        }
    }

    /// UI-test launches use an isolated alarm domain so app-flow captures never depend
    /// on a previous simulator run. Demo launches receive one representative disabled
    /// alarm; empty-state launches remain genuinely empty.
    static func makeForLaunch() -> WakeAlarmStore {
        guard AppConfiguration.isUITest else { return WakeAlarmStore() }

        let suiteName = "koala.wake-alarm.uitest"
        let storageKey = "koala.wake-alarm-domain.v1"
        let migrationKey = "koala.wake-alarm-domain.did-migrate-legacy.v1"
        let suite = UserDefaults(suiteName: suiteName) ?? .standard
        suite.removePersistentDomain(forName: suiteName)
        suite.set(true, forKey: migrationKey)

        let store = WakeAlarmStore(
            defaults: suite,
            storageKey: storageKey,
            migrationKey: migrationKey
        )

        if AppConfiguration.seedDemo,
           let time = try? AlarmLocalTime(hour: 7, minute: 15),
           let schedule = try? RepeatingAlarmSchedule(
               time: time,
               weekdays: Set(AlarmWeekday.allCases)
           ) {
            let alarm = WakeAlarm(
                label: "Morning reset",
                isEnabled: false,
                schedule: .repeating(schedule),
                sound: AlarmSoundSelection(
                    soundID: AlarmSoundID(AlarmSound.defaultID)
                ),
                wakeMission: .objectHunt(.allV1Targets),
                isSleepTrackingEnabled: true
            )
            try? store.add(alarm)
        }

        return store
    }

    var alarms: [WakeAlarm] {
        state.alarms
    }

    var pendingWakeRuns: [WakeRun] {
        state.pendingWakeRuns
    }

    var activeWakeRun: WakeRun? {
        pendingWakeRuns.sorted(by: Self.wakeRunPrecedes).first
    }

    func alarm(withID id: AlarmID) -> WakeAlarm? {
        state.alarm(withID: id)
    }

    func wakeRun(withID id: WakeRunID) -> WakeRun? {
        state.wakeRun(withID: id)
    }

    func recentlyFinishedWakeRun(
        for alarmID: AlarmID,
        near firedAt: Date,
        within tolerance: TimeInterval = 1
    ) -> WakeRun? {
        guard let alarm = alarm(withID: alarmID),
              let occurrence = scheduledOccurrence(for: alarm, near: firedAt)
        else {
            return nil
        }

        return state.wakeRuns
            .filter { run in
                run.alarmID == alarmID
                    && run.state.isTerminal
                    && Self.isSameOccurrence(
                        run.scheduledFor,
                        occurrence,
                        tolerance: tolerance
                    )
            }
            .max { ($0.finishedAt ?? .distantPast) < ($1.finishedAt ?? .distantPast) }
    }

    /// Imports the pre-AlarmKit daily wake time once. A separate marker prevents an
    /// intentionally empty alarm list from being repopulated after the user deletes it.
    func migrateLegacyAlarmIfNeeded(from settings: AlarmSettings) throws {
        guard !defaults.bool(forKey: migrationKey) else { return }

        if alarms.isEmpty {
            let time = try AlarmLocalTime(
                hour: settings.wakeHour,
                minute: settings.wakeMinute
            )
            let schedule = try RepeatingAlarmSchedule(
                time: time,
                weekdays: Set(AlarmWeekday.allCases)
            )
            let alarm = WakeAlarm(
                label: "Wake up",
                // The legacy notification alarm never required Camera or AlarmKit
                // authorization. Import it disabled so the user explicitly preflights
                // Object Hunt and grants system alarm access before relying on it.
                isEnabled: false,
                schedule: .repeating(schedule),
                sound: AlarmSoundSelection(
                    soundID: AlarmSoundID(settings.alarmSound.id)
                ),
                wakeMission: .objectHunt(.allV1Targets),
                isSleepTrackingEnabled: false
            )
            try add(alarm)
        }

        defaults.set(true, forKey: migrationKey)
    }

    func add(_ alarm: WakeAlarm) throws {
        try commit { state in
            try state.addAlarm(alarm)
        }
    }

    func update(_ alarm: WakeAlarm) throws {
        try commit { state in
            try state.updateAlarm(alarm)
        }
    }

    @discardableResult
    func remove(id: AlarmID) throws -> WakeAlarm? {
        var removed: WakeAlarm?
        try commit { state in
            removed = state.removeAlarm(withID: id)
        }
        return removed
    }

    func setEnabled(_ isEnabled: Bool, for id: AlarmID) throws {
        guard var alarm = alarm(withID: id) else {
            throw AlarmDomainError.alarmNotFound(id)
        }
        alarm.isEnabled = isEnabled
        try update(alarm)
    }

    /// Returns an existing nonterminal occurrence for an idempotent intent callback,
    /// otherwise snapshots the alarm's current mission/sound choices into a new run.
    @discardableResult
    func prepareWakeRun(
        for alarmID: AlarmID,
        scheduledFor firedAt: Date = Date(),
        createdAt: Date = Date()
    ) throws -> WakeRun {
        guard let alarm = alarm(withID: alarmID) else {
            throw AlarmDomainError.alarmNotFound(alarmID)
        }
        guard alarm.isEnabled else {
            throw AlarmDomainError.alarmIsDisabled(alarmID)
        }
        guard let occurrence = scheduledOccurrence(for: alarm, near: firedAt) else {
            throw WakeAlarmStoreError.occurrenceCouldNotBeResolved(alarmID)
        }

        if let existing = pendingWakeRuns.first(where: {
            $0.alarmID == alarmID
                && Self.isSameOccurrence($0.scheduledFor, occurrence)
        }) {
            return existing
        }
        if let terminal = recentlyFinishedWakeRun(for: alarmID, near: firedAt) {
            throw WakeAlarmStoreError.duplicateTerminalHandoff(terminal.id)
        }

        var created: WakeRun?
        try commit { state in
            created = try state.scheduleWakeRun(
                for: alarmID,
                scheduledFor: occurrence,
                createdAt: createdAt
            )
        }
        return try required(created)
    }

    /// Advances a handoff through ringing into the mission. Repeated scene or intent
    /// callbacks are safe and return the already-active run.
    @discardableResult
    func beginMission(
        for alarmID: AlarmID,
        scheduledFor firedAt: Date = Date(),
        at date: Date = Date()
    ) throws -> WakeRun {
        let run = try prepareWakeRun(
            for: alarmID,
            scheduledFor: firedAt,
            createdAt: date
        )

        switch run.state {
        case .scheduled:
            try transition(run.id, to: .ringing, at: date)
            try transition(run.id, to: .mission, at: date)
        case .ringing:
            try transition(run.id, to: .mission, at: date)
        case .mission:
            break
        case .complete, .emergency:
            throw AlarmDomainError.invalidWakeRunTransition(
                from: run.state,
                to: .mission
            )
        }

        return try required(wakeRun(withID: run.id))
    }

    @discardableResult
    func completeMission(
        runID: WakeRunID,
        verificationOutcome: WakeQuestVerificationOutcome = .verifiedOnline,
        at date: Date = Date()
    ) throws -> WakeRun {
        try commit { state in
            try state.completeWakeRun(
                withID: runID,
                verificationOutcome: verificationOutcome,
                at: date
            )
        }
        return try required(wakeRun(withID: runID))
    }

    @discardableResult
    func endWithEmergency(runID: WakeRunID, at date: Date = Date()) throws -> WakeRun {
        try transition(runID, to: .emergency, at: date)
        return try required(wakeRun(withID: runID))
    }

    func nextOccurrence(
        for alarm: WakeAlarm,
        after date: Date = Date()
    ) -> Date? {
        switch alarm.schedule {
        case let .oneTime(schedule):
            return schedule.fireDate > date ? schedule.fireDate : nil
        case let .repeating(schedule):
            return schedule.weekdays.compactMap { weekday in
                var components = DateComponents()
                components.weekday = weekday.rawValue
                components.hour = schedule.time.hour
                components.minute = schedule.time.minute
                components.second = 0
                return calendar.nextDate(
                    after: date,
                    matching: components,
                    matchingPolicy: .nextTime,
                    repeatedTimePolicy: .first,
                    direction: .forward
                )
            }.min()
        }
    }

    var nextEnabledAlarm: UpcomingWakeAlarm? {
        alarms.compactMap { alarm -> UpcomingWakeAlarm? in
            guard alarm.isEnabled,
                  let date = nextOccurrence(for: alarm)
            else {
                return nil
            }
            return UpcomingWakeAlarm(alarm: alarm, date: date)
        }
        .min { $0.date < $1.date }
    }

    /// Resolves an intent/action timestamp to the schedule occurrence that produced it.
    /// AlarmKit actions can arrive seconds or minutes after the alarm began alerting, so
    /// persisting the action time itself is not a stable idempotency key.
    private func scheduledOccurrence(for alarm: WakeAlarm, near firedAt: Date) -> Date? {
        switch alarm.schedule {
        case let .oneTime(schedule):
            return schedule.fireDate

        case let .repeating(schedule):
            let inclusionEpsilon: TimeInterval = 1
            var candidates: [Date] = []

            for weekday in schedule.weekdays {
                var components = DateComponents()
                components.calendar = calendar
                components.timeZone = calendar.timeZone
                components.weekday = weekday.rawValue
                components.hour = schedule.time.hour
                components.minute = schedule.time.minute
                components.second = 0

                if let previous = calendar.nextDate(
                    after: firedAt.addingTimeInterval(inclusionEpsilon),
                    matching: components,
                    matchingPolicy: .nextTime,
                    repeatedTimePolicy: .first,
                    direction: .backward
                ) {
                    candidates.append(previous)
                }

                if let next = calendar.nextDate(
                    after: firedAt.addingTimeInterval(-inclusionEpsilon),
                    matching: components,
                    matchingPolicy: .nextTime,
                    repeatedTimePolicy: .first,
                    direction: .forward
                ) {
                    candidates.append(next)
                }
            }

            return candidates.min { lhs, rhs in
                let leftDistance = abs(lhs.timeIntervalSince(firedAt))
                let rightDistance = abs(rhs.timeIntervalSince(firedAt))
                if leftDistance == rightDistance {
                    // An alarm action normally arrives after its occurrence, so prefer
                    // the earlier candidate for the otherwise ambiguous midpoint.
                    return lhs < rhs
                }
                return leftDistance < rightDistance
            }
        }
    }

    private static func isSameOccurrence(
        _ lhs: Date,
        _ rhs: Date,
        // Canonical occurrences are calendar-derived, but tolerate subsecond
        // differences introduced by encoding or calendar APIs.
        tolerance: TimeInterval = 1
    ) -> Bool {
        abs(lhs.timeIntervalSince(rhs)) <= max(0, tolerance)
    }

    private func transition(
        _ runID: WakeRunID,
        to state: WakeRunState,
        at date: Date
    ) throws {
        try commit { aggregate in
            try aggregate.transitionWakeRun(withID: runID, to: state, at: date)
        }
    }

    private func commit(_ mutation: (inout AlarmDomainState) throws -> Void) throws {
        var candidate = state
        try mutation(&candidate)
        let data = try JSONEncoder().encode(candidate)
        defaults.set(data, forKey: storageKey)
        state = candidate
    }

    private func required<T>(_ value: T?) throws -> T {
        guard let value else { throw WakeAlarmStoreError.mutationProducedNoValue }
        return value
    }

    private static func wakeRunPrecedes(_ lhs: WakeRun, _ rhs: WakeRun) -> Bool {
        func priority(_ state: WakeRunState) -> Int {
            switch state {
            case .mission: 0
            case .ringing: 1
            case .scheduled: 2
            case .complete, .emergency: 3
            }
        }

        let leftPriority = priority(lhs.state)
        let rightPriority = priority(rhs.state)
        return leftPriority == rightPriority
            ? lhs.scheduledFor < rhs.scheduledFor
            : leftPriority < rightPriority
    }
}

struct UpcomingWakeAlarm: Identifiable, Hashable {
    var id: AlarmID { alarm.id }

    let alarm: WakeAlarm
    let date: Date
}

enum WakeAlarmStoreError: Error {
    case mutationProducedNoValue
    case duplicateTerminalHandoff(WakeRunID)
    case occurrenceCouldNotBeResolved(AlarmID)
}
