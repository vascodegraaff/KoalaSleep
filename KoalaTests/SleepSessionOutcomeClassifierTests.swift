import XCTest
@testable import Koala

final class SleepSessionOutcomeClassifierTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testUsableRecordingIsTheDefaultCompleteOutcome() {
        XCTAssertEqual(
            classify(samples: usableSamples(), recording: recording()),
            .usableRecording
        )
    }

    func testNoRecordingUsesWindowEstimateIncludingSimulatorUnavailableState() {
        XCTAssertEqual(
            classify(
                recorderState: .unavailable(
                    "Microphone analysis is disabled in the simulator."
                )
            ),
            .windowEstimateOnly
        )
    }

    func testPoorSignalWinsOverManualEndWhenARecordingExists() {
        XCTAssertEqual(
            classify(
                samples: poorSamples(),
                recording: recording(),
                endReason: .userEnded
            ),
            .poorSignal
        )
    }

    func testTooShortSessionWinsOverNoRecordingAndManualEnd() {
        XCTAssertEqual(
            classify(
                duration: SleepSessionOutcomeClassifier.minimumUsableSessionDuration - 1,
                endReason: .userEnded
            ),
            .incompleteData
        )
    }

    func testMinimumDurationBoundaryCanUseAWindowEstimate() {
        XCTAssertEqual(
            classify(
                duration: SleepSessionOutcomeClassifier.minimumUsableSessionDuration
            ),
            .windowEstimateOnly
        )
    }

    func testEmptyRecordingMetadataUsesAWindowEstimate() {
        XCTAssertEqual(
            classify(
                samples: usableSamples(),
                recording: SleepAudioRecording(
                    fileName: "empty.m4a",
                    startedAt: start,
                    endedAt: start,
                    duration: 0,
                    fileSizeBytes: 0
                )
            ),
            .windowEstimateOnly
        )
    }

    func testDeniedPermissionWinsEvenForShortSession() {
        XCTAssertEqual(
            classify(duration: 60, recorderState: .denied),
            .microphoneDenied
        )
    }

    func testManualEndIsReportedWhenRetainedCaptureIsOtherwiseUsable() {
        XCTAssertEqual(
            classify(
                samples: usableSamples(),
                recording: recording(),
                endReason: .userEnded
            ),
            .manuallyEnded
        )
    }

    func testSignalAssessmentUsesInclusiveQualityAndRatioBoundaries() {
        let boundarySamples = [
            sample(quality: 0.3, event: .quiet),
            sample(quality: 0.3, event: .restlessMovement),
            sample(quality: 0.9, event: .poorSignal),
            sample(quality: 0.29, event: .quiet)
        ]

        XCTAssertEqual(
            SleepSessionOutcomeClassifier.signalQuality(for: boundarySamples),
            .usable
        )
        XCTAssertEqual(
            SleepSessionOutcomeClassifier.signalQuality(
                for: [
                    boundarySamples[0],
                    boundarySamples[2],
                    boundarySamples[3],
                    sample(quality: 0.1, event: .poorSignal)
                ]
            ),
            .poor
        )
        XCTAssertEqual(
            SleepSessionOutcomeClassifier.signalQuality(for: []),
            .unavailable
        )
    }

    private func classify(
        duration: TimeInterval = 8 * 60 * 60,
        recorderState: SleepAudioRecorderState = .idle,
        samples: [SleepAudioSample] = [],
        recording: SleepAudioRecording? = nil,
        endReason: SleepSessionEndReason = .expected
    ) -> SleepSessionOutcome {
        SleepSessionOutcomeClassifier.classify(
            SleepSessionOutcomeContext(
                sessionStart: start,
                sessionEnd: start.addingTimeInterval(duration),
                recorderStateAtEnd: recorderState,
                samples: samples,
                recording: recording,
                endReason: endReason
            )
        )
    }

    private func recording() -> SleepAudioRecording {
        SleepAudioRecording(
            fileName: "fixture.m4a",
            startedAt: start,
            endedAt: start.addingTimeInterval(8 * 60 * 60),
            duration: 8 * 60 * 60,
            fileSizeBytes: 1_024
        )
    }

    private func usableSamples() -> [SleepAudioSample] {
        [
            sample(quality: 0.7),
            sample(quality: 0.8),
            sample(quality: 0.6),
            sample(quality: 0.9)
        ]
    }

    private func poorSamples() -> [SleepAudioSample] {
        [
            sample(quality: 0.2, event: .poorSignal),
            sample(quality: 0.25, event: .poorSignal),
            sample(quality: 0.2, event: .poorSignal),
            sample(quality: 0.8)
        ]
    }

    private func sample(
        quality: Double,
        event: SleepAudioEventKind = .quiet
    ) -> SleepAudioSample {
        SleepAudioSample(
            timestamp: start,
            averagePower: -45,
            peakPower: -30,
            sampleQuality: quality,
            restlessnessScore: 0.2,
            eventKind: event
        )
    }
}
