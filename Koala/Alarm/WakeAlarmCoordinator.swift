import Foundation
import SwiftUI

/// Main-actor bridge between the persisted alarm domain and AlarmKit. SwiftUI never
/// needs to import AlarmKit directly, and editing an alarm always reuses its stable ID.
@MainActor
final class WakeAlarmCoordinator: ObservableObject {
    @Published private(set) var authorizationStatus: WakeAlarmAuthorizationStatus = .notDetermined
    @Published private(set) var isSynchronizing = false
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var lastResyncReport: WakeAlarmResyncReport?

    private let scheduler: any WakeAlarmScheduling
    private let missionGuardController: WakeMissionGuardController
    private let defaults: UserDefaults
    private let soundResourceVersionKey: String
    private let now: () -> Date
    private var isSchedulingOperationActive = false
    private var schedulingOperationWaiters: [CheckedContinuation<Void, Never>] = []
    private var explicitMutationGeneration: UInt = 0
    private var onboardingTestAlarm: WakeAlarmRequest?

    init(
        scheduler: any WakeAlarmScheduling = AlarmKitWakeAlarmAdapter(),
        missionGuardController: WakeMissionGuardController = .shared,
        defaults: UserDefaults = .standard,
        soundResourceVersionKey: String = "koala.alarm-sound-resource-version",
        now: @escaping () -> Date = Date.init
    ) {
        self.scheduler = scheduler
        self.missionGuardController = missionGuardController
        self.defaults = defaults
        self.soundResourceVersionKey = soundResourceVersionKey
        self.now = now
    }

    func refreshAuthorizationStatus() async {
        authorizationStatus = await scheduler.authorizationStatus()
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        await beginSchedulingOperation()
        defer { endSchedulingOperation() }

        isSynchronizing = true
        defer { isSynchronizing = false }

        do {
            authorizationStatus = try await scheduler.requestAuthorization()
            lastErrorMessage = nil
            return authorizationStatus == .authorized
        } catch {
            capture(error)
            return false
        }
    }

    /// Launch/foreground reconciliation. It intentionally does not show the system
    /// permission prompt; the user sees that prompt while explicitly enabling/saving.
    func synchronize(_ alarms: [WakeAlarm]) async {
        let startingMutationGeneration = explicitMutationGeneration
        await beginSchedulingOperation()
        defer { endSchedulingOperation() }

        // A user edit queued after this reconciliation was requested is newer than
        // the captured array. Let that explicit mutation win instead of restoring a
        // stale schedule after it finishes.
        guard startingMutationGeneration == explicitMutationGeneration else { return }

        await refreshAuthorizationStatus()
        guard authorizationStatus == .authorized else { return }

        isSynchronizing = true
        defer { isSynchronizing = false }

        do {
            let requests = alarms.compactMap(makeDesiredRequest)
            if defaults.integer(forKey: soundResourceVersionKey)
                < AlarmToneGenerator.soundResourceVersion,
               try await refreshRegisteredSoundResourcesIfPossible(requests) {
                defaults.set(
                    AlarmToneGenerator.soundResourceVersion,
                    forKey: soundResourceVersionKey
                )
            }
            let preservedAlarmIDs = activeOnboardingTestAlarmIDs()
                .union(await missionGuardController.registeredGuardAlarmIDs())
            let report = try await scheduler.resync(
                desired: requests,
                preserving: preservedAlarmIDs
            )
            lastResyncReport = report
            if let firstFailure = report.failures.first {
                lastErrorMessage = firstFailure.error.localizedDescription
            } else {
                lastErrorMessage = nil
            }
        } catch {
            capture(error)
        }
    }

    /// Registers, updates, or cancels one alarm. Enabled alarms request authorization
    /// as a direct result of the user's save/toggle action.
    func apply(_ alarm: WakeAlarm) async throws {
        explicitMutationGeneration &+= 1
        await beginSchedulingOperation()
        defer { endSchedulingOperation() }

        isSynchronizing = true
        defer { isSynchronizing = false }

        do {
            if alarm.isEnabled {
                try await ensureAuthorized()
            } else {
                authorizationStatus = await scheduler.authorizationStatus()
                guard authorizationStatus == .authorized else {
                    lastErrorMessage = nil
                    return
                }
            }

            let snapshots = try await scheduler.scheduledAlarms()
            let isRegistered = snapshots.contains { $0.id == alarm.id.rawValue }

            if alarm.isEnabled {
                let request = try makeRequest(for: alarm)
                if isRegistered {
                    _ = try await scheduler.update(request)
                } else {
                    _ = try await scheduler.schedule(request)
                }
            } else if isRegistered {
                try await scheduler.cancel(id: alarm.id.rawValue)
            }
            lastErrorMessage = nil
        } catch {
            capture(error)
            throw error
        }
    }

