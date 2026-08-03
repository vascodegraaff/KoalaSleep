import XCTest
@testable import Koala

@MainActor
final class WakeMissionSafetyIntegrationTests: XCTestCase {
    func testWakeMissionAudioPolicyRingsOnlyDuringRequiredQuestState() {
        XCTAssertFalse(WakeMissionAudioPolicy.shouldRing(for: .scheduled))
        XCTAssertFalse(WakeMissionAudioPolicy.shouldRing(for: .ringing))
        XCTAssertTrue(WakeMissionAudioPolicy.shouldRing(for: .mission))
        XCTAssertFalse(WakeMissionAudioPolicy.shouldRing(for: .complete))
        XCTAssertFalse(WakeMissionAudioPolicy.shouldRing(for: .emergency))
        XCTAssertLessThanOrEqual(
            WakeMissionAudioPolicy.supervisionInterval,
            .seconds(1)
        )
        XCTAssertLessThan(
            WakeMissionGuardController.foregroundLeaseRenewalInterval,
            WakeMissionGuardController.foregroundLeaseDuration
        )
        XCTAssertLessThanOrEqual(
            WakeMissionGuardController.dismissalRearmDelay,
            WakeMissionGuardController.foregroundLeaseDuration
        )
        XCTAssertLessThanOrEqual(
            WakeQuestCompletionAnimation.handoffDelay,
            .seconds(1.5)
        )
    }

    func testHandstandManualAttestationIsHonestAndIneligibleForXP() throws {
        let completedAt = Date(timeIntervalSince1970: 10_000)
        let completion = HandstandMissionCompletion(
            verificationMethod: .manualAttestation,
            holdDurationSeconds: 10,
            supportPolicy: .wallSupported,
            completedAt: completedAt
        )
        let verificationOutcome = WakeQuestVerificationOutcome(
            handstandCompletion: completion
        )

        XCTAssertEqual(verificationOutcome, .manualAttestation)
        XCTAssertFalse(verificationOutcome.awardsQuestXP)

        let (store, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let alarm = makeHandstandAlarm()
        try store.add(alarm)
        let run = try store.beginMission(for: alarm.id, at: completedAt)
        let completedRun = try store.completeMission(
            runID: run.id,
            verificationOutcome: verificationOutcome,
            at: completedAt
        )

        XCTAssertEqual(completedRun.state, .complete)
        XCTAssertEqual(completedRun.questVerificationOutcome, .manualAttestation)
        XCTAssertFalse(completedRun.awardsQuestXP)
    }

    func testEmergencyRunIsNeverEligibleForQuestXP() throws {
        let (store, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let alarm = makeHandstandAlarm()
        try store.add(alarm)
        let run = try store.beginMission(for: alarm.id)

        let emergencyRun = try store.endWithEmergency(runID: run.id)

        XCTAssertEqual(emergencyRun.state, .emergency)
        XCTAssertNil(emergencyRun.questVerificationOutcome)
        XCTAssertFalse(emergencyRun.awardsQuestXP)
    }

    func testPreviewModeHasDismissOnlyCapability() {
        let mode = ObjectHuntMissionPresentationMode.preview(.book)

        XCTAssertTrue(mode.isPreview)
        XCTAssertTrue(mode.allowsInteractiveDismiss)
        XCTAssertEqual(mode.completionDisposition, .dismissPreview)

        _ = ObjectHuntMissionView(
            previewing: .book,
            availableTargets: [.book],
            onPreviewFinished: {}
        )
        _ = HandstandMissionView(
            previewing: .provisionalDefault,
            onPreviewFinished: {}
        )
    }

    func testGeminiVerifiedHandstandIsEligibleForQuestXP() {
        let completion = HandstandMissionCompletion(
            verificationMethod: .geminiVideo,
            holdDurationSeconds: 10,
            supportPolicy: .wallSupported,
            completedAt: Date(timeIntervalSince1970: 10_000)
        )

        let outcome = WakeQuestVerificationOutcome(
            handstandCompletion: completion
        )

        XCTAssertEqual(outcome, .verifiedOnline)
        XCTAssertTrue(outcome.awardsQuestXP)
    }

    func testSafeTestAlarmExperienceIsBoundedAndCapabilityIsolated() {
        let (wakeAlarmStore, defaults) = makeStore()
        defer { defaults.removePersistentDomain(forName: defaultsSuiteName) }
        let configuration = SafeTestAlarmPreviewConfiguration(
            alarmSound: .option(for: "deep-pulse"),
            target: .book,
            availableTargets: [.book, .mug]
        )
        var dismissals = 0

        _ = SafeTestAlarmExperienceView(configuration: configuration) {
            dismissals += 1
        }

        XCTAssertEqual(configuration.alarmSound.id, "deep-pulse")
        XCTAssertEqual(configuration.target, .book)
        XCTAssertEqual(configuration.availableTargets, [.book, .mug])
        XCTAssertLessThanOrEqual(SafeTestAlarmPreviewConfiguration.playbackVolume, 0.5)
        XCTAssertLessThanOrEqual(
            SafeTestAlarmPreviewConfiguration.maximumPlaybackDuration,
            15
        )
        XCTAssertTrue(wakeAlarmStore.alarms.isEmpty)
        XCTAssertTrue(wakeAlarmStore.state.wakeRuns.isEmpty)
        XCTAssertEqual(dismissals, 0)
    }

    func testSaferFallbackRemainsALiveWakeRoute() {
        let runID = WakeRunID()
        var completions = 0

        _ = ObjectHuntMissionView(
            saferFallbackFor: runID,
            target: .book,
            onMissionCompleted: { _ in completions += 1 }
        )

        let mode = ObjectHuntMissionPresentationMode.wakeRun(runID)
        XCTAssertFalse(mode.isPreview)
        XCTAssertFalse(mode.allowsInteractiveDismiss)
        XCTAssertEqual(mode.completionDisposition, .finishWakeRun)
        XCTAssertEqual(completions, 0)
    }

    private var defaultsSuiteName: String {
        "WakeMissionSafetyIntegrationTests"
    }

    private func makeStore() -> (WakeAlarmStore, UserDefaults) {
        let defaults = UserDefaults(suiteName: defaultsSuiteName)!
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        return (
            WakeAlarmStore(
                defaults: defaults,
                storageKey: "wake-mission-safety",
                migrationKey: "wake-mission-safety-migration"
            ),
            defaults
        )
    }

    private func makeHandstandAlarm() -> WakeAlarm {
        WakeAlarm(
            label: "Safety test",
            schedule: .oneTime(
                OneTimeAlarmSchedule(
                    fireDate: Date().addingTimeInterval(60)
                )
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .handstand(.provisionalDefault)
        )
    }
}
