import Foundation

/// Persists the post-sleep achievement presentation ledger.
///
/// A completed night supplies explicit before/after snapshots so achievements earned
/// outside that boundary are never inferred to belong to the night. Pending IDs survive
/// relaunches, while an ID is marked presented when it is dequeued so it cannot appear
/// more than once.
@MainActor
final class AchievementPresentationStore: ObservableObject {
    @Published private(set) var pendingAchievementIDs: [String]
    private(set) var presentedAchievementIDs: Set<String>
    private(set) var processedCompletionIDs: Set<String>

    private struct Envelope: Codable {
        static let currentSchemaVersion = 1

        let schemaVersion: Int
        var pendingAchievementIDs: [String]
        var presentedAchievementIDs: Set<String>
        var processedCompletionIDs: Set<String>
    }

    private let defaults: UserDefaults
    private let storageKey: String

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "koala.achievement-presentations.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey

        guard let data = defaults.data(forKey: storageKey) else {
            pendingAchievementIDs = []
            presentedAchievementIDs = []
            processedCompletionIDs = []
            return
        }

        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
           envelope.schemaVersion == Envelope.currentSchemaVersion {
            pendingAchievementIDs = envelope.pendingAchievementIDs
            presentedAchievementIDs = envelope.presentedAchievementIDs
            processedCompletionIDs = envelope.processedCompletionIDs
        } else {
            defaults.set(data, forKey: "\(storageKey).corrupt-backup")
            pendingAchievementIDs = []
            presentedAchievementIDs = []
            processedCompletionIDs = []
        }
    }

    static func makeForLaunch() -> AchievementPresentationStore {
        guard AppConfiguration.isUITest else {
            return AchievementPresentationStore()
        }

        // KoalaStore clears this isolated suite before ContentView is created. Sharing
        // it keeps the journey deterministic without touching a user's presentation
        // ledger or leaking a previously presented achievement into another UI test.
        let suite = UserDefaults(suiteName: "koala.uitest") ?? .standard
        let store = AchievementPresentationStore(defaults: suite)

        if AppConfiguration.seedDemo,
           let firstVerifiedWakeQuest = WakeAlarmDemoFixture.runs.max(
               by: { $0.dayOffset < $1.dayOffset }
           ) {
            let eventID = "wake-quest:\(firstVerifiedWakeQuest.id.rawValue.uuidString)"
            store.recordUnlockEvent(
                eventID: eventID,
                achievementIDs: ["first-wake-quest"]
            )
            _ = store.takeNextAchievementID()
        }

        return store
    }

    /// Records achievements newly unlocked by one completed night, in the canonical
    /// order supplied by `Achievement.all(for:)`. Reprocessing the same completion is
    /// harmless, including after a relaunch.
    func recordCompletedNight(
        completionID: String,
        unlockedAchievementIDsBefore: [String],
        unlockedAchievementIDsAfter: [String]
    ) {
        guard !processedCompletionIDs.contains(completionID) else { return }

        let unlockedBefore = Set(unlockedAchievementIDsBefore)
        var queuedOrPresented = presentedAchievementIDs
        queuedOrPresented.formUnion(pendingAchievementIDs)

        var uniqueAfter: Set<String> = []
        let newlyUnlocked = unlockedAchievementIDsAfter.filter { achievementID in
            uniqueAfter.insert(achievementID).inserted
                && !unlockedBefore.contains(achievementID)
                && !queuedOrPresented.contains(achievementID)
        }

        processedCompletionIDs.insert(completionID)
        pendingAchievementIDs.append(contentsOf: newlyUnlocked)
        save()
    }

    /// Records achievements earned at a non-sleep boundary, such as completing the
    /// first verified Morning Quest. Both the event and badge IDs are idempotent.
    func recordUnlockEvent(
        eventID: String,
        achievementIDs: [String]
    ) {
        guard !processedCompletionIDs.contains(eventID) else { return }

        var queuedOrPresented = presentedAchievementIDs
        queuedOrPresented.formUnion(pendingAchievementIDs)
        var uniqueIDs: Set<String> = []
        let newlyUnlocked = achievementIDs.filter { achievementID in
            uniqueIDs.insert(achievementID).inserted
                && !queuedOrPresented.contains(achievementID)
        }

        processedCompletionIDs.insert(eventID)
        pendingAchievementIDs.append(contentsOf: newlyUnlocked)
        save()
    }

    /// Claims the next pending presentation exactly once.
    func takeNextAchievementID() -> String? {
        guard !pendingAchievementIDs.isEmpty else { return nil }

        let achievementID = pendingAchievementIDs.removeFirst()
        presentedAchievementIDs.insert(achievementID)
        save()
        return achievementID
    }

    private func save() {
        let envelope = Envelope(
            schemaVersion: Envelope.currentSchemaVersion,
            pendingAchievementIDs: pendingAchievementIDs,
            presentedAchievementIDs: presentedAchievementIDs,
            processedCompletionIDs: processedCompletionIDs
        )
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
