import XCTest
@testable import Koala

final class AlarmDomainTests: XCTestCase {
    func testAlarmKeepsSoundAndWakeMissionAsIndependentChoices() throws {
        let alarm = try makeAlarm(
            soundID: "bright-bells",
            targets: [.mug, .book]
        )

        let data = try JSONEncoder().encode(alarm)
        let restored = try JSONDecoder().decode(WakeAlarm.self, from: data)

        XCTAssertEqual(restored, alarm)
        XCTAssertEqual(restored.sound.soundID, AlarmSoundID("bright-bells"))

        guard case let .objectHunt(configuration) = restored.wakeMission else {
            return XCTFail("Expected the separately configured Object Hunt mission.")
        }
        XCTAssertEqual(configuration.targetPool, [.mug, .book])
    }

    func testHandstandConfigurationRoundTripsWithAlarmAndWakeRun() throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 8,
            holdDurationSeconds: 20,
            supportPolicy: .usualSafePractice
        )
        let alarm = WakeAlarm(
            label: "Handstand wake-up",
            schedule: .oneTime(.init(fireDate: Date(timeIntervalSince1970: 2_000))),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .handstand(configuration),
            isSleepTrackingEnabled: true
        )
        var state = try AlarmDomainState(alarms: [alarm])

        let restoredAlarm = try JSONDecoder().decode(
            WakeAlarm.self,
            from: JSONEncoder().encode(alarm)
        )
        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 2_000),
            createdAt: Date(timeIntervalSince1970: 1_900)
        )

        XCTAssertEqual(restoredAlarm, alarm)
        XCTAssertEqual(run.wakeMission, .handstand(configuration))
        XCTAssertTrue(run.isSleepTrackingEnabled)
    }

    func testMakeBedRoundTripsAndAlwaysCreatesMakeBedOccurrence() throws {
        let alarm = WakeAlarm(
            label: "Tidy start",
            schedule: .oneTime(.init(fireDate: Date(timeIntervalSince1970: 2_000))),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .makeBed,
            isSleepTrackingEnabled: true
        )
        var state = try AlarmDomainState(alarms: [alarm])

        let restoredAlarm = try JSONDecoder().decode(
            WakeAlarm.self,
            from: JSONEncoder().encode(alarm)
        )
        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 2_000),
            createdAt: Date(timeIntervalSince1970: 1_900)
        )

        XCTAssertEqual(restoredAlarm, alarm)
        XCTAssertEqual(run.wakeMission, .makeBed)
        XCTAssertTrue(run.isSleepTrackingEnabled)
    }

    func testOlderAlarmPayloadDefaultsMissingMissionAndTrackingBehavior() throws {
        let alarm = try makeAlarm(
            isEnabled: false,
            soundID: "soft-chimes",
            targets: [.book]
        )
        let encoded = try JSONEncoder().encode(alarm)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        object.removeValue(forKey: "wakeMission")
        object.removeValue(forKey: "wakeCheckDelay")
        object.removeValue(forKey: "isSnoozeEnabled")
        object.removeValue(forKey: "isSleepTrackingEnabled")

        let restored = try JSONDecoder().decode(
            WakeAlarm.self,
            from: JSONSerialization.data(withJSONObject: object)
        )

        XCTAssertEqual(restored.id, alarm.id)
        XCTAssertFalse(restored.isEnabled)
        XCTAssertTrue(restored.isSnoozeEnabled)
        XCTAssertFalse(restored.isSleepTrackingEnabled)
        XCTAssertNil(restored.wakeCheckDelay)
        XCTAssertEqual(
            restored.wakeMission,
            .objectHunt(.allV1Targets)
        )
    }

    func testWakeRunSnapshotsWakeCheckDelayFromAlarm() throws {
        let alarm = WakeAlarm(
            label: "Wake Check",
            schedule: .oneTime(.init(fireDate: Date(timeIntervalSince1970: 4_000))),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .makeBed,
            wakeCheckDelay: .tenMinutes
        )
        var state = try AlarmDomainState(alarms: [alarm])

        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 4_000),
            createdAt: Date(timeIntervalSince1970: 3_900)
        )

        XCTAssertEqual(run.wakeCheckDelay, .tenMinutes)
        XCTAssertEqual(WakeCheckDelay.tenMinutes.duration, 10 * 60)
        XCTAssertEqual(WakeCheckDelay.tenMinutes.alarmEditorSummary, "10 min after quest")
    }

    func testOneTimeAndRepeatingSchedulesAreRepresentedSeparately() throws {
        let oneTimeDate = Date(timeIntervalSince1970: 1_800_000_000)
        let oneTime = AlarmSchedule.oneTime(
            OneTimeAlarmSchedule(fireDate: oneTimeDate)
        )
        let repeating = AlarmSchedule.repeating(
            try RepeatingAlarmSchedule(
                time: AlarmLocalTime(hour: 7, minute: 15),
                weekdays: [.monday, .wednesday, .friday]
            )
        )

        XCTAssertEqual(
            oneTime,
            .oneTime(OneTimeAlarmSchedule(fireDate: oneTimeDate))
        )
        XCTAssertEqual(
            repeating,
            .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 7, minute: 15),
                    weekdays: [.monday, .wednesday, .friday]
                )
            )
        )
    }

    func testScheduleAndObjectHuntConfigurationRejectInvalidValues() throws {
        XCTAssertThrowsError(try AlarmLocalTime(hour: 24, minute: 0)) { error in
            XCTAssertEqual(error as? AlarmDomainError, .invalidHour(24))
        }
        XCTAssertThrowsError(try AlarmLocalTime(hour: 7, minute: 60)) { error in
            XCTAssertEqual(error as? AlarmDomainError, .invalidMinute(60))
        }
        XCTAssertThrowsError(
            try RepeatingAlarmSchedule(
                time: AlarmLocalTime(hour: 7, minute: 0),
                weekdays: []
            )
        ) { error in
            XCTAssertEqual(error as? AlarmDomainError, .emptyRepeatingWeekdays)
        }
        XCTAssertThrowsError(
            try ObjectHuntConfiguration(targetPool: [])
        ) { error in
            XCTAssertEqual(error as? AlarmDomainError, .emptyObjectHuntPool)
        }
        let mugOnly = try ObjectHuntConfiguration(targetPool: [.mug])
        XCTAssertThrowsError(
            try ObjectHuntOccurrence(
                configuration: mugOnly,
                selectedTarget: .plant
            )
        ) { error in
            XCTAssertEqual(
                error as? AlarmDomainError,
                .targetOutsideObjectHuntPool(.plant)
            )
        }
        XCTAssertEqual(
            ObjectHuntConfiguration.allV1Targets.targetPool,
            Set(ObjectHuntTarget.objectHuntCases)
        )
    }

    func testEachWakeRunSnapshotsRandomTargetSoundAndSleepTrackingChoice() throws {
        let alarmID = AlarmID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
        var alarm = try makeAlarm(
            id: alarmID,
            soundID: "bright-bells",
            targets: [.mug, .book, .shoes],
            isSleepTrackingEnabled: true
        )
        var state = try AlarmDomainState(alarms: [alarm])
        var generator = SeededRandomNumberGenerator(seed: 42)

        let firstRun = try state.scheduleWakeRun(
            for: alarmID,
            id: WakeRunID(UUID(uuidString: "10000000-0000-0000-0000-000000000001")!),
            scheduledFor: Date(timeIntervalSince1970: 1_800_000_000),
            createdAt: Date(timeIntervalSince1970: 1_799_900_000),
            using: &generator
        )

        guard case let .objectHunt(firstHunt) = firstRun.wakeMission else {
            return XCTFail("Expected an Object Hunt occurrence.")
        }
        XCTAssertTrue([.mug, .book, .shoes].contains(firstHunt.selectedTarget))
        XCTAssertEqual(firstRun.sound.soundID, AlarmSoundID("bright-bells"))
        XCTAssertTrue(firstRun.isSleepTrackingEnabled)

        alarm.sound = AlarmSoundSelection(soundID: AlarmSoundID("forest"))
        alarm.wakeMission = .objectHunt(
            try ObjectHuntConfiguration(targetPool: [.plant])
        )
        alarm.isSleepTrackingEnabled = false
        try state.updateAlarm(alarm)

        let secondRun = try state.scheduleWakeRun(
            for: alarmID,
            id: WakeRunID(UUID(uuidString: "10000000-0000-0000-0000-000000000002")!),
            scheduledFor: Date(timeIntervalSince1970: 1_800_086_400),
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            using: &generator
        )

        guard case let .objectHunt(secondHunt) = secondRun.wakeMission else {
            return XCTFail("Expected an Object Hunt occurrence.")
        }
        XCTAssertEqual(secondHunt.selectedTarget, .plant)
        XCTAssertEqual(secondRun.sound.soundID, AlarmSoundID("forest"))
        XCTAssertFalse(secondRun.isSleepTrackingEnabled)

        let unchangedFirstRun = try XCTUnwrap(state.wakeRun(withID: firstRun.id))
        XCTAssertEqual(unchangedFirstRun, firstRun)
    }

    func testObjectHuntRandomSelectionNeverLeavesConfiguredPool() throws {
        let configuredTargets: Set<ObjectHuntTarget> = [.book, .mug, .plant]
        let configuration = try ObjectHuntConfiguration(targetPool: configuredTargets)
        var generator = SeededRandomNumberGenerator(seed: 42)

        for _ in 0..<100 {
            XCTAssertTrue(
                configuredTargets.contains(
                    configuration.randomTarget(using: &generator)
                )
            )
        }
    }

    func testConsecutiveWakeRunsAvoidRepeatingObjectHuntTarget() throws {
        let alarmID = AlarmID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
        let alarm = try makeAlarm(
            id: alarmID,
            targets: [.book, .mug, .plant]
        )
        var state = try AlarmDomainState(alarms: [alarm])
        var generator = FixedRandomNumberGenerator(value: 0)
        var selectedTargets: [ObjectHuntTarget] = []

        for index in 1...4 {
            let run = try state.scheduleWakeRun(
                for: alarmID,
                id: WakeRunID(
                    UUID(
                        uuidString: "10000000-0000-0000-0000-00000000000\(index)"
                    )!
                ),
                scheduledFor: Date(timeIntervalSince1970: 1_800_000_000 + Double(index)),
                createdAt: Date(timeIntervalSince1970: 1_799_900_000 + Double(index)),
                using: &generator
            )

            guard case let .objectHunt(hunt) = run.wakeMission else {
                return XCTFail("Expected an Object Hunt occurrence.")
            }
            selectedTargets.append(hunt.selectedTarget)
        }

        XCTAssertEqual(selectedTargets, [.book, .mug, .book, .mug])
        XCTAssertTrue(
            zip(selectedTargets, selectedTargets.dropFirst())
                .allSatisfy { pair in pair.0 != pair.1 }
        )
    }

    func testOneObjectHuntTargetCanRepeatAcrossWakeRuns() throws {
        let alarmID = AlarmID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
        let alarm = try makeAlarm(id: alarmID, targets: [.mug])
        var state = try AlarmDomainState(alarms: [alarm])
        var generator = FixedRandomNumberGenerator(value: 0)

        let firstRun = try state.scheduleWakeRun(
            for: alarmID,
            scheduledFor: Date(timeIntervalSince1970: 1_800_000_000),
            createdAt: Date(timeIntervalSince1970: 1_799_900_000),
            using: &generator
        )
        let secondRun = try state.scheduleWakeRun(
            for: alarmID,
            scheduledFor: Date(timeIntervalSince1970: 1_800_086_400),
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            using: &generator
        )

        guard case let .objectHunt(firstHunt) = firstRun.wakeMission,
              case let .objectHunt(secondHunt) = secondRun.wakeMission
        else {
            return XCTFail("Expected Object Hunt occurrences.")
        }
        XCTAssertEqual(firstHunt.selectedTarget, .mug)
        XCTAssertEqual(secondHunt.selectedTarget, .mug)
    }

    func testNormalWakeRunRequiresMissionBeforeCompletion() throws {
        let alarm = try makeAlarm()
        var state = try AlarmDomainState(alarms: [alarm])
        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 1_800_000_000),
            createdAt: Date(timeIntervalSince1970: 1_799_900_000)
        )

        XCTAssertThrowsError(
            try state.transitionWakeRun(
                withID: run.id,
                to: .complete,
                at: Date(timeIntervalSince1970: 1_800_000_001)
            )
        ) { error in
            XCTAssertEqual(
                error as? AlarmDomainError,
                .invalidWakeRunTransition(from: .scheduled, to: .complete)
            )
        }

        let ringingAt = Date(timeIntervalSince1970: 1_800_000_002)
        XCTAssertEqual(
            try state.transitionWakeRun(withID: run.id, to: .ringing, at: ringingAt),
            .transitioned
        )
        XCTAssertEqual(
            try state.transitionWakeRun(
                withID: run.id,
                to: .ringing,
                at: Date(timeIntervalSince1970: 1_800_000_003)
            ),
            .alreadyInState
        )
        XCTAssertEqual(
            state.wakeRun(withID: run.id)?.stateChangedAt,
            ringingAt,
            "An idempotent callback must not rewrite transition timestamps."
        )

        let missionAt = Date(timeIntervalSince1970: 1_800_000_004)
        let completeAt = Date(timeIntervalSince1970: 1_800_000_005)
        try state.transitionWakeRun(withID: run.id, to: .mission, at: missionAt)
        try state.transitionWakeRun(withID: run.id, to: .complete, at: completeAt)

        let completedRun = try XCTUnwrap(state.wakeRun(withID: run.id))
        XCTAssertEqual(completedRun.state, .complete)
        XCTAssertEqual(completedRun.ringingStartedAt, ringingAt)
        XCTAssertEqual(completedRun.missionStartedAt, missionAt)
        XCTAssertEqual(completedRun.finishedAt, completeAt)
        XCTAssertTrue(state.pendingWakeRuns.isEmpty)

        XCTAssertThrowsError(
            try state.transitionWakeRun(
                withID: run.id,
                to: .emergency,
                at: Date(timeIntervalSince1970: 1_800_000_006)
            )
        ) { error in
            XCTAssertEqual(
                error as? AlarmDomainError,
                .invalidWakeRunTransition(from: .complete, to: .emergency)
            )
        }
    }

    func testEmergencyStopCanTerminateBeforeAppReceivesRingingHandoff() throws {
        let alarm = try makeAlarm()
        var state = try AlarmDomainState(alarms: [alarm])
        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 1_800_000_000),
            createdAt: Date(timeIntervalSince1970: 1_799_900_000)
        )
        let emergencyAt = Date(timeIntervalSince1970: 1_800_000_001)

        try state.transitionWakeRun(
            withID: run.id,
            to: .emergency,
            at: emergencyAt
        )

        let stoppedRun = try XCTUnwrap(state.wakeRun(withID: run.id))
        XCTAssertEqual(stoppedRun.state, .emergency)
        XCTAssertEqual(stoppedRun.finishedAt, emergencyAt)
        XCTAssertTrue(state.pendingWakeRuns.isEmpty)
    }

    func testPendingMissionSurvivesRelaunchAndCanThenComplete() throws {
        let alarm = try makeAlarm()
        var original = try AlarmDomainState(alarms: [alarm])
        let run = try original.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 1_800_000_000),
            createdAt: Date(timeIntervalSince1970: 1_799_900_000)
        )
        try original.transitionWakeRun(
            withID: run.id,
            to: .ringing,
            at: Date(timeIntervalSince1970: 1_800_000_001)
        )
        try original.transitionWakeRun(
            withID: run.id,
            to: .mission,
            at: Date(timeIntervalSince1970: 1_800_000_002)
        )

        let data = try JSONEncoder().encode(original)
        var restored = try JSONDecoder().decode(AlarmDomainState.self, from: data)

        XCTAssertEqual(restored, original)
        XCTAssertEqual(restored.schemaVersion, AlarmDomainState.currentSchemaVersion)
        XCTAssertEqual(restored.pendingWakeRuns.map(\.id), [run.id])
        XCTAssertEqual(restored.pendingWakeRuns.first?.state, .mission)

        try restored.transitionWakeRun(
            withID: run.id,
            to: .complete,
            at: Date(timeIntervalSince1970: 1_800_000_003)
        )

        XCTAssertEqual(restored.wakeRun(withID: run.id)?.state, .complete)
        XCTAssertTrue(restored.pendingWakeRuns.isEmpty)
    }

    func testDomainSupportsMultipleAlarmsAndRejectsDuplicateStableIDs() throws {
        let firstID = AlarmID(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
        let secondID = AlarmID(UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)
        let firstAlarm = try makeAlarm(id: firstID, soundID: "bells", targets: [.mug])
        let secondAlarm = try makeAlarm(id: secondID, soundID: "forest", targets: [.plant])
        var state = AlarmDomainState()

        try state.addAlarm(firstAlarm)
        try state.addAlarm(secondAlarm)

        XCTAssertEqual(state.alarms.map(\.id), [firstID, secondID])
        XCTAssertThrowsError(try state.addAlarm(firstAlarm)) { error in
            XCTAssertEqual(error as? AlarmDomainError, .duplicateAlarmID(firstID))
        }
    }

    func testDisabledAlarmCannotCreateWakeRun() throws {
        let alarm = try makeAlarm(isEnabled: false)
        var state = try AlarmDomainState(alarms: [alarm])

        XCTAssertThrowsError(
            try state.scheduleWakeRun(
                for: alarm.id,
                scheduledFor: Date(timeIntervalSince1970: 1_800_000_000),
                createdAt: Date(timeIntervalSince1970: 1_799_900_000)
            )
        ) { error in
            XCTAssertEqual(error as? AlarmDomainError, .alarmIsDisabled(alarm.id))
        }
    }

    private func makeAlarm(
        id: AlarmID = AlarmID(),
        isEnabled: Bool = true,
        soundID: String = "bright-bells",
        targets: Set<ObjectHuntTarget> = [.mug, .book, .shoes, .plant],
        isSleepTrackingEnabled: Bool = false
    ) throws -> WakeAlarm {
        let schedule = try RepeatingAlarmSchedule(
            time: AlarmLocalTime(hour: 7, minute: 0),
            weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday]
        )
        let mission = try ObjectHuntConfiguration(targetPool: targets)

        return WakeAlarm(
            id: id,
            label: "Wake up",
            isEnabled: isEnabled,
            schedule: .repeating(schedule),
            sound: AlarmSoundSelection(soundID: AlarmSoundID(soundID)),
            wakeMission: .objectHunt(mission),
            isSleepTrackingEnabled: isSleepTrackingEnabled
        )
    }
}

private struct SeededRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state
    }
}

private struct FixedRandomNumberGenerator: RandomNumberGenerator {
    let value: UInt64

    mutating func next() -> UInt64 {
        value
    }
}
