import AppIntents
import Foundation

@available(iOS 26.0, *)
struct StartWakeMissionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start Morning Quest"
    static let description = IntentDescription(
        "Opens Koala's wake screen for a ringing alarm action."
    )
    static var supportedModes: IntentModes { [.foreground(.immediate)] }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Alarm ID")
    var alarmID: String

    @Parameter(title: "Morning Quest ID")
    var missionID: String

    @Parameter(title: "Sound ID")
    var soundID: String

    /// Present only for a disposable mission-guard alarm. The original user alarm
    /// leaves this nil so repeated taps reuse one pending guard instead of creating
    /// several. A fired guard passes its own ID so the controller replaces it.
    @Parameter(title: "Mission Guard Alarm ID")
    var guardAlarmID: String?

    /// Present when the mission starts from the final alert in a bounded snooze chain.
    @Parameter(title: "Snooze Alarm ID")
    var snoozeAlarmID: String?

    @Parameter(title: "Wake Check Alarm ID")
    var wakeCheckAlarmID: String?

    @Parameter(title: "Snoozes Remaining")
    var snoozesRemaining: Int?

    init(
        alarmID: UUID,
        missionID: String,
        soundID: String,
        guardAlarmID: UUID? = nil,
        snoozeAlarmID: UUID? = nil,
        wakeCheckAlarmID: UUID? = nil,
        snoozesRemaining: Int? = nil
    ) {
        self.alarmID = alarmID.uuidString
        self.missionID = missionID
        self.soundID = soundID
        self.guardAlarmID = guardAlarmID?.uuidString
        self.snoozeAlarmID = snoozeAlarmID?.uuidString
        self.wakeCheckAlarmID = wakeCheckAlarmID?.uuidString
        self.snoozesRemaining = snoozesRemaining
    }

    init() {
        alarmID = ""
        missionID = ""
        soundID = ""
        guardAlarmID = nil
        snoozeAlarmID = nil
        wakeCheckAlarmID = nil
        snoozesRemaining = nil
    }

    func perform() async throws -> some IntentResult {
        guard let alarmID = UUID(uuidString: alarmID) else {
            throw StartWakeMissionIntentError.invalidAlarmID
        }

        let soundSelection = await MainActor.run {
            let sound = AlarmSound.option(for: soundID)
            return WakeAlarmSoundSelection(
                id: sound.id,
                resourceName: AlarmToneGenerator.notificationSoundName(for: sound)
            )
        }
        await WakeAlarmSnoozeController.shared.clearSnooze(
            for: alarmID,
            alertAlarmID: snoozeAlarmID.flatMap(UUID.init(uuidString:))
        )
        _ = try? await WakeMissionGuardController.shared.arm(
            sourceAlarmID: alarmID,
            missionID: missionID,
            sound: soundSelection,
            replacingGuardAlarmID: guardAlarmID.flatMap(UUID.init(uuidString:)),
            delay: WakeMissionGuardController.foregroundLeaseDuration
        )

        let signal = PendingWakeRouteSignal(
            alarmID: alarmID,
            alertAlarmID: wakeCheckAlarmID.flatMap(UUID.init(uuidString:))
                ?? snoozeAlarmID.flatMap(UUID.init(uuidString:))
                ?? alarmID,
            missionID: missionID,
            soundID: soundID,
            snoozesRemaining: snoozesRemaining,
            origin: .alarmSystemAction
        )
        try await PendingWakeRouteSignalStore.shared.publish(signal)
        return .result()
    }
}

