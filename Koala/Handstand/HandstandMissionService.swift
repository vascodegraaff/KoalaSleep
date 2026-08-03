import AVFoundation
import Combine
import Foundation

struct HandstandMissionEvidence: Equatable, Sendable {
    let timedHoldFinished: Bool
    let userAttestedCompletion: Bool
}

enum HandstandMissionVerificationRejection: Equatable, Sendable {
    case timerIncomplete
    case manualConfirmationMissing
    case videoMissing
    case videoNotMatched(String)
    case verificationUnavailable(String)

    var message: String {
        switch self {
        case .timerIncomplete:
            "Finish the timed hold before confirming."
        case .manualConfirmationMissing:
            "Confirm the hold only after you have safely returned to the floor."
        case .videoMissing:
            "The Handstand video was not captured. Set up the camera and try again."
        case .videoNotMatched(let reason), .verificationUnavailable(let reason):
            reason
        }
    }
}

enum HandstandMissionVerificationDecision: Equatable, Sendable {
    case accepted(HandstandMissionVerificationMethod)
    case rejected(HandstandMissionVerificationRejection)
}

protocol HandstandMissionVerifying: Sendable {
    func verify(
        evidence: HandstandMissionEvidence
    ) async -> HandstandMissionVerificationDecision
}

/// V1's intentionally honest verifier.
///
/// A completed timer proves only that time passed. This service accepts the mission
/// only when the timer finished and the user deliberately attests completion. It does
/// not inspect camera, pose, motion, health, or form data.
struct ManualAttestationHandstandMissionVerifier: HandstandMissionVerifying {
    func verify(
        evidence: HandstandMissionEvidence
    ) async -> HandstandMissionVerificationDecision {
        guard evidence.timedHoldFinished else {
            return .rejected(.timerIncomplete)
        }
        guard evidence.userAttestedCompletion else {
            return .rejected(.manualConfirmationMissing)
        }
        return .accepted(.manualAttestation)
    }
}

enum HandstandRemoteVerificationResult: Equatable, Sendable {
    case matched(description: String)
    case notMatched(reason: String)
    case unavailable(reason: String)
}

protocol HandstandVideoVerifying: Sendable {
    func verify(
        videoData: Data,
        configuration: HandstandMissionConfiguration
    ) async -> HandstandRemoteVerificationResult
}

struct CloudflareHandstandConfiguration: Equatable, Sendable {
    let endpoint: URL
    let requestTimeout: TimeInterval

    init(endpoint: URL, requestTimeout: TimeInterval = 30) {
        self.endpoint = endpoint
        self.requestTimeout = requestTimeout
    }

    static func fromMainBundle() -> CloudflareHandstandConfiguration? {
        guard let objectHunt = CloudflareObjectHuntConfiguration.fromMainBundle(),
              var components = URLComponents(
                url: objectHunt.endpoint,
                resolvingAgainstBaseURL: false
              )
        else {
            return nil
        }

        components.path = "/v1/quests/handstand/verify"
        guard let endpoint = components.url else { return nil }
        return CloudflareHandstandConfiguration(endpoint: endpoint)
    }
}

/// Uploads the deliberate, silent quest clip through the same credential-hiding
/// Cloudflare boundary as Object Hunt. The Worker owns the Gemini model and prompt.
struct CloudflareHandstandVerifier: HandstandVideoVerifying {
    private let configuration: CloudflareHandstandConfiguration?
    private let installationID: UUID
    private let session: URLSession

    init(
        configuration: CloudflareHandstandConfiguration? = .fromMainBundle(),
        installationID: UUID? = nil,
        session: URLSession = .shared
    ) {
        self.configuration = configuration
        self.installationID = installationID ?? KoalaInstallationIdentifier.current()
        self.session = session
    }

    func verify(
        videoData: Data,
        configuration missionConfiguration: HandstandMissionConfiguration
    ) async -> HandstandRemoteVerificationResult {
        guard let configuration else {
            return .unavailable(reason: "Cloud verification is not configured.")
        }
        guard !videoData.isEmpty else {
            return .unavailable(reason: "Koala could not prepare the Handstand video.")
        }

        do {
            var request = URLRequest(
                url: configuration.endpoint,
                cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
                timeoutInterval: configuration.requestTimeout
            )
            request.httpMethod = "POST"
            request.allowsCellularAccess = true
            request.allowsConstrainedNetworkAccess = true
            request.allowsExpensiveNetworkAccess = true
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(
                installationID.uuidString.lowercased(),
                forHTTPHeaderField: "X-Koala-Install-ID"
            )
            request.httpBody = try Self.requestBody(
                videoData: videoData,
                configuration: missionConfiguration
            )

            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()

            guard let httpResponse = response as? HTTPURLResponse,
                  let result = Self.parseResponse(data)
            else {
                return .unavailable(reason: "Cloud verification returned an unreadable result.")
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                return .unavailable(reason: "Cloud verification is unavailable right now.")
            }
            return result
        } catch is CancellationError {
            return .unavailable(reason: "Verification was cancelled.")
        } catch {
            return .unavailable(reason: "Cloud verification is unavailable right now.")
        }
    }

