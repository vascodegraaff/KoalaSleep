import XCTest
@testable import Koala

@MainActor
final class MissionSelectionIntegrationTests: XCTestCase {
    nonisolated(unsafe) private var defaults: UserDefaults!
    nonisolated(unsafe) private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "MissionSelectionIntegrationTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testEmptyObjectSelectionCannotProduceOrPersistAlarm() throws {
        var draft = WakeAlarmDraft(
            alarm: nil,
            now: Date(timeIntervalSince1970: 2_000),
            calendar: calendar
        )
        draft.objectHuntTargets = []

        XCTAssertNil(draft.makeAlarm(id: AlarmID(), calendar: calendar))
        XCTAssertThrowsError(try ObjectHuntConfiguration(targetPool: [])) { error in
            XCTAssertEqual(error as? AlarmDomainError, .emptyObjectHuntPool)
        }

        let store = makeWakeAlarmStore()
        XCTAssertTrue(store.alarms.isEmpty)
        XCTAssertNil(defaults.data(forKey: "wake-alarms"))
    }

    func testSingleSelectedTargetIsAlwaysChosen() throws {
        let alarm = try makeAlarm(targets: [.mug])
        var state = try AlarmDomainState(alarms: [alarm])
        var generator = DeterministicRandomNumberGenerator()
        var selectedTargets: [ObjectHuntTarget] = []

        for index in 0..<3 {
            let run = try state.scheduleWakeRun(
                for: alarm.id,
                scheduledFor: Date(timeIntervalSince1970: 3_000 + Double(index)),
                createdAt: Date(timeIntervalSince1970: 2_900 + Double(index)),
                using: &generator
            )
            selectedTargets.append(try objectHuntOccurrence(from: run).selectedTarget)
        }

        XCTAssertEqual(selectedTargets, [.mug, .mug, .mug])
    }

    func testManySelectedTargetsStayInsidePoolAndAvoidImmediateRepeats() throws {
        let targetPool: Set<ObjectHuntTarget> = [.book, .mug, .plant]
        let alarm = try makeAlarm(targets: targetPool)
        var state = try AlarmDomainState(alarms: [alarm])
        var generator = DeterministicRandomNumberGenerator()
        var selectedTargets: [ObjectHuntTarget] = []

        for index in 0..<8 {
            let run = try state.scheduleWakeRun(
                for: alarm.id,
                scheduledFor: Date(timeIntervalSince1970: 4_000 + Double(index)),
                createdAt: Date(timeIntervalSince1970: 3_900 + Double(index)),
                using: &generator
            )
            selectedTargets.append(try objectHuntOccurrence(from: run).selectedTarget)
        }

        XCTAssertTrue(selectedTargets.allSatisfy { targetPool.contains($0) })
        XCTAssertTrue(
            zip(selectedTargets, selectedTargets.dropFirst())
                .allSatisfy { pair in pair.0 != pair.1 }
        )
    }

    func testSelectedQuestPoolPersistsAndAvoidsImmediateMissionRepeats() throws {
        let selection = try WakeMissionSelection.combining([
            .makeBed,
            .handstand(.provisionalDefault)
        ])
        let encoded = try JSONEncoder().encode(selection)
        XCTAssertEqual(
            try JSONDecoder().decode(WakeMissionSelection.self, from: encoded),
            selection
        )

        let alarm = WakeAlarm(
            label: "Quest rotation",
            schedule: .oneTime(.init(fireDate: Date(timeIntervalSince1970: 9_000))),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: selection
        )
        var state = try AlarmDomainState(alarms: [alarm])
        var generator = DeterministicRandomNumberGenerator()
        var occurrences: [WakeMissionIdentifier] = []

        for index in 0..<6 {
            let run = try state.scheduleWakeRun(
                for: alarm.id,
                scheduledFor: Date(timeIntervalSince1970: 9_000 + Double(index)),
                createdAt: Date(timeIntervalSince1970: 8_900 + Double(index)),
                using: &generator
            )
            switch run.wakeMission {
            case .makeBed:
                occurrences.append(.makeBed)
            case .handstand:
                occurrences.append(.handstand)
            case .objectHunt:
                XCTFail("Object Hunt was not selected.")
            }
        }

        XCTAssertEqual(occurrences.count, 6)
        XCTAssertTrue(
            occurrences.allSatisfy { [.makeBed, .handstand].contains($0) }
        )
        XCTAssertTrue(
            zip(occurrences, occurrences.dropFirst())
                .allSatisfy { pair in pair.0 != pair.1 }
        )
    }

    func testConfiguredPoolAndChosenOccurrenceSurviveRelaunch() throws {
        let targetPool: Set<ObjectHuntTarget> = [.book, .keys, .waterBottle]
        let fireDate = Date(timeIntervalSince1970: 5_000)
        let alarm = try makeAlarm(targets: targetPool, fireDate: fireDate)
        let originalStore = makeWakeAlarmStore()
        try originalStore.add(alarm)

        let restoredConfigurationStore = makeWakeAlarmStore()
        let restoredAlarm = try XCTUnwrap(
            restoredConfigurationStore.alarm(withID: alarm.id)
        )
        guard case let .objectHunt(configuration) = restoredAlarm.wakeMission else {
            return XCTFail("Expected the persisted Object Hunt configuration.")
        }
        XCTAssertEqual(configuration.targetPool, targetPool)

        let run = try restoredConfigurationStore.beginMission(
            for: alarm.id,
            scheduledFor: fireDate,
            at: fireDate.addingTimeInterval(1)
        )
        let selectedOccurrence = try objectHuntOccurrence(from: run)
        XCTAssertEqual(selectedOccurrence.configuration.targetPool, targetPool)
        XCTAssertTrue(targetPool.contains(selectedOccurrence.selectedTarget))

        let restoredRunStore = makeWakeAlarmStore()
        let restoredRun = try XCTUnwrap(restoredRunStore.wakeRun(withID: run.id))
        XCTAssertEqual(restoredRun, run)
        XCTAssertEqual(restoredRunStore.activeWakeRun, run)
        XCTAssertEqual(
            try objectHuntOccurrence(from: restoredRun).selectedTarget,
            selectedOccurrence.selectedTarget
        )
    }

    func testPreviewCapabilityCannotCompleteStopOrAwardLiveMission() {
        let wakeAlarmStore = makeWakeAlarmStore()
        let progressionStore = makeProgressionStore()
        let completionStore = makeCompletionStore()
        var previewDismissals = 0
        var alarmStopRequests = 0

        // This initializer is a compile-time capability boundary: preview callers can
        // provide only a dismissal callback, never a wake-run completion or emergency
        // callback that can reach alarm persistence, system stopping, or progression.
        _ = ObjectHuntMissionView(
            previewing: .book,
            availableTargets: [.book]
        ) {
            previewDismissals += 1
        }

        let mode = ObjectHuntMissionPresentationMode.preview(.book)
        switch mode.completionDisposition {
        case .dismissPreview:
            previewDismissals += 1
        case .finishWakeRun:
            alarmStopRequests += 1
            XCTFail("Preview mode must never route into live wake completion.")
        }

        XCTAssertEqual(previewDismissals, 1)
        XCTAssertEqual(alarmStopRequests, 0)
        XCTAssertTrue(wakeAlarmStore.state.wakeRuns.isEmpty)
        XCTAssertEqual(progressionStore.totalXP, 0)
        XCTAssertTrue(completionStore.records.isEmpty)
    }

    func testDuplicateLiveCompletionPersistsStateRecordAndXPExactlyOnce() throws {
        let fireDate = Date(timeIntervalSince1970: 6_000)
        let firstCompletionDate = fireDate.addingTimeInterval(10)
        let duplicateCompletionDate = fireDate.addingTimeInterval(20)
        let wakeAlarmStore = makeWakeAlarmStore()
        let progressionStore = makeProgressionStore()
        let completionStore = makeCompletionStore()
        let alarm = try makeAlarm(
            targets: [.book, .mug],
            fireDate: fireDate
        )
        try wakeAlarmStore.add(alarm)
        let run = try wakeAlarmStore.beginMission(
            for: alarm.id,
            scheduledFor: fireDate,
            at: fireDate.addingTimeInterval(1)
        )

        let firstResult = try processLiveCompletion(
            runID: run.id,
            at: firstCompletionDate,
            wakeAlarmStore: wakeAlarmStore,
            progressionStore: progressionStore,
            completionStore: completionStore
        )
        let duplicateResult = try processLiveCompletion(
            runID: run.id,
            at: duplicateCompletionDate,
            wakeAlarmStore: wakeAlarmStore,
            progressionStore: progressionStore,
            completionStore: completionStore
        )

        XCTAssertEqual(firstResult.finishedAt, firstCompletionDate)
        XCTAssertEqual(duplicateResult.finishedAt, firstCompletionDate)
        XCTAssertEqual(wakeAlarmStore.state.wakeRuns.count, 1)
        XCTAssertNil(wakeAlarmStore.activeWakeRun)
        XCTAssertEqual(progressionStore.totalXP, XPRewardKind.wakeMission.xpValue)
        XCTAssertEqual(progressionStore.ledger.transactions.count, 1)
        XCTAssertEqual(completionStore.records.count, 1)
        XCTAssertEqual(
            completionStore.record(for: run.id)?.missionAwardedXP,
            XPRewardKind.wakeMission.xpValue
        )

        let restoredWakeAlarmStore = makeWakeAlarmStore()
        let restoredProgressionStore = makeProgressionStore()
        let restoredCompletionStore = makeCompletionStore()
        XCTAssertEqual(
            restoredWakeAlarmStore.wakeRun(withID: run.id)?.finishedAt,
            firstCompletionDate
        )
        XCTAssertEqual(restoredProgressionStore.ledger.transactions.count, 1)
        XCTAssertEqual(restoredProgressionStore.totalXP, XPRewardKind.wakeMission.xpValue)
        XCTAssertEqual(restoredCompletionStore.records.count, 1)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func makeWakeAlarmStore() -> WakeAlarmStore {
        WakeAlarmStore(
            defaults: defaults,
            storageKey: "wake-alarms",
            migrationKey: "wake-alarms-migration",
            calendar: calendar
        )
    }

    private func makeProgressionStore() -> ProgressionStore {
        ProgressionStore(
            defaults: defaults,
            calendar: calendar,
            storageKey: "progression"
        )
    }

    private func makeCompletionStore() -> WakeCompletionStore {
        WakeCompletionStore(
            defaults: defaults,
            storageKey: "wake-completions"
        )
    }

    private func makeAlarm(
        targets: Set<ObjectHuntTarget>,
        fireDate: Date = Date(timeIntervalSince1970: 10_000)
    ) throws -> WakeAlarm {
        WakeAlarm(
            label: "Mission selection test",
            schedule: .oneTime(.init(fireDate: fireDate)),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .objectHunt(
                try ObjectHuntConfiguration(targetPool: targets)
            )
        )
    }

    private func objectHuntOccurrence(from run: WakeRun) throws -> ObjectHuntOccurrence {
        guard case let .objectHunt(occurrence) = run.wakeMission else {
            throw MissionSelectionTestError.expectedObjectHunt
        }
        return occurrence
    }

    private func processLiveCompletion(
        runID: WakeRunID,
        at date: Date,
        wakeAlarmStore: WakeAlarmStore,
        progressionStore: ProgressionStore,
        completionStore: WakeCompletionStore
    ) throws -> WakeRun {
        let completed = try wakeAlarmStore.completeMission(
            runID: runID,
            verificationOutcome: .verifiedOnline,
            at: date
        )
        let sourceEventID = XPSourceEventID.wakeMission(runID: runID)
        let priorXP = progressionStore.awardedXP(sourceEventID: sourceEventID)
        let award = progressionStore.award(
            .wakeMission,
            sourceEventID: sourceEventID,
            at: completed.finishedAt ?? date
        )
        _ = completionStore.recordCompletion(
            runID: runID,
            missionAwardedXP: priorXP ?? award.awardedXP,
            shouldOpenSleepSummary: false,
            at: completed.finishedAt ?? date
        )
        return completed
    }
}

private struct DeterministicRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64 = 0x4B4F_414C_4153_4C50

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005
            &+ 1_442_695_040_888_963_407
        return state
    }
}

private enum MissionSelectionTestError: Error {
    case expectedObjectHunt
}
