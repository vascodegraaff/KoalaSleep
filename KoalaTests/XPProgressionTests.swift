import Combine
import XCTest
@testable import Koala

final class XPProgressionTests: XCTestCase {
    func testApprovedRewardValues() {
        XCTAssertEqual(XPRewardKind.quest.xpValue, 10)
        XCTAssertEqual(XPRewardKind.sleepTracking.xpValue, 10)
        XCTAssertEqual(XPRewardKind.wakeMission.xpValue, 30)
        XCTAssertEqual(XPRewardKind.wakeCheck.xpValue, 5)
        XCTAssertEqual(XPRewardKind.morningCheckIn.xpValue, 10)
        XCTAssertEqual(XPRewardKind.completeNightBonus.xpValue, 20)
        XCTAssertEqual(XPProgressionRules.maximumXPPerDay, 80)
    }

    func testLevelCurveStartsAtOneHundredAndGrowsByTwentyFive() {
        XCTAssertEqual(XPLevelRules.cumulativeXPRequired(for: 1), 0)
        XCTAssertEqual(XPLevelRules.cumulativeXPRequired(for: 2), 100)
        XCTAssertEqual(XPLevelRules.cumulativeXPRequired(for: 3), 225)
        XCTAssertEqual(XPLevelRules.cumulativeXPRequired(for: 4), 375)
    }

    func testLevelProgressAtBoundary() {
        XCTAssertEqual(
            XPLevelRules.progress(for: 99),
            XPLevelProgress(level: 1, totalXP: 99, levelStartXP: 0, nextLevelXP: 100)
        )
        XCTAssertEqual(
            XPLevelRules.progress(for: 100),
            XPLevelProgress(level: 2, totalXP: 100, levelStartXP: 100, nextLevelXP: 225)
        )
        XCTAssertEqual(XPLevelRules.progress(for: 100).fraction, 0)
        XCTAssertEqual(XPLevelRules.progress(for: 100).xpNeededForNextLevel, 125)
    }

    func testNegativeXPIsNormalizedToLevelOne() {
        XCTAssertEqual(
            XPLevelRules.progress(for: -20),
            XPLevelProgress(level: 1, totalXP: 0, levelStartXP: 0, nextLevelXP: 100)
        )
    }

    func testSourceEventAwardsXPExactlyOnce() {
        let dayID = ProgressionDayID("2026-07-20")
        let sourceEventID = XPSourceEventID("night-1:wake-mission:1")
        var ledger = XPTransactionLedger()

        let firstResult = ledger.award(
            .wakeMission,
            for: dayID,
            sourceEventID: sourceEventID
        )
        let duplicateResult = ledger.award(
            .wakeMission,
            for: dayID,
            sourceEventID: sourceEventID
        )

        XCTAssertEqual(firstResult.status, .awarded)
        XCTAssertEqual(firstResult.awardedXP, 30)
        XCTAssertEqual(duplicateResult.status, .duplicate)
        XCTAssertEqual(duplicateResult.awardedXP, 0)
        XCTAssertEqual(ledger.transactions.count, 1)
        XCTAssertEqual(ledger.totalXP, 30)
    }

    func testDailyCapPartiallyAwardsThenRecordsFullyCappedEvents() {
        let dayID = ProgressionDayID("2026-07-20")
        var ledger = XPTransactionLedger()

        _ = ledger.award(.wakeMission, for: dayID, sourceEventID: XPSourceEventID("wake-1"))
        _ = ledger.award(.wakeMission, for: dayID, sourceEventID: XPSourceEventID("wake-2"))
        let partialResult = ledger.award(
            .wakeMission,
            for: dayID,
            sourceEventID: XPSourceEventID("wake-3")
        )
        let cappedEventID = XPSourceEventID("quest-after-cap")
        let cappedResult = ledger.award(.quest, for: dayID, sourceEventID: cappedEventID)
        let cappedRetry = ledger.award(.quest, for: dayID, sourceEventID: cappedEventID)

        XCTAssertEqual(partialResult.status, .partiallyAwarded)
        XCTAssertEqual(partialResult.requestedXP, 30)
        XCTAssertEqual(partialResult.awardedXP, 20)
        XCTAssertEqual(cappedResult.status, .dailyCapReached)
        XCTAssertEqual(cappedResult.awardedXP, 0)
        XCTAssertEqual(cappedRetry.status, .duplicate)
        XCTAssertEqual(ledger.xp(for: dayID), 80)
        XCTAssertEqual(ledger.totalXP, 80)
        XCTAssertEqual(ledger.transactions.count, 4)
    }

