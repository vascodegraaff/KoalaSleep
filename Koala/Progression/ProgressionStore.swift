import Foundation

@MainActor
final class ProgressionStore: ObservableObject {
    @Published private(set) var ledger: XPTransactionLedger

    private struct Envelope: Codable {
        static let currentSchemaVersion = 1

        let schemaVersion: Int
        let ledger: XPTransactionLedger
    }

    private let defaults: UserDefaults
    private let storageKey: String
    private let calendar: Calendar

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        storageKey: String = "koala.progression-ledger.v1"
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.storageKey = storageKey

        guard let data = defaults.data(forKey: storageKey) else {
            ledger = XPTransactionLedger()
            return
        }

        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
           envelope.schemaVersion == Envelope.currentSchemaVersion {
            ledger = envelope.ledger
        } else if let legacyLedger = try? JSONDecoder().decode(XPTransactionLedger.self, from: data) {
            // Preserve XP and exact-once source IDs from builds that stored the raw
            // ledger before persistence became schema-versioned.
            ledger = legacyLedger
            persist(legacyLedger)
        } else {
            // Never destroy the only copy of unreadable progression data. Keep a
            // recovery blob before a future award replaces the primary value.
            defaults.set(data, forKey: "\(storageKey).corrupt-backup")
            ledger = XPTransactionLedger()
        }
    }

    static func makeForLaunch() -> ProgressionStore {
        guard AppConfiguration.isUITest else { return ProgressionStore() }

        let suiteName = "koala.uitest.progression"
        let suite = UserDefaults(suiteName: suiteName) ?? .standard
        suite.removePersistentDomain(forName: suiteName)
        let store = ProgressionStore(defaults: suite)

        if AppConfiguration.seedDemo {
            _ = store.award(.quest, sourceEventID: XPSourceEventID("uitest:quest"))
            _ = store.award(.sleepTracking, sourceEventID: XPSourceEventID("uitest:tracking"))
            _ = store.award(.wakeMission, sourceEventID: XPSourceEventID("uitest:wake-mission"))
        }
        return store
    }

    var totalXP: Int {
        ledger.totalXP
    }

    var levelProgress: XPLevelProgress {
        XPLevelRules.progress(for: totalXP)
    }

    var currentWeekXP: Int {
        xp(inWeekContaining: Date())
    }

    var transactions: [XPTransaction] {
        ledger.transactions
    }

    func xp(on date: Date) -> Int {
        ledger.xp(for: dayID(for: date))
    }

    func xp(inWeekContaining date: Date) -> Int {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return xp(on: date)
        }

        var total = 0
        var cursor = interval.start
        while cursor < interval.end {
            total += xp(on: cursor)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursor) else {
                break
            }
            cursor = nextDay
        }
        return total
    }

    func hasAward(sourceEventID: XPSourceEventID) -> Bool {
        ledger.transaction(for: sourceEventID) != nil
    }

    func awardedXP(sourceEventID: XPSourceEventID) -> Int? {
        ledger.transaction(for: sourceEventID)?.awardedXP
    }

    @discardableResult
    func award(
        _ rewardKind: XPRewardKind,
        sourceEventID: XPSourceEventID,
        at date: Date = Date()
    ) -> XPAwardResult {
        let result = ledger.award(
            rewardKind,
            for: dayID(for: date),
            sourceEventID: sourceEventID
        )
        save()
        return result
    }

    private func dayID(for date: Date) -> ProgressionDayID {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return ProgressionDayID(
            String(
                format: "%04d-%02d-%02d",
                components.year ?? 0,
                components.month ?? 0,
                components.day ?? 0
            )
        )
    }

    private func save() {
        persist(ledger)
    }

    private func persist(_ ledger: XPTransactionLedger) {
        let envelope = Envelope(
            schemaVersion: Envelope.currentSchemaVersion,
            ledger: ledger
        )
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