    func removeSystemAlarm(id: AlarmID) async throws {
        explicitMutationGeneration &+= 1
        await beginSchedulingOperation()
        defer { endSchedulingOperation() }

        isSynchronizing = true
        defer { isSynchronizing = false }

        do {
            authorizationStatus = await scheduler.authorizationStatus()
            guard authorizationStatus == .authorized else {
                lastErrorMessage = nil
                return
            }
            let snapshots = try await scheduler.scheduledAlarms()
            if snapshots.contains(where: { $0.id == id.rawValue }) {
                try await scheduler.cancel(id: id.rawValue)
            }
            lastErrorMessage = nil
        } catch {
            capture(error)
            throw error
        }
    }

    /// Schedules one disposable system alarm so a new user can verify the selected
    /// sound and the real AlarmKit presentation before finishing onboarding.
    ///
    /// The fire date is calculated after authorization returns, so time spent reading
    /// the system consent prompt never causes the test date to become stale.
    func scheduleOnboardingTestAlarm(
        sound: AlarmSound,
        missionID: String = "onboarding-test",
        delay: TimeInterval = 10
    ) async -> Date? {
        explicitMutationGeneration &+= 1
        await beginSchedulingOperation()
        defer { endSchedulingOperation() }

        isSynchronizing = true
        defer { isSynchronizing = false }

        do {
            try await ensureAuthorized()
            try await cancelOnboardingTestAlarmRegistrationIfPresent()

            let fireDate = now().addingTimeInterval(max(5, delay))
            let request = WakeAlarmRequest(
                label: "Time to wake up",
                schedule: .fixed(fireDate),
                missionID: missionID,
                sound: WakeAlarmSoundSelection(
                    id: sound.id,
                    resourceName: AlarmToneGenerator.notificationSoundName(for: sound)
                )
            )
            _ = try await scheduler.scheduleTest(request)
            onboardingTestAlarm = request
            lastErrorMessage = nil
            return fireDate
        } catch {
            capture(error)
            return nil
        }
    }

    func cancelOnboardingTestAlarm() async {
        explicitMutationGeneration &+= 1
        await beginSchedulingOperation()
        defer { endSchedulingOperation() }

        isSynchronizing = true
        defer { isSynchronizing = false }

        do {
            try await cancelOnboardingTestAlarmRegistrationIfPresent()
            lastErrorMessage = nil
        } catch {
            capture(error)
        }
    }

    /// Stops only the currently alerting occurrence. Unlike cancel, AlarmKit keeps a
    /// recurring alarm registered for its next scheduled day.
    func stopAlertingOccurrence(id: AlarmID) async {
        authorizationStatus = await scheduler.authorizationStatus()
        guard authorizationStatus == .authorized else { return }

        do {
            guard let snapshot = try await scheduler.scheduledAlarms()
                .first(where: { $0.id == id.rawValue }),
                  snapshot.state == .alerting
            else {
                return
            }
            try await scheduler.stop(id: id.rawValue)
        } catch {
            capture(error)
        }
    }

    func alertingAlarmIDs() async -> [AlarmID] {
        guard authorizationStatus == .authorized else { return [] }
        do {
            return try await scheduler.scheduledAlarms()
                .filter { $0.state == .alerting }
                .map { AlarmID($0.id) }
        } catch {
            capture(error)
            return []
        }
    }

    /// Starts a short system-owned lease while an app-owned quest is active. The
    /// foreground watchdog renews it before it fires; if Koala is terminated, the
    /// already-registered lease becomes the next system alarm.
    @discardableResult
    func ensureMissionGuard(for run: WakeRun) async -> Bool {
        await renewMissionGuardLease(for: run)
    }

    @discardableResult
    func renewMissionGuardLease(for run: WakeRun) async -> Bool {
        await configureMissionGuard(
            for: run,
            replacingCurrentGuard: true,
            delay: WakeMissionGuardController.foregroundLeaseDuration
        )
    }

    /// When the user leaves an unfinished quest, replace the normal safety guard
    /// with a near-immediate system alarm. The guard is already registered before
    /// iOS suspends or terminates the app, so force-quitting cannot create a quiet
    /// multi-minute escape window.
    @discardableResult
    func expediteMissionGuard(for run: WakeRun) async -> Bool {
        await configureMissionGuard(
            for: run,
            replacingCurrentGuard: true,
            delay: WakeMissionGuardController.dismissalRearmDelay
        )
    }

    /// A brief inactive transition (Control Center, an incoming permission prompt,
    /// or the app switcher) can return to Koala without ending the quest. Restore the
    /// rolling foreground lease once the quest is visible again.
    @discardableResult
    func restoreMissionGuard(for run: WakeRun) async -> Bool {
        await renewMissionGuardLease(for: run)
    }

    private func configureMissionGuard(
        for run: WakeRun,
        replacingCurrentGuard: Bool = false,
        delay: TimeInterval? = nil
    ) async -> Bool {
        let sound = AlarmSound.option(for: run.sound.soundID.rawValue)
        let selection = WakeAlarmSoundSelection(
            id: sound.id,
            resourceName: AlarmToneGenerator.notificationSoundName(for: sound)
        )

        do {
            _ = try await missionGuardController.arm(
                sourceAlarmID: run.alarmID.rawValue,
                missionID: Self.missionID(for: run.wakeMission),
                sound: selection,
                replacingCurrentGuard: replacingCurrentGuard,
                delay: delay
            )
            return true
        } catch {
            capture(error)
            return false
        }
    }

