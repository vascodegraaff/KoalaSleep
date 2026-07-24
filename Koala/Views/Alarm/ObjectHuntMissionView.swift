import SwiftUI
import UIKit

enum ObjectHuntMissionPresentationMode: Hashable {
    case wakeRun(WakeRunID)
    case preview(ObjectHuntTarget)

    enum CompletionDisposition: Equatable {
        case finishWakeRun
        case dismissPreview
    }

    var isPreview: Bool {
        if case .preview = self { return true }
        return false
    }

    var allowsInteractiveDismiss: Bool { isPreview }
    var showsEmergencyExit: Bool { !isPreview }

    var completionDisposition: CompletionDisposition {
        isPreview ? .dismissPreview : .finishWakeRun
    }

    /// Presentation copy shared by the mission UI and its regression tests.
    var eyebrowTitle: String {
        isPreview ? "KOALA SLEEP" : "WAKE-UP QUEST"
    }
}

/// Deterministic UI-test states for the Figma app-flow capture harness.
///
/// The iOS Simulator has no rear camera, so the real mission correctly stops at its
/// unavailable-camera state there. These states render the shipping mission chrome and
/// result cards without starting AVFoundation. They are only reachable through the
/// `-KOALA_QUEST_SNAPSHOT` UI-test launch hook in `KoalaApp`.
enum ObjectHuntMissionSnapshotState: String, Hashable {
    case camera
    case checking
    case failure
    case success
}

/// The full-screen camera experience shared by persisted wake runs and safe previews.
///
/// Alarm audio, persistence, and progression remain owned outside this view. Preview
/// mode receives only a target and a dismiss callback, so it cannot complete a wake
/// run, stop an alarm, or award XP.
@MainActor
struct ObjectHuntMissionView: View {
    @State private var target: ObjectHuntTarget
    private let availableTargets: [ObjectHuntTarget]
    private let presentationMode: ObjectHuntMissionPresentationMode
    private let snapshotState: ObjectHuntMissionSnapshotState?

    private let onWakeMissionCompleted: ((WakeQuestVerificationOutcome) -> Void)?
    private let onEmergencyExit: (() -> Void)?
    private let onPreviewFinished: (() -> Void)?

    @StateObject private var cameraService: ObjectHuntCameraService
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var hasReportedMissionCompletion = false
    @State private var hasReportedExit = false
    @State private var displayedScrollerTarget: ObjectHuntTarget?

    init(
        wakeRun: WakeRun,
        onMissionCompleted: @escaping (WakeQuestVerificationOutcome) -> Void,
        onEmergencyExit: @escaping () -> Void
    ) {
        let selectedTarget: ObjectHuntTarget
        let configuredTargets: [ObjectHuntTarget]

        switch wakeRun.wakeMission {
        case let .objectHunt(occurrence):
            selectedTarget = occurrence.selectedTarget
            configuredTargets = ObjectHuntTarget.objectHuntCases.filter(
                occurrence.configuration.targetPool.contains
            )
        case .makeBed:
            selectedTarget = .madeBed
            configuredTargets = [.madeBed]
        case .handstand:
            // ContentView must dispatch handstand runs to HandstandMissionView. Fail
            // closed if a future call site routes one into the camera-only view;
            // silently substituting Object Hunt could falsely complete the wrong quest.
            preconditionFailure(
                "Handstand wake runs must be presented with HandstandMissionView."
            )
        }
        _target = State(initialValue: selectedTarget)
        availableTargets = configuredTargets
        presentationMode = .wakeRun(wakeRun.id)
        snapshotState = nil
        onWakeMissionCompleted = onMissionCompleted
        self.onEmergencyExit = onEmergencyExit
        onPreviewFinished = nil
        _cameraService = StateObject(wrappedValue: ObjectHuntCameraService())
    }

    /// Presents a live Object Hunt as a safety handoff without rewriting the original
    /// persisted mission occurrence. This remains a live route: success and the
    /// deliberate emergency exit are reported to the owning wake flow.
    init(
        saferFallbackFor wakeRunID: WakeRunID,
        target: ObjectHuntTarget,
        onMissionCompleted: @escaping (WakeQuestVerificationOutcome) -> Void,
        onEmergencyExit: @escaping () -> Void
    ) {
        _target = State(initialValue: target)
        availableTargets = ObjectHuntTarget.objectHuntCases
        presentationMode = .wakeRun(wakeRunID)
        snapshotState = nil
        onWakeMissionCompleted = onMissionCompleted
        self.onEmergencyExit = onEmergencyExit
        onPreviewFinished = nil
        _cameraService = StateObject(wrappedValue: ObjectHuntCameraService())
    }

