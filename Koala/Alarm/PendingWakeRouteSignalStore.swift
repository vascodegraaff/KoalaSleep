import Foundation

enum PendingWakeRouteOrigin: String, Codable, Equatable, Sendable {
    /// Published by either AlarmKit alert action. The system Stop action remains visible,
    /// but it hands off into the same mission-gated app flow as Start Mission.
    case alarmSystemAction
    case alertingAlarmRecovery
}

/// Durable handoff from an AlarmKit App Intent to the app's root router.
///
/// Alarm sound and wake mission identifiers are intentionally independent. The route tells
/// the app which mission to present and which app-owned sound to continue during the mission.
struct PendingWakeRouteSignal: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let alarmID: UUID
    let alertAlarmID: UUID?
    let missionID: String
    let soundID: String
    let snoozesRemaining: Int?
    let createdAt: Date
    let origin: PendingWakeRouteOrigin

    init(
        id: UUID = UUID(),
        alarmID: UUID,
        alertAlarmID: UUID? = nil,
        missionID: String,
        soundID: String,
        snoozesRemaining: Int? = nil,
        createdAt: Date = Date(),
        origin: PendingWakeRouteOrigin
    ) {
        self.id = id
        self.alarmID = alarmID
        self.alertAlarmID = alertAlarmID
        self.missionID = missionID
        self.soundID = soundID
        self.snoozesRemaining = snoozesRemaining
        self.createdAt = createdAt
        self.origin = origin
    }
}

enum PendingWakeRouteSignalStoreError: Error, Equatable, Sendable {
    case invalidMissionID
    case invalidSoundID
    case corruptStoredSignals
    case encodingFailed(String)
}

/// Serializes the read-modify-write cycle around standard app-container UserDefaults.
/// This needs no App Group because the LiveActivityIntent and the consuming scene live in
/// the same application target. Moving the intent into an extension would require revisiting
/// the container choice.
actor PendingWakeRouteSignalStore {
    static let shared = PendingWakeRouteSignalStore()

    nonisolated static let didChangeNotification = Notification.Name(
        "com.vascodegraaff.koala.pending-wake-route.did-change"
    )

    private let defaults: UserDefaults
    private let storageKey: String
    private let maximumPendingSignalCount: Int
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "koala.pending-wake-routes.v1",
        maximumPendingSignalCount: Int = 8
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.maximumPendingSignalCount = max(1, maximumPendingSignalCount)
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    /// Suite-name initializer keeps the non-Sendable `UserDefaults` instance owned
    /// entirely by this actor (and makes isolated queue tests Swift 6 safe).
    init(
        userDefaultsSuiteName suiteName: String,
        storageKey: String = "koala.pending-wake-routes.v1",
        maximumPendingSignalCount: Int = 8
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create UserDefaults suite \(suiteName)")
        }
        self.defaults = defaults
        self.storageKey = storageKey
        self.maximumPendingSignalCount = max(1, maximumPendingSignalCount)
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    /// Publishes the latest route for an alarm. Repeated taps for the same alarm coalesce,
    /// while simultaneous alarms retain separate FIFO entries.
    func publish(_ signal: PendingWakeRouteSignal) throws {
        guard !signal.missionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PendingWakeRouteSignalStoreError.invalidMissionID
        }
        guard !signal.soundID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PendingWakeRouteSignalStoreError.invalidSoundID
        }

        // A corrupt stale queue must never prevent a real alarm action from reaching the app.
        var signals = (try? loadSignals()) ?? []
        signals.removeAll { $0.alarmID == signal.alarmID }
        signals.append(signal)
        signals = Array(signals.suffix(maximumPendingSignalCount))
        try persist(signals)
    }

    func pendingSignals() throws -> [PendingWakeRouteSignal] {
        try loadSignals()
    }

    /// Reads the oldest handoff without removing it. The app acknowledges the exact
    /// signal only after a durable WakeRun has been created, so a crash or persistence
    /// error cannot silently bypass the required mission.
    func peekNext() throws -> PendingWakeRouteSignal? {
        try loadSignals().first
    }

    @discardableResult
    func acknowledge(signalID: UUID) throws -> Bool {
        var signals = try loadSignals()
        guard let index = signals.firstIndex(where: { $0.id == signalID }) else {
            return false
        }
        signals.remove(at: index)
        try persist(signals)
        return true
    }

    @discardableResult
    func consumeNext() throws -> PendingWakeRouteSignal? {
        var signals = try loadSignals()
        guard !signals.isEmpty else { return nil }
        let signal = signals.removeFirst()
        try persist(signals)
        return signal
    }

    @discardableResult
    func consume(alarmID: UUID) throws -> PendingWakeRouteSignal? {
        var signals = try loadSignals()
        guard let index = signals.firstIndex(where: { $0.alarmID == alarmID }) else {
            return nil
        }
        let signal = signals.remove(at: index)
        try persist(signals)
        return signal
    }

    func clear() {
        defaults.removeObject(forKey: storageKey)
        postChangeNotification()
    }

    private func loadSignals() throws -> [PendingWakeRouteSignal] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        do {
            return try decoder.decode([PendingWakeRouteSignal].self, from: data)
        } catch {
            throw PendingWakeRouteSignalStoreError.corruptStoredSignals
        }
    }

    private func persist(_ signals: [PendingWakeRouteSignal]) throws {
        if signals.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else {
            do {
                defaults.set(try encoder.encode(signals), forKey: storageKey)
            } catch {
                throw PendingWakeRouteSignalStoreError.encodingFailed(String(describing: error))
            }
        }
        postChangeNotification()
    }

    private nonisolated func postChangeNotification() {
        Task { @MainActor in
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
    }
}

