import XCTest
@testable import Koala

@MainActor
final class AchievementPresentationStoreTests: XCTestCase {
    nonisolated(unsafe) private var defaults: UserDefaults!
    nonisolated(unsafe) private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "AchievementPresentationStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testOnlyAchievementsNewAtCompletedNightAreQueuedInCanonicalOrder() {
        let store = makeStore()

        store.recordCompletedNight(
            completionID: "night-1",
            unlockedAchievementIDsBefore: ["habit-streak", "first-night"],
            unlockedAchievementIDsAfter: [
                "first-night",
                "habit-streak",
                "score-90",
                "deep-1h",
                "score-90",
            ]
        )

        XCTAssertEqual(store.pendingAchievementIDs, ["score-90", "deep-1h"])
    }

    func testProcessedCompletionCannotQueueTwice() {
        let store = makeStore()

        store.recordCompletedNight(
            completionID: "night-1",
            unlockedAchievementIDsBefore: [],
            unlockedAchievementIDsAfter: ["first-night"]
        )
        store.recordCompletedNight(
            completionID: "night-1",
            unlockedAchievementIDsBefore: [],
            unlockedAchievementIDsAfter: ["first-night", "score-90"]
        )

        XCTAssertEqual(store.pendingAchievementIDs, ["first-night"])
    }

    func testPendingQueueSurvivesRelaunchAndDrainsDeterministically() {
        let store = makeStore()
        store.recordCompletedNight(
            completionID: "night-1",
            unlockedAchievementIDsBefore: [],
            unlockedAchievementIDsAfter: ["first-night", "score-90"]
        )

        let restored = makeStore()
        XCTAssertEqual(restored.takeNextAchievementID(), "first-night")
        XCTAssertEqual(restored.takeNextAchievementID(), "score-90")
        XCTAssertNil(restored.takeNextAchievementID())
    }

    func testPresentedAchievementIsNeverQueuedAgainAfterRelaunch() {
        let store = makeStore()
        store.recordCompletedNight(
            completionID: "night-1",
            unlockedAchievementIDsBefore: [],
            unlockedAchievementIDsAfter: ["first-night"]
        )
        XCTAssertEqual(store.takeNextAchievementID(), "first-night")

        let restored = makeStore()
        restored.recordCompletedNight(
            completionID: "night-2",
            unlockedAchievementIDsBefore: [],
            unlockedAchievementIDsAfter: ["first-night"]
        )

        XCTAssertTrue(restored.pendingAchievementIDs.isEmpty)
        XCTAssertNil(restored.takeNextAchievementID())
    }

    func testAchievementUnlockedBeforeNightBoundaryIsNotQueued() {
        let store = makeStore()

        store.recordCompletedNight(
            completionID: "night-1",
            unlockedAchievementIDsBefore: ["routine-pro"],
            unlockedAchievementIDsAfter: ["routine-pro"]
        )

        XCTAssertTrue(store.pendingAchievementIDs.isEmpty)
    }

    func testWakeQuestUnlockEventQueuesBadgeOnlyOnce() {
        let store = makeStore()

        store.recordUnlockEvent(
            eventID: "wake-quest-1",
            achievementIDs: ["first-wake-quest", "first-wake-quest"]
        )
        store.recordUnlockEvent(
            eventID: "wake-quest-2",
            achievementIDs: ["first-wake-quest"]
        )

        XCTAssertEqual(store.pendingAchievementIDs, ["first-wake-quest"])
    }

    private func makeStore() -> AchievementPresentationStore {
        AchievementPresentationStore(
            defaults: defaults,
            storageKey: "achievement-presentations"
        )
    }
}
