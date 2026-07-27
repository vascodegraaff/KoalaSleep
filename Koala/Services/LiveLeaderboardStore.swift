import Foundation

struct LiveLeaderboardMember: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let rank: Int
    let displayName: String
    let xp: Int
    let online: Bool
    let updatedAt: Date
    let badgeIDs: [String]

    private enum CodingKeys: String, CodingKey {
        case id
        case rank
        case displayName = "display_name"
        case xp
        case online
        case updatedAt = "updated_at"
        case badgeIDs = "badge_ids"
    }

    init(
        id: String,
        rank: Int,
        displayName: String,
        xp: Int,
        online: Bool,
        updatedAt: Date,
        badgeIDs: [String] = []
    ) {
        self.id = id
        self.rank = rank
        self.displayName = displayName
        self.xp = xp
        self.online = online
        self.updatedAt = updatedAt
        self.badgeIDs = badgeIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        rank = try container.decode(Int.self, forKey: .rank)
        displayName = try container.decode(String.self, forKey: .displayName)
        xp = try container.decode(Int.self, forKey: .xp)
        online = try container.decode(Bool.self, forKey: .online)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        badgeIDs = try container.decodeIfPresent([String].self, forKey: .badgeIDs) ?? []
    }
}

struct LiveLeaderboardSnapshot: Codable, Equatable, Sendable {
    let type: String
    let weekID: String
    let tier: String
    let updatedAt: Date
    let members: [LiveLeaderboardMember]
    let viewerMemberID: String?

    private enum CodingKeys: String, CodingKey {
        case type
        case weekID = "week_id"
        case tier
        case updatedAt = "updated_at"
        case members
        case viewerMemberID = "viewer_member_id"
    }
}

@MainActor
final class LiveLeaderboardStore: ObservableObject {
    enum ConnectionState: Equatable {
        case preview
        case connecting
        case live
        case offline

        var label: String {
            switch self {
            case .preview:
                "Preview"
            case .connecting:
                "Updating"
            case .live:
                "Live"
            case .offline:
                "Offline"
            }
        }

        var isLive: Bool {
            self == .live
        }
    }

    @Published private(set) var snapshot: LiveLeaderboardSnapshot?
    @Published private(set) var connectionState: ConnectionState = .preview
    @Published private(set) var errorMessage: String?

    private struct JoinBody: Encodable {
        let tier: String
        let displayName: String
        let badgeIDs: [String]

        private enum CodingKeys: String, CodingKey {
            case tier
            case displayName = "display_name"
            case badgeIDs = "badge_ids"
        }
    }

    private struct EventBody: Encodable {
        let events: [Event]

        struct Event: Encodable {
            let sourceEventID: String
            let dayID: String
            let rewardKind: String

            private enum CodingKeys: String, CodingKey {
                case sourceEventID = "source_event_id"
                case dayID = "day_id"
                case rewardKind = "reward_kind"
            }
        }
    }

    private struct APIError: Decodable {
        let error: String
        let code: String
    }

    private static let cacheKeyPrefix = "koala.live-leaderboard.snapshot.v1"
    private static let maximumEventsPerRequest = 100

    private let session: URLSession
    private let defaults: UserDefaults
    private weak var accountSession: AccountSessionController?
    private var webSocket: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var reconnectAttempt = 0
    private var connectionGeneration = UUID()
    private var currentIdentity: String?
    private var currentTier: String?
    private var currentDisplayName: String?
    private var currentBadgeIDs: [String] = []
    private var shouldStayConnected = false
    private var syncedEventIDs = Set<String>()

    init(
        session: URLSession = .shared,
        defaults: UserDefaults = .standard
    ) {
        self.session = session
        self.defaults = defaults
    }

    @discardableResult
    func connect(
        accountSession: AccountSessionController,
        tier: String,
        displayName: String,
        badgeIDs: [String],
        transactions: [XPTransaction]
    ) async -> Bool {
        guard let userID = accountSession.user?.id.uuidString.lowercased() else {
            stop(keepsSnapshot: false)
            return false
        }

        let identity = "\(userID):\(tier)"
        let isNewRoom = currentIdentity != identity
        let cleanedName = cleanedDisplayName(displayName)
        let cleanedBadgeIDs = normalizedBadgeIDs(badgeIDs)
        let publicProfileChanged = currentDisplayName != cleanedName
            || currentBadgeIDs != cleanedBadgeIDs
        self.accountSession = accountSession
        currentIdentity = identity
        currentTier = tier
        currentDisplayName = cleanedName
        currentBadgeIDs = cleanedBadgeIDs
        shouldStayConnected = true
        reconnectTask?.cancel()
        reconnectTask = nil

        if isNewRoom {
            cancelSocket()
            syncedEventIDs.removeAll()
            snapshot = Self.loadCachedSnapshot(
                from: defaults,
                key: Self.cacheKey(for: identity)
            )
            connectionState = snapshot == nil ? .connecting : .offline
        } else if webSocket != nil, !publicProfileChanged {
            await sync(transactions: transactions)
            return connectionState != .offline
        }

        connectionState = .connecting
        errorMessage = nil
        do {
            let joined = try await post(
                path: "/v1/leaderboard/join",
                body: JoinBody(
                    tier: tier,
                    displayName: currentDisplayName ?? "Koala",
                    badgeIDs: currentBadgeIDs
                ),
                accountSession: accountSession
            )
            apply(joined)
            try await syncTransactions(
                transactions,
                weekID: joined.weekID,
                accountSession: accountSession
            )
            try await openWebSocket(accountSession: accountSession)
            return true
        } catch is CancellationError {
            return false
        } catch {
            showOffline(error)
            scheduleReconnect()
            return false
        }
    }

