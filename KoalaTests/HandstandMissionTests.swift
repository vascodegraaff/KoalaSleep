import XCTest
@testable import Koala

final class HandstandMissionDomainTests: XCTestCase {
    func testConfigurationUsesBackwardCompatibleDefaultsForMissingFields() throws {
        let configuration = try JSONDecoder().decode(
            HandstandMissionConfiguration.self,
            from: Data("{}".utf8)
        )

        XCTAssertEqual(configuration, .provisionalDefault)
        XCTAssertEqual(configuration.preparationDurationSeconds, 5)
        XCTAssertEqual(configuration.holdDurationSeconds, 10)
        XCTAssertEqual(configuration.supportPolicy, .wallSupported)
    }

    func testConfigurationRejectsUnsafeTimerBounds() {
        XCTAssertThrowsError(
            try HandstandMissionConfiguration(holdDurationSeconds: 4)
        ) { error in
            XCTAssertEqual(
                error as? HandstandMissionConfigurationError,
                .invalidHoldDuration(4)
            )
        }

        XCTAssertThrowsError(
            try HandstandMissionConfiguration(preparationDurationSeconds: 31)
        ) { error in
            XCTAssertEqual(
                error as? HandstandMissionConfigurationError,
                .invalidPreparationDuration(31)
            )
        }
    }

    func testTimerAloneNeverCompletesMission() throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        var progress = HandstandMissionProgress(configuration: configuration)

        XCTAssertEqual(progress.state, .ready)
        XCTAssertEqual(progress.begin(), .transitioned)

        for _ in 0..<configuration.holdDurationSeconds {
            XCTAssertEqual(progress.advanceCountdown(), .transitioned)
        }

        XCTAssertEqual(progress.state, .awaitingManualConfirmation)
        XCTAssertFalse(progress.state.isTerminal)
    }

    func testManualAttestationCreatesExplicitCompletion() throws {
        let completionDate = Date(timeIntervalSince1970: 1_721_715_400)
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5,
            supportPolicy: .wallSupported
        )
        var progress = HandstandMissionProgress(configuration: configuration)

        progress.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            progress.advanceCountdown()
        }
        XCTAssertEqual(progress.beginManualConfirmation(), .transitioned)
        XCTAssertEqual(
            progress.applyVerification(
                .accepted(.manualAttestation),
                at: completionDate
            ),
            .transitioned
        )

        XCTAssertEqual(
            progress.state,
            .completed(
                HandstandMissionCompletion(
                    verificationMethod: .manualAttestation,
                    holdDurationSeconds: 5,
                    supportPolicy: .wallSupported,
                    completedAt: completionDate
                )
            )
        )
    }

    func testRejectedManualConfirmationReturnsToConfirmationState() throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        var progress = HandstandMissionProgress(configuration: configuration)

        progress.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            progress.advanceCountdown()
        }
        progress.beginManualConfirmation()
        progress.applyVerification(
            .rejected(.manualConfirmationMissing),
            at: Date()
        )

        XCTAssertEqual(progress.state, .awaitingManualConfirmation)
    }

    func testUnconfirmedAttemptCanRestartWithoutCompleting() throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        var progress = HandstandMissionProgress(configuration: configuration)

        progress.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            progress.advanceCountdown()
        }

        XCTAssertEqual(progress.restartAfterUnconfirmedAttempt(), .transitioned)
        XCTAssertEqual(progress.state, .ready)
        XCTAssertFalse(progress.state.isTerminal)
    }

    func testSaferMissionDoesNotCompleteHandstand() {
        var progress = HandstandMissionProgress()

        XCTAssertEqual(progress.requestSaferMission(), .transitioned)
        XCTAssertEqual(progress.state, .saferMissionRequested)
        XCTAssertFalse(progress.state.isTerminal)
    }

    func testEmergencyExitRemainsAvailableDuringFallbackHandoff() {
        var progress = HandstandMissionProgress()

        progress.requestSaferMission()

        XCTAssertEqual(progress.emergencyExit(), .transitioned)
        XCTAssertEqual(progress.state, .emergencyExited)
        XCTAssertTrue(progress.state.isTerminal)
    }

    func testSafetyStopReturnsAnActiveTimerToReady() throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 1,
            holdDurationSeconds: 5
        )
        var progress = HandstandMissionProgress(configuration: configuration)

        progress.begin()

        XCTAssertEqual(progress.stopForSafety(), .transitioned)
        XCTAssertEqual(progress.state, .ready)
    }
}

final class HandstandMissionVerifierTests: XCTestCase {
    func testVideoRequestContainsOnlyQuestConfigurationAndMP4() throws {
        let configuration = HandstandMissionConfiguration.provisionalDefault
        let bodyData = try CloudflareHandstandVerifier.requestBody(
            videoData: Data(repeating: 0xAB, count: 32),
            configuration: configuration
        )
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
        )

