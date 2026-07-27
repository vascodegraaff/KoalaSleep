import AppIntents
import Foundation

@available(iOS 26.0, *)
struct StartWakeMissionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start Wake Quest"
    static let description = IntentDescription(
        "Opens Koala directly into the quest for a ringing alarm action."
    )
    static var supportedModes: IntentModes { [.foreground(.immediate)] }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Alarm ID")
    var alarmID: String

    @Parameter(title: "Quest ID")
    var missionID: String

    @Parameter(title: "Sound ID")
    var soundID: String

    /// Present only for a disposable mission-guard alarm. The original user alarm
    /// leaves this nil so repeated taps reuse one pending guard instead of creating
    /// several. A fired guard passes its own ID so the controller replaces it.
    @Parameter(title: "Mission Guard Alarm ID")
    var guardAlarmID: String?

    init(
        alarmID: UUID,
        missionID: String,
        soundID: String,
        guardAlarmID: UUID? = nil
    ) {
        self.alarmID = alarmID.uuidString
        self.missionID = missionID
        self.soundID = soundID
        self.guardAlarmID = guardAlarmID?.uuidString
    }

    init() {
        alarmID = ""
        missionID = ""
        soundID = ""
        guardAlarmID = nil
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
        _ = try? await WakeMissionGuardController.shared.arm(
            sourceAlarmID: alarmID,
            missionID: missionID,
            sound: soundSelection,
            replacingGuardAlarmID: guardAlarmID.flatMap(UUID.init(uuidString:)),
            delay: WakeMissionGuardController.foregroundLeaseDuration
        )

        let signal = PendingWakeRouteSignal(
            alarmID: alarmID,
            missionID: missionID,
            soundID: soundID,
            origin: .alarmSystemAction
        )
        try await PendingWakeRouteSignalStore.shared.publish(signal)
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
        "Opens Koala so a new user can start their selected wake-up quest."
    )
    static var supportedModes: IntentModes { [.foreground(.immediate)] }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Alarm ID")
    var alarmID: String

    @Parameter(title: "Quest ID")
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