    func sync(transactions: [XPTransaction]) async {
        guard shouldStayConnected,
              let accountSession,
              let weekID = snapshot?.weekID else { return }
        do {
            try await syncTransactions(
                transactions,
                weekID: weekID,
                accountSession: accountSession
            )
        } catch is CancellationError {
            return
        } catch {
            showOffline(error)
        }
    }

    func refresh(
        badgeIDs: [String],
        transactions: [XPTransaction]
    ) async {
        guard let accountSession,
              let currentTier,
              let currentDisplayName else { return }
        Haptics.impact(.light)
        cancelSocket()
        _ = await connect(
            accountSession: accountSession,
            tier: currentTier,
            displayName: currentDisplayName,
            badgeIDs: badgeIDs,
            transactions: transactions
        )
    }

    func leave(accountSession: AccountSessionController) async {
        shouldStayConnected = false
        do {
            let request = try await accountSession.authorizedRequest(
                path: "/v1/leaderboard/membership",
                method: "DELETE"
            )
            let (_, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 204 else {
                throw LiveLeaderboardError.unavailable
            }
        } catch {
            // The local opt-out is immediate. A stale remote membership is harmless
            // and is automatically expired by the weekly cleanup.
        }
        stop(keepsSnapshot: false)
    }

    func stop(keepsSnapshot: Bool = true) {
        let cacheKey = currentIdentity.map { Self.cacheKey(for: $0) }
        shouldStayConnected = false
        reconnectTask?.cancel()
        reconnectTask = nil
        cancelSocket()
        currentIdentity = nil
        currentTier = nil
        currentDisplayName = nil
        currentBadgeIDs = []
        syncedEventIDs.removeAll()
        errorMessage = nil
        if keepsSnapshot, snapshot != nil {
            connectionState = .offline
        } else {
            snapshot = nil
            if let cacheKey {
                defaults.removeObject(forKey: cacheKey)
            }
            connectionState = .preview
        }
    }

    private func syncTransactions(
        _ transactions: [XPTransaction],
        weekID: String,
        accountSession: AccountSessionController
    ) async throws {
        let events = transactions
            .filter { Self.isInWeek($0.dayID.rawValue, weekID: weekID) }
            .filter { !syncedEventIDs.contains($0.sourceEventID.rawValue) }
            .map {
                EventBody.Event(
                    sourceEventID: $0.sourceEventID.rawValue,
                    dayID: $0.dayID.rawValue,
                    rewardKind: $0.rewardKind.rawValue
                )
            }

        guard !events.isEmpty else { return }
        var start = events.startIndex
        while start < events.endIndex {
            let end = min(start + Self.maximumEventsPerRequest, events.endIndex)
            let chunk = Array(events[start..<end])
            let updated = try await post(
                path: "/v1/leaderboard/xp-events",
                body: EventBody(events: chunk),
                accountSession: accountSession
            )
            syncedEventIDs.formUnion(chunk.map(\.sourceEventID))
            apply(updated)
            start = end
        }
    }

    private func post<Body: Encodable>(
        path: String,
        body: Body,
        accountSession: AccountSessionController
    ) async throws -> LiveLeaderboardSnapshot {
        var request = try await accountSession.authorizedRequest(
            path: path,
            method: "POST"
        )
        request.httpBody = try Self.encoder.encode(body)
        let (data, response) = try await session.data(for: request)
        return try Self.decodeSnapshot(data: data, response: response)
    }

    private func openWebSocket(
        accountSession: AccountSessionController
    ) async throws {
        var request = try await accountSession.authorizedRequest(
            path: "/v1/leaderboard/live"
        )
        guard let url = request.url,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw LiveLeaderboardError.unavailable
        }
        components.scheme = components.scheme == "https" ? "wss" : "ws"
        guard let socketURL = components.url else {
            throw LiveLeaderboardError.unavailable
        }
        request.url = socketURL

        cancelSocket()
        let generation = UUID()
        connectionGeneration = generation
        let socket = session.webSocketTask(with: request)
        webSocket = socket
        socket.resume()
        connectionState = .connecting
        reconnectAttempt = 0

        receiveTask = Task { [weak self] in
            await self?.receiveMessages(from: socket, generation: generation)
        }
        heartbeatTask = Task { [weak self] in
            await self?.sendHeartbeats(to: socket, generation: generation)
        }
    }

