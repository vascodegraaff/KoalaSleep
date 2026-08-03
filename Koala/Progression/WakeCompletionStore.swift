import Foundation
import SwiftUI

enum WakeCheckInState: Codable, Equatable, Sendable {
    case pending
    case skipped
    case answered(energy: Int)
}

enum WakeSleepSummaryState: String, Codable, Equatable, Sendable {
    case notNeeded
    case pending
    case delivered
}

enum WakeCheckState: String, Codable, Equatable, Sendable {
    case pending
    case completed
    case emergency
    case schedulingFailed

    var allowsMorningCheckIn: Bool {
        self != .pending
    }
}

struct WakeCheckChallenge: Codable, Equatable, Sendable {
    let phrase: String

    static func make(for runID: WakeRunID) -> WakeCheckChallenge {
        let digits = runID.rawValue.uuidString.filter(\.isNumber)
        let suffix = String((digits + "27").prefix(2))
        return WakeCheckChallenge(phrase: "Morning Kobi \(suffix)")
    }

    func matches(_ answer: String) -> Bool {
        normalized(answer) == normalized(phrase)
    }

    private func normalized(_ value: String) -> String {
        value
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}

struct WakeCheckRecord: Codable, Equatable, Sendable {
    let systemAlarmID: UUID
    let scheduledFor: Date
    let challenge: WakeCheckChallenge
    private(set) var state: WakeCheckState
    private(set) var resolvedAt: Date?

    init(
        systemAlarmID: UUID = UUID(),
        scheduledFor: Date,
        challenge: WakeCheckChallenge,
        state: WakeCheckState = .pending,
        resolvedAt: Date? = nil
    ) {
        self.systemAlarmID = systemAlarmID
        self.scheduledFor = scheduledFor
        self.challenge = challenge
        self.state = state
        self.resolvedAt = resolvedAt
    }

    fileprivate mutating func resolve(as state: WakeCheckState, at date: Date) {
        guard self.state == .pending else { return }
        self.state = state
        resolvedAt = date
    }
}

struct WakeCompletionRecord: Identifiable, Codable, Equatable, Sendable {
    var id: WakeRunID { runID }

    let runID: WakeRunID
    let createdAt: Date
    let missionAwardedXP: Int
    private(set) var wakeCheck: WakeCheckRecord?
    private(set) var checkInState: WakeCheckInState
    private(set) var sleepSummaryState: WakeSleepSummaryState

    fileprivate mutating func answer(energy: Int) {
        checkInState = .answered(energy: energy)
    }

    fileprivate mutating func skip() {
        checkInState = .skipped
    }

    fileprivate mutating func markSummaryDelivered() {
        if sleepSummaryState == .pending {
            sleepSummaryState = .delivered
        }
    }

    fileprivate mutating func resolveWakeCheck(
        as state: WakeCheckState,
        at date: Date
    ) {
        wakeCheck?.resolve(as: state, at: date)
    }
}

@MainActor
final class WakeCompletionStore: ObservableObject {
    @Published private(set) var records: [WakeCompletionRecord]

    private struct Envelope: Codable {
        static let currentSchemaVersion = 1

        let schemaVersion: Int
        var records: [WakeCompletionRecord]
    }

    private let defaults: UserDefaults
    private let storageKey: String

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "koala.wake-completions.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey

        guard let data = defaults.data(forKey: storageKey) else {
            records = []
            return
        }

        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
           envelope.schemaVersion == Envelope.currentSchemaVersion {
            records = envelope.records
        } else {
            defaults.set(data, forKey: "\(storageKey).corrupt-backup")
            records = []
        }
    }

    static func makeForLaunch() -> WakeCompletionStore {
        guard AppConfiguration.isUITest else { return WakeCompletionStore() }

        let suiteName = "koala.wake-completions.uitest"
        let suite = UserDefaults(suiteName: suiteName) ?? .standard
        suite.removePersistentDomain(forName: suiteName)
        let store = WakeCompletionStore(defaults: suite)

        if AppConfiguration.seedDemo || AppConfiguration.alarmOnlyStatsSnapshot {
            let fixtures = AppConfiguration.alarmOnlyStatsSnapshot
                ? WakeAlarmDemoFixture.alarmOnlyRuns
                : WakeAlarmDemoFixture.runs

            for (index, fixture) in fixtures.enumerated() {
                let ringingAt = WakeAlarmDemoFixture.ringingDate(for: fixture)
                let finishedAt = ringingAt.addingTimeInterval(fixture.finishDelay)
                let wakeCheck: WakeCheckRecord? = AppConfiguration.alarmOnlyStatsSnapshot
                    ? WakeCheckRecord(
                        scheduledFor: finishedAt.addingTimeInterval(
                            TimeInterval(index == 0 ? 5 : 10) * 60
                        ),
                        challenge: WakeCheckChallenge.make(for: fixture.id)
                    )
                    : nil
                _ = store.recordCompletion(
                    runID: fixture.id,
                    missionAwardedXP: AppConfiguration.alarmOnlyStatsSnapshot
                        ? 0
                        : XPRewardKind.wakeMission.xpValue,
                    shouldOpenSleepSummary: false,
                    wakeCheck: wakeCheck,
                    at: finishedAt
                )
                if let wakeCheck {
                    store.completeWakeCheck(
                        runID: fixture.id,
                        at: wakeCheck.scheduledFor.addingTimeInterval(54)
                    )
                }
                store.answerCheckIn(runID: fixture.id, energy: fixture.energy)
            }
        }

        return store
    }

