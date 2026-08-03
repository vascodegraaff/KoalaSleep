import ActivityKit
@preconcurrency import AlarmKit
import Foundation
import SwiftUI

@available(iOS 26.0, *)
struct KoalaWakeAlarmMetadata: AlarmMetadata {
    let alarmID: UUID
    let missionID: String
    let soundID: String
}

/// Thin AlarmKit boundary for Koala's persisted multiple-alarm model.
///
/// AlarmKit owns the system Stop action, which Koala routes into the required Morning Quest.
/// When enabled, the secondary action schedules a fresh five-minute AlarmKit registration in
/// the background. This bounded chain avoids AlarmKit countdown mode and its widget-extension
/// requirement while remaining durable if the app is suspended or terminated.
@available(iOS 26.0, *)
actor AlarmKitWakeAlarmAdapter: WakeAlarmScheduling {
    private let manager: AlarmManager
    private let now: @Sendable () -> Date
    private let fileManager: FileManager

    init(
        manager: AlarmManager = .shared,
        fileManager: FileManager = .default,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.manager = manager
        self.fileManager = fileManager
        self.now = now
    }

    func authorizationStatus() async -> WakeAlarmAuthorizationStatus {
        Self.authorizationStatus(from: manager.authorizationState)
    }

    func requestAuthorization() async throws -> WakeAlarmAuthorizationStatus {
        do {
            return Self.authorizationStatus(from: try await manager.requestAuthorization())
        } catch {
            throw map(error, operation: .authorize)
        }
    }

    func scheduledAlarms() async throws -> [SystemWakeAlarmSnapshot] {
        do {
            return try manager.alarms.map(Self.snapshot(from:))
        } catch {
            throw map(error, operation: .list)
        }
    }

    func schedule(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot {
        try requireAuthorization()
        try request.validate(now: now())
        return try await register(request, operation: .schedule)
    }

    /// Registers a short-lived onboarding test with a custom action that opens Koala's
    /// safe rehearsal gateway. The system-provided Stop control still dismisses normally,
    /// and the test deliberately has no countdown/snooze behavior.
    func scheduleTest(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot {
        try requireAuthorization()
        try request.validate(now: now())

        let metadata = KoalaWakeAlarmMetadata(
            alarmID: request.id,
            missionID: request.missionID,
            soundID: request.sound.id
        )
        let openTestButton = AlarmButton(
            text: "Open Koala",
            textColor: .white,
            systemImageName: "figure.run"
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(
                alert: makeTestAlert(
                    title: LocalizedStringResource(stringLiteral: request.label),
                    openTestButton: openTestButton
                )
            ),
            metadata: metadata,
            tintColor: KoalaTheme.teal
        )
        let openTestIntent = StartOnboardingAlarmTestIntent(
            alarmID: request.id,
            missionID: request.missionID,
            soundID: request.sound.id
        )
        let configuration = AlarmManager.AlarmConfiguration<KoalaWakeAlarmMetadata>.alarm(
            schedule: Self.alarmKitSchedule(from: request.schedule),
            attributes: attributes,
            secondaryIntent: openTestIntent,
            sound: try alertSound(for: request.sound)
        )

        do {
            let alarm = try await manager.schedule(id: request.id, configuration: configuration)
            return Self.snapshot(from: alarm)
        } catch {
            throw map(error, operation: .schedule)
        }
    }

    func scheduleSnooze(
        _ request: WakeAlarmSnoozeRequest
    ) async throws -> SystemWakeAlarmSnapshot {
        try requireAuthorization()
        try request.validate(now: now())

        let metadata = KoalaWakeAlarmMetadata(
            alarmID: request.sourceAlarmID,
            missionID: request.missionID,
            soundID: request.sound.id
        )
        let isWakeCheck = WakeCheckRoute.runID(from: request.missionID) != nil
        let secondaryButton = snoozeButton(
            snoozesRemaining: request.snoozesRemaining
        )
        let alert = makeAlert(
            title: LocalizedStringResource(stringLiteral: request.label),
            secondaryButton: secondaryButton,
            legacyStopTitle: isWakeCheck
                ? "Start Wake Check"
                : "Start Morning Quest",
            legacyStopSystemImage: isWakeCheck
                ? "text.cursor"
                : "figure.run"
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: metadata,
            tintColor: KoalaTheme.lavender
        )
        let missionHandoffIntent = StartWakeMissionIntent(
            alarmID: request.sourceAlarmID,
            missionID: request.missionID,
            soundID: request.sound.id,
            snoozeAlarmID: isWakeCheck ? nil : request.id,
            wakeCheckAlarmID: isWakeCheck ? request.id : nil,
            snoozesRemaining: request.snoozesRemaining
        )
        let configuration: AlarmManager.AlarmConfiguration<KoalaWakeAlarmMetadata>
        if request.snoozesRemaining > 0 {
            let snoozeIntent = SnoozeWakeAlarmIntent(
                sourceAlarmID: request.sourceAlarmID,
                alertAlarmID: request.id,
                label: request.label,
                missionID: request.missionID,
                soundID: request.sound.id,
                snoozesRemaining: request.snoozesRemaining
            )
            configuration = .alarm(
                schedule: .fixed(request.fireDate),
                attributes: attributes,
                stopIntent: missionHandoffIntent,
                secondaryIntent: snoozeIntent,
                sound: try alertSound(for: request.sound)
            )
        } else {
            configuration = .alarm(
                schedule: .fixed(request.fireDate),
                attributes: attributes,
                stopIntent: missionHandoffIntent,
                sound: try alertSound(for: request.sound)
            )
        }

        do {
            let alarm = try await manager.schedule(id: request.id, configuration: configuration)
            return Self.snapshot(from: alarm)
        } catch {
            throw map(error, operation: .schedule)
        }
    }

    func scheduleMissionGuard(
        _ request: WakeMissionGuardRequest
    ) async throws -> SystemWakeAlarmSnapshot {
        try requireAuthorization()
        try request.validate(now: now())

        let metadata = KoalaWakeAlarmMetadata(
            alarmID: request.sourceAlarmID,
            missionID: request.missionID,
            soundID: request.sound.id
        )
        let isWakeCheck = WakeCheckRoute.runID(from: request.missionID) != nil
        let continueQuestButton = AlarmButton(
            text: isWakeCheck ? "Continue Wake Check" : "Continue Morning Quest",
            textColor: .white,
            systemImageName: isWakeCheck ? "text.cursor" : "figure.run"
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(
                alert: makeAlert(
                    title: isWakeCheck
                        ? "Wake Check unfinished"
                        : "Morning Quest unfinished",
                    secondaryButton: continueQuestButton
                )
            ),
            metadata: metadata,
            tintColor: KoalaTheme.coral
        )
        let missionHandoffIntent = StartWakeMissionIntent(
            alarmID: request.sourceAlarmID,
            missionID: request.missionID,
            soundID: request.sound.id,
            guardAlarmID: request.id
        )
        let configuration = AlarmManager.AlarmConfiguration<KoalaWakeAlarmMetadata>.alarm(
            schedule: .fixed(request.fireDate),
            attributes: attributes,
            stopIntent: missionHandoffIntent,
            secondaryIntent: missionHandoffIntent,
            sound: try alertSound(for: request.sound)
        )

        do {
            let alarm = try await manager.schedule(id: request.id, configuration: configuration)
            return Self.snapshot(from: alarm)
        } catch {
            throw map(error, operation: .schedule)
        }
    }

    func update(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot {
        try requireAuthorization()
        try request.validate(now: now())

        let current: [Alarm]
        do {
            current = try manager.alarms
        } catch {
            throw map(error, operation: .list)
        }
        guard current.contains(where: { $0.id == request.id }) else {
            throw WakeAlarmServiceError.alarmNotFound(request.id)
        }

        // AlarmKit's `schedule` API only creates a new alarm. Passing an ID that is
        // already registered is rejected as invalid input, so an edit must explicitly
        // cancel the old registration before recreating it with the same stable ID.
        return try await replace(request, operation: .update)
    }

    func cancel(id: UUID) async throws {
        do {
            try manager.cancel(id: id)
        } catch {
            throw map(error, operation: .cancel)
        }
    }

    func stop(id: UUID) async throws {
        do {
            try manager.stop(id: id)
        } catch {
            throw map(error, operation: .stop)
        }
    }

    func resync(
        desired requests: [WakeAlarmRequest],
        preserving alarmIDs: Set<UUID>
    ) async throws -> WakeAlarmResyncReport {
        try requireAuthorization()

        var seenIDs = Set<UUID>()
        for request in requests {
            guard seenIDs.insert(request.id).inserted else {
                throw WakeAlarmServiceError.duplicateAlarmID(request.id)
            }
            try request.validate(now: now())
        }

        let currentAlarms: [Alarm]
        do {
            currentAlarms = try manager.alarms
        } catch {
            throw map(error, operation: .list)
        }

        let desiredIDs = Set(requests.map(\.id))
        var retainedIDs: [UUID] = []
        var scheduledIDs: [UUID] = []
        var cancelledIDs: [UUID] = []
        var failures: [WakeAlarmResyncFailure] = []

        for alarm in currentAlarms
        where !desiredIDs.contains(alarm.id) && !alarmIDs.contains(alarm.id) {
            do {
                try manager.cancel(id: alarm.id)
                cancelledIDs.append(alarm.id)
            } catch {
                failures.append(
                    WakeAlarmResyncFailure(
                        alarmID: alarm.id,
                        operation: .cancel,
                        error: map(error, operation: .cancel)
                    )
                )
            }
        }

        for request in requests {
            do {
                if let current = currentAlarms.first(where: { $0.id == request.id }),
                   current.state == .alerting {
                    // Never replace an occurrence while it is actively alerting. The
                    // next foreground reconciliation reapplies the desired definition
                    // after the mission has stopped this occurrence.
                    retainedIDs.append(request.id)
                    continue
                }

                if let current = currentAlarms.first(where: { $0.id == request.id }) {
                    let desiredSchedule = Self.alarmKitSchedule(from: request.schedule)
                    if current.schedule == desiredSchedule {
                        // Never pass an existing identifier back to `schedule`. AlarmKit
                        // treats that as invalid input rather than an in-place update.
                        retainedIDs.append(request.id)
                        continue
                    }

                    _ = try await replace(request, operation: .resync)
                    retainedIDs.append(request.id)
                } else {
                    _ = try await register(request, operation: .resync)
                    scheduledIDs.append(request.id)
                }
            } catch let error as WakeAlarmServiceError {
                failures.append(
                    WakeAlarmResyncFailure(
                        alarmID: request.id,
                        operation: .resync,
                        error: error
                    )
                )
            } catch {
                failures.append(
                    WakeAlarmResyncFailure(
                        alarmID: request.id,
                        operation: .resync,
                        error: map(error, operation: .resync)
                    )
                )
            }
        }

        retainedIDs.sort { $0.uuidString < $1.uuidString }
        scheduledIDs.sort { $0.uuidString < $1.uuidString }
        cancelledIDs.sort { $0.uuidString < $1.uuidString }

        return WakeAlarmResyncReport(
            retainedAlarmIDs: retainedIDs,
            scheduledAlarmIDs: scheduledIDs,
            cancelledAlarmIDs: cancelledIDs,
            failures: failures
        )
    }

    private func replace(
        _ request: WakeAlarmRequest,
        operation: WakeAlarmOperation
    ) async throws -> SystemWakeAlarmSnapshot {
        do {
            try manager.cancel(id: request.id)
        } catch {
            // The registration can disappear between the caller's list and cancel
            // (for example, a one-time alarm completing). In that case it is safe to
            // proceed as a fresh schedule; otherwise preserve the real failure.
            do {
                if try !manager.alarms.contains(where: { $0.id == request.id }) {
                    return try await register(request, operation: operation)
                }
            } catch {
                throw map(error, operation: operation)
            }
            throw map(error, operation: operation)
        }

        return try await register(request, operation: operation)
    }

    private func register(
        _ request: WakeAlarmRequest,
        operation: WakeAlarmOperation
    ) async throws -> SystemWakeAlarmSnapshot {
        let metadata = KoalaWakeAlarmMetadata(
            alarmID: request.id,
            missionID: request.missionID,
            soundID: request.sound.id
        )
        let secondaryButton = request.isSnoozeEnabled
            ? snoozeButton(snoozesRemaining: WakeAlarmSnoozePolicy.maximumCount)
            : AlarmButton(
                text: "Start Morning Quest",
                textColor: .white,
                systemImageName: "camera.viewfinder"
            )
        let alert = makeAlert(
            title: LocalizedStringResource(stringLiteral: request.label),
            secondaryButton: secondaryButton
        )
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: metadata,
            tintColor: KoalaTheme.lavender
        )
        let missionHandoffIntent = StartWakeMissionIntent(
            alarmID: request.id,
            missionID: request.missionID,
            soundID: request.sound.id,
            snoozesRemaining: request.isSnoozeEnabled
                ? WakeAlarmSnoozePolicy.maximumCount
                : nil
        )
        let configuration: AlarmManager.AlarmConfiguration<KoalaWakeAlarmMetadata>
        if request.isSnoozeEnabled {
            let snoozeIntent = SnoozeWakeAlarmIntent(
                sourceAlarmID: request.id,
                alertAlarmID: request.id,
                label: request.label,
                missionID: request.missionID,
                soundID: request.sound.id,
                snoozesRemaining: WakeAlarmSnoozePolicy.maximumCount
            )
            configuration = .alarm(
                schedule: Self.alarmKitSchedule(from: request.schedule),
                attributes: attributes,
                stopIntent: missionHandoffIntent,
                secondaryIntent: snoozeIntent,
                sound: try alertSound(for: request.sound)
            )
        } else {
            configuration = .alarm(
                schedule: Self.alarmKitSchedule(from: request.schedule),
                attributes: attributes,
                stopIntent: missionHandoffIntent,
                secondaryIntent: missionHandoffIntent,
                sound: try alertSound(for: request.sound)
            )
        }

        do {
            let alarm = try await manager.schedule(id: request.id, configuration: configuration)
            return Self.snapshot(from: alarm)
        } catch {
            throw map(error, operation: operation)
        }
    }

    private func requireAuthorization() throws {
        let status = Self.authorizationStatus(from: manager.authorizationState)
        guard status == .authorized else {
            throw WakeAlarmServiceError.authorizationRequired(status)
        }
    }

    private func alertSound(
        for selection: WakeAlarmSoundSelection
    ) throws -> AlertConfiguration.AlertSound {
        guard let rawResourceName = selection.resourceName else { return .default }
        let resourceName = rawResourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard soundResourceExists(named: resourceName) else {
            throw WakeAlarmServiceError.soundResourceUnavailable(resourceName)
        }
        return .named(resourceName)
    }

    private func soundResourceExists(named resourceName: String) -> Bool {
        let resource = resourceName as NSString
        let fileExtension = resource.pathExtension
        let baseName = resource.deletingPathExtension
        let bundleURL = Bundle.main.url(
            forResource: baseName,
            withExtension: fileExtension.isEmpty ? nil : fileExtension
        )
        if bundleURL != nil { return true }

        guard let libraryURL = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return false
        }
        let soundsURL = libraryURL
            .appendingPathComponent("Sounds", isDirectory: true)
            .appendingPathComponent(resourceName, isDirectory: false)
        return fileManager.fileExists(atPath: soundsURL.path)
    }

    private func makeAlert(
        title: LocalizedStringResource,
        secondaryButton: AlarmButton?,
        legacyStopTitle: LocalizedStringResource = "Start Morning Quest",
        legacyStopSystemImage: String = "figure.run"
    ) -> AlarmPresentation.Alert {
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(
                title: title,
                secondaryButton: secondaryButton,
                secondaryButtonBehavior: secondaryButton.map { _ in .custom }
            )
        } else {
            return makeLegacyAlert(
                title: title,
                secondaryButton: secondaryButton,
                stopTitle: legacyStopTitle,
                stopSystemImage: legacyStopSystemImage
            )
        }
    }

    private func makeTestAlert(
        title: LocalizedStringResource,
        openTestButton: AlarmButton
    ) -> AlarmPresentation.Alert {
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(
                title: title,
                secondaryButton: openTestButton,
                secondaryButtonBehavior: .custom
            )
        } else {
            return makeLegacyTestAlert(title: title, openTestButton: openTestButton)
        }
    }

    @available(iOS, introduced: 26.0, obsoleted: 26.1)
    private func makeLegacyTestAlert(
        title: LocalizedStringResource,
        openTestButton: AlarmButton
    ) -> AlarmPresentation.Alert {
        AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(
                text: "Stop Test",
                textColor: .white,
                systemImageName: "stop.circle"
            ),
            secondaryButton: openTestButton,
            secondaryButtonBehavior: .custom
        )
    }

    @available(iOS, introduced: 26.0, obsoleted: 26.1)
    private func makeLegacyAlert(
        title: LocalizedStringResource,
        secondaryButton: AlarmButton?,
        stopTitle: LocalizedStringResource,
        stopSystemImage: String
    ) -> AlarmPresentation.Alert {
        AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(
                text: stopTitle,
                textColor: .white,
                systemImageName: stopSystemImage
            ),
            secondaryButton: secondaryButton,
            secondaryButtonBehavior: secondaryButton.map { _ in .custom }
        )
    }

    private func snoozeButton(snoozesRemaining: Int) -> AlarmButton? {
        guard snoozesRemaining > 0 else { return nil }
        let suffix = snoozesRemaining == 1
            ? "1 left"
            : "\(snoozesRemaining) left"
        return AlarmButton(
            text: LocalizedStringResource(
                stringLiteral: "Snooze 5 min · \(suffix)"
            ),
            textColor: .white,
            systemImageName: "moon.zzz.fill"
        )
    }

    private func map(
        _ error: Error,
        operation: WakeAlarmOperation
    ) -> WakeAlarmServiceError {
        if let alarmError = error as? AlarmManager.AlarmError,
           alarmError == .maximumLimitReached {
            return .maximumSystemAlarmLimitReached
        }
        if let serviceError = error as? WakeAlarmServiceError {
            return serviceError
        }
        let nsError = error as NSError
        if nsError.domain == "com.apple.AlarmKit.Alarm", nsError.code == 0 {
            return .invalidSystemAlarmConfiguration(operation)
        }
        return .systemFailure(operation: operation, reason: String(describing: error))
    }

    private static func authorizationStatus(
        from state: AlarmManager.AuthorizationState
    ) -> WakeAlarmAuthorizationStatus {
        switch state {
        case .notDetermined:
            .notDetermined
        case .denied:
            .denied
        case .authorized:
            .authorized
        @unknown default:
            .notDetermined
        }
    }

    private static func alarmKitSchedule(from schedule: WakeAlarmSchedule) -> Alarm.Schedule {
        switch schedule {
        case .fixed(let date):
            .fixed(date)
        case .relative(let time, let recurrence):
            .relative(
                Alarm.Schedule.Relative(
                    time: Alarm.Schedule.Relative.Time(hour: time.hour, minute: time.minute),
                    repeats: alarmKitRecurrence(from: recurrence)
                )
            )
        }
    }

    private static func alarmKitRecurrence(
        from recurrence: WakeAlarmRecurrence
    ) -> Alarm.Schedule.Relative.Recurrence {
        switch recurrence {
        case .never:
            .never
        case .weekly(let weekdays):
            .weekly(Array(Set(weekdays)).sorted { $0.rawValue < $1.rawValue }.map(\.localeWeekday))
        }
    }

    private static func snapshot(from alarm: Alarm) -> SystemWakeAlarmSnapshot {
        SystemWakeAlarmSnapshot(
            id: alarm.id,
            schedule: alarm.schedule.flatMap(wakeAlarmSchedule(from:)),
            state: wakeAlarmState(from: alarm.state)
        )
    }

    private static func wakeAlarmSchedule(from schedule: Alarm.Schedule) -> WakeAlarmSchedule? {
        switch schedule {
        case .fixed(let date):
            .fixed(date)
        case .relative(let relative):
            wakeAlarmRecurrence(from: relative.repeats).map { recurrence in
                .relative(
                    time: WakeAlarmTime(hour: relative.time.hour, minute: relative.time.minute),
                    recurrence: recurrence
                )
            }
        @unknown default:
            nil
        }
    }

    private static func wakeAlarmRecurrence(
        from recurrence: Alarm.Schedule.Relative.Recurrence
    ) -> WakeAlarmRecurrence? {
        switch recurrence {
        case .never:
            .never
        case .weekly(let weekdays):
            {
                let mappedWeekdays = weekdays.compactMap(\.wakeAlarmWeekday)
                guard mappedWeekdays.count == weekdays.count else { return nil }
                return .weekly(mappedWeekdays)
            }()
        @unknown default:
            nil
        }
    }

    private static func wakeAlarmState(from state: Alarm.State) -> SystemWakeAlarmState {
        switch state {
        case .scheduled:
            .scheduled
        case .countdown:
            .countdown
        case .paused:
            .paused
        case .alerting:
            .alerting
        @unknown default:
            .unknown
        }
    }
}

private extension WakeAlarmWeekday {
    var localeWeekday: Locale.Weekday {
        switch self {
        case .sunday: .sunday
        case .monday: .monday
        case .tuesday: .tuesday
        case .wednesday: .wednesday
        case .thursday: .thursday
        case .friday: .friday
        case .saturday: .saturday
        }
    }
}

private extension Locale.Weekday {
    var wakeAlarmWeekday: WakeAlarmWeekday? {
        switch self {
        case .sunday: .sunday
        case .monday: .monday
        case .tuesday: .tuesday
        case .wednesday: .wednesday
        case .thursday: .thursday
        case .friday: .friday
        case .saturday: .saturday
        @unknown default: nil
        }
    }
}
