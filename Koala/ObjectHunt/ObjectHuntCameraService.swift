import AVFoundation
import Combine
import Foundation

enum ObjectHuntCameraPreflightState: Equatable, Sendable {
    case idle
    case checking
    case needsPermission
    case requestingPermission
    case ready
    case denied
    case restricted
    case unavailable(String)
}

enum ObjectHuntCameraInterruption: Equatable, Sendable {
    case appInBackground
    case cameraInUseByAnotherApp
    case multipleForegroundApps
    case systemPressure
    case sensitiveContentProtection
    case system
}

enum ObjectHuntCameraRunState: Equatable, Sendable {
    case idle
    case starting
    case running
    case interrupted(ObjectHuntCameraInterruption)
    case confirmed(ObjectHuntTarget, WakeQuestVerificationOutcome)
    case stopped
    case failed(String)
}

enum ObjectHuntTorchState: Equatable, Sendable {
    case unavailable
    case off
    case on
    case failed(String)
}

enum ObjectHuntPhotoCaptureState: Equatable, Sendable {
    case idle
    case ready
    case capturing
    case noMatch
    case failed(String)
    case matched
}

/// UI-facing camera state for an Object Hunt quest.
///
/// A shutter press creates an in-memory `AVCapturePhoto`, then sends that single photo
/// to the configured verifier. The service never writes the photo to local storage.
@MainActor
final class ObjectHuntCameraService: ObservableObject {
    @Published private(set) var preflightState: ObjectHuntCameraPreflightState = .idle
    @Published private(set) var runState: ObjectHuntCameraRunState = .idle
    @Published private(set) var torchState: ObjectHuntTorchState = .unavailable
    @Published private(set) var photoCaptureState: ObjectHuntPhotoCaptureState = .idle
    @Published private(set) var latestAnalysisError: String?

    private let photoVerifier: any ObjectHuntPhotoVerifying
    private var target: ObjectHuntTarget?
    private var verificationTask: Task<Void, Never>?

    private lazy var captureEngine = ObjectHuntCaptureEngine { [weak self] event in
        Task { @MainActor [weak self] in
            self?.handle(event)
        }
    }

    init(photoVerifier: any ObjectHuntPhotoVerifying = CloudflareObjectHuntVerifier()) {
        self.photoVerifier = photoVerifier
    }

    /// The SwiftUI camera-preview wrapper can use this session with
    /// `AVCaptureVideoPreviewLayer`; capture remains owned by this service.
    var previewSession: AVCaptureSession {
        captureEngine.session
    }

    var canCapturePhoto: Bool {
        guard runState == .running else { return false }
        return photoCaptureState != .capturing
    }

    private var isQuestConfirmed: Bool {
        if case .confirmed = runState { return true }
        return false
    }

    @discardableResult
    func preflight() -> ObjectHuntCameraPreflightState {
        preflightState = .checking

        #if targetEnvironment(simulator)
        preflightState = .unavailable("Photo quests need a physical device camera.")
        return preflightState
        #else
        guard ObjectHuntCaptureEngine.hasBackCamera else {
            preflightState = .unavailable("A rear camera is not available on this device.")
            return preflightState
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            preflightState = .ready
        case .notDetermined:
            preflightState = .needsPermission
        case .denied:
            preflightState = .denied
        case .restricted:
            preflightState = .restricted
        @unknown default:
            preflightState = .unavailable("Camera authorization could not be determined.")
        }
        return preflightState
        #endif
    }

    /// Call during quest setup, not when the alarm is already ringing, so a wake-up
    /// flow is never blocked behind an unexpected system permission prompt.
    func requestPermission() async {
        #if targetEnvironment(simulator)
        _ = preflight()
        #else
        guard AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined else {
            _ = preflight()
            return
        }

        preflightState = .requestingPermission
        _ = await AVCaptureDevice.requestAccess(for: .video)
        _ = preflight()
        #endif
    }

    /// Starts a new quest only after setup-time camera preflight has succeeded.
    /// Alarm audio is intentionally controlled by the wake-flow coordinator, not here.
    func start(target: ObjectHuntTarget) {
        guard preflight() == .ready else {
            runState = .failed("Camera access must be ready before the photo quest can start.")
            return
        }

        verificationTask?.cancel()
        verificationTask = nil
        self.target = target
        photoCaptureState = .idle
        latestAnalysisError = nil
        runState = .starting
        captureEngine.start()
    }

    /// Captures one in-memory photo and sends it to the configured verifier. A failed
    /// match leaves the live camera running so the user can immediately try again.
    func capturePhoto() {
        guard canCapturePhoto else { return }
        photoCaptureState = .capturing
        latestAnalysisError = nil
        captureEngine.capturePhoto()
    }

    /// Clears a completed preview result without taking another photo. The live
    /// camera stays active so the user can reposition the object before retrying.
    func prepareForAnotherPhoto() {
        guard runState == .running, photoCaptureState != .capturing else { return }
        latestAnalysisError = nil
        photoCaptureState = .ready
    }

