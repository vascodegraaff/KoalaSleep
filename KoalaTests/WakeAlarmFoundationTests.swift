import XCTest
@testable import Koala

@MainActor
final class WakeAlarmFoundationTests: XCTestCase {
    func testMissionAndSoundRemainIndependentAcrossCodingRoundTrip() throws {
        let request = WakeAlarmRequest(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            label: "Weekday wake-up",
            schedule: .relative(
                time: WakeAlarmTime(hour: 7, minute: 15),
                recurrence: .weekly([.monday, .wednesday, .friday])
            ),
            missionID: "object-hunt-kitchen",
            sound: WakeAlarmSoundSelection(
                id: "soft-chimes",
                resourceName: "koala-alarm-morning-chimes-v2.wav"
            )
        )

        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(WakeAlarmRequest.self, from: data)

        XCTAssertEqual(decoded, request)
        XCTAssertEqual(decoded.missionID, "object-hunt-kitchen")
        XCTAssertEqual(decoded.sound.id, "soft-chimes")
    }

    func testRequestValidationRejectsEmptyRepeatingDays() {
        let request = WakeAlarmRequest(
            schedule: .relative(
                time: WakeAlarmTime(hour: 7, minute: 0),
                recurrence: .weekly([])
            ),
            missionID: "object-hunt"
        )

        XCTAssertThrowsError(try request.validate()) { error in
            XCTAssertEqual(error as? WakeAlarmServiceError, .emptyWeeklyRecurrence)
        }
    }

    func testRouteQueueCoalescesRepeatedAlarmAndKeepsFIFOOrder() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PendingWakeRouteSignalStore(userDefaultsSuiteName: suiteName)

        let firstAlarmID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let secondAlarmID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let firstSignal = PendingWakeRouteSignal(
            id: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!,
            alarmID: firstAlarmID,
            missionID: "object-hunt-bedroom",
            soundID: "soft-chimes",
            createdAt: Date(timeIntervalSince1970: 1),
            origin: .alarmSystemAction
        )
        let secondSignal = PendingWakeRouteSignal(
            id: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!,
            alarmID: secondAlarmID,
            missionID: "object-hunt-kitchen",
            soundID: "sunrise-bells",
            createdAt: Date(timeIntervalSince1970: 2),
            origin: .alarmSystemAction
        )
        let replacement = PendingWakeRouteSignal(
            id: UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!,
            alarmID: firstAlarmID,
            missionID: "object-hunt-living-room",
            soundID: "deep-pulse",
            createdAt: Date(timeIntervalSince1970: 3),
            origin: .alarmSystemAction
        )

        try await store.publish(firstSignal)
        try await store.publish(secondSignal)
        try await store.publish(replacement)

        let pendingSignals = try await store.pendingSignals()
        let firstConsumedSignal = try await store.consumeNext()
        let replacementConsumedSignal = try await store.consume(alarmID: firstAlarmID)
        let remainingSignals = try await store.pendingSignals()

