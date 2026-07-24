import SwiftUI
import UIKit

/// Deterministic Handstand states for the UI-test screenshot harness.
///
/// A simulator cannot record the physical camera video required by the real quest,
/// so these states exercise the shipping chrome without touching AVFoundation.
enum HandstandMissionSnapshotState: String, Hashable {
    case ready
    case preparing
    case recording
    case checking
    case failure
    case success
}

/// A timed Handstand mission using the same full-screen camera language as the
/// Object Hunt and Make the Bed quests.
///
/// Preview mode can exercise the complete recording and verification flow, but it
/// cannot complete a live wake run or award XP.
@MainActor
struct HandstandMissionView: View {
    @State private var session: HandstandMissionSession
    @StateObject private var videoCapture = HandstandVideoCaptureService()
    @State private var hasReportedCompletion = false
    @State private var hasReportedFallback = false
    @State private var hasReportedEmergencyExit = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    private let snapshotState: HandstandMissionSnapshotState?
    private let onCompleted: (HandstandMissionCompletion) -> Void
    private let onSaferMissionRequested: () -> Void
    private let onEmergencyExit: () -> Void
    private let onPreviewFinished: (() -> Void)?

    private var isPreview: Bool {
        onPreviewFinished != nil || snapshotState != nil
    }

    init(
        configuration: HandstandMissionConfiguration = .provisionalDefault,
        verifier: any HandstandMissionVerifying = ManualAttestationHandstandMissionVerifier(),
        videoVerifier: any HandstandVideoVerifying = CloudflareHandstandVerifier(),
        now: @escaping () -> Date = Date.init,
        onCompleted: @escaping (HandstandMissionCompletion) -> Void,
        onSaferMissionRequested: @escaping () -> Void,
        onEmergencyExit: @escaping () -> Void
    ) {
        _session = State(
            initialValue: HandstandMissionSession(
                configuration: configuration,
                verifier: verifier,
                videoVerifier: videoVerifier,
                now: now
            )
        )
        snapshotState = nil
        self.onCompleted = onCompleted
        self.onSaferMissionRequested = onSaferMissionRequested
        self.onEmergencyExit = onEmergencyExit
        onPreviewFinished = nil
    }

    init(
        previewing configuration: HandstandMissionConfiguration = .provisionalDefault,
        videoVerifier: any HandstandVideoVerifying = CloudflareHandstandVerifier(),
        onPreviewFinished: @escaping () -> Void
    ) {
        _session = State(
            initialValue: HandstandMissionSession(
                configuration: configuration,
                videoVerifier: videoVerifier
            )
        )
        snapshotState = nil
        onCompleted = { _ in }
        onSaferMissionRequested = {}
        onEmergencyExit = {}
        self.onPreviewFinished = onPreviewFinished
    }