    func endMissionGuard(for alarmID: AlarmID) async {
        do {
            try await missionGuardController.cancelGuard(for: alarmID.rawValue)
        } catch {
            capture(error)
        }
    }

    func clearError() {
        lastErrorMessage = nil
    }

    private func ensureAuthorized() async throws {
        var status = await scheduler.authorizationStatus()
        if status == .notDetermined {
            status = try await scheduler.requestAuthorization()
        }
        authorizationStatus = status
        guard status == .authorized else {
            throw WakeAlarmServiceError.authorizationRequired(status)
        }
    }

    private func makeDesiredRequest(for alarm: WakeAlarm) -> WakeAlarmRequest? {
        guard alarm.isEnabled else { return nil }
        if case let .oneTime(schedule) = alarm.schedule,
           schedule.fireDate <= now() {
            return nil
        }
        return try? makeRequest(for: alarm)
    }

    /// AlarmKit snapshots don't expose the configured sound filename, so a resource
    /// mastering upgrade needs an explicit one-time re-registration. Never replace an
    /// alarm that is currently alerting; the migration retries on the next foreground.
    private func refreshRegisteredSoundResourcesIfPossible(
        _ requests: [WakeAlarmRequest]
    ) async throws -> Bool {
        let snapshots = try await scheduler.scheduledAlarms()
        let desiredIDs = Set(requests.map(\.id))
        guard !snapshots.contains(where: {
            desiredIDs.contains($0.id) && $0.state == .alerting
        }) else {
            return false
        }

        let registeredIDs = Set(snapshots.map(\.id))
        for request in requests where registeredIDs.contains(request.id) {
            _ = try await scheduler.update(request)
        }
        return true
    }

    private func activeOnboardingTestAlarmIDs() -> Set<UUID> {
        guard let request = onboardingTestAlarm,
              case let .fixed(fireDate) = request.schedule,
              fireDate.addingTimeInterval(60) > now()
        else {
            onboardingTestAlarm = nil
            return []
        }
        return [request.id]
    }

    private func cancelOnboardingTestAlarmRegistrationIfPresent() async throws {
        guard let request = onboardingTestAlarm else { return }
        defer { onboardingTestAlarm = nil }

        let snapshots = try await scheduler.scheduledAlarms()
        if snapshots.contains(where: { $0.id == request.id }) {
            try await scheduler.cancel(id: request.id)
        }
    }

    private func makeRequest(for alarm: WakeAlarm) throws -> WakeAlarmRequest {
        let sound = AlarmSound.option(for: alarm.sound.soundID.rawValue)
        let generatedResourceName = AlarmToneGenerator.notificationSoundName(for: sound)

        return WakeAlarmRequest(
            id: alarm.id.rawValue,
            label: alarm.label.isEmpty ? "Wake up" : alarm.label,
            schedule: Self.platformSchedule(from: alarm.schedule),
            missionID: Self.missionID(for: alarm.wakeMission),
            sound: WakeAlarmSoundSelection(
                id: sound.id,
                resourceName: generatedResourceName
            )
        )
    }

    private static func platformSchedule(from schedule: AlarmSchedule) -> WakeAlarmSchedule {
        switch schedule {
        case let .oneTime(oneTime):
            .fixed(oneTime.fireDate)
        case let .repeating(repeating):
            .relative(
                time: WakeAlarmTime(
                    hour: repeating.time.hour,
                    minute: repeating.time.minute
                ),
                recurrence: .weekly(
                    repeating.weekdays
                        .sorted { $0.rawValue < $1.rawValue }
                        .compactMap { WakeAlarmWeekday(rawValue: $0.rawValue) }
                )
            )
        }
    }

    private static func missionID(for mission: WakeMissionSelection) -> String {
        switch mission {
        case .objectHunt:
            "object-hunt"
        case .makeBed:
            "make-bed"
        case .handstand:
            "handstand"
        }
    }

    private static func missionID(for mission: WakeMissionOccurrence) -> String {
        switch mission {
        case .objectHunt:
            "object-hunt"
        case .makeBed:
            "make-bed"
        case .handstand:
            "handstand"
        }
    }

    private func capture(_ error: Error) {
        lastErrorMessage = (error as? LocalizedError)?.errorDescription
            ?? error.localizedDescription
    }

    /// Main-actor FIFO gate. Actor methods can otherwise interleave whenever an
    /// AlarmKit call suspends, allowing two callers to race `schedule(id:)` with the
    /// same identifier.
    private func beginSchedulingOperation() async {
        guard isSchedulingOperationActive else {
            isSchedulingOperationActive = true
            return
        }

        await withCheckedContinuation { continuation in
            schedulingOperationWaiters.append(continuation)
        }
    }

    private func endSchedulingOperation() {
        guard !schedulingOperationWaiters.isEmpty else {
            isSchedulingOperationActive = false
            return
        }

        schedulingOperationWaiters.removeFirst().resume()
    }
}
