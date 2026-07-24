import Foundation

enum HandstandSupportPolicy: String, CaseIterable, Codable, Hashable, Sendable {
    /// The safest provisional default. The user should use a wall only if this is
    /// already part of their normal handstand practice.
    case wallSupported

    /// Preserves a user's established practice without encouraging a new variation.
    case usualSafePractice

    var displayName: String {
        switch self {
        case .wallSupported:
            "Wall-supported"
        case .usualSafePractice:
            "Usual safe practice"
        }
    }
}

enum HandstandMissionConfigurationError: Error, Equatable, Sendable {
    case invalidPreparationDuration(Int)
    case invalidHoldDuration(Int)
}

extension HandstandMissionConfigurationError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidPreparationDuration:
            "Handstand preparation must be between 0 and 30 seconds."
        case .invalidHoldDuration:
            "Handstand hold duration must be between 5 and 60 seconds."
        }
    }
}

/// Mission-only configuration. Alarm persistence owns the eventual enum wiring.
///
/// The 5-second preparation and 10-second hold are provisional product defaults,
/// pending an explicit safety/product decision. Missing fields decode to those values
/// so a future persisted representation can add configuration without breaking an
/// earlier handstand payload.
struct HandstandMissionConfiguration: Hashable, Codable, Sendable {
    static let preparationDurationRange = 0...30
    static let holdDurationRange = 5...60

    static let defaultPreparationDurationSeconds = 5
    static let defaultHoldDurationSeconds = 10
    static let defaultSupportPolicy = HandstandSupportPolicy.wallSupported

    static let provisionalDefault = HandstandMissionConfiguration(
        validatedPreparationDurationSeconds: defaultPreparationDurationSeconds,
        validatedHoldDurationSeconds: defaultHoldDurationSeconds,
        supportPolicy: defaultSupportPolicy
    )

    let preparationDurationSeconds: Int
    let holdDurationSeconds: Int
    let supportPolicy: HandstandSupportPolicy

    init(
        preparationDurationSeconds: Int = defaultPreparationDurationSeconds,
        holdDurationSeconds: Int = defaultHoldDurationSeconds,
        supportPolicy: HandstandSupportPolicy = defaultSupportPolicy
    ) throws {
        guard Self.preparationDurationRange.contains(preparationDurationSeconds) else {
            throw HandstandMissionConfigurationError.invalidPreparationDuration(
                preparationDurationSeconds
            )
        }
        guard Self.holdDurationRange.contains(holdDurationSeconds) else {
            throw HandstandMissionConfigurationError.invalidHoldDuration(
                holdDurationSeconds
            )
        }

        self.preparationDurationSeconds = preparationDurationSeconds
        self.holdDurationSeconds = holdDurationSeconds
        self.supportPolicy = supportPolicy
    }

    private init(
        validatedPreparationDurationSeconds preparationDurationSeconds: Int,
        validatedHoldDurationSeconds holdDurationSeconds: Int,
        supportPolicy: HandstandSupportPolicy
    ) {
        self.preparationDurationSeconds = preparationDurationSeconds
        self.holdDurationSeconds = holdDurationSeconds
        self.supportPolicy = supportPolicy
    }

    private enum CodingKeys: String, CodingKey {
        case preparationDurationSeconds
        case holdDurationSeconds
        case supportPolicy
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let preparationDurationSeconds = try container.decodeIfPresent(
            Int.self,
            forKey: .preparationDurationSeconds
        ) ?? Self.defaultPreparationDurationSeconds
        let holdDurationSeconds = try container.decodeIfPresent(
            Int.self,
            forKey: .holdDurationSeconds
        ) ?? Self.defaultHoldDurationSeconds
        let supportPolicy = try container.decodeIfPresent(
            HandstandSupportPolicy.self,
            forKey: .supportPolicy
        ) ?? Self.defaultSupportPolicy

        do {
            try self.init(
                preparationDurationSeconds: preparationDurationSeconds,
                holdDurationSeconds: holdDurationSeconds,
                supportPolicy: supportPolicy
            )
        } catch {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: error.localizedDescription,
                    underlyingError: error
                )
            )
        }
    }
}

enum HandstandMissionVerificationMethod: String, Codable, Hashable, Sendable {
    /// A deliberate user confirmation after the timer. It is not computer vision or
    /// motion verification and must never be presented as such.
    case manualAttestation
    case geminiVideo
}

struct HandstandMissionCompletion: Codable, Equatable, Hashable, Sendable {
    let verificationMethod: HandstandMissionVerificationMethod
    let holdDurationSeconds: Int
    let supportPolicy: HandstandSupportPolicy
    let completedAt: Date
}

