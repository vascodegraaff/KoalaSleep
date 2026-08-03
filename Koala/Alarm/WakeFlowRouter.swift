import Foundation
import SwiftUI

@MainActor
final class WakeFlowRouter: ObservableObject {
    @Published private(set) var sleepSummaryRequest: WakeSleepSummaryRequest?
    @Published private(set) var completedNightAchievementRequest: CompletedNightAchievementRequest?
    @Published private(set) var sleepFlowDismissalCount = 0

    func requestSleepSummary(for runID: WakeRunID) {
        sleepSummaryRequest = WakeSleepSummaryRequest(runID: runID)
    }

    func consumeSleepSummaryRequest() {
        sleepSummaryRequest = nil
    }

    func recordCompletedNight(
        completionID: String,
        unlockedAchievementIDsBefore: [String],
        unlockedAchievementIDsAfter: [String]
    ) {
        completedNightAchievementRequest = CompletedNightAchievementRequest(
            completionID: completionID,
            unlockedAchievementIDsBefore: unlockedAchievementIDsBefore,
            unlockedAchievementIDsAfter: unlockedAchievementIDsAfter
        )
    }

    func consumeCompletedNightAchievementRequest() {
        completedNightAchievementRequest = nil
    }

    func notifySleepFlowDismissed() {
        sleepFlowDismissalCount += 1
    }
}

struct WakeSleepSummaryRequest: Identifiable, Equatable {
    let id = UUID()
    let runID: WakeRunID
}

struct CompletedNightAchievementRequest: Equatable {
    let completionID: String
    let unlockedAchievementIDsBefore: [String]
    let unlockedAchievementIDsAfter: [String]
}

extension XPSourceEventID {
    static func wakeMission(runID: WakeRunID) -> XPSourceEventID {
        XPSourceEventID("wake-run:\(runID.rawValue.uuidString):mission")
    }

    static func wakeCheck(runID: WakeRunID) -> XPSourceEventID {
        XPSourceEventID("wake-run:\(runID.rawValue.uuidString):wake-check")
    }

    static func morningCheckIn(runID: WakeRunID) -> XPSourceEventID {
        XPSourceEventID("wake-run:\(runID.rawValue.uuidString):check-in")
    }

    static func completeNight(runID: WakeRunID) -> XPSourceEventID {
        XPSourceEventID("wake-run:\(runID.rawValue.uuidString):complete-night")
    }

    static func sleepSession(startedAt date: Date) -> XPSourceEventID {
        XPSourceEventID(
            "sleep-session:\(Int64(date.timeIntervalSinceReferenceDate * 1_000))"
        )
    }
}
