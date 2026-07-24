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

struct WakeCompletionRecord: Identifiable, Codable, Equatable, Sendable {
    var id: WakeRunID { runID }

    let runID: WakeRunID
    let createdAt: Date
    let missionAwardedXP: Int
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

    func record(for runID: WakeRunID) -> WakeCompletionRecord? {
        records.first { $0.runID == runID }
    }

    @discardableResult
    func recordCompletion(
        runID: WakeRunID,
        missionAwardedXP: Int,
        shouldOpenSleepSummary: Bool,
        at date: Date = Date()
    ) -> WakeCompletionRecord {
        if let existing = record(for: runID) {
            return existing
        }

        let record = WakeCompletionRecord(
            runID: runID,
            createdAt: date,
            missionAwardedXP: missionAwardedXP,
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

    func pendingCheckIn(since cutoff: Date) -> WakeCompletionRecord? {
        records
            .filter { record in
                record.createdAt >= cutoff && record.checkInState == .pending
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

    private func save() {
        let envelope = Envelope(
            schemaVersion: Envelope.currentSchemaVersion,
            records: records
        )
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