enum HandstandMissionState: Equatable, Hashable, Sendable {
    case ready
    case preparing(secondsRemaining: Int)
    case holding(secondsRemaining: Int)
    case awaitingManualConfirmation
    case verifyingManualConfirmation
    case completed(HandstandMissionCompletion)
    case saferMissionRequested
    case emergencyExited

    var isTerminal: Bool {
        switch self {
        case .completed, .emergencyExited:
            true
        case .ready, .preparing, .holding, .awaitingManualConfirmation,
             .verifyingManualConfirmation, .saferMissionRequested:
            false
        }
    }
}

enum HandstandMissionTransitionOutcome: Equatable, Sendable {
    case transitioned
    case ignored
}

struct HandstandMissionProgress: Equatable, Sendable {
    let configuration: HandstandMissionConfiguration
    private(set) var state: HandstandMissionState

    init(configuration: HandstandMissionConfiguration = .provisionalDefault) {
        self.configuration = configuration
        state = .ready
    }

    @discardableResult
    mutating func begin() -> HandstandMissionTransitionOutcome {
        guard state == .ready else { return .ignored }

        if configuration.preparationDurationSeconds == 0 {
            state = .holding(secondsRemaining: configuration.holdDurationSeconds)
        } else {
            state = .preparing(
                secondsRemaining: configuration.preparationDurationSeconds
            )
        }
        return .transitioned
    }

    @discardableResult
    mutating func advanceCountdown() -> HandstandMissionTransitionOutcome {
        switch state {
        case .preparing(let secondsRemaining) where secondsRemaining > 1:
            state = .preparing(secondsRemaining: secondsRemaining - 1)
        case .preparing:
            state = .holding(secondsRemaining: configuration.holdDurationSeconds)
        case .holding(let secondsRemaining) where secondsRemaining > 1:
            state = .holding(secondsRemaining: secondsRemaining - 1)
        case .holding:
            // Timer completion alone is deliberately not mission completion.
            state = .awaitingManualConfirmation
        case .ready, .awaitingManualConfirmation, .verifyingManualConfirmation,
             .completed, .saferMissionRequested, .emergencyExited:
            return .ignored
        }
        return .transitioned
    }

    @discardableResult
    mutating func stopForSafety() -> HandstandMissionTransitionOutcome {
        switch state {
        case .preparing, .holding:
            state = .ready
            return .transitioned
        case .ready, .awaitingManualConfirmation, .verifyingManualConfirmation,
             .completed, .saferMissionRequested, .emergencyExited:
            return .ignored
        }
    }

    @discardableResult
    mutating func restartAfterUnconfirmedAttempt() -> HandstandMissionTransitionOutcome {
        guard state == .awaitingManualConfirmation else { return .ignored }
        state = .ready
        return .transitioned
    }

    @discardableResult
    mutating func beginManualConfirmation() -> HandstandMissionTransitionOutcome {
        guard state == .awaitingManualConfirmation else { return .ignored }
        state = .verifyingManualConfirmation
        return .transitioned
    }

    @discardableResult
    mutating func beginVideoVerification() -> HandstandMissionTransitionOutcome {
        beginManualConfirmation()
    }

    @discardableResult
    mutating func applyVerification(
        _ decision: HandstandMissionVerificationDecision,
        at date: Date
    ) -> HandstandMissionTransitionOutcome {
        guard state == .verifyingManualConfirmation else { return .ignored }

        switch decision {
        case .accepted(let method):
            state = .completed(
                HandstandMissionCompletion(
                    verificationMethod: method,
                    holdDurationSeconds: configuration.holdDurationSeconds,
                    supportPolicy: configuration.supportPolicy,
                    completedAt: date
                )
            )
        case .rejected:
            state = .awaitingManualConfirmation
        }
        return .transitioned
    }

    @discardableResult
    mutating func requestSaferMission() -> HandstandMissionTransitionOutcome {
        switch state {
        case .completed, .emergencyExited, .saferMissionRequested:
            return .ignored
        case .ready, .preparing, .holding, .awaitingManualConfirmation,
             .verifyingManualConfirmation:
            state = .saferMissionRequested
            return .transitioned
        }
    }

    @discardableResult
    mutating func emergencyExit() -> HandstandMissionTransitionOutcome {
        switch state {
        case .completed, .emergencyExited:
            return .ignored
        case .ready, .preparing, .holding, .awaitingManualConfirmation,
             .verifyingManualConfirmation, .saferMissionRequested:
            state = .emergencyExited
            return .transitioned
        }
    }
}