    static func requestBody(
        videoData: Data,
        configuration: HandstandMissionConfiguration
    ) throws -> Data {
        try JSONEncoder().encode(
            HandstandVerificationRequest(
                holdDurationSeconds: configuration.holdDurationSeconds,
                supportPolicy: configuration.supportPolicy.workerValue,
                videoBase64: videoData.base64EncodedString()
            )
        )
    }

    static func parseResponse(_ data: Data) -> HandstandRemoteVerificationResult? {
        guard let response = try? JSONDecoder().decode(
            HandstandVerificationResponse.self,
            from: data
        ) else {
            return nil
        }

        switch response.status {
        case .matched:
            return .matched(
                description: response.description?.nonemptyTrimmed
                    ?? "completed handstand"
            )
        case .notMatched:
            return .notMatched(
                reason: response.reason?.nonemptyTrimmed
                    ?? "The full timed handstand was not clear in the video."
            )
        case .unavailable:
            return .unavailable(
                reason: response.reason?.nonemptyTrimmed
                    ?? "Cloud verification is unavailable right now."
            )
        }
    }
}

private struct HandstandVerificationRequest: Encodable {
    let holdDurationSeconds: Int
    let supportPolicy: String
    let videoBase64: String

    private enum CodingKeys: String, CodingKey {
        case holdDurationSeconds = "hold_duration_seconds"
        case supportPolicy = "support_policy"
        case videoBase64 = "video_base64"
    }
}

private struct HandstandVerificationResponse: Decodable {
    enum Status: String, Decodable {
        case matched
        case notMatched = "not_matched"
        case unavailable
    }

    let status: Status
    let description: String?
    let reason: String?
    let requestID: String

    private enum CodingKeys: String, CodingKey {
        case status
        case description
        case reason
        case requestID = "request_id"
    }
}

private extension HandstandSupportPolicy {
    var workerValue: String {
        switch self {
        case .wallSupported:
            "wall_supported"
        case .usualSafePractice:
            "usual_safe_practice"
        }
    }
}

private extension String {
    var nonemptyTrimmed: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

enum HandstandVideoCaptureState: Equatable {
    case idle
    case requestingPermission
    case previewing
    case recording
    case processing
    case recorded(Data)
    case failed(String)

    var isReadyToBegin: Bool {
        self == .previewing
    }
}

@MainActor
final class HandstandVideoCaptureService: ObservableObject {
    @Published private(set) var state: HandstandVideoCaptureState = .idle

    private var shouldDiscardNextRecording = false
    private var processingTask: Task<Void, Never>?

    private lazy var captureEngine = HandstandVideoCaptureEngine { [weak self] event in
        Task { @MainActor [weak self] in
            self?.handle(event)
        }
    }

    var previewSession: AVCaptureSession {
        captureEngine.session
    }

    func prepare() async {
        #if targetEnvironment(simulator)
        state = .failed("Handstand video preview needs a physical device camera.")
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            state = .idle
            captureEngine.startPreview()
        case .notDetermined:
            state = .requestingPermission
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                state = .failed("Camera access is required for Handstand verification.")
                return
            }
            captureEngine.startPreview()
        case .denied:
            state = .failed("Camera access is off. Enable Camera for Koala in Settings.")
        case .restricted:
            state = .failed("Camera access is restricted on this iPhone.")
        @unknown default:
            state = .failed("Camera access could not be determined.")
        }
        #endif
    }

    func beginRecording(maximumDurationSeconds: Int) {
        guard state.isReadyToBegin else { return }
        shouldDiscardNextRecording = false
        state = .recording
        captureEngine.startRecording(
            maximumDurationSeconds: maximumDurationSeconds
        )
    }

    func finishRecording() {
        guard state == .recording else { return }
        state = .processing
        captureEngine.stopRecording()
    }

    func discardRecording() {
        processingTask?.cancel()
        processingTask = nil

        switch state {
        case .recording, .processing:
            shouldDiscardNextRecording = true
            captureEngine.stopRecording()
        case .recorded:
            state = .previewing
        case .idle, .requestingPermission, .previewing, .failed:
            break
        }
    }

    func stop() {
        shouldDiscardNextRecording = true
        processingTask?.cancel()
        processingTask = nil
        captureEngine.stop()
        state = .idle
    }

    private func handle(_ event: HandstandVideoCaptureEvent) {
        switch event {
        case .previewReady:
            if state != .recording && state != .processing {
                state = .previewing
            }
        case .recordingStarted:
            state = .recording
        case .recordingFinished(let url):
            if shouldDiscardNextRecording {
                shouldDiscardNextRecording = false
                try? FileManager.default.removeItem(at: url)
                state = .previewing
                return
            }
            state = .processing
            processingTask?.cancel()
            processingTask = Task { [weak self] in
                do {
                    let data = try await Self.prepareVideoForUpload(from: url)
                    guard !Task.isCancelled else { return }
                    self?.state = .recorded(data)
                } catch {
                    self?.state = .failed(
                        "Koala could not prepare the Handstand video. Please try again."
                    )
                }
            }
        case .failed(let message):
            state = .failed(message)
        }
    }

    private static func prepareVideoForUpload(from sourceURL: URL) async throws -> Data {
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("koala-handstand-\(UUID().uuidString)")
            .appendingPathExtension("mp4")
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let asset = AVURLAsset(url: sourceURL)
        guard let exporter = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetLowQuality
        ) else {
            throw HandstandVideoCaptureError.exportUnavailable
        }

        try await exporter.export(to: outputURL, as: .mp4)
        let data = try Data(contentsOf: outputURL, options: .mappedIfSafe)
        guard !data.isEmpty, data.count <= 8_000_000 else {
            throw HandstandVideoCaptureError.outputTooLarge
        }
        return data
    }
}