/// A short-lived route published by the custom action on an onboarding AlarmKit alert.
///
/// This is intentionally separate from `PendingWakeRouteSignal`: onboarding rehearsals
/// must never create, complete, or award a persisted production wake run.
struct PendingOnboardingAlarmTestSignal: Codable, Equatable, Sendable {
    let alarmID: UUID
    let missionID: String
    let soundID: String
    let createdAt: Date

    init(
        alarmID: UUID,
        missionID: String,
        soundID: String,
        createdAt: Date = Date()
    ) {
        self.alarmID = alarmID
        self.missionID = missionID
        self.soundID = soundID
        self.createdAt = createdAt
    }
}

enum PendingOnboardingAlarmTestSignalStoreError: Error, Equatable, Sendable {
    case invalidMissionID
    case invalidSoundID
    case corruptStoredSignal
    case encodingFailed(String)
}

actor PendingOnboardingAlarmTestSignalStore {
    static let shared = PendingOnboardingAlarmTestSignalStore()

    nonisolated static let didChangeNotification = Notification.Name(
        "com.vascodegraaff.koala.pending-onboarding-alarm-test.did-change"
    )

    private let defaults: UserDefaults
    private let storageKey: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "koala.pending-onboarding-alarm-test.v1"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    init(
        userDefaultsSuiteName suiteName: String,
        storageKey: String = "koala.pending-onboarding-alarm-test.v1"
    ) {
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create UserDefaults suite \(suiteName)")
        }
        self.defaults = defaults
        self.storageKey = storageKey
    }

    func publish(_ signal: PendingOnboardingAlarmTestSignal) throws {
        guard !signal.missionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PendingOnboardingAlarmTestSignalStoreError.invalidMissionID
        }
        guard !signal.soundID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PendingOnboardingAlarmTestSignalStoreError.invalidSoundID
        }

        do {
            defaults.set(try encoder.encode(signal), forKey: storageKey)
        } catch {
            throw PendingOnboardingAlarmTestSignalStoreError.encodingFailed(String(describing: error))
        }
        postChangeNotification()
    }

    func pendingSignal() throws -> PendingOnboardingAlarmTestSignal? {
        guard let data = defaults.data(forKey: storageKey) else { return nil }
        do {
            return try decoder.decode(PendingOnboardingAlarmTestSignal.self, from: data)
        } catch {
            throw PendingOnboardingAlarmTestSignalStoreError.corruptStoredSignal
        }
    }

    @discardableResult
    func consume() throws -> PendingOnboardingAlarmTestSignal? {
        let signal = try pendingSignal()
        defaults.removeObject(forKey: storageKey)
        return signal
    }

    func clear() {
        defaults.removeObject(forKey: storageKey)
    }

    private nonisolated func postChangeNotification() {
        Task { @MainActor in
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
    }
}