        XCTAssertEqual(pendingSignals, [secondSignal, replacement])
        XCTAssertEqual(firstConsumedSignal, secondSignal)
        XCTAssertEqual(replacementConsumedSignal, replacement)
        XCTAssertTrue(remainingSignals.isEmpty)
    }

    func testPublishingRealAlarmRecoversFromCorruptStaleQueue() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storageKey = "pending"
        defaults.set(Data("not-json".utf8), forKey: storageKey)
        let store = PendingWakeRouteSignalStore(
            userDefaultsSuiteName: suiteName,
            storageKey: storageKey
        )
        let signal = PendingWakeRouteSignal(
            alarmID: UUID(),
            missionID: "object-hunt",
            soundID: "system-default",
            origin: .alarmSystemAction
        )

        try await store.publish(signal)

        let pendingSignals = try await store.pendingSignals()
        XCTAssertEqual(pendingSignals, [signal])
    }

    func testPeekKeepsRouteDurableUntilExactSignalIsAcknowledged() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PendingWakeRouteSignalStore(userDefaultsSuiteName: suiteName)
        let signal = PendingWakeRouteSignal(
            alarmID: UUID(),
            missionID: "object-hunt",
            soundID: "system-default",
            origin: .alarmSystemAction
        )

        try await store.publish(signal)

        let firstPeek = try await store.peekNext()
        let secondPeek = try await store.peekNext()
        let didAcknowledge = try await store.acknowledge(signalID: signal.id)
        let afterAcknowledge = try await store.peekNext()
        let duplicateAcknowledge = try await store.acknowledge(signalID: signal.id)

        XCTAssertEqual(firstPeek, signal)
        XCTAssertEqual(secondPeek, signal)
        XCTAssertTrue(didAcknowledge)
        XCTAssertNil(afterAcknowledge)
        XCTAssertFalse(duplicateAcknowledge)
    }

    func testOnboardingAlarmRouteIsDisposableAndSeparateFromWakeRunQueue() async throws {
        let suiteName = "koala.tests.pending-onboarding-alarm.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let onboardingStore = PendingOnboardingAlarmTestSignalStore(
            userDefaultsSuiteName: suiteName
        )
        let wakeRouteStore = PendingWakeRouteSignalStore(
            userDefaultsSuiteName: suiteName
        )
        let signal = PendingOnboardingAlarmTestSignal(
            alarmID: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            missionID: "object-hunt:book",
            soundID: "deep-pulse",
            createdAt: Date(timeIntervalSince1970: 4)
        )

        try await onboardingStore.publish(signal)

        let pendingSignal = try await onboardingStore.pendingSignal()
        let productionSignals = try await wakeRouteStore.pendingSignals()
        let consumedSignal = try await onboardingStore.consume()
        let remainingSignal = try await onboardingStore.pendingSignal()

        XCTAssertEqual(pendingSignal, signal)
        XCTAssertTrue(productionSignals.isEmpty)
        XCTAssertEqual(consumedSignal, signal)
        XCTAssertNil(remainingSignal)
    }

    func testRhythmProgressRequiresFiveConsistentNightsForWeeklyGoal() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let nights = try (20...24).map {
            try rhythmNight(wakeDay: $0, wakeMinuteOffset: 0)
        }

        let progress = RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: [],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 5)
        XCTAssertTrue(progress.isWeeklyGoalComplete)
        XCTAssertEqual(progress.weekStreak, 1)
    }

    func testRhythmProgressCombinesTrackingAndAlarmWithoutDoubleCountingDay() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let nights = try (20...23).map {
            try rhythmNight(wakeDay: $0, wakeMinuteOffset: 0)
        }
        let thursdayAlarm = try completedWakeRun(
            scheduledFor: rhythmDate(year: 2026, month: 7, day: 23, hour: 7, minute: 15),
            completionDelay: 5 * 60
        )
        let fridayAlarm = try completedWakeRun(
            scheduledFor: rhythmDate(year: 2026, month: 7, day: 24, hour: 7, minute: 15),
            completionDelay: 12 * 60
        )

        let progress = RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: [thursdayAlarm, fridayAlarm],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 5)
        XCTAssertEqual(progress.qualifyingDays.count, 5)
    }

    func testRhythmProgressRejectsLateAlarmAndOffScheduleNight() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let offScheduleNight = try rhythmNight(
            wakeDay: 23,
            wakeMinuteOffset: 75
        )
        let lateAlarm = try completedWakeRun(
            scheduledFor: rhythmDate(year: 2026, month: 7, day: 24, hour: 7, minute: 15),
            completionDelay: 31 * 60
        )

        let progress = RhythmProgressEvaluator.progress(
            nights: [offScheduleNight],
            wakeRuns: [lateAlarm],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 0)
        XCTAssertFalse(progress.isWeeklyGoalComplete)
        XCTAssertEqual(progress.weekStreak, 0)
    }

    func testRhythmProgressCountsConsecutiveCompletedWeeks() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let nights = try (15...24).map {
            try rhythmNight(wakeDay: $0, wakeMinuteOffset: 0)
        }

        let progress = RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: [],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 5)
        XCTAssertEqual(progress.weekStreak, 2)
    }

    func testBrandNewRhythmIsNeverBehindPace() throws {
        let progress = RhythmProgressEvaluator.progress(
            nights: [],
            wakeRuns: [],
            settings: AlarmSettings(),
            now: try rhythmDate(year: 2026, month: 7, day: 24, hour: 12),
            calendar: rhythmCalendar
        )

        XCTAssertFalse(progress.isBehindPace)
    }

    private var rhythmCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    private func rhythmDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0
    ) throws -> Date {
        try XCTUnwrap(
            rhythmCalendar.date(
                from: DateComponents(
                    year: year,
                    month: month,
                    day: day,
                    hour: hour,
                    minute: minute
                )
            )
        )
    }

    private func rhythmNight(
        wakeDay: Int,
        wakeMinuteOffset: Int
    ) throws -> SleepNight {
        let wakeTarget = try rhythmDate(
            year: 2026,
            month: 7,
            day: wakeDay,
            hour: 7,
            minute: 15
        )
        let wakeTime = wakeTarget.addingTimeInterval(
            TimeInterval(wakeMinuteOffset * 60)
        )
        let bedtime = wakeTime.addingTimeInterval(-8 * 60 * 60)

        return SleepNight(
            date: rhythmCalendar.startOfDay(for: wakeTime),
            bedtime: bedtime,
            wakeTime: wakeTime,
            quality: 80,
            disturbances: 0,
            factors: [],
            note: "",
            source: .phone
        )
    }

    private func completedWakeRun(
        scheduledFor: Date,
        completionDelay: TimeInterval
    ) throws -> WakeRun {
        let alarm = WakeAlarm(
            label: "Rhythm test",
            schedule: .oneTime(OneTimeAlarmSchedule(fireDate: scheduledFor)),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("test")),
            wakeMission: .objectHunt(.allV1Targets)
        )
        var state = try AlarmDomainState(alarms: [alarm])
        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: scheduledFor,
            createdAt: scheduledFor
        )
        try state.transitionWakeRun(
            withID: run.id,
            to: .ringing,
            at: scheduledFor
        )
        try state.transitionWakeRun(
            withID: run.id,
            to: .mission,
            at: scheduledFor
        )
        try state.completeWakeRun(
            withID: run.id,
            verificationOutcome: .verifiedOnline,
            at: scheduledFor.addingTimeInterval(completionDelay)
        )
        return try XCTUnwrap(state.wakeRun(withID: run.id))
    }
}