    init(
        snapshotting state: HandstandMissionSnapshotState,
        configuration: HandstandMissionConfiguration = .provisionalDefault
    ) {
        _session = State(
            initialValue: HandstandMissionSession(configuration: configuration)
        )
        snapshotState = state
        onCompleted = { _ in }
        onSaferMissionRequested = {}
        onEmergencyExit = {}
        onPreviewFinished = nil
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                KoalaTheme.gamifiedCanvas
                    .ignoresSafeArea()

                missionContent(in: geometry.size)

                if let feedback = displayedFeedback {
                    resultOverlay(feedback, minimumHeight: geometry.size.height)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                if snapshotState == nil, let blockingState {
                    blockingOverlay(
                        for: blockingState,
                        minimumHeight: geometry.size.height
                    )
                }
            }
        }
        .background(KoalaTheme.gamifiedCanvas)
        .interactiveDismissDisabled(!isPreview)
        .task {
            guard snapshotState == nil else { return }
            await videoCapture.prepare()
        }
        .task(id: session.state) {
            guard snapshotState == nil else { return }
            await advanceCountdownAfterDelayIfNeeded()
        }
        .animation(
            reduceMotion ? nil : .snappy(duration: 0.28),
            value: session.state
        )
        .onChange(of: session.state) { oldState, newState in
            guard snapshotState == nil else { return }
            updateVideoCapture(from: oldState, to: newState)
            announceProgress(for: newState)
        }
        .onChange(of: videoCapture.state) { _, newState in
            guard snapshotState == nil else { return }
            handleVideoCaptureStateChange(newState)
        }
        .onDisappear {
            if snapshotState == nil {
                videoCapture.stop()
            }
        }
        .accessibilityIdentifier("handstand-mission")
    }

    private func missionContent(in size: CGSize) -> some View {
        let guideWidth = min(max(size.width * 0.54, 170), 244)
        let guideHeight = min(guideWidth * 1.28, max(size.height * 0.36, 230))

        return VStack(spacing: 14) {
            brandHeader

            cameraViewport(
                guideWidth: guideWidth,
                guideHeight: guideHeight
            )

            missionControls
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

            if isPreview {
                Button(action: finishPreview) {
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
                .accessibilityLabel("Close Handstand preview")
            }
        }
        .frame(height: 52)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .contain)
    }

    private func cameraViewport(
        guideWidth: CGFloat,
        guideHeight: CGFloat
    ) -> some View {
        let phase = displayedPhase
        let isChecking = phase.isChecking

        return ZStack {
            Group {
                if snapshotState != nil {
                    snapshotCameraBackdrop
                } else if showsLiveCameraPreview {
                    ObjectHuntCameraPreview(session: videoCapture.previewSession)
                        .accessibilityHidden(true)
                } else {
                    KoalaTheme.nightSheetGradient
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .blur(radius: isChecking ? 18 : 0)
            .scaleEffect(isChecking ? 1.04 : 1)
            .animation(.easeInOut(duration: 0.22), value: isChecking)

            LinearGradient(
                colors: [
                    Color.black.opacity(0.24),
                    Color.black.opacity(0.03),
                    Color.black.opacity(0.34),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .accessibilityHidden(true)

            HandstandBodyGuide()
                .frame(width: guideWidth, height: guideHeight)
                .opacity(isChecking ? 0 : 1)
                .scaleEffect(isChecking ? 0.96 : 1)
                .animation(.easeOut(duration: 0.18), value: isChecking)
                .accessibilityHidden(true)

            phaseCenterContent(for: phase)

            VStack(spacing: 12) {
                Text("Do a handstand against a wall")
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.72)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: .black.opacity(0.42), radius: 8, y: 2)

                Spacer()

                phaseStatusChip(for: phase)
            }
            .padding(18)
            .opacity(isChecking ? 0 : 1)
            .animation(.easeOut(duration: 0.18), value: isChecking)

            if isChecking {
                checkingOverlay(for: phase)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 18, y: 8)
        .accessibilityLabel(
            "Handstand camera viewfinder. Keep your full body inside the frame."
        )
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

    @ViewBuilder
    private func phaseCenterContent(for phase: HandstandDisplayPhase) -> some View {
        switch phase {
        case .ready:
            Image(systemName: "figure.gymnastics")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 88, height: 88)
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle().stroke(.white.opacity(0.7), lineWidth: 2)
                }
                .shadow(color: .black.opacity(0.24), radius: 12, y: 5)
                .accessibilityHidden(true)

        case .preparing(let secondsRemaining, let totalSeconds):
            HandstandCountdownDisplay(
                secondsRemaining: secondsRemaining,
                totalSeconds: totalSeconds,
                title: "GET READY",
                tint: KoalaTheme.amber,
                isRecording: false
            )

        case .recording(let secondsRemaining, let totalSeconds):
            HandstandCountdownDisplay(
                secondsRemaining: secondsRemaining,
                totalSeconds: totalSeconds,
                title: "HOLD",
                tint: KoalaTheme.coral,
                isRecording: true
            )

        case .processing, .verifying, .failed, .completed, .handoff, .exited:
            EmptyView()
        }
    }

    @ViewBuilder
    private func phaseStatusChip(for phase: HandstandDisplayPhase) -> some View {
        switch phase {
        case .ready:
            if snapshotState == nil,
               (videoCapture.state == .idle
                   || videoCapture.state == .requestingPermission) {
                statusChip(
                    "Starting camera…",
                    symbol: nil,
                    tint: .white,
                    showsProgress: true
                )
            } else {
                statusChip(
                    "\(session.configuration.holdDurationSeconds)-second video",
                    symbol: "video.fill",
                    tint: .white
                )
            }

        case .preparing(let secondsRemaining, _):
            statusChip(
                "Recording starts in \(secondsRemaining)",
                symbol: "timer",
                tint: KoalaTheme.amber
            )

        case .recording(let secondsRemaining, _):
            statusChip(
                "REC · \(secondsRemaining)s left",
                symbol: "record.circle.fill",
                tint: KoalaTheme.coral
            )

        case .processing:
            statusChip(
                "Saving video…",
                symbol: nil,
                tint: .white,
                showsProgress: true
            )

        case .verifying:
            statusChip(
                "Checking video…",
                symbol: nil,
                tint: .white,
                showsProgress: true
            )

        case .failed:
            statusChip(
                "Try again",
                symbol: "arrow.clockwise",
                tint: KoalaTheme.amber
            )

        case .completed:
            statusChip(
                "Handstand confirmed",
                symbol: "checkmark",
                tint: KoalaTheme.goodGreen
            )

        case .handoff:
            statusChip(
                "Opening another quest…",
                symbol: "arrow.triangle.branch",
                tint: .white
            )

        case .exited:
            statusChip(
                "Quest ended",
                symbol: "xmark",
                tint: .white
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

    private func checkingOverlay(for phase: HandstandDisplayPhase) -> some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(.white)
                .controlSize(.large)

            Text(phase == .processing ? "Saving your video…" : "Checking your handstand…")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
        }
        .accessibilityElement(children: .combine)
    }

    private var missionControls: some View {
        VStack(spacing: 6) {
            ZStack {
                attemptButton

                HStack {
                    Spacer()
                    durationBadge
                }
            }
            .frame(height: 88)
            .padding(.horizontal, 10)

            if !isPreview {
                HandstandEmergencyExitButton(duration: 3) {
                    reportEmergencyExit()
                }
            }
        }
    }

    private var durationBadge: some View {
        VStack(spacing: 1) {
            Text("\(session.configuration.holdDurationSeconds)")
                .font(.headline.weight(.heavy))
                .monospacedDigit()
            Text("SEC")
                .font(.system(size: 8, weight: .black, design: .rounded))
                .tracking(0.5)
        }
        .foregroundStyle(KoalaTheme.iris)
        .frame(width: 56, height: 56)
        .background(Color.white.opacity(0.64), in: Circle())
        .overlay {
            Circle().stroke(Color.black.opacity(0.06), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(session.configuration.holdDurationSeconds)-second handstand timer"
        )
    }

    private var attemptButton: some View {
        let phase = displayedPhase
        let presentation = attemptButtonPresentation(for: phase)

        return Button {
            guard snapshotState == nil else { return }

            switch phase {
            case .ready:
                if videoCapture.state.isReadyToBegin {
                    Haptics.impact(.medium)
                    session.begin()
                } else {
                    Task { await videoCapture.prepare() }
                }

            case .preparing, .recording:
                cancelAttempt()

            case .failed:
                restartAttempt()

            case .processing, .verifying, .completed, .handoff, .exited:
                break
            }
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
                    .fill(presentation.tint)
                    .frame(width: 64, height: 64)

                if presentation.showsProgress {
                    ProgressView()
                        .tint(.white)
                        .controlSize(.regular)
                } else if presentation.showsStop {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(.white)
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: presentation.symbol)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!presentation.isEnabled)
        .opacity(presentation.isEnabled || presentation.showsProgress ? 1 : 0.55)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityHint(presentation.accessibilityHint)
        .accessibilityIdentifier("handstand-begin")
    }

    private func attemptButtonPresentation(
        for phase: HandstandDisplayPhase
    ) -> HandstandAttemptButtonPresentation {
        switch phase {
        case .ready:
            let isReady = snapshotState == .ready || videoCapture.state.isReadyToBegin
            return HandstandAttemptButtonPresentation(
                symbol: isReady ? "video.fill" : "camera.fill",
                tint: KoalaTheme.ink,
                isEnabled: snapshotState != nil || isReady,
                showsProgress: videoCapture.state == .requestingPermission,
                showsStop: false,
                accessibilityLabel: isReady ? "Start Handstand timer" : "Prepare camera",
                accessibilityHint: isReady
                    ? "Starts the preparation timer. Video recording begins with the hold."
                    : "Checks camera access for Handstand recording."
            )

        case .preparing:
            return HandstandAttemptButtonPresentation(
                symbol: "xmark",
                tint: KoalaTheme.iris,
                isEnabled: true,
                showsProgress: false,
                showsStop: true,
                accessibilityLabel: "Cancel Handstand timer",
                accessibilityHint: "Returns to the camera preview."
            )

        case .recording:
            return HandstandAttemptButtonPresentation(
                symbol: "stop.fill",
                tint: KoalaTheme.coral,
                isEnabled: true,
                showsProgress: false,
                showsStop: true,
                accessibilityLabel: "Stop Handstand recording",
                accessibilityHint: "Discards this attempt and returns to the camera preview."
            )

        case .failed:
            return HandstandAttemptButtonPresentation(
                symbol: "arrow.clockwise",
                tint: KoalaTheme.ink,
                isEnabled: snapshotState == nil,
                showsProgress: false,
                showsStop: false,
                accessibilityLabel: "Try Handstand again",
                accessibilityHint: "Returns to the camera preview for another recording."
            )

        case .processing, .verifying:
            return HandstandAttemptButtonPresentation(
                symbol: "sparkles",
                tint: KoalaTheme.ink.opacity(0.72),
                isEnabled: false,
                showsProgress: true,
                showsStop: false,
                accessibilityLabel: "Checking Handstand video",
                accessibilityHint: ""
            )

        case .completed, .handoff, .exited:
            return HandstandAttemptButtonPresentation(
                symbol: "checkmark",
                tint: KoalaTheme.goodGreen,
                isEnabled: false,
                showsProgress: false,
                showsStop: false,
                accessibilityLabel: "Handstand quest complete",
                accessibilityHint: ""
            )
        }
    }

    private var displayedPhase: HandstandDisplayPhase {
        if let snapshotState {
            switch snapshotState {
            case .ready:
                return .ready
            case .preparing:
                return .preparing(
                    secondsRemaining: min(
                        3,
                        session.configuration.preparationDurationSeconds
                    ),
                    totalSeconds: session.configuration.preparationDurationSeconds
                )
            case .recording:
                return .recording(
                    secondsRemaining: min(
                        7,
                        session.configuration.holdDurationSeconds
                    ),
                    totalSeconds: session.configuration.holdDurationSeconds
                )
            case .checking:
                return .verifying
            case .failure:
                return .failed
            case .success:
                return .completed
            }
        }

        switch session.state {
        case .ready:
            return .ready
        case .preparing(let secondsRemaining):
            return .preparing(
                secondsRemaining: secondsRemaining,
                totalSeconds: session.configuration.preparationDurationSeconds
            )
        case .holding(let secondsRemaining):
            return .recording(
                secondsRemaining: secondsRemaining,
                totalSeconds: session.configuration.holdDurationSeconds
            )
        case .awaitingManualConfirmation:
            if session.lastVerificationRejection != nil {
                return .failed
            }
            if case .failed = videoCapture.state {
                return .failed
            }
            return .processing
        case .verifyingManualConfirmation:
            return .verifying
        case .completed:
            return .completed
        case .saferMissionRequested:
            return .handoff
        case .emergencyExited:
            return .exited
        }
    }

    private var showsLiveCameraPreview: Bool {
        switch videoCapture.state {
        case .previewing, .recording, .processing, .recorded:
            true
        case .idle, .requestingPermission, .failed:
            false
        }
    }

    private var displayedFeedback: HandstandMissionFeedback? {
        switch snapshotState {
        case .failure:
            return .failure(
                title: "Handstand not confirmed",
                detail: "The full timed handstand was not clear in the video."
            )
        case .success:
            return .success
        case .ready, .preparing, .recording, .checking:
            return nil
        case nil:
            break
        }

        if let rejection = session.lastVerificationRejection {
            return .failure(
                title: "Handstand not confirmed",
                detail: rejection.message
            )
        }

        if case .awaitingManualConfirmation = session.state,
           case .failed(let message) = videoCapture.state {
            return .failure(title: "Video check failed", detail: message)
        }

        if case .completed = session.state, isPreview {
            return .success
        }

        return nil
    }

    private func resultOverlay(
        _ feedback: HandstandMissionFeedback,
        minimumHeight: CGFloat
    ) -> some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()

            resultCard(for: feedback)
                .padding(.horizontal, 22)
                .padding(.vertical, 34)
        }
        .frame(maxWidth: .infinity, minHeight: minimumHeight)
        .animation(.snappy(duration: 0.28), value: feedback)
    }

    private func resultCard(for feedback: HandstandMissionFeedback) -> some View {
        let presentation = feedback.presentation(isPreview: isPreview)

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
                        restartAttempt()
                    case .success:
                        finishPreview()
                    }
                }
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(presentation.tint, in: Capsule())
                .buttonStyle(.plain)

                if case .failure = feedback {
                    Button(isPreview ? "Close preview" : "Choose another quest") {
                        if isPreview {
                            finishPreview()
                        } else {
                            requestSaferMission()
                        }
                    }
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(26)
        .frame(maxWidth: 390)
        .background(
            KoalaTheme.cardSurface,
            in: RoundedRectangle(cornerRadius: 30, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(presentation.tint.opacity(0.24), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.34), radius: 24, y: 14)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(presentation.accessibilityIdentifier)
    }

    private var blockingState: HandstandCameraBlockingState? {
        guard displayedFeedback == nil else { return nil }

        switch videoCapture.state {
        case .idle:
            return .checking
        case .requestingPermission:
            return .requestingPermission
        case .failed(let message):
            return .failed(
                message,
                opensSettings: message.localizedCaseInsensitiveContains(
                    "Camera access is off"
                )
            )
        case .previewing, .recording, .processing, .recorded:
            return nil
        }
    }

    private func blockingOverlay(
        for state: HandstandCameraBlockingState,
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

                    if isPreview {
                        Divider()

                        missionActionButton("Close Preview", symbol: "xmark") {
                            finishPreview()
                        }
                    } else if state.allowsEmergencyExit {
                        Divider()

                        HandstandEmergencyExitButton(duration: 3) {
                            reportEmergencyExit()
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 420)
                .background(
                    KoalaTheme.cardSurface,
                    in: RoundedRectangle(cornerRadius: 30, style: .continuous)
                )
                .shadow(color: .black.opacity(0.32), radius: 24, y: 14)
                .padding(.horizontal, 22)
                .padding(.vertical, 34)
                .frame(
                    maxWidth: .infinity,
                    minHeight: minimumHeight,
                    alignment: .center
                )
            }
            .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func blockingPrimaryAction(
        for state: HandstandCameraBlockingState
    ) -> some View {
        switch state {
        case .checking, .requestingPermission:
            ProgressView()
                .tint(KoalaTheme.iris)
                .controlSize(.large)
                .accessibilityLabel(state.title)

        case .failed(_, let opensSettings):
            if opensSettings {
                missionActionButton("Open Camera Settings", symbol: "gearshape.fill") {
                    guard let settingsURL = URL(
                        string: UIApplication.openSettingsURLString
                    ) else {
                        return
                    }
                    openURL(settingsURL)
                }
            } else {
                missionActionButton("Try Camera Again", symbol: "arrow.clockwise") {
                    Task { await videoCapture.prepare() }
                }
            }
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

    private func handleVideoCaptureStateChange(
        _ newState: HandstandVideoCaptureState
    ) {
        if case .recorded(let videoData) = newState,
           case .awaitingManualConfirmation = session.state {
            confirmCompletion(with: videoData)
            return
        }

        if case .failed = newState {
            switch session.state {
            case .preparing, .holding:
                session.stopForSafety()
            case .ready, .awaitingManualConfirmation,
                 .verifyingManualConfirmation, .completed,
                 .saferMissionRequested, .emergencyExited:
                break
            }
        }
    }

    private func advanceCountdownAfterDelayIfNeeded() async {
        switch session.state {
        case .preparing, .holding:
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            session.advanceCountdown()
        case .ready, .awaitingManualConfirmation, .verifyingManualConfirmation,
             .completed, .saferMissionRequested, .emergencyExited:
            break
        }
    }

    private func updateVideoCapture(
        from oldState: HandstandMissionState,
        to newState: HandstandMissionState
    ) {
        switch newState {
        case .holding:
            if case .holding = oldState {
                return
            }
            videoCapture.beginRecording(
                maximumDurationSeconds: session.configuration.holdDurationSeconds
            )

        case .awaitingManualConfirmation:
            if case .verifyingManualConfirmation = oldState {
                return
            }
            videoCapture.finishRecording()

        case .ready:
            videoCapture.discardRecording()

        case .preparing, .verifyingManualConfirmation, .completed,
             .saferMissionRequested, .emergencyExited:
            break
        }
    }

    private func confirmCompletion(with videoData: Data) {
        Task {
            guard let completion = await session.confirmVideoCompletion(
                videoData: videoData
            ),
            !hasReportedCompletion,
            !hasReportedFallback,
            !hasReportedEmergencyExit else {
                return
            }

            hasReportedCompletion = true
            videoCapture.stop()
            Haptics.success()

            if !isPreview {
                onCompleted(completion)
            }
        }
    }

    private func cancelAttempt() {
        videoCapture.discardRecording()
        session.stopForSafety()
        Haptics.impact(.light)
    }

    private func restartAttempt() {
        guard snapshotState == nil else { return }

        switch session.state {
        case .awaitingManualConfirmation:
            videoCapture.discardRecording()
            session.restartAfterUnconfirmedAttempt()
            if case .failed = videoCapture.state {
                Task { await videoCapture.prepare() }
            }

        case .ready:
            Task { await videoCapture.prepare() }

        case .preparing, .holding:
            cancelAttempt()

        case .verifyingManualConfirmation, .completed,
             .saferMissionRequested, .emergencyExited:
            break
        }
    }

    private func requestSaferMission() {
        guard !isPreview,
              !hasReportedCompletion,
              !hasReportedFallback,
              !hasReportedEmergencyExit,
              session.requestSaferMission() else {
            return
        }

        hasReportedFallback = true
        videoCapture.stop()
        onSaferMissionRequested()
    }

    private func reportEmergencyExit() {
        guard !hasReportedCompletion,
              !hasReportedEmergencyExit,
              session.emergencyExit() else {
            return
        }

        hasReportedEmergencyExit = true
        videoCapture.stop()
        onEmergencyExit()
    }

    private func finishPreview() {
        guard snapshotState == nil, let onPreviewFinished else { return }
        videoCapture.stop()
        onPreviewFinished()
    }

    private func announceProgress(for state: HandstandMissionState) {
        let announcement: String? = switch state {
        case .ready:
            "Camera ready. Start the Handstand timer when you are in frame."
        case .preparing(let secondsRemaining):
            countdownAnnouncement(
                phase: "Recording starts in",
                secondsRemaining: secondsRemaining,
                totalSeconds: session.configuration.preparationDurationSeconds
            )
        case .holding(let secondsRemaining):
            countdownAnnouncement(
                phase: "Recording",
                secondsRemaining: secondsRemaining,
                totalSeconds: session.configuration.holdDurationSeconds
            )
        case .awaitingManualConfirmation:
            "Timer finished. Saving your Handstand video."
        case .verifyingManualConfirmation:
            "Gemini is checking your Handstand video."
        case .completed:
            "Handstand quest complete."
        case .saferMissionRequested:
            "Opening another quest."
        case .emergencyExited:
            "Handstand quest ended without completion."
        }

        guard let announcement else { return }
        UIAccessibility.post(notification: .announcement, argument: announcement)
    }

    private func countdownAnnouncement(
        phase: String,
        secondsRemaining: Int,
        totalSeconds: Int
    ) -> String? {
        let shouldAnnounce = secondsRemaining == totalSeconds
            || secondsRemaining <= 3
            || secondsRemaining.isMultiple(of: 5)
        guard shouldAnnounce else { return nil }
        return "\(phase), \(secondsRemaining) seconds."
    }
}

private enum HandstandDisplayPhase: Equatable {
    case ready
    case preparing(secondsRemaining: Int, totalSeconds: Int)
    case recording(secondsRemaining: Int, totalSeconds: Int)
    case processing
    case verifying
    case failed
    case completed
    case handoff
    case exited

    var isChecking: Bool {
        self == .processing || self == .verifying
    }
}

private struct HandstandAttemptButtonPresentation {
    let symbol: String
    let tint: Color
    let isEnabled: Bool
    let showsProgress: Bool
    let showsStop: Bool
    let accessibilityLabel: String
    let accessibilityHint: String
}

private enum HandstandMissionFeedback: Equatable {
    case failure(title: String, detail: String)
    case success

    func presentation(isPreview: Bool) -> HandstandResultPresentation {
        switch self {
        case .failure(let title, let detail):
            return HandstandResultPresentation(
                eyebrow: "QUEST TEST FAILED",
                title: title,
                detail: detail,
                symbol: "xmark.circle.fill",
                tint: KoalaTheme.coral,
                primaryActionTitle: "Try again",
                accessibilityIdentifier: "handstand-preview-failure"
            )

        case .success:
            return HandstandResultPresentation(
                eyebrow: isPreview ? "QUEST TEST PASSED" : "QUEST COMPLETE",
                title: "Nice work!",
                detail: isPreview
                    ? "Gemini confirmed the full timed handstand. Preview tests never award XP."
                    : "Gemini confirmed the full timed handstand.",
                symbol: "checkmark.circle.fill",
                tint: KoalaTheme.goodGreen,
                primaryActionTitle: "Done",
                accessibilityIdentifier: "handstand-preview-success"
            )
        }
    }
}

private struct HandstandResultPresentation {
    let eyebrow: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    let primaryActionTitle: String
    let accessibilityIdentifier: String
}

private enum HandstandCameraBlockingState {
    case checking
    case requestingPermission
    case failed(String, opensSettings: Bool)

    var title: String {
        switch self {
        case .checking:
            "Checking camera"
        case .requestingPermission:
            "Waiting for camera access"
        case .failed:
            "Camera unavailable"
        }
    }

    var message: String {
        switch self {
        case .checking:
            "Koala is preparing the front camera for the Handstand video."
        case .requestingPermission:
            "Choose Allow in the iOS camera prompt to continue."
        case .failed(let message, _):
            message
        }
    }

    var symbol: String {
        switch self {
        case .checking, .requestingPermission:
            "camera.metering.center.weighted"
        case .failed:
            "exclamationmark.camera.fill"
        }
    }

    var tint: Color {
        switch self {
        case .checking, .requestingPermission:
            KoalaTheme.iris
        case .failed:
            KoalaTheme.coral
        }
    }

    var allowsEmergencyExit: Bool {
        if case .failed = self { return true }
        return false
    }
}

private struct HandstandBodyGuide: View {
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

private struct HandstandCountdownDisplay: View {
    let secondsRemaining: Int
    let totalSeconds: Int
    let title: String
    let tint: Color
    let isRecording: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard totalSeconds > 0 else { return 1 }
        return min(
            1,
            max(
                0.04,
                Double(totalSeconds - secondsRemaining) / Double(totalSeconds)
            )
        )
    }

    var body: some View {
        VStack(spacing: 11) {
            ZStack {
                Circle()
                    .stroke(.black.opacity(0.34), lineWidth: 10)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        tint,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(
                        reduceMotion ? nil : .linear(duration: 0.28),
                        value: progress
                    )

                Text("\(secondsRemaining)")
                    .font(.system(size: 68, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
                    .shadow(color: .black.opacity(0.42), radius: 8, y: 3)
            }
            .frame(width: 138, height: 138)

            if isRecording {
                HandstandRecordingBadge()
            } else {
                Text(title)
                    .font(.caption.weight(.black))
                    .tracking(1.2)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 30)
                    .background(.black.opacity(0.58), in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            isRecording
                ? "Recording. \(secondsRemaining) seconds remaining."
                : "Recording starts in \(secondsRemaining) seconds."
        )
        .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct HandstandRecordingBadge: View {
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(KoalaTheme.coral)
                .frame(width: 10, height: 10)
                .scaleEffect(isPulsing ? 1.16 : 0.88)
                .opacity(isPulsing ? 1 : 0.68)

            Text("RECORDING")
                .font(.caption.weight(.black))
                .tracking(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .frame(height: 30)
        .background(.black.opacity(0.62), in: Capsule())
        .overlay {
            Capsule().stroke(KoalaTheme.coral.opacity(0.7), lineWidth: 1)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(
                .easeInOut(duration: 0.72)
                    .repeatForever(autoreverses: true)
            ) {
                isPulsing = true
            }
        }
    }
}

private struct HandstandEmergencyExitButton: View {
    let duration: TimeInterval
    let onCompleted: () -> Void

    @State private var progress = 0.0
    @State private var didComplete = false
    @State private var accessibilityTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(KoalaTheme.coral.opacity(0.13))

            GeometryReader { geometry in
                Capsule()
                    .fill(KoalaTheme.coral.opacity(0.3))
                    .frame(width: geometry.size.width * progress)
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
            finish()
        } onPressingChanged: { isPressing in
            guard !didComplete else { return }
            withAnimation(
                reduceMotion
                    ? nil
                    : (isPressing
                        ? .linear(duration: duration)
                        : .easeOut(duration: 0.18))
            ) {
                progress = isPressing ? 1 : 0
            }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Emergency exit. End Handstand quest without XP")
        .accessibilityHint("Activate, then wait three seconds.")
        .accessibilityAction {
            beginAccessibilityHold()
        }
        .accessibilityIdentifier("handstand-emergency-exit")
        .onDisappear {
            accessibilityTask?.cancel()
        }
    }

    private func beginAccessibilityHold() {
        guard accessibilityTask == nil, !didComplete else { return }

        withAnimation(reduceMotion ? nil : .linear(duration: duration)) {
            progress = 1
        }

        accessibilityTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(duration))
            } catch {
                return
            }
            finish()
        }
    }

    private func finish() {
        guard !didComplete else { return }
        didComplete = true
        accessibilityTask?.cancel()
        accessibilityTask = nil
        progress = 1
        onCompleted()
    }
}

#Preview("Handstand mission") {
    HandstandMissionView(
        snapshotting: .recording
    )
}