private enum HandstandVideoCaptureError: Error {
    case exportUnavailable
    case outputTooLarge
}

private enum HandstandVideoCaptureEvent: Sendable {
    case previewReady
    case recordingStarted
    case recordingFinished(URL)
    case failed(String)
}

private final class HandstandVideoCaptureEngine: NSObject,
    AVCaptureFileOutputRecordingDelegate,
    @unchecked Sendable
{
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(
        label: "com.koala.handstand.capture-session"
    )
    private let eventHandler: @Sendable (HandstandVideoCaptureEvent) -> Void
    private let movieOutput = AVCaptureMovieFileOutput()

    private var isConfigured = false
    private var activeURL: URL?
    private var activeCamera: AVCaptureDevice?

    init(eventHandler: @escaping @Sendable (HandstandVideoCaptureEvent) -> Void) {
        self.eventHandler = eventHandler
        super.init()
    }

    func startPreview() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            do {
                if !isConfigured {
                    try configureSession()
                }
                if !session.isRunning {
                    session.startRunning()
                }
                eventHandler(
                    session.isRunning
                        ? .previewReady
                        : .failed("The Handstand camera did not start.")
                )
            } catch {
                eventHandler(.failed(error.localizedDescription))
            }
        }
    }

    func startRecording(maximumDurationSeconds: Int) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard session.isRunning, !movieOutput.isRecording else {
                eventHandler(.failed("The Handstand camera is not ready yet."))
                return
            }

            applyMovieOrientation()

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("koala-handstand-source-\(UUID().uuidString)")
                .appendingPathExtension("mov")
            activeURL = url
            movieOutput.maxRecordedDuration = CMTime(
                seconds: Double(maximumDurationSeconds + 2),
                preferredTimescale: 600
            )
            movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        sessionQueue.async { [weak self] in
            guard let self, movieOutput.isRecording else { return }
            movieOutput.stopRecording()
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if movieOutput.isRecording {
                movieOutput.stopRecording()
            }
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    private func configureSession() throws {
        let camera = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .front
        ) ?? AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        )
        guard let camera else {
            throw HandstandVideoCaptureEngineError.cameraUnavailable
        }
        activeCamera = camera

        let input = try AVCaptureDeviceInput(device: camera)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .medium

        guard session.canAddInput(input) else {
            throw HandstandVideoCaptureEngineError.cannotAddCameraInput
        }
        session.addInput(input)

        guard session.canAddOutput(movieOutput) else {
            session.removeInput(input)
            throw HandstandVideoCaptureEngineError.cannotAddMovieOutput
        }
        session.addOutput(movieOutput)

        applyMovieOrientation()
        isConfigured = true
    }

    /// Applies the camera-specific, gravity-aware angle to the MP4 connection.
    /// This keeps the recorded evidence aligned with the live preview.
    private func applyMovieOrientation() {
        guard
            let camera = activeCamera,
            let connection = movieOutput.connection(with: .video)
        else {
            return
        }

        let coordinator = AVCaptureDevice.RotationCoordinator(
            device: camera,
            previewLayer: nil
        )
        let angle = coordinator.videoRotationAngleForHorizonLevelCapture

        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }

        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = camera.position == .front
        }
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didStartRecordingTo fileURL: URL,
        from connections: [AVCaptureConnection]
    ) {
        eventHandler(.recordingStarted)
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        activeURL = nil
        if let error {
            try? FileManager.default.removeItem(at: outputFileURL)
            eventHandler(.failed("The Handstand video stopped: \(error.localizedDescription)"))
            return
        }
        eventHandler(.recordingFinished(outputFileURL))
    }
}

private enum HandstandVideoCaptureEngineError: LocalizedError {
    case cameraUnavailable
    case cannotAddCameraInput
    case cannotAddMovieOutput

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            "A camera is not available for the Handstand Morning Quest."
        case .cannotAddCameraInput:
            "The Handstand camera input could not be opened."
        case .cannotAddMovieOutput:
            "The Handstand video recorder could not be started."
        }
    }
}
