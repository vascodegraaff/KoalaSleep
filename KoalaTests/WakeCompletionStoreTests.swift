import XCTest
@testable import Koala

@MainActor
final class WakeCompletionStoreTests: XCTestCase {
    nonisolated(unsafe) private var defaults: UserDefaults!
    nonisolated(unsafe) private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "WakeCompletionStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testPendingCheckInSurvivesStoreRelaunch() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 10_000)
        let store = makeStore()

        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: true,
            at: completionDate
        )

        let restored = makeStore()
        let pending = try XCTUnwrap(
            restored.pendingCheckIn(since: completionDate.addingTimeInterval(-1))
        )

        XCTAssertEqual(pending.runID, runID)
        XCTAssertEqual(pending.createdAt, completionDate)
        XCTAssertEqual(pending.missionAwardedXP, 30)
        XCTAssertEqual(pending.checkInState, .pending)
        XCTAssertEqual(pending.sleepSummaryState, .pending)
    }

    func testEnergyAnswerSurvivesStoreRelaunch() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 20_000)
        let store = makeStore()
        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: false,
            at: completionDate
        )

        store.answerCheckIn(runID: runID, energy: 4)

        let restored = makeStore()
        let record = try XCTUnwrap(restored.record(for: runID))
        XCTAssertEqual(record.checkInState, .answered(energy: 4))
        XCTAssertNil(restored.pendingCheckIn(since: completionDate.addingTimeInterval(-1)))
    }

    func testSkippedCheckInSurvivesStoreRelaunch() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 30_000)
        let store = makeStore()
        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: false,
            at: completionDate
        )

        store.skipCheckIn(runID: runID)

        let restored = makeStore()
        let record = try XCTUnwrap(restored.record(for: runID))
        XCTAssertEqual(record.checkInState, .skipped)
        XCTAssertNil(restored.pendingCheckIn(since: completionDate.addingTimeInterval(-1)))
    }

    func testSleepSummaryStaysBlockedUntilCheckInIsResolved() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 40_000)
        let cutoff = completionDate.addingTimeInterval(-1)
        let store = makeStore()
        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: true,
            at: completionDate
        )

        XCTAssertNil(store.pendingSleepSummary(since: cutoff))

        store.answerCheckIn(runID: runID, energy: 5)

        let pendingSummary = try XCTUnwrap(store.pendingSleepSummary(since: cutoff))
        XCTAssertEqual(pendingSummary.runID, runID)
        XCTAssertEqual(pendingSummary.checkInState, .answered(energy: 5))
        XCTAssertEqual(pendingSummary.sleepSummaryState, .pending)
    }

    func testDeliveredSleepSummaryDoesNotReappearAfterRelaunch() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 50_000)
        let cutoff = completionDate.addingTimeInterval(-1)
        let store = makeStore()
        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: true,
            at: completionDate
        )
        store.skipCheckIn(runID: runID)
        XCTAssertEqual(store.pendingSleepSummary(since: cutoff)?.runID, runID)

        store.markSleepSummaryDelivered(runID: runID)

        let restored = makeStore()
        let record = try XCTUnwrap(restored.record(for: runID))
        XCTAssertEqual(record.sleepSummaryState, .delivered)
        XCTAssertNil(restored.pendingSleepSummary(since: cutoff))
    }

    func testPendingWakeCheckSurvivesRelaunchAndBlocksMorningCheckIn() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 60_000)
        let wakeCheckDate = completionDate.addingTimeInterval(10 * 60)
        let store = makeStore()
        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: true,
            wakeCheck: WakeCheckRecord(
                scheduledFor: wakeCheckDate,
                challenge: .make(for: runID)
            ),
            at: completionDate
        )

        let restored = makeStore()
        let pendingWakeCheck = try XCTUnwrap(
            restored.pendingWakeChecks(since: completionDate.addingTimeInterval(-1)).first
        )

        XCTAssertEqual(pendingWakeCheck.runID, runID)
        XCTAssertEqual(pendingWakeCheck.wakeCheck?.scheduledFor, wakeCheckDate)
        XCTAssertEqual(pendingWakeCheck.wakeCheck?.state, .pending)
        XCTAssertNil(restored.pendingCheckIn(since: completionDate.addingTimeInterval(-1)))
        XCTAssertNil(restored.pendingSleepSummary(since: completionDate.addingTimeInterval(-1)))
    }

    func testCompletingWakeCheckUnblocksMorningCheckInAndPersists() throws {
        let runID = WakeRunID()
        let completionDate = Date(timeIntervalSince1970: 70_000)
        let store = makeStore()
        store.recordCompletion(
            runID: runID,
            missionAwardedXP: 30,
            shouldOpenSleepSummary: false,
            wakeCheck: WakeCheckRecord(
                scheduledFor: completionDate.addingTimeInterval(5 * 60),
                challenge: .make(for: runID)
            ),
            at: completionDate
        )

        store.completeWakeCheck(runID: runID, at: completionDate.addingTimeInterval(6 * 60))

        let restored = makeStore()
        XCTAssertEqual(restored.record(for: runID)?.wakeCheck?.state, .completed)
        XCTAssertEqual(
            restored.pendingCheckIn(since: completionDate.addingTimeInterval(-1))?.runID,
            runID
        )
        XCTAssertTrue(
            restored.pendingWakeChecks(since: completionDate.addingTimeInterval(-1)).isEmpty
        )
    }

    func testWakeCheckChallengeIgnoresCaseAndRepeatedWhitespace() {
        let challenge = WakeCheckChallenge(phrase: "Morning Kobi 27")

        XCTAssertTrue(challenge.matches("  morning   kobi 27 "))
        XCTAssertFalse(challenge.matches("Morning Kobi 72"))
    }

    private func makeStore() -> WakeCompletionStore {
        WakeCompletionStore(defaults: defaults, storageKey: "wake-completions")
    }
}