        XCTAssertEqual(body["hold_duration_seconds"] as? Int, 10)
        XCTAssertEqual(body["support_policy"] as? String, "wall_supported")
        XCTAssertNotNil(body["video_base64"] as? String)
        XCTAssertEqual(
            Set(body.keys),
            ["hold_duration_seconds", "support_policy", "video_base64"]
        )
        XCTAssertNil(body["model"])
        XCTAssertNil(body["provider"])
        XCTAssertNil(body["api_key"])
    }

    func testHandstandEndpointUsesQuestWorkerHost() throws {
        let configuration = try XCTUnwrap(
            CloudflareHandstandConfiguration.fromMainBundle()
        )

        XCTAssertEqual(configuration.endpoint.scheme, "https")
        XCTAssertEqual(configuration.endpoint.host, "koala-quest-api.vascoo.workers.dev")
        XCTAssertEqual(configuration.endpoint.path, "/v1/quests/handstand/verify")
    }

    func testManualVerifierRejectsElapsedTimerWithoutAttestation() async {
        let verifier = ManualAttestationHandstandMissionVerifier()

        let decision = await verifier.verify(
            evidence: HandstandMissionEvidence(
                timedHoldFinished: true,
                userAttestedCompletion: false
            )
        )

        XCTAssertEqual(decision, .rejected(.manualConfirmationMissing))
    }

    func testManualVerifierRejectsAttestationBeforeTimerFinishes() async {
        let verifier = ManualAttestationHandstandMissionVerifier()

        let decision = await verifier.verify(
            evidence: HandstandMissionEvidence(
                timedHoldFinished: false,
                userAttestedCompletion: true
            )
        )

        XCTAssertEqual(decision, .rejected(.timerIncomplete))
    }

    func testManualVerifierLabelsAcceptedEvidenceHonestly() async {
        let verifier = ManualAttestationHandstandMissionVerifier()

        let decision = await verifier.verify(
            evidence: HandstandMissionEvidence(
                timedHoldFinished: true,
                userAttestedCompletion: true
            )
        )

        XCTAssertEqual(decision, .accepted(.manualAttestation))
    }
}

@MainActor
final class HandstandMissionSessionTests: XCTestCase {
    func testSessionCannotConfirmBeforeTimerFinishes() async {
        let session = HandstandMissionSession()

        let completion = await session.confirmManualCompletion()

        XCTAssertNil(completion)
        XCTAssertEqual(session.state, .ready)
    }

    func testSessionProducesManualCompletionAfterCountdown() async throws {
        let completedAt = Date(timeIntervalSince1970: 1_721_715_400)
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        let session = HandstandMissionSession(
            configuration: configuration,
            now: { completedAt }
        )

        session.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            session.advanceCountdown()
        }

        let completion = await session.confirmManualCompletion()

        XCTAssertEqual(completion?.verificationMethod, .manualAttestation)
        XCTAssertEqual(completion?.completedAt, completedAt)
        guard let completion else {
            return XCTFail("Expected manual completion")
        }
        XCTAssertEqual(session.state, .completed(completion))
    }

    func testSessionProducesGeminiVideoCompletionAfterCountdown() async throws {
        let completedAt = Date(timeIntervalSince1970: 1_721_715_400)
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        let session = HandstandMissionSession(
            configuration: configuration,
            videoVerifier: StubHandstandVideoVerifier(
                result: .matched(description: "wall-supported handstand")
            ),
            now: { completedAt }
        )

        session.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            session.advanceCountdown()
        }

        let completion = await session.confirmVideoCompletion(
            videoData: Data(repeating: 0x42, count: 64)
        )

        XCTAssertEqual(completion?.verificationMethod, .geminiVideo)
        XCTAssertEqual(completion?.completedAt, completedAt)
        guard let completion else {
            return XCTFail("Expected video-verified completion")
        }
        XCTAssertEqual(session.state, .completed(completion))
    }

    func testVideoRejectionKeepsHandstandOpenForAnotherRecording() async throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        let session = HandstandMissionSession(
            configuration: configuration,
            videoVerifier: StubHandstandVideoVerifier(
                result: .notMatched(reason: "The full hold was not visible.")
            )
        )

        session.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            session.advanceCountdown()
        }

        let completion = await session.confirmVideoCompletion(
            videoData: Data(repeating: 0x42, count: 64)
        )

        XCTAssertNil(completion)
        XCTAssertEqual(session.state, .awaitingManualConfirmation)
        XCTAssertEqual(
            session.lastVerificationRejection,
            .videoNotMatched("The full hold was not visible.")
        )
    }

    func testUnavailableVideoVerificationCompletesSilentlyWithoutQuestXP() async throws {
        let completedAt = Date(timeIntervalSince1970: 1_721_715_400)
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 0,
            holdDurationSeconds: 5
        )
        let session = HandstandMissionSession(
            configuration: configuration,
            videoVerifier: StubHandstandVideoVerifier(
                result: .unavailable(reason: "The internet connection is offline.")
            ),
            now: { completedAt }
        )

        session.begin()
        for _ in 0..<configuration.holdDurationSeconds {
            session.advanceCountdown()
        }

        let completion = await session.confirmVideoCompletion(
            videoData: Data(repeating: 0x42, count: 64)
        )

        XCTAssertEqual(completion?.verificationMethod, .manualAttestation)
        XCTAssertNil(session.lastVerificationRejection)
        guard let completion else {
            return XCTFail("Expected offline manual completion")
        }
        XCTAssertEqual(session.state, .completed(completion))
        XCTAssertFalse(
            WakeQuestVerificationOutcome(
                handstandCompletion: completion
            ).awardsQuestXP
        )
    }
}

private struct StubHandstandVideoVerifier: HandstandVideoVerifying {
    let result: HandstandRemoteVerificationResult

    func verify(
        videoData: Data,
        configuration: HandstandMissionConfiguration
    ) async -> HandstandRemoteVerificationResult {
        result
    }
}
