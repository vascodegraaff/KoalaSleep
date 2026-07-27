import Foundation
import Observation

@MainActor
@Observable
final class HandstandMissionSession {
    private(set) var progress: HandstandMissionProgress
    private(set) var lastVerificationRejection: HandstandMissionVerificationRejection?

    private let verifier: any HandstandMissionVerifying
    private let videoVerifier: any HandstandVideoVerifying
    private let now: () -> Date

    var state: HandstandMissionState { progress.state }
    var configuration: HandstandMissionConfiguration { progress.configuration }

    init(
        configuration: HandstandMissionConfiguration = .provisionalDefault,
        verifier: any HandstandMissionVerifying = ManualAttestationHandstandMissionVerifier(),
        videoVerifier: any HandstandVideoVerifying = CloudflareHandstandVerifier(),
        now: @escaping () -> Date = Date.init
    ) {
        progress = HandstandMissionProgress(configuration: configuration)
        self.verifier = verifier
        self.videoVerifier = videoVerifier
        self.now = now
    }

    func begin() {
        lastVerificationRejection = nil
        progress.begin()
    }

    func advanceCountdown() {
        progress.advanceCountdown()
    }

    func stopForSafety() {
        progress.stopForSafety()
    }

    func restartAfterUnconfirmedAttempt() {
        lastVerificationRejection = nil
        progress.restartAfterUnconfirmedAttempt()
    }

    func requestSaferMission() -> Bool {
        progress.requestSaferMission() == .transitioned
    }

    func emergencyExit() -> Bool {
        progress.emergencyExit() == .transitioned
    }

    /// Returns a completion only after the manual verifier accepts explicit evidence.
    /// A delayed verifier cannot overwrite a fallback or emergency exit selected while
    /// verification is in flight.
    func confirmManualCompletion() async -> HandstandMissionCompletion? {
        guard progress.beginManualConfirmation() == .transitioned else {
            return nil
        }

        let decision = await verifier.verify(
            evidence: HandstandMissionEvidence(
                timedHoldFinished: true,
                userAttestedCompletion: true
            )
        )

        guard state == .verifyingManualConfirmation else { return nil }

        if case .rejected(let rejection) = decision {
            lastVerificationRejection = rejection
        } else {
            lastVerificationRejection = nil
        }

        progress.applyVerification(decision, at: now())

        guard case .completed(let completion) = state else { return nil }
        return completion
    }

    func confirmVideoCompletion(videoData: Data?) async -> HandstandMissionCompletion? {
        guard let videoData, !videoData.isEmpty else {
            lastVerificationRejection = .videoMissing
            return nil
        }
        guard progress.beginVideoVerification() == .transitioned else {
            return nil
        }

        let result = await videoVerifier.verify(
            videoData: videoData,
            configuration: configuration
        )
        guard state == .verifyingManualConfirmation else { return nil }

        let decision: HandstandMissionVerificationDecision
        switch result {
        case .matched:
            decision = .accepted(.geminiVideo)
            lastVerificationRejection = nil
        case .notMatched(let reason):
            let rejection = HandstandMissionVerificationRejection.videoNotMatched(reason)
            decision = .rejected(rejection)
            lastVerificationRejection = rejection
        case .unavailable:
            // The full local timer and recording already completed. If the cloud is
            // unreachable, finish silently as manual attestation rather than trapping
            // the user in a ringing quest that cannot be verified.
            decision = .accepted(.manualAttestation)
            lastVerificationRejection = nil
        }

        progress.applyVerification(decision, at: now())
        guard case .completed(let completion) = state else { return nil }
        return completion
    }
}