    private func receiveMessages(
        from socket: URLSessionWebSocketTask,
        generation: UUID
    ) async {
        do {
            while !Task.isCancelled, generation == connectionGeneration {
                let message = try await socket.receive()
                guard case .string(let text) = message,
                      text != "pong",
                      let data = text.data(using: .utf8) else { continue }
                apply(try Self.decoder.decode(LiveLeaderboardSnapshot.self, from: data))
                connectionState = .live
                reconnectAttempt = 0
            }
        } catch is CancellationError {
            return
        } catch {
            connectionDidFail(error, generation: generation)
        }
    }

    private func sendHeartbeats(
        to socket: URLSessionWebSocketTask,
        generation: UUID
    ) async {
        do {
            while !Task.isCancelled, generation == connectionGeneration {
                try await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled, generation == connectionGeneration else { return }
                try await socket.send(.string("ping"))
            }
        } catch is CancellationError {
            return
        } catch {
            connectionDidFail(error, generation: generation)
        }
    }

    private func connectionDidFail(_ error: Error, generation: UUID) {
        guard generation == connectionGeneration, shouldStayConnected else { return }
        connectionGeneration = UUID()
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        webSocket?.cancel(with: .goingAway, reason: nil)
        webSocket = nil
        showOffline(error)
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        guard shouldStayConnected, reconnectTask == nil else { return }
        reconnectAttempt += 1
        let delay = min(30, Int(pow(2, Double(min(reconnectAttempt, 4)))))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.reconnectTask = nil
            guard let accountSession = self.accountSession,
                  let tier = self.currentTier,
                  let displayName = self.currentDisplayName else { return }
            _ = await self.connect(
                accountSession: accountSession,
                tier: tier,
                displayName: displayName,
                badgeIDs: self.currentBadgeIDs,
                transactions: []
            )
        }
    }

    private func cancelSocket() {
        connectionGeneration = UUID()
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        webSocket?.cancel(with: .goingAway, reason: nil)
        webSocket = nil
    }

    private func apply(_ value: LiveLeaderboardSnapshot) {
        let previousViewer = snapshot?.viewerMemberID
        let viewerID = value.viewerMemberID ?? previousViewer
        let updated = LiveLeaderboardSnapshot(
            type: value.type,
            weekID: value.weekID,
            tier: value.tier,
            updatedAt: value.updatedAt,
            members: value.members,
            viewerMemberID: viewerID
        )
        snapshot = updated
        errorMessage = nil
        if let currentIdentity,
           let data = try? Self.encoder.encode(updated) {
            defaults.set(data, forKey: Self.cacheKey(for: currentIdentity))
        }
    }

    private func showOffline(_ error: Error) {
        connectionState = .offline
        if let liveError = error as? LiveLeaderboardError {
            errorMessage = liveError.message
        } else {
            errorMessage = "Live updates will reconnect automatically."
        }
    }

    static func isInWeek(_ dayID: String, weekID: String) -> Bool {
        guard let day = Self.dayFormatter.date(from: dayID),
              let start = Self.dayFormatter.date(from: weekID),
              let end = Calendar(identifier: .iso8601).date(
                byAdding: .day,
                value: 7,
                to: start
              ) else { return false }
        return day >= start && day < end
    }

    private func cleanedDisplayName(_ value: String) -> String? {
        let cleaned = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard !cleaned.isEmpty else { return nil }
        return String(cleaned.prefix(30))
    }

    private func normalizedBadgeIDs(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values {
            let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty, seen.insert(cleaned).inserted else { continue }
            result.append(cleaned)
            if result.count == 15 { break }
        }
        return result
    }

    private static func decodeSnapshot(
        data: Data,
        response: URLResponse
    ) throws -> LiveLeaderboardSnapshot {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LiveLeaderboardError.unavailable
        }
        guard 200...299 ~= httpResponse.statusCode else {
            if let apiError = try? decoder.decode(APIError.self, from: data) {
                throw LiveLeaderboardError.server(
                    code: apiError.code,
                    message: apiError.error
                )
            }
            throw LiveLeaderboardError.unavailable
        }
        return try decoder.decode(LiveLeaderboardSnapshot.self, from: data)
    }

    private static func loadCachedSnapshot(
        from defaults: UserDefaults,
        key: String
    ) -> LiveLeaderboardSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(LiveLeaderboardSnapshot.self, from: data)
    }

    private static func cacheKey(for identity: String) -> String {
        "\(cacheKeyPrefix).\(identity)"
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            let fractionalFormatter = ISO8601DateFormatter()
            fractionalFormatter.formatOptions = [
                .withInternetDateTime,
                .withFractionalSeconds
            ]
            if let date = fractionalFormatter.date(from: value)
                ?? ISO8601DateFormatter().date(from: value) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Expected an ISO 8601 date."
            )
        }
        return decoder
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .iso8601)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

private enum LiveLeaderboardError: Error {
    case unavailable
    case server(code: String, message: String)

    var message: String {
        switch self {
        case .unavailable:
            return "Live updates will reconnect automatically."
        case .server(let code, let message):
            if code == "league_not_joined" {
                return "Join this week’s league to see live standings."
            }
            return message
        }
    }
}