    init(
        previewing target: ObjectHuntTarget,
        onPreviewFinished: @escaping () -> Void
    ) {
        _target = State(initialValue: target)
        availableTargets = target == .madeBed ? [.madeBed] : ObjectHuntTarget.objectHuntCases
        presentationMode = .preview(target)
        snapshotState = nil
        onWakeMissionCompleted = nil
        onEmergencyExit = nil
        self.onPreviewFinished = onPreviewFinished
        _cameraService = StateObject(wrappedValue: ObjectHuntCameraService())
    }

    init(
        snapshotting state: ObjectHuntMissionSnapshotState,
        target: ObjectHuntTarget = .book
    ) {
        _target = State(initialValue: target)
        availableTargets = target == .madeBed ? [.madeBed] : ObjectHuntTarget.objectHuntCases
        presentationMode = .preview(target)
        snapshotState = state
        onWakeMissionCompleted = nil
        onEmergencyExit = nil
        onPreviewFinished = nil
        _cameraService = StateObject(wrappedValue: ObjectHuntCameraService())
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                KoalaTheme.gamifiedCanvas
                    .ignoresSafeArea()

                missionContent(in: geometry.size)

                if let displayedPreviewFeedback {
                    previewFeedbackOverlay(
                        displayedPreviewFeedback,
                        minimumHeight: geometry.size.height
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                if snapshotState == nil, let blockingState {
                    blockingOverlay(for: blockingState, minimumHeight: geometry.size.height)
                }
            }
        }
        .background(KoalaTheme.gamifiedCanvas)
        .interactiveDismissDisabled(!presentationMode.allowsInteractiveDismiss)
        .task(id: presentationMode) {
            guard snapshotState == nil else { return }
            prepareCameraIfNeeded()
        }
        .onChange(of: cameraService.runState) { _, newState in
            reportMissionCompletionIfNeeded(for: newState)
        }
        .onChange(of: cameraService.photoCaptureState) { _, newState in
            guard presentationMode.isPreview else { return }
            switch newState {
            case .noMatch, .failed:
                Haptics.impact(.rigid)
            case .idle, .ready, .capturing, .matched:
                break
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard snapshotState == nil, newPhase == .active else { return }
            prepareCameraIfNeeded()
        }
        .onDisappear {
            if snapshotState == nil {
                cameraService.stop()
            }
        }
    }

    private func missionContent(in size: CGSize) -> some View {
        let scanSize = min(max(size.width * 0.54, 170), min(size.height * 0.3, 250))

        return VStack(spacing: 14) {
            brandHeader

            cameraViewport(scanSize: scanSize)

            cameraControls
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
    }

    private var brandHeader: some View {
        HStack(spacing: 10) {
            Image("KoalaAppIcon")
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                }
                .accessibilityHidden(true)

            Text("Koala Sleep")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)

            Spacer()

            if presentationMode.isPreview {
                Button(action: reportExitIfNeeded) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                        .frame(width: 44, height: 44)
                        .background(Color.black.opacity(0.055), in: Circle())
                        .overlay {
                            Circle().stroke(Color.black.opacity(0.055), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close quest preview")
            }
        }
        .frame(height: 52)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .contain)
    }

    private func cameraViewport(scanSize: CGFloat) -> some View {
        let isAnalyzing = displayedPhotoCaptureState == .capturing

        return ZStack {
            Group {
                if snapshotState != nil {
                    snapshotCameraBackdrop
                } else if cameraService.preflightState == .ready {
                    ObjectHuntCameraPreview(session: cameraService.previewSession)
                        .blur(radius: isAnalyzing ? 18 : 0)
                        .scaleEffect(isAnalyzing ? 1.04 : 1)
                        .animation(.easeInOut(duration: 0.22), value: isAnalyzing)
                        .accessibilityHidden(true)
                } else {
                    KoalaTheme.nightSheetGradient
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            LinearGradient(
                colors: [Color.black.opacity(0.2), .clear, Color.black.opacity(0.28)],
                startPoint: .top,
                endPoint: .bottom
            )
            .accessibilityHidden(true)

            ZStack {
                ObjectHuntScanGuide()
                    .frame(width: scanSize, height: scanSize)

                ObjectHuntTargetScroller(
                    target: target,
                    targets: availableTargets
                ) { displayedTarget in
                    displayedScrollerTarget = displayedTarget
                }
                    .id(target)
                    .frame(maxWidth: .infinity)
            }
            .opacity(isAnalyzing ? 0 : 1)
            .scaleEffect(isAnalyzing ? 0.96 : 1)
            .animation(.easeOut(duration: 0.18), value: isAnalyzing)
            .accessibilityHidden(true)

            if isAnalyzing {
                analysisOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }

            VStack {
                Text((displayedScrollerTarget ?? target).questPrompt)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.72)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.42), radius: 8, y: 2)
                    .contentTransition(.numericText())
                    .animation(
                        .snappy(duration: 0.22),
                        value: displayedScrollerTarget
                    )

                Spacer()

                cameraStatusChip
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 18, y: 8)
        .accessibilityLabel("Camera viewfinder. Center the \(target.displayName.lowercased()) inside the frame.")
    }

    private var snapshotCameraBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: 0x202C3C),
                    Color(hex: 0x344A57),
                    Color(hex: 0x151D2A),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(KoalaTheme.teal.opacity(0.16))
                .frame(width: 280, height: 280)
                .blur(radius: 26)
                .offset(x: -100, y: -170)