    func testTotalsIncludeAllAwardKinds() {
        let dayID = ProgressionDayID("2026-07-20")
        var ledger = XPTransactionLedger()

        _ = ledger.award(.quest, for: dayID, sourceEventID: XPSourceEventID("quest"))
        _ = ledger.award(.sleepTracking, for: dayID, sourceEventID: XPSourceEventID("tracking"))
        _ = ledger.award(.wakeMission, for: dayID, sourceEventID: XPSourceEventID("mission"))
        _ = ledger.award(.wakeCheck, for: dayID, sourceEventID: XPSourceEventID("wake-check"))
        _ = ledger.award(.morningCheckIn, for: dayID, sourceEventID: XPSourceEventID("check-in"))
        _ = ledger.award(.completeNightBonus, for: dayID, sourceEventID: XPSourceEventID("bonus"))

        XCTAssertEqual(ledger.xp(for: dayID), 80)
        XCTAssertEqual(ledger.totalXP, 80)
    }

    func testDailyCapsAreIndependent() {
        let firstDayID = ProgressionDayID("2026-07-20")
        let secondDayID = ProgressionDayID("2026-07-21")
        var ledger = XPTransactionLedger()

        for index in 1...3 {
            _ = ledger.award(
                .wakeMission,
                for: firstDayID,
                sourceEventID: XPSourceEventID("night-1:mission:\(index)")
            )
            _ = ledger.award(
                .wakeMission,
                for: secondDayID,
                sourceEventID: XPSourceEventID("night-2:mission:\(index)")
            )
        }

        XCTAssertEqual(ledger.xp(for: firstDayID), 80)
        XCTAssertEqual(ledger.xp(for: secondDayID), 80)
        XCTAssertEqual(ledger.totalXP, 160)
    }

    func testCodableRoundTripPreservesLedgerAndIdempotency() throws {
        let dayID = ProgressionDayID("2026-07-20")
        let missionEventID = XPSourceEventID("night-1:wake-mission:1")
        var original = XPTransactionLedger()
        _ = original.award(.sleepTracking, for: dayID, sourceEventID: XPSourceEventID("night-1:tracking"))
        _ = original.award(.wakeMission, for: dayID, sourceEventID: missionEventID)

        let data = try JSONEncoder().encode(original)
        var decoded = try JSONDecoder().decode(XPTransactionLedger.self, from: data)
        let duplicateResult = decoded.award(
            .wakeMission,
            for: dayID,
            sourceEventID: missionEventID
        )

        XCTAssertEqual(decoded, original)
        XCTAssertEqual(duplicateResult.status, .duplicate)
        XCTAssertEqual(decoded.totalXP, 40)
        XCTAssertEqual(decoded.transactions.count, 2)
    }

    func testLeagueStandingsFavorUserOnTieAndCenterTheRankWindow() {
        let standings = KoalaLeagueRules.standings(weeklyXP: 290)
        let user = standings.first(where: \.isUser)
        let focused = KoalaLeagueRules.focusedRows(in: standings)

        XCTAssertEqual(user?.rank, KoalaLeagueRules.promotionRank)
        XCTAssertEqual(focused.count, 5)
        XCTAssertEqual(focused.map(\.rank), [8, 9, 10, 11, 12])
        XCTAssertTrue(focused.contains(where: \.isUser))
    }

    func testLiveLeaderboardConnectionLabelsDoNotCallFailuresPreview() {
        XCTAssertEqual(LiveLeaderboardStore.ConnectionState.preview.label, "Preview")
        XCTAssertEqual(LiveLeaderboardStore.ConnectionState.connecting.label, "Updating")
        XCTAssertEqual(LiveLeaderboardStore.ConnectionState.live.label, "Live")
        XCTAssertEqual(LiveLeaderboardStore.ConnectionState.offline.label, "Offline")
    }

    @MainActor
    func testLiveLeaderboardSyncUsesTheServerWeekWindow() {
        XCTAssertTrue(
            LiveLeaderboardStore.isInWeek("2026-07-20", weekID: "2026-07-20")
        )
        XCTAssertTrue(
            LiveLeaderboardStore.isInWeek("2026-07-26", weekID: "2026-07-20")
        )
        XCTAssertFalse(
            LiveLeaderboardStore.isInWeek("2026-07-19", weekID: "2026-07-20")
        )
        XCTAssertFalse(
            LiveLeaderboardStore.isInWeek("2026-07-27", weekID: "2026-07-20")
        )
    }

    @MainActor
    func testProgressionStoreReportsOnlyXPFromRequestedWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4

