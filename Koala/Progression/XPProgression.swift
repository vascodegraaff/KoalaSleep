import Foundation

enum XPRewardKind: String, CaseIterable, Codable, Sendable {
    case quest
    case sleepTracking
    case wakeMission
    case wakeCheck
    case morningCheckIn
    case completeNightBonus

    var xpValue: Int {
        switch self {
        case .quest:
            10
        case .sleepTracking:
            10
        case .wakeMission:
            30
        case .wakeCheck:
            5
        case .morningCheckIn:
            10
        case .completeNightBonus:
            20
        }
    }
}

enum XPProgressionRules {
    static let maximumXPPerDay = 80
}

enum XPLevelRules {
    static let firstLevelXP = 100
    static let additionalXPPerLevel = 25

    static func cumulativeXPRequired(for level: Int) -> Int {
        let normalizedLevel = max(1, level)
        let completedLevels = normalizedLevel - 1
        return completedLevels * firstLevelXP
            + (completedLevels * max(0, completedLevels - 1) / 2) * additionalXPPerLevel
    }

    static func progress(for totalXP: Int) -> XPLevelProgress {
        let normalizedXP = max(0, totalXP)
        var level = 1

        while cumulativeXPRequired(for: level + 1) <= normalizedXP {
            level += 1
        }

        return XPLevelProgress(
            level: level,
            totalXP: normalizedXP,
            levelStartXP: cumulativeXPRequired(for: level),
            nextLevelXP: cumulativeXPRequired(for: level + 1)
        )
    }
}

struct XPLevelProgress: Equatable, Sendable {
    let level: Int
    let totalXP: Int
    let levelStartXP: Int
    let nextLevelXP: Int

    var xpIntoLevel: Int {
        totalXP - levelStartXP
    }

    var xpNeededForNextLevel: Int {
        nextLevelXP - totalXP
    }

    var fraction: Double {
        let span = max(1, nextLevelXP - levelStartXP)
        return min(1, max(0, Double(xpIntoLevel) / Double(span)))
    }
}

struct ProgressionDayID: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(_ rawValue: String) {
        self.init(rawValue: rawValue)
    }
}

struct XPSourceEventID: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(_ rawValue: String) {
        self.init(rawValue: rawValue)
    }

    static func daily(
        _ namespace: String,
        entityID: String? = nil,
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> XPSourceEventID {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let day = String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
        let entitySuffix = entityID.map { ":\($0)" } ?? ""
        return XPSourceEventID("\(namespace):\(day)\(entitySuffix)")
    }
}

struct XPTransaction: Identifiable, Hashable, Codable, Sendable {
    var id: XPSourceEventID { sourceEventID }

    let sourceEventID: XPSourceEventID
    let dayID: ProgressionDayID
    let rewardKind: XPRewardKind
    let awardedXP: Int

    fileprivate init(
        sourceEventID: XPSourceEventID,
        dayID: ProgressionDayID,
        rewardKind: XPRewardKind,
        awardedXP: Int
    ) {
        self.sourceEventID = sourceEventID
        self.dayID = dayID
        self.rewardKind = rewardKind
        self.awardedXP = awardedXP
    }
}

enum XPAwardStatus: String, Equatable, Sendable {
    case awarded
    case partiallyAwarded
    case dailyCapReached
    case duplicate
}

struct XPAwardResult: Equatable, Sendable {
    let status: XPAwardStatus
    let requestedXP: Int
    let awardedXP: Int
    let dayXP: Int
    let totalXP: Int
    let transaction: XPTransaction
}

struct XPTransactionLedger: Codable, Equatable, Sendable {
    private(set) var transactions: [XPTransaction] = []

    var totalXP: Int {
        transactions.reduce(into: 0) { total, transaction in
            total += transaction.awardedXP
        }
    }

    func xp(for dayID: ProgressionDayID) -> Int {
        transactions.reduce(into: 0) { total, transaction in
            guard transaction.dayID == dayID else { return }
            total += transaction.awardedXP
        }
    }

    func transaction(for sourceEventID: XPSourceEventID) -> XPTransaction? {
        transactions.first { $0.sourceEventID == sourceEventID }
    }

    @discardableResult
    mutating func award(
        _ rewardKind: XPRewardKind,
        for dayID: ProgressionDayID,
        sourceEventID: XPSourceEventID
    ) -> XPAwardResult {
        if let existingTransaction = transaction(for: sourceEventID) {
            return XPAwardResult(
                status: .duplicate,
                requestedXP: rewardKind.xpValue,
                awardedXP: 0,
                dayXP: xp(for: existingTransaction.dayID),
                totalXP: totalXP,
                transaction: existingTransaction
            )
        }

        let currentDayXP = xp(for: dayID)
        let remainingXP = max(0, XPProgressionRules.maximumXPPerDay - currentDayXP)
        let awardedXP = min(rewardKind.xpValue, remainingXP)
        let transaction = XPTransaction(
            sourceEventID: sourceEventID,
            dayID: dayID,
            rewardKind: rewardKind,
            awardedXP: awardedXP
        )
        transactions.append(transaction)

        let status: XPAwardStatus
        if awardedXP == 0 {
            status = .dailyCapReached
        } else if awardedXP < rewardKind.xpValue {
            status = .partiallyAwarded
        } else {
            status = .awarded
        }

        return XPAwardResult(
            status: status,
            requestedXP: rewardKind.xpValue,
            awardedXP: awardedXP,
            dayXP: currentDayXP + awardedXP,
            totalXP: totalXP,
            transaction: transaction
        )
    }
}