            Circle()
                .fill(KoalaTheme.iris.opacity(0.18))
                .frame(width: 240, height: 240)
                .blur(radius: 32)
                .offset(x: 120, y: 190)
        }
        .accessibilityHidden(true)
    }

    private var torchButton: some View {
        let isOn = cameraService.torchState == .on
        let isAnalyzing = displayedPhotoCaptureState == .capturing
        let isAvailable: Bool = if snapshotState != nil {
            true
        } else {
            switch cameraService.torchState {
            case .off, .on:
                true
            case .unavailable, .failed:
                false
            }
        }

        return Button {
            cameraService.setTorchEnabled(!isOn)
        } label: {
            Image(systemName: "bolt.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isOn ? KoalaTheme.amber : KoalaTheme.inkMuted)
                .frame(width: 56, height: 56)
                .background(isOn ? KoalaTheme.amber.opacity(0.14) : Color.black.opacity(0.055), in: Circle())
                .overlay {
                    Circle().stroke(Color.black.opacity(0.055), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable || isAnalyzing)
        .opacity(isAvailable && !isAnalyzing ? 1 : 0.38)
        .accessibilityLabel(isOn ? "Turn flashlight off" : "Turn flashlight on")
        .accessibilityHint(isAvailable ? "Toggles the rear camera light." : "The flashlight is unavailable.")
    }

    private var cameraControls: some View {
        VStack(spacing: 6) {
            ZStack {
                captureButton

                HStack {
                    if availableTargets.count > 1 {
                        shuffleButton
                    }

                    Spacer()

                    torchButton
                }
            }
            .frame(height: 88)
            .padding(.horizontal, 10)

            if presentationMode.showsEmergencyExit {
                HoldToEmergencyExitButton(duration: 3) {
                    reportExitIfNeeded()
                }
            }
        }
    }

    private var shuffleButton: some View {
        Button(action: shuffleTarget) {
            Image(systemName: "shuffle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 56, height: 56)
                .background(Color.white.opacity(0.64), in: Circle())
                .overlay {
                    Circle().stroke(Color.black.opacity(0.06), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(!canShuffleTarget)
        .opacity(canShuffleTarget ? 1 : 0.4)
        .accessibilityLabel("Shuffle object")
        .accessibilityHint("Chooses a different object for this hunt.")
    }

    private var captureButton: some View {
        let isCapturing = displayedPhotoCaptureState == .capturing
        let canCapture = snapshotState == .camera || cameraService.canCapturePhoto
        let title: String = switch displayedPhotoCaptureState {
        case .noMatch, .failed:
            "Try another photo"
        case .idle, .ready, .capturing, .matched:
            "Take photo"
        }

        return Button {
            guard snapshotState == nil else { return }
            Haptics.impact(.medium)
            cameraService.capturePhoto()
        } label: {
            ZStack {
                Circle()
                    .fill(.white)
                    .frame(width: 82, height: 82)
                    .overlay {
                        Circle().stroke(Color.black.opacity(0.12), lineWidth: 2)
                    }
                    .shadow(color: Color.black.opacity(0.11), radius: 12, y: 5)

                Circle()
                    .fill(isCapturing ? KoalaTheme.iris.opacity(0.42) : KoalaTheme.ink)
                    .frame(width: 64, height: 64)

                if isCapturing {
                    ProgressView()
                        .tint(.white)
                        .controlSize(.regular)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!canCapture)
        .opacity(canCapture || isCapturing ? 1 : 0.55)
        .accessibilityLabel(isCapturing ? "Checking photo" : title)
        .accessibilityHint("Takes a photo and sends it securely for quest verification.")
    }

    @ViewBuilder
    private var cameraStatusChip: some View {
        switch displayedPhotoCaptureState {
        case .idle:
            statusChip("Starting…", symbol: nil, tint: .white, showsProgress: true)
        case .ready:
            EmptyView()
        case .capturing:
            EmptyView()
        case .noMatch:
            statusChip("Try again", symbol: "arrow.clockwise", tint: KoalaTheme.amber)
        case .failed:
            statusChip("Try again", symbol: "exclamationmark", tint: KoalaTheme.amber)
        case .matched:
            statusChip(
                target.verificationStatusTitle,
                symbol: "checkmark",
                tint: KoalaTheme.goodGreen
            )
        }
    }

    private func statusChip(
        _ title: String,
        symbol: String?,
        tint: Color,
        showsProgress: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            if showsProgress {
                ProgressView()
                    .tint(tint)
                    .controlSize(.small)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.caption.weight(.heavy))
            }

            Text(title)
                .font(.subheadline.weight(.bold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 15)
        .frame(height: 40)
        .background(.black.opacity(0.58), in: Capsule())
        .overlay {
            Capsule().stroke(.white.opacity(0.12), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var analysisOverlay: some View {
        Text("Checking \(target.displayName.lowercased())…")
            .font(.system(.title2, design: .rounded, weight: .bold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
            .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
            .accessibilityLabel("Checking photo for a \(target.displayName.lowercased())")
    }

    private var previewFeedback: ObjectHuntPreviewFeedback? {
        guard presentationMode.isPreview else { return nil }

        switch cameraService.photoCaptureState {
        case .idle, .ready, .capturing:
            return nil
        case .noMatch:
            return .failure(
                title: target.verificationFailureTitle,
                detail: target.verificationRetryMessage
            )
        case .failed(let message):
            return .failure(
                title: "Photo check failed",
                detail: message
            )
        case .matched:
            return .success(
                usedOfflineFallback: cameraService.latestAnalysisError != nil
            )
        }
    }

    private var displayedPhotoCaptureState: ObjectHuntPhotoCaptureState {
        switch snapshotState {
        case .camera:
            .ready
        case .checking:
            .capturing
        case .failure:
            .noMatch
        case .success:
            .matched
        case nil:
            cameraService.photoCaptureState
        }
    }

    private var displayedPreviewFeedback: ObjectHuntPreviewFeedback? {
        switch snapshotState {
        case .camera, .checking:
            nil
        case .failure:
            .failure(
                title: target.verificationFailureTitle,
                detail: target.verificationRetryMessage
            )
        case .success:
            .success(usedOfflineFallback: false)
        case nil:
            previewFeedback
        }
    }

    private func previewFeedbackOverlay(
        _ feedback: ObjectHuntPreviewFeedback,
        minimumHeight: CGFloat
    ) -> some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()

            previewResultCard(for: feedback)
                .padding(.horizontal, 22)
                .padding(.vertical, 34)
        }
        .frame(maxWidth: .infinity, minHeight: minimumHeight)
        .animation(.snappy(duration: 0.28), value: feedback)
    }

    private func previewResultCard(for feedback: ObjectHuntPreviewFeedback) -> some View {
        let presentation = feedback.resultPresentation(for: target)

        return VStack(spacing: 20) {
            Image(systemName: presentation.symbol)
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(presentation.tint)
                .frame(width: 82, height: 82)
                .background(presentation.tint.opacity(0.14), in: Circle())

            VStack(spacing: 8) {
                Text(presentation.eyebrow)
                    .font(.caption.weight(.heavy))
                    .tracking(0.8)
                    .foregroundStyle(presentation.tint)

                Text(presentation.title)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)

                Text(presentation.detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                Button(presentation.primaryActionTitle) {
                    switch feedback {
                    case .failure:
                        cameraService.prepareForAnotherPhoto()
                    case .success:
                        reportExitIfNeeded()
                    }
                }
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(presentation.tint, in: Capsule())
                .buttonStyle(.plain)

                Button(presentation.secondaryActionTitle) {
                    switch feedback {
                    case .failure:
                        reportExitIfNeeded()
                    case .success:
                        cameraService.start(target: target)
                    }
                }
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(KoalaTheme.inkSub)
                .buttonStyle(.plain)
            }
        }
        .padding(26)
        .frame(maxWidth: 390)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(presentation.tint.opacity(0.24), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.34), radius: 24, y: 14)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(presentation.accessibilityIdentifier)
    }

    private var blockingState: ObjectHuntMissionBlockingState? {
        switch cameraService.preflightState {
        case .idle, .checking:
            return .checking
        case .needsPermission:
            return .needsPermission
        case .requestingPermission:
            return .requestingPermission
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .unavailable(let message):
            return .unavailable(message)
        case .ready:
            break
        }

        switch cameraService.runState {
        case .idle, .starting, .running, .confirmed:
            return nil
        case .interrupted(let interruption):
            return .interrupted(interruption)
        case .stopped:
            guard !hasReportedMissionCompletion, !hasReportedExit else { return nil }
            return .failed("The camera session ended before Koala found the object.")
        case .failed(let message):
            return .failed(message)
        }
    }

    private func blockingOverlay(
        for state: ObjectHuntMissionBlockingState,
        minimumHeight: CGFloat
    ) -> some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: state.symbol)
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(state.tint)
                        .frame(width: 70, height: 70)
                        .background(state.tint.opacity(0.14), in: Circle())

                    VStack(spacing: 8) {
                        Text(state.title)
                            .font(.system(.title2, design: .rounded, weight: .heavy))
                            .foregroundStyle(KoalaTheme.ink)
                            .multilineTextAlignment(.center)

                        Text(state.message)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    blockingPrimaryAction(for: state)

                    if presentationMode.isPreview {
                        Divider()

                        missionActionButton("Close Preview", symbol: "xmark") {
                            reportExitIfNeeded()
                        }
                    } else if presentationMode.showsEmergencyExit && state.allowsEmergencyExit {
                        Divider()

                        VStack(spacing: 9) {
                            Text("Only use this if the camera cannot work.")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(KoalaTheme.inkSub)

                            HoldToEmergencyExitButton(duration: 3) {
                                reportExitIfNeeded()
                            }
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 420)
                .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .shadow(color: .black.opacity(0.32), radius: 24, y: 14)
                .padding(.horizontal, 22)
                .padding(.vertical, 34)
                .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .center)
            }
            .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func blockingPrimaryAction(for state: ObjectHuntMissionBlockingState) -> some View {
        switch state {
        case .checking, .requestingPermission:
            ProgressView()
                .tint(KoalaTheme.iris)
                .controlSize(.large)
                .accessibilityLabel(state.title)

        case .needsPermission:
            missionActionButton("Allow camera", symbol: "camera.fill") {
                Task {
                    await cameraService.requestPermission()
                    startCameraIfReady()
                }
            }

        case .denied:
            missionActionButton("Open Camera Settings", symbol: "gearshape.fill") {
                guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
                openURL(settingsURL)
            }

        case .failed:
            missionActionButton("Try Camera Again", symbol: "arrow.clockwise") {
                cameraService.start(target: target)
            }

        case .unavailable:
            missionActionButton("Check Camera Again", symbol: "arrow.clockwise") {
                prepareCameraIfNeeded(forceRestart: true)
            }

        case .restricted, .interrupted:
            EmptyView()
        }
    }

    private func missionActionButton(
        _ title: String,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(KoalaTheme.iris, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func prepareCameraIfNeeded(forceRestart: Bool = false) {
        guard snapshotState == nil, !hasReportedMissionCompletion, !hasReportedExit else { return }

        let preflight = cameraService.preflight()
        guard preflight == .ready else { return }

        if forceRestart {
            cameraService.start(target: target)
            return
        }

        switch cameraService.runState {
        case .idle, .stopped:
            cameraService.start(target: target)
        case .starting, .running, .interrupted, .confirmed, .failed:
            break
        }
    }

    private var canShuffleTarget: Bool {
        availableTargets.count > 1 &&
            displayedPhotoCaptureState != .capturing &&
            displayedPreviewFeedback == nil
    }

    private func shuffleTarget() {
        guard canShuffleTarget,
              let newTarget = availableTargets.filter({ $0 != target }).randomElement()
        else {
            return
        }

        Haptics.prepare(.light)
        displayedScrollerTarget = nil

        withAnimation(.snappy(duration: 0.22)) {
            target = newTarget
        }

        if snapshotState == nil {
            cameraService.start(target: newTarget)
        }
    }

    private func startCameraIfReady() {
        guard cameraService.preflightState == .ready else { return }
        cameraService.start(target: target)
    }

    private func reportMissionCompletionIfNeeded(for state: ObjectHuntCameraRunState) {
        guard case let .confirmed(confirmedTarget, verificationOutcome) = state,
              confirmedTarget == target,
              !hasReportedMissionCompletion,
              !hasReportedExit else {
            return
        }

        // A preview must remain visible long enough to communicate the result and
        // let the user deliberately finish or test another photo.
        if presentationMode.isPreview {
            Haptics.success()
            return
        }

        hasReportedMissionCompletion = true
        cameraService.stop()
        Haptics.success()

        switch presentationMode.completionDisposition {
        case .finishWakeRun:
            onWakeMissionCompleted?(verificationOutcome)
        case .dismissPreview:
            onPreviewFinished?()
        }
    }

    private func reportExitIfNeeded() {
        guard !hasReportedMissionCompletion, !hasReportedExit else { return }

        hasReportedExit = true
        cameraService.stop()

        if presentationMode.isPreview {
            onPreviewFinished?()
        } else {
            onEmergencyExit?()
        }
    }
}

private enum ObjectHuntMissionBlockingState: Equatable {
    case checking
    case needsPermission
    case requestingPermission
    case denied
    case restricted
    case unavailable(String)
    case interrupted(ObjectHuntCameraInterruption)
    case failed(String)

    var title: String {
        switch self {
        case .checking:
            "Checking camera"
        case .needsPermission:
            "Camera access needed"
        case .requestingPermission:
            "Waiting for camera access"
        case .denied:
            "Camera access is off"
        case .restricted:
            "Camera access is restricted"
        case .unavailable:
            "Rear camera unavailable"
        case .interrupted:
            "Camera paused"
        case .failed:
            "Camera stopped"
        }
    }

    var message: String {
        switch self {
        case .checking:
            "Koala is checking whether this photo quest can use the rear camera."
        case .needsPermission:
            "This photo quest needs the rear camera. Only photos you take are sent through Koala’s secure service to Gemini for verification."
        case .requestingPermission:
            "Choose Allow in the iOS camera prompt to continue the quest."
        case .denied:
            "Turn on Camera access for Koala in Settings, then return here to finish the quest."
        case .restricted:
            "iOS restrictions are preventing Koala from using the camera."
        case .unavailable(let detail), .failed(let detail):
            detail
        case .interrupted(let interruption):
            interruption.message
        }
    }

    var symbol: String {
        switch self {
        case .checking, .requestingPermission:
            "camera.metering.center.weighted"
        case .needsPermission:
            "camera.fill"
        case .denied, .restricted:
            "camera.fill.badge.ellipsis"
        case .unavailable, .failed:
            "exclamationmark.camera.fill"
        case .interrupted:
            "pause.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .checking, .needsPermission, .requestingPermission:
            KoalaTheme.iris
        case .denied, .restricted, .unavailable, .interrupted, .failed:
            KoalaTheme.coral
        }
    }

    var allowsEmergencyExit: Bool {
        switch self {
        case .denied, .restricted, .unavailable, .interrupted, .failed:
            true
        case .checking, .needsPermission, .requestingPermission:
            false
        }
    }
}

private enum ObjectHuntPreviewFeedback: Equatable {
    case failure(title: String, detail: String)
    case success(usedOfflineFallback: Bool)

    func resultPresentation(for target: ObjectHuntTarget) -> ObjectHuntPreviewResultPresentation {
        switch self {
        case .failure(let title, let detail):
            return ObjectHuntPreviewResultPresentation(
                eyebrow: "QUEST TEST FAILED",
                title: title,
                detail: detail,
                symbol: "xmark.circle.fill",
                tint: KoalaTheme.coral,
                primaryActionTitle: "Try again",
                secondaryActionTitle: "Close preview",
                accessibilityIdentifier: "quest-preview-failure"
            )
        case .success(let usedOfflineFallback):
            return ObjectHuntPreviewResultPresentation(
                eyebrow: usedOfflineFallback ? "OFFLINE FALLBACK" : "QUEST TEST PASSED",
                title: "Nice work!",
                detail: usedOfflineFallback
                    ? "Verification was unavailable, so Koala allowed this photo. Preview tests never award XP."
                    : "Gemini confirmed the \(target.displayName.lowercased()). This quest is ready for your alarm.",
                symbol: "checkmark.circle.fill",
                tint: KoalaTheme.goodGreen,
                primaryActionTitle: "Done",
                secondaryActionTitle: "Test again",
                accessibilityIdentifier: "quest-preview-success"
            )
        }
    }
}

private struct ObjectHuntPreviewResultPresentation {
    let eyebrow: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    let primaryActionTitle: String
    let secondaryActionTitle: String
    let accessibilityIdentifier: String
}

private extension ObjectHuntCameraInterruption {
    var message: String {
        switch self {
        case .appInBackground:
            "Keep Koala open in the foreground. The camera will resume automatically."
        case .cameraInUseByAnotherApp:
            "Another app is using the camera. Close it and return to Koala."
        case .multipleForegroundApps:
            "Make Koala full screen so iOS can restore the camera."
        case .systemPressure:
            "Your iPhone paused the camera to protect itself. Give it a moment to recover."
        case .sensitiveContentProtection:
            "iOS paused camera access for privacy protection."
        case .system:
            "iOS temporarily interrupted the camera. It will resume when available."
        }
    }
}

private struct ObjectHuntScanGuide: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 34, style: .continuous)
            .fill(Color.black.opacity(0.035))
            .overlay {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .stroke(.white.opacity(0.88), lineWidth: 3)
            }
        .shadow(color: .black.opacity(0.2), radius: 18, y: 7)
    }
}

/// A Wayk-inspired presentation reel that spins through possible objects and settles
/// on the mission's already-selected target. It never changes the verification target.
private struct ObjectHuntTargetScroller: View {
    let target: ObjectHuntTarget
    let targets: [ObjectHuntTarget]
    let onDisplayedTargetChanged: (ObjectHuntTarget) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var displayedTarget: ObjectHuntTarget
    @State private var hasStarted = false

    init(
        target: ObjectHuntTarget,
        targets: [ObjectHuntTarget],
        onDisplayedTargetChanged: @escaping (ObjectHuntTarget) -> Void
    ) {
        self.target = target
        self.targets = targets.contains(target) ? targets : [target]
        self.onDisplayedTargetChanged = onDisplayedTargetChanged
        _displayedTarget = State(initialValue: target)
    }

    var body: some View {
        Group {
            if targets.count == 1 {
                targetCard(displayedTarget, isSelected: true)
            } else {
                HStack(spacing: 14) {
                    targetCard(previousTarget, isSelected: false)
                    targetCard(displayedTarget, isSelected: true)
                    targetCard(nextTarget, isSelected: false)
                }
            }
        }
        .frame(height: 82)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Photo quest target: \(target.displayName)")
        .task {
            await runScroller()
        }
    }

    private func targetCard(
        _ item: ObjectHuntTarget,
        isSelected: Bool
    ) -> some View {
        Text(item.emoji)
            .font(.system(size: isSelected ? 52 : 34))
            .frame(
                width: isSelected ? 78 : 54,
                height: isSelected ? 78 : 54
            )
            .background(
                isSelected ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.black.opacity(0.22)),
                in: Circle()
            )
            .overlay {
                Circle()
                    .stroke(
                        .white.opacity(isSelected ? 0.72 : 0.26),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .scaleEffect(isSelected ? 1 : 0.88)
            .opacity(isSelected ? 1 : 0.62)
            .shadow(color: .black.opacity(isSelected ? 0.24 : 0.12), radius: 10, y: 4)
            .contentTransition(.numericText())
            .animation(.snappy(duration: 0.22), value: item)
    }

    @MainActor
    private func runScroller() async {
        guard !hasStarted else { return }
        hasStarted = true
        onDisplayedTargetChanged(displayedTarget)

        guard targets.count > 1 else {
            displayedTarget = target
            return
        }

        if !reduceMotion {
            Haptics.prepare(.light)

            for candidate in shuffleCandidates {
                guard !Task.isCancelled else { return }
                withAnimation(.snappy(duration: 0.22)) {
                    displayedTarget = candidate
                    onDisplayedTargetChanged(candidate)
                }
                Haptics.impact(.light)
                try? await Task.sleep(for: .milliseconds(180))
            }

            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.28, extraBounce: 0.08)) {
                displayedTarget = target
                onDisplayedTargetChanged(target)
            }
            Haptics.impact(.rigid)
        } else {
            displayedTarget = target
            onDisplayedTargetChanged(target)
            Haptics.impact(.rigid)
        }
    }

    private var shuffleCandidates: [ObjectHuntTarget] {
        Array(targets.lazy.filter { $0 != target }.prefix(5))
    }

    private var previousTarget: ObjectHuntTarget {
        relativeTarget(offset: -1)
    }

    private var nextTarget: ObjectHuntTarget {
        relativeTarget(offset: 1)
    }

    private func relativeTarget(offset: Int) -> ObjectHuntTarget {
        let currentIndex = targets.firstIndex(of: displayedTarget) ?? targets.startIndex
        let wrappedIndex = (currentIndex + offset + targets.count) % targets.count
        return targets[wrappedIndex]
    }
}

private struct HoldToEmergencyExitButton: View {
    let duration: TimeInterval
    let onCompleted: () -> Void

    @State private var holdProgress = 0.0
    @State private var didComplete = false
    @State private var accessibilityHoldTask: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(KoalaTheme.coral.opacity(0.13))

            GeometryReader { geometry in
                Capsule()
                    .fill(KoalaTheme.coral.opacity(0.3))
                    .frame(width: geometry.size.width * holdProgress)
            }
            .clipShape(Capsule())

            Label("Hold 3 seconds · end without XP", systemImage: "hand.tap.fill")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(KoalaTheme.coral)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
        }
        .frame(height: 52)
        .overlay {
            Capsule().stroke(KoalaTheme.coral.opacity(0.42), lineWidth: 1)
        }
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: duration, maximumDistance: 44) {
            finishHold()
        } onPressingChanged: { isPressing in
            guard !didComplete else { return }
            if isPressing {
                withAnimation(.linear(duration: duration)) {
                    holdProgress = 1
                }
            } else {
                withAnimation(.easeOut(duration: 0.18)) {
                    holdProgress = 0
                }
            }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Emergency exit. End quest without XP")
        .accessibilityHint("Activate, then wait three seconds. Use only when the camera cannot work.")
        .accessibilityAction {
            beginAccessibilityHold()
        }
        .onDisappear {
            accessibilityHoldTask?.cancel()
        }
    }

    private func beginAccessibilityHold() {
        guard accessibilityHoldTask == nil, !didComplete else { return }

        withAnimation(.linear(duration: duration)) {
            holdProgress = 1
        }

        accessibilityHoldTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(duration))
            } catch {
                return
            }
            finishHold()
        }
    }

    private func finishHold() {
        guard !didComplete else { return }
        didComplete = true
        accessibilityHoldTask?.cancel()
        accessibilityHoldTask = nil
        holdProgress = 1
        onCompleted()
    }
}