    func stop() {
        captureEngine.stop()
        verificationTask?.cancel()
        verificationTask = nil
        target = nil
        photoCaptureState = .idle
        latestAnalysisError = nil
    }

    func setTorchEnabled(_ enabled: Bool) {
        captureEngine.setTorchEnabled(enabled)
    }

    private func handle(_ event: ObjectHuntCaptureEvent) {
        switch event {
        case .running:
            if !isQuestConfirmed {
                runState = .running
                if photoCaptureState == .idle {
                    photoCaptureState = .ready
                }
            }
        case .stopped:
            if !isQuestConfirmed {
                runState = .stopped
            }
        case .interrupted(let interruption):
            runState = .interrupted(interruption)
        case .torchChanged(let state):
            torchState = state
        case .photoCheckFailed(let message):
            latestAnalysisError = message
            photoCaptureState = .failed(message)
        case .failed(let message):
            runState = .failed(message)
        case .photoCaptured(let data):
            verifyPhoto(data)
        }
    }

    private func verifyPhoto(_ data: Data) {
        guard let target, !isQuestConfirmed else { return }

        verificationTask?.cancel()
        let verifier = photoVerifier
        verificationTask = Task { [weak self] in
            let result = await verifier.verify(photoData: data, target: target)
            guard !Task.isCancelled else { return }
            self?.consumeVerification(result, target: target)
        }
    }

    private func consumeVerification(
        _ result: ObjectHuntRemoteVerificationResult,
        target: ObjectHuntTarget
    ) {
        guard !isQuestConfirmed else { return }
        latestAnalysisError = nil

        if case .notMatched(let reason) = result {
            latestAnalysisError = reason
            photoCaptureState = .noMatch
            return
        }

        if case .unavailable(let reason) = result {
            latestAnalysisError = reason
            if target == .madeBed {
                // Make the Bed is a completed-task check, so failing open here makes
                // an unreachable or stale Worker look like a successful result.
                // Keep the quest open until Gemini explicitly confirms the bed.
                photoCaptureState = .failed(reason)
                return
            }
        }

        guard let completionOutcome = result.questCompletionOutcome(for: target) else {
            return
        }
        photoCaptureState = .matched
        runState = .confirmed(target, completionOutcome)
        captureEngine.stop()
    }
}

private enum ObjectHuntCaptureEvent: Sendable {
    case running
    case stopped
    case interrupted(ObjectHuntCameraInterruption)
    case torchChanged(ObjectHuntTorchState)
    case photoCaptured(Data)
    case photoCheckFailed(String)
    case failed(String)
}

private enum ObjectHuntCaptureEngineError: LocalizedError {
    case cameraUnavailable
    case cameraInputUnavailable(String)
    case cannotAddCameraInput
    case cannotAddPhotoOutput

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable:
            "A rear camera is not available."
        case .cameraInputUnavailable(let detail):
            "The camera could not be opened: \(detail)"
        case .cannotAddCameraInput:
            "The camera input could not be added to the capture session."
        case .cannotAddPhotoOutput:
            "The camera photo output could not be added to the capture session."
        }
    }
}