        let suiteName = "koala.tests.weekly-xp.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = ProgressionStore(defaults: defaults, calendar: calendar, storageKey: "progression")
        let thisWeek = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 7, day: 22)))
        let previousWeek = try XCTUnwrap(calendar.date(byAdding: .day, value: -7, to: thisWeek))

        _ = store.award(.quest, sourceEventID: XPSourceEventID("this-week"), at: thisWeek)
        _ = store.award(.wakeMission, sourceEventID: XPSourceEventID("previous-week"), at: previousWeek)

        XCTAssertEqual(store.xp(inWeekContaining: thisWeek), 10)
        XCTAssertEqual(store.xp(inWeekContaining: previousWeek), 30)
        XCTAssertEqual(store.totalXP, 40)
    }

    @MainActor
    func testProgressionStorePublishesAwardAndPersistsItAcrossRelaunch() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let suiteName = "koala.tests.live-progression.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storageKey = "progression"
        let awardDate = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 22,
                    hour: 8
                )
            )
        )
        let store = ProgressionStore(
            defaults: defaults,
            calendar: calendar,
            storageKey: storageKey
        )
        var publishedTotals: [Int] = []
        let ledgerObservation = store.$ledger
            .dropFirst()
            .sink { publishedTotals.append($0.totalXP) }

        let result = store.award(
            .wakeMission,
            sourceEventID: XPSourceEventID("live-wake-mission"),
            at: awardDate
        )
        let restored = ProgressionStore(
            defaults: defaults,
            calendar: calendar,
            storageKey: storageKey
        )

        XCTAssertEqual(result.status, .awarded)
        XCTAssertEqual(store.totalXP, 30)
        XCTAssertEqual(publishedTotals, [30])
        XCTAssertEqual(restored.totalXP, 30)
        XCTAssertEqual(restored.xp(on: awardDate), 30)
        withExtendedLifetime(ledgerObservation) {}
    }

    func testRhythmProgressUsesLiveWakeDatesAndCarriesACompletedWeekStreak() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        calendar.firstWeekday = 2
        let date: (Int, Int) throws -> Date = { day, hour in
            try XCTUnwrap(
                calendar.date(
                    from: DateComponents(
                        year: 2026,
                        month: 7,
                        day: day,
                        hour: hour,
                        minute: 15
                    )
                )
            )
        }
        let makeNight: (Int) throws -> SleepNight = { wakeDay in
            let wakeTime = try date(wakeDay, 7)
            return SleepNight(
                // Rhythm must use the actual wake day, not a stale persisted
                // presentation date from a legacy or imported record.
                date: .distantPast,
                bedtime: wakeTime.addingTimeInterval(-8 * 60 * 60),
                wakeTime: wakeTime,
                quality: 80,
                disturbances: 0,
                factors: [],
                note: "",
                source: .phone
            )
        }
        let priorCompletedWeek = try (13...17).map(makeNight)
        let currentPartialWeek = try (20...21).map(makeNight)

        let progress = RhythmProgressEvaluator.progress(
            nights: priorCompletedWeek + currentPartialWeek,
            wakeRuns: [],
            settings: AlarmSettings(
                wakeHour: 7,
                wakeMinute: 15,
                sleepGoalHours: 8
            ),
            now: try date(22, 12),
            calendar: calendar
        )

        XCTAssertEqual(progress.qualifyingDays.count, 7)
        XCTAssertEqual(progress.currentWeekCount, 2)
        XCTAssertEqual(progress.weekStreak, 1)
        XCTAssertFalse(progress.isWeeklyGoalComplete)
    }

    @MainActor
    func testProgressionStoreMigratesLegacyLedgerWithoutLosingExactOnceHistory() throws {
        let suiteName = "koala.tests.progression.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storageKey = "progression"
        let sourceID = XPSourceEventID("legacy-mission")
        var legacy = XPTransactionLedger()
        _ = legacy.award(
            .wakeMission,
            for: ProgressionDayID("2026-07-20"),
            sourceEventID: sourceID
        )
        defaults.set(try JSONEncoder().encode(legacy), forKey: storageKey)

        let store = ProgressionStore(defaults: defaults, storageKey: storageKey)
        let duplicate = store.award(.wakeMission, sourceEventID: sourceID)
        let restored = ProgressionStore(defaults: defaults, storageKey: storageKey)

        XCTAssertEqual(store.totalXP, 30)
        XCTAssertEqual(duplicate.status, .duplicate)
        XCTAssertEqual(restored.totalXP, 30)
        XCTAssertTrue(restored.hasAward(sourceEventID: sourceID))
    }

    @MainActor
    func testProgressionStorePreservesUnreadableBlobForRecovery() throws {
        let suiteName = "koala.tests.progression.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storageKey = "progression"
        let corruptData = Data("not-a-ledger".utf8)
        defaults.set(corruptData, forKey: storageKey)

        let store = ProgressionStore(defaults: defaults, storageKey: storageKey)

        XCTAssertEqual(store.totalXP, 0)
        XCTAssertEqual(
            defaults.data(forKey: "\(storageKey).corrupt-backup"),
            corruptData
        )
    }
}