/// Silences the current occurrence and schedules a durable five-minute AlarmKit alarm.
///
/// This runs in the background, so choosing Snooze does not flash Koala onscreen. A
/// fresh one-time registration carries the reduced remaining count into the next alert.
@available(iOS 26.0, *)
struct SnoozeWakeAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Snooze Wake Alarm"
    static let description = IntentDescription(
        "Snoozes a Koala wake-up alarm for five minutes."
    )
    static var supportedModes: IntentModes { [.background] }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Source Alarm ID")
    var sourceAlarmID: String

    @Parameter(title: "Alert Alarm ID")
    var alertAlarmID: String

    @Parameter(title: "Alarm Label")
    var label: String

    @Parameter(title: "Morning Quest ID")
    var missionID: String

    @Parameter(title: "Sound ID")
    var soundID: String

    @Parameter(title: "Snoozes Remaining")
    var snoozesRemaining: Int

    init(
        sourceAlarmID: UUID,
        alertAlarmID: UUID,
        label: String,
        missionID: String,
        soundID: String,
        snoozesRemaining: Int
    ) {
        self.sourceAlarmID = sourceAlarmID.uuidString
        self.alertAlarmID = alertAlarmID.uuidString
        self.label = label
        self.missionID = missionID
        self.soundID = soundID
        self.snoozesRemaining = snoozesRemaining
    }

    init() {
        sourceAlarmID = ""
        alertAlarmID = ""
        label = ""
        missionID = ""
        soundID = ""
        snoozesRemaining = 0
    }

    func perform() async throws -> some IntentResult {
        guard let sourceAlarmID = UUID(uuidString: sourceAlarmID),
              let alertAlarmID = UUID(uuidString: alertAlarmID)
        else {
            throw SnoozeWakeAlarmIntentError.invalidAlarmID
        }
        guard (1...WakeAlarmSnoozePolicy.maximumCount).contains(snoozesRemaining) else {
            throw SnoozeWakeAlarmIntentError.noSnoozesRemaining
        }

        let soundSelection = await MainActor.run {
            let sound = AlarmSound.option(for: soundID)
            return WakeAlarmSoundSelection(
                id: sound.id,
                resourceName: AlarmToneGenerator.notificationSoundName(for: sound)
            )
        }
        _ = try await WakeAlarmSnoozeController.shared.snooze(
            sourceAlarmID: sourceAlarmID,
            alertAlarmID: alertAlarmID,
            label: label,
            missionID: missionID,
            sound: soundSelection,
            snoozesRemaining: snoozesRemaining
        )
        return .result()
    }
}

/// Opens Koala into the onboarding alarm rehearsal without creating a real wake run.
///
/// The onboarding test has no snooze/countdown behavior. Its custom AlarmKit action
/// only publishes enough context for the active onboarding flow to show its Start Quest
/// gateway and then launch the already-selected safe quest preview.
@available(iOS 26.0, *)
struct StartOnboardingAlarmTestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open Alarm Test"
    static let description = IntentDescription(
        "Opens Koala so a new user can start their selected Morning Quest."
    )
    static var supportedModes: IntentModes { [.foreground(.immediate)] }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Alarm ID")
    var alarmID: String

    @Parameter(title: "Morning Quest ID")
    var missionID: String

    @Parameter(title: "Sound ID")
    var soundID: String

    init(alarmID: UUID, missionID: String, soundID: String) {
        self.alarmID = alarmID.uuidString
        self.missionID = missionID
        self.soundID = soundID
    }

    init() {
        alarmID = ""
        missionID = ""
        soundID = ""
    }

    func perform() async throws -> some IntentResult {
        guard let alarmID = UUID(uuidString: alarmID) else {
            throw StartOnboardingAlarmTestIntentError.invalidAlarmID
        }

        let signal = PendingOnboardingAlarmTestSignal(
            alarmID: alarmID,
            missionID: missionID,
            soundID: soundID
        )
        try await PendingOnboardingAlarmTestSignalStore.shared.publish(signal)
        return .result()
    }
}

private enum StartWakeMissionIntentError: Error, LocalizedError {
    case invalidAlarmID

    var errorDescription: String? {
        "Koala could not identify this alarm. Open Koala and choose the alarm again."
    }
}

private enum StartOnboardingAlarmTestIntentError: Error, LocalizedError {
    case invalidAlarmID

    var errorDescription: String? {
        "Koala could not identify this alarm test. Return to onboarding and schedule it again."
    }
}

private enum SnoozeWakeAlarmIntentError: Error, LocalizedError {
    case invalidAlarmID
    case noSnoozesRemaining

    var errorDescription: String? {
        switch self {
        case .invalidAlarmID:
            "Koala could not identify this alarm. Open Koala and choose the alarm again."
        case .noSnoozesRemaining:
            "The snooze limit has been reached. Start your Morning Quest."
        }
    }
}