/// Owns all blocking AVFoundation work away from the main actor.
private final class ObjectHuntCaptureEngine: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    static var hasBackCamera: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.koala.object-hunt.capture-session")
    private let eventHandler: @Sendable (ObjectHuntCaptureEvent) -> Void
    private let stillPhotoOutput = AVCapturePhotoOutput()

    private var camera: AVCaptureDevice?
    private var isConfigured = false
    private var observersInstalled = false

    init(eventHandler: @escaping @Sendable (ObjectHuntCaptureEvent) -> Void) {
        self.eventHandler = eventHandler
        super.init()
    }

    func start() {
        sessionQueue.async { [weak self] in
            guard let self else { return }

            do {
                if !isConfigured {
                    try configureSession()
                }
                installObserversIfNeeded()
                guard !session.isRunning else {
                    eventHandler(.running)
                    return
                }
                session.startRunning()
                eventHandler(session.isRunning ? .running : .failed("The camera session did not start."))
            } catch {
                eventHandler(.failed(error.localizedDescription))
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            turnTorchOffIfNeeded()
            if session.isRunning {
                session.stopRunning()
            }
            removeObservers()
            eventHandler(.torchChanged(camera?.hasTorch == true ? .off : .unavailable))
            eventHandler(.stopped)
        }
    }

    func setTorchEnabled(_ enabled: Bool) {
        sessionQueue.async { [weak self] in
            guard let self, let camera, camera.hasTorch, camera.isTorchAvailable else {
                self?.eventHandler(.torchChanged(.unavailable))
                return
            }

            do {
                try camera.lockForConfiguration()
                defer { camera.unlockForConfiguration() }

                if enabled {
                    try camera.setTorchModeOn(level: min(AVCaptureDevice.maxAvailableTorchLevel, 0.7))
                    eventHandler(.torchChanged(.on))
                } else {
                    camera.torchMode = .off
                    eventHandler(.torchChanged(.off))
                }
            } catch {
                eventHandler(.torchChanged(.failed(error.localizedDescription)))
            }
        }
    }

    func capturePhoto() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard session.isRunning else {
                eventHandler(.photoCheckFailed("The camera is not ready yet. Try again in a moment."))
                return
            }

            guard let connection = stillPhotoOutput.connection(with: .video) else {
                eventHandler(.photoCheckFailed("The camera could not prepare a photo."))
                return
            }

            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }

            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .balanced
            stillPhotoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func configureSession() throws {
        guard let camera = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        ) else {
            throw ObjectHuntCaptureEngineError.cameraUnavailable
        }

        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: camera)
        } catch {
            throw ObjectHuntCaptureEngineError.cameraInputUnavailable(error.localizedDescription)
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo

        guard session.canAddInput(input) else {
            throw ObjectHuntCaptureEngineError.cannotAddCameraInput
        }
        session.addInput(input)

        guard session.canAddOutput(stillPhotoOutput) else {
            session.removeInput(input)
            throw ObjectHuntCaptureEngineError.cannotAddPhotoOutput
        }
        session.addOutput(stillPhotoOutput)

        if let connection = stillPhotoOutput.connection(with: .video),
           connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }

        self.camera = camera
        isConfigured = true
        eventHandler(.torchChanged(camera.hasTorch ? .off : .unavailable))
    }

    private func installObserversIfNeeded() {
        guard !observersInstalled else { return }
        let center = NotificationCenter.default
        center.addObserver(
            self,
            selector: #selector(sessionWasInterrupted(_:)),
            name: AVCaptureSession.wasInterruptedNotification,
            object: session
        )
        center.addObserver(
            self,
            selector: #selector(sessionInterruptionEnded(_:)),
            name: AVCaptureSession.interruptionEndedNotification,
            object: session
        )
        center.addObserver(
            self,
            selector: #selector(sessionRuntimeError(_:)),
            name: AVCaptureSession.runtimeErrorNotification,
            object: session
        )
        observersInstalled = true
    }

    private func removeObservers() {
        guard observersInstalled else { return }
        NotificationCenter.default.removeObserver(self, name: AVCaptureSession.wasInterruptedNotification, object: session)
        NotificationCenter.default.removeObserver(self, name: AVCaptureSession.interruptionEndedNotification, object: session)
        NotificationCenter.default.removeObserver(self, name: AVCaptureSession.runtimeErrorNotification, object: session)
        observersInstalled = false
    }

    @objc private func sessionWasInterrupted(_ notification: Notification) {
        eventHandler(.interrupted(Self.interruption(from: notification)))
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !session.isRunning {
                session.startRunning()
            }
            eventHandler(session.isRunning ? .running : .failed("The camera did not resume after an interruption."))
        }
    }

    @objc private func sessionRuntimeError(_ notification: Notification) {
        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? NSError
        if error?.code == AVError.Code.mediaServicesWereReset.rawValue {
            sessionQueue.async { [weak self] in
                guard let self else { return }
                if !session.isRunning {
                    session.startRunning()
                }
                eventHandler(session.isRunning ? .running : .failed("The camera could not recover after a system reset."))
            }
        } else {
            eventHandler(.failed(error?.localizedDescription ?? "The camera session stopped unexpectedly."))
        }
    }

    private static func interruption(from notification: Notification) -> ObjectHuntCameraInterruption {
        guard let value = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber,
              let reason = AVCaptureSession.InterruptionReason(rawValue: value.intValue) else {
            return .system
        }

        switch reason {
        case .videoDeviceNotAvailableInBackground:
            return .appInBackground
        case .audioDeviceInUseByAnotherClient, .videoDeviceInUseByAnotherClient:
            return .cameraInUseByAnotherApp
        case .videoDeviceNotAvailableWithMultipleForegroundApps:
            return .multipleForegroundApps
        case .videoDeviceNotAvailableDueToSystemPressure:
            return .systemPressure
        case .sensitiveContentMitigationActivated:
            return .sensitiveContentProtection
        @unknown default:
            return .system
        }
    }

    private func turnTorchOffIfNeeded() {
        guard let camera, camera.hasTorch, camera.torchMode != .off else { return }
        do {
            try camera.lockForConfiguration()
            camera.torchMode = .off
            camera.unlockForConfiguration()
        } catch {
            eventHandler(.torchChanged(.failed(error.localizedDescription)))
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            eventHandler(.photoCheckFailed(error.localizedDescription))
            return
        }

        guard let photoData = photo.fileDataRepresentation() else {
            eventHandler(.photoCheckFailed("Koala could not read that photo. Please try again."))
            return
        }

        eventHandler(.photoCaptured(photoData))
    }
}