    func record(for runID: WakeRunID) -> WakeCompletionRecord? {
        records.first { $0.runID == runID }
    }

    @discardableResult
    func recordCompletion(
        runID: WakeRunID,
        missionAwardedXP: Int,
        shouldOpenSleepSummary: Bool,
        wakeCheck: WakeCheckRecord? = nil,
        at date: Date = Date()
    ) -> WakeCompletionRecord {
        if let existing = record(for: runID) {
            return existing
        }

        let record = WakeCompletionRecord(
            runID: runID,
            createdAt: date,
            missionAwardedXP: missionAwardedXP,
            wakeCheck: wakeCheck,
            checkInState: .pending,
            sleepSummaryState: shouldOpenSleepSummary ? .pending : .notNeeded
        )
        records.append(record)
        save()
        return record
    }

    func answerCheckIn(runID: WakeRunID, energy: Int) {
        guard (1...5).contains(energy),
              let index = records.firstIndex(where: { $0.runID == runID })
        else {
            return
        }
        records[index].answer(energy: energy)
        save()
    }

    func skipCheckIn(runID: WakeRunID) {
        guard let index = records.firstIndex(where: { $0.runID == runID }) else { return }
        records[index].skip()
        save()
    }

    func markSleepSummaryDelivered(runID: WakeRunID) {
        guard let index = records.firstIndex(where: { $0.runID == runID }) else { return }
        records[index].markSummaryDelivered()
        save()
    }

    func completeWakeCheck(runID: WakeRunID, at date: Date = Date()) {
        resolveWakeCheck(runID: runID, as: .completed, at: date)
    }

    func endWakeCheckWithEmergency(runID: WakeRunID, at date: Date = Date()) {
        resolveWakeCheck(runID: runID, as: .emergency, at: date)
    }

    func markWakeCheckSchedulingFailed(runID: WakeRunID, at date: Date = Date()) {
        resolveWakeCheck(runID: runID, as: .schedulingFailed, at: date)
    }

    func pendingWakeChecks(since cutoff: Date) -> [WakeCompletionRecord] {
        records
            .filter { record in
                record.createdAt >= cutoff && record.wakeCheck?.state == .pending
            }
            .sorted { lhs, rhs in
                guard let lhsDate = lhs.wakeCheck?.scheduledFor,
                      let rhsDate = rhs.wakeCheck?.scheduledFor
                else {
                    return lhs.createdAt < rhs.createdAt
                }
                return lhsDate < rhsDate
            }
    }

    func pendingCheckIn(since cutoff: Date) -> WakeCompletionRecord? {
        records
            .filter { record in
                record.createdAt >= cutoff
                    && record.checkInState == .pending
                    && (record.wakeCheck?.state.allowsMorningCheckIn ?? true)
            }
            .min { $0.createdAt < $1.createdAt }
    }

    func pendingSleepSummary(since cutoff: Date) -> WakeCompletionRecord? {
        records
            .filter { record in
                record.createdAt >= cutoff
                    && record.checkInState != .pending
                    && record.sleepSummaryState == .pending
            }
            .min { $0.createdAt < $1.createdAt }
    }

    private func resolveWakeCheck(
        runID: WakeRunID,
        as state: WakeCheckState,
        at date: Date
    ) {
        guard state != .pending,
              let index = records.firstIndex(where: { $0.runID == runID }),
              records[index].wakeCheck != nil
        else {
            return
        }
        records[index].resolveWakeCheck(as: state, at: date)
        save()
    }

    private func save() {
        let envelope = Envelope(
            schemaVersion: Envelope.currentSchemaVersion,
            records: records
        )
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
