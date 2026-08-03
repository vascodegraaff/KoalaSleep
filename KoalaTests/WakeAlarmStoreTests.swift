import XCTest
@testable import Koala

@MainActor
final class WakeAlarmStoreTests: XCTestCase {
    nonisolated(unsafe) private var defaults: UserDefaults!
    nonisolated(unsafe) private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "WakeAlarmStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testMissionTargetAndStateSurviveStoreRelaunch() throws {
        let store = makeStore()
        let alarm = try makeAlarm()
        try store.add(alarm)

        let run = try store.beginMission(
            for: alarm.id,
            scheduledFor: Date(timeIntervalSince1970: 2_000),
            at: Date(timeIntervalSince1970: 2_001)
        )

        let restored = makeStore()
        XCTAssertEqual(restored.activeWakeRun, run)
        XCTAssertEqual(restored.activeWakeRun?.state, .mission)
        XCTAssertEqual(restored.activeWakeRun?.wakeMission, run.wakeMission)
    }

    func testEditingAlarmPersistsHandstandConfigurationAndBehavior() throws {
        let store = makeStore()
        var alarm = try makeAlarm()
        try store.add(alarm)
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 9,
            holdDurationSeconds: 25,
            supportPolicy: .usualSafePractice
        )

        alarm.isEnabled = false
        alarm.sound = AlarmSoundSelection(soundID: AlarmSoundID("bright-bells"))
        alarm.wakeMission = .handstand(configuration)
        alarm.isSleepTrackingEnabled = true
        try store.update(alarm)

        let restored = try XCTUnwrap(makeStore().alarm(withID: alarm.id))
        XCTAssertEqual(restored, alarm)
        XCTAssertEqual(restored.wakeMission, .handstand(configuration))
        XCTAssertFalse(restored.isEnabled)
        XCTAssertTrue(restored.isSleepTrackingEnabled)
        XCTAssertEqual(restored.sound.soundID, AlarmSoundID("bright-bells"))
    }

    func testDuplicateHandoffReusesPendingRun() throws {
        let store = makeStore()
        let alarm = try makeAlarm()
        try store.add(alarm)

        let first = try store.beginMission(for: alarm.id)
        let second = try store.beginMission(for: alarm.id)

        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(store.pendingWakeRuns.count, 1)
    }

    func testNormalCompletionStillRequiresMissionState() throws {
        let store = makeStore()
        let alarm = try makeAlarm()
        try store.add(alarm)
        let run = try store.prepareWakeRun(for: alarm.id)

        XCTAssertThrowsError(try store.completeMission(runID: run.id))
        XCTAssertEqual(store.activeWakeRun?.state, .scheduled)
    }

    func testUnavailableCloudCompletionPersistsAsIneligibleForQuestXP() throws {
        let store = makeStore()
        let alarm = try makeAlarm()
        try store.add(alarm)
        let run = try store.beginMission(for: alarm.id)

        let completed = try store.completeMission(
            runID: run.id,
            verificationOutcome: .bypassedUnavailable
        )
        let restored = try XCTUnwrap(makeStore().wakeRun(withID: run.id))

        XCTAssertEqual(completed.questVerificationOutcome, .bypassedUnavailable)
        XCTAssertFalse(completed.awardsQuestXP)
        XCTAssertEqual(restored.questVerificationOutcome, .bypassedUnavailable)
        XCTAssertFalse(restored.awardsQuestXP)
    }

    func testDuplicateCompletionCannotRewriteOfflineXPEligibility() throws {
        let store = makeStore()
        let alarm = try makeAlarm()
        try store.add(alarm)
        let run = try store.beginMission(for: alarm.id)

        _ = try store.completeMission(
            runID: run.id,
            verificationOutcome: .bypassedUnavailable
        )
        let duplicate = try store.completeMission(
            runID: run.id,
            verificationOutcome: .verifiedOnline
        )

        XCTAssertEqual(duplicate.questVerificationOutcome, .bypassedUnavailable)
        XCTAssertFalse(duplicate.awardsQuestXP)
    }

    func testDuplicateHandoffAfterTerminalRunRejectsSameScheduledOccurrence() throws {
        let calendar = utcCalendar
        let store = makeStore(calendar: calendar)
        let occurrence = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 20,
                    hour: 7,
                    minute: 0
                )
            )
        )
        let alarm = try makeAlarm(
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 7, minute: 0),
                    weekdays: [.monday]
                )
            )
        )
        try store.add(alarm)
        let firedAt = occurrence.addingTimeInterval(45)
        let run = try store.beginMission(for: alarm.id, scheduledFor: firedAt, at: firedAt)
        try store.completeMission(runID: run.id, at: firedAt.addingTimeInterval(30))

        XCTAssertEqual(run.scheduledFor, occurrence)
        XCTAssertThrowsError(
            try store.beginMission(
                for: alarm.id,
                scheduledFor: occurrence.addingTimeInterval(90),
                at: occurrence.addingTimeInterval(90)
            )
        ) { error in
            guard let storeError = error as? WakeAlarmStoreError,
                  case let .duplicateTerminalHandoff(existingRunID) = storeError
            else {
                return XCTFail("Expected duplicate terminal handoff, got \(error)")
            }
            XCTAssertEqual(existingRunID, run.id)
        }
        XCTAssertEqual(store.state.wakeRuns.count, 1)
    }

    func testReschedulingSameAlarmWithinTwoHoursCreatesNewOccurrence() throws {
        let calendar = utcCalendar
        let store = makeStore(calendar: calendar)
        let firstOccurrence = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 20,
                    hour: 7,
                    minute: 0
                )
            )
        )
        let secondOccurrence = firstOccurrence.addingTimeInterval(60 * 60)
        var alarm = try makeAlarm(
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 7, minute: 0),
                    weekdays: [.monday]
                )
            )
        )
        try store.add(alarm)

        let firstRun = try store.beginMission(
            for: alarm.id,
            scheduledFor: firstOccurrence.addingTimeInterval(30),
            at: firstOccurrence.addingTimeInterval(30)
        )
        try store.completeMission(
            runID: firstRun.id,
            at: firstOccurrence.addingTimeInterval(90)
        )

        alarm.schedule = .repeating(
            try RepeatingAlarmSchedule(
                time: AlarmLocalTime(hour: 8, minute: 0),
                weekdays: [.monday]
            )
        )
        try store.update(alarm)

        let secondRun = try store.beginMission(
            for: alarm.id,
            scheduledFor: secondOccurrence.addingTimeInterval(30),
            at: secondOccurrence.addingTimeInterval(30)
        )

        XCTAssertNotEqual(secondRun.id, firstRun.id)
        XCTAssertEqual(firstRun.scheduledFor, firstOccurrence)
        XCTAssertEqual(secondRun.scheduledFor, secondOccurrence)
        XCTAssertEqual(store.state.wakeRuns.count, 2)
    }

    func testDeletingLastAlarmDoesNotCauseLegacyRemigration() throws {
        let store = makeStore()
        try store.migrateLegacyAlarmIfNeeded(from: AlarmSettings())
        let alarmID = try XCTUnwrap(store.alarms.first?.id)
        try store.remove(id: alarmID)

        let restored = makeStore()
        try restored.migrateLegacyAlarmIfNeeded(from: AlarmSettings())

        XCTAssertTrue(restored.alarms.isEmpty)
    }

    func testUnreadableAlarmStateIsPreservedForRecovery() {
        let corruptData = Data("not-alarm-state".utf8)
        defaults.set(corruptData, forKey: "state")

        let store = makeStore()

        XCTAssertTrue(store.alarms.isEmpty)
        XCTAssertEqual(
            defaults.data(forKey: "state.corrupt-backup"),
            corruptData
        )
    }

    func testNextOccurrenceChoosesSoonestEnabledAlarm() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let store = makeStore(calendar: calendar)
        let later = try makeAlarm(
            label: "Later",
            schedule: .oneTime(.init(fireDate: now.addingTimeInterval(600)))
        )
        let sooner = try makeAlarm(
            label: "Sooner",
            schedule: .oneTime(.init(fireDate: now.addingTimeInterval(60)))
        )
        try store.add(later)
        try store.add(sooner)

        let upcoming = [later, sooner].compactMap { alarm in
            store.nextOccurrence(for: alarm, after: now).map {
                UpcomingWakeAlarm(alarm: alarm, date: $0)
            }
        }.min { $0.date < $1.date }

        XCTAssertEqual(upcoming?.alarm.id, sooner.id)
    }

    func testExpiredSubscriptionEvidenceRequiresInactiveEntitlementRecord() {
        XCTAssertFalse(
            SubscriptionStore.shouldDisableAlarmsForExpiredSubscription(
                hasEntitlementRecord: false,
                entitlementIsActive: false
            )
        )
        XCTAssertFalse(
            SubscriptionStore.shouldDisableAlarmsForExpiredSubscription(
                hasEntitlementRecord: true,
                entitlementIsActive: true
            )
        )
        XCTAssertTrue(
            SubscriptionStore.shouldDisableAlarmsForExpiredSubscription(
                hasEntitlementRecord: true,
                entitlementIsActive: false
            )
        )
    }

    func testDisablingAllEnabledAlarmsPreservesDefinitionsAndPersists() throws {
        let store = makeStore()
        let enabled = try makeAlarm(label: "Weekday wake-up")
        var alreadyDisabled = try makeAlarm(label: "Weekend wake-up")
        alreadyDisabled.isEnabled = false
        try store.add(enabled)
        try store.add(alreadyDisabled)

        let changed = try store.disableAllEnabledAlarms()

        XCTAssertEqual(changed.map(\.id), [enabled.id])
        XCTAssertTrue(changed.allSatisfy { !$0.isEnabled })
        XCTAssertEqual(store.alarms.map(\.label), [enabled.label, alreadyDisabled.label])
        XCTAssertTrue(store.alarms.allSatisfy { !$0.isEnabled })

        let restored = makeStore()
        XCTAssertTrue(restored.alarms.allSatisfy { !$0.isEnabled })
        XCTAssertEqual(restored.alarm(withID: enabled.id)?.schedule, enabled.schedule)
        XCTAssertEqual(restored.alarm(withID: enabled.id)?.wakeMission, enabled.wakeMission)
    }

    func testDisablingAllEnabledAlarmsIsIdempotent() throws {
        let store = makeStore()
        let alarm = try makeAlarm()
        try store.add(alarm)

        XCTAssertEqual(try store.disableAllEnabledAlarms().map(\.id), [alarm.id])
        XCTAssertTrue(try store.disableAllEnabledAlarms().isEmpty)
    }

    private func makeStore(calendar: Calendar = .current) -> WakeAlarmStore {
        WakeAlarmStore(
            defaults: defaults,
            storageKey: "state",
            migrationKey: "migration",
            calendar: calendar
        )
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    private func makeAlarm(
        label: String = "Wake up",
        schedule: AlarmSchedule? = nil
    ) throws -> WakeAlarm {
        let resolvedSchedule: AlarmSchedule
        if let schedule {
            resolvedSchedule = schedule
        } else {
            resolvedSchedule = .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 7, minute: 15),
                    weekdays: Set(AlarmWeekday.allCases)
                )
            )
        }

        return WakeAlarm(
            label: label,
            schedule: resolvedSchedule,
            sound: AlarmSoundSelection(soundID: AlarmSoundID(AlarmSound.defaultID)),
            wakeMission: .objectHunt(.allV1Targets)
        )
    }
}
