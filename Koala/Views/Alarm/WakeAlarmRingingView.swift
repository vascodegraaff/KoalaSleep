import SwiftUI

enum WakeAlarmRingingAction: Equatable {
    case startingMission
    case snoozing
}

struct WakeAlarmRingingPresentation: Identifiable, Equatable {
    let signalID: UUID?
    let alarm: WakeAlarm
    let alertAlarmID: UUID
    let missionID: String
    let firedAt: Date
    let snoozesRemaining: Int?

    var id: UUID {
        signalID ?? alertAlarmID
    }

    var missionTitle: String {
        switch alarm.wakeMission {
        case .pool:
            "Your Morning Quest"
        case .objectHunt, .makeBed, .handstand:
            WakeAlarmPresentation.missionTitle(for: alarm.wakeMission)
        }
    }

    var missionInstruction: String {
        switch alarm.wakeMission {
        case .pool:
            "Complete your Morning Quest to turn off your alarm."
        case .objectHunt, .makeBed, .handstand:
            "Complete \(missionTitle) quest to turn off your alarm."
        }
    }

    init(alarm: WakeAlarm, signal: PendingWakeRouteSignal) {
        self.alarm = alarm
        signalID = signal.id
        alertAlarmID = signal.alertAlarmID ?? alarm.id.rawValue
        missionID = signal.missionID
        firedAt = signal.createdAt
        if alarm.isSnoozeEnabled,
           let remaining = signal.snoozesRemaining,
           (1...WakeAlarmSnoozePolicy.maximumCount).contains(remaining) {
            snoozesRemaining = remaining
        } else {
            snoozesRemaining = nil
        }
    }

    init(recovering alarm: WakeAlarm, alertAlarmID: UUID, firedAt: Date = Date()) {
        self.alarm = alarm
        signalID = nil
        self.alertAlarmID = alertAlarmID
        missionID = Self.missionID(for: alarm.wakeMission)
        self.firedAt = firedAt
        snoozesRemaining = alarm.isSnoozeEnabled
            ? WakeAlarmSnoozePolicy.maximumCount
            : nil
    }

    static var snapshot: WakeAlarmRingingPresentation {
        let time = try! AlarmLocalTime(hour: 7, minute: 15)
        let schedule = try! RepeatingAlarmSchedule(
            time: time,
            weekdays: Set(AlarmWeekday.allCases)
        )
        let alarm = WakeAlarm(
            label: "Morning reset",
            schedule: .repeating(schedule),
            sound: AlarmSoundSelection(
                soundID: AlarmSoundID(AlarmSound.defaultID)
            ),
            wakeMission: .objectHunt(.allV1Targets),
            isSnoozeEnabled: true
        )
        let signal = PendingWakeRouteSignal(
            alarmID: alarm.id.rawValue,
            alertAlarmID: alarm.id.rawValue,
            missionID: "object-hunt",
            soundID: AlarmSound.defaultID,
            snoozesRemaining: WakeAlarmSnoozePolicy.maximumCount,
            origin: .alarmSystemAction
        )
        return WakeAlarmRingingPresentation(alarm: alarm, signal: signal)
    }

    private static func missionID(for selection: WakeMissionSelection) -> String {
        switch selection {
        case .objectHunt:
            "object-hunt"
        case .makeBed:
            "make-bed"
        case .handstand:
            "handstand"
        case .pool:
            "quest-rotation"
        }
    }
}

struct WakeAlarmRingingView: View {
    let presentation: WakeAlarmRingingPresentation
    let pendingAction: WakeAlarmRingingAction?
    let onStartMission: () -> Void
    let onSnooze: () -> Void

    var body: some View {
        KoalaWakeMomentScaffold(
            isPreparingMission: pendingAction == .startingMission,
            actionsDisabled: pendingAction != nil,
            startAccessibilityIdentifier: "wake-alarm.start-mission",
            onStartMission: onStartMission,
            secondaryAction: snoozeAction,
            footerAction: nil,
            statusMessage: nil,
            accessibilityIdentifier: "wake-alarm.ringing",
            mascotAccessibilityIdentifier: "wake-alarm.mascot"
        )
    }

    private var snoozeAction: KoalaWakeSecondaryAction? {
        guard let snoozesRemaining = presentation.snoozesRemaining else {
            return nil
        }

        return KoalaWakeSecondaryAction(
            title: pendingAction == .snoozing ? "Snoozing…" : "Snooze 5 min",
            detail: "\(snoozesRemaining) left",
            systemImage: "clock.arrow.circlepath",
            isPending: pendingAction == .snoozing,
            accessibilityLabel: "Snooze for 5 minutes. \(snoozesRemaining) "
                + (snoozesRemaining == 1 ? "snooze" : "snoozes")
                + " remaining.",
            accessibilityIdentifier: "wake-alarm.snooze",
            action: onSnooze
        )
    }
}

struct WakeCheckPresentation: Identifiable {
    var id: WakeRunID { run.id }

    let signalID: UUID?
    let run: WakeRun
    let record: WakeCheckRecord

    static var snapshot: WakeCheckPresentation {
        let prompt = WakeCompletionPrompt.snapshot
        return WakeCheckPresentation(
            signalID: nil,
            run: prompt.run,
            record: WakeCheckRecord(
                scheduledFor: .now,
                challenge: WakeCheckChallenge(phrase: "Morning Kobi 27")
            )
        )
    }
}

struct WakeCheckView: View {
    let presentation: WakeCheckPresentation
    let onCompleted: () -> Void
    let onEmergency: () -> Void

    @State private var answer = ""
    @State private var attemptedSubmission = false
    @State private var showingEmergencyConfirmation = false
    @FocusState private var isAnswerFocused: Bool

    private var challenge: WakeCheckChallenge {
        presentation.record.challenge
    }

    private var isAnswerEmpty: Bool {
        answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 760

            ZStack {
                ZStack {
                    Color(hex: 0x244D43)
                    Image("WakeMorningBackground")
                        .resizable()
                        .scaledToFill()
                }
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: compact ? 16 : 22) {
                        VStack(spacing: 6) {
                            Text("Still up?")
                                .font(KoalaTypography.textStyle(.displayTitle))
                                .foregroundStyle(.white)
                                .shadow(
                                    color: KoalaTheme.ink.opacity(0.72),
                                    radius: 8,
                                    y: 3
                                )
                                .accessibilityAddTraits(.isHeader)

                            Text("One quick check, then your morning is complete.")
                                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, compact ? 12 : 20)

                        KoalaRiveTransientViewport(
                            mood: .wakeUp,
                            contentScale: compact ? 1.72 : 1.76,
                            verticalOffset: 0.05
                        )
                        .frame(
                            width: compact ? 246 : 288,
                            height: compact ? 178 : 210
                        )
                        .accessibilityHidden(true)

                        VStack(spacing: 16) {
                            VStack(spacing: 6) {
                                Text("Type this phrase")
                                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                                    .foregroundStyle(KoalaTheme.inkSub)

                                Text(challenge.phrase)
                                    .font(KoalaTypography.system(
                                        size: compact ? 24 : 27,
                                        weight: .heavy,
                                        design: .rounded
                                    ))
                                    .foregroundStyle(KoalaTheme.ink)
                                    .multilineTextAlignment(.center)
                                    .accessibilityIdentifier("wake-check.phrase")
                            }

                            TextField("Type the phrase", text: $answer)
                                .font(KoalaTypography.style(.headline, weight: .bold))
                                .foregroundStyle(KoalaTheme.ink)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .focused($isAnswerFocused)
                                .onSubmit(submit)
                                .padding(.horizontal, 16)
                                .frame(height: 54)
                                .background(
                                    KoalaTheme.appCanvas,
                                    in: RoundedRectangle(cornerRadius: 17, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                                        .stroke(
                                            attemptedSubmission
                                                ? KoalaTheme.coral
                                                : KoalaTheme.cardTrack,
                                            lineWidth: attemptedSubmission ? 2 : 1
                                        )
                                }
                                .accessibilityIdentifier("wake-check.answer")

                            if attemptedSubmission {
                                Label(
                                    "Match the phrase exactly to finish.",
                                    systemImage: "exclamationmark.circle.fill"
                                )
                                .font(KoalaTypography.style(.caption, weight: .semibold))
                                .foregroundStyle(KoalaTheme.coral)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            Button(action: submit) {
                                Text("Finish Wake Check")
                                    .font(KoalaTypography.style(.headline, weight: .heavy))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 56)
                                    .background(
                                        isAnswerEmpty
                                            ? KoalaTheme.inkMuted
                                            : KoalaTheme.iris,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(WakeAlarmPressButtonStyle())
                            .disabled(isAnswerEmpty)
                            .accessibilityIdentifier("wake-check.complete")

                            Button("Emergency stop") {
                                showingEmergencyConfirmation = true
                            }
                            .font(KoalaTypography.style(.footnote, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("wake-check.emergency")
                        }
                        .padding(compact ? 18 : 22)
                        .background(
                            .white.opacity(0.96),
                            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
                        )
                        .shadow(color: Color.black.opacity(0.16), radius: 20, y: 10)
                    }
                    .padding(.horizontal, compact ? 16 : 22)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height, alignment: .top)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .preferredColorScheme(.light)
        .interactiveDismissDisabled()
        .accessibilityIdentifier("wake-check")
        .onAppear {
            isAnswerFocused = true
        }
        .alert("Stop Wake Check?", isPresented: $showingEmergencyConfirmation) {
            Button("Keep checking", role: .cancel) {}
            Button("Emergency stop", role: .destructive, action: onEmergency)
        } message: {
            Text("This ends the second alarm without completing its phrase.")
        }
    }

    private func submit() {
        guard challenge.matches(answer) else {
            attemptedSubmission = true
            Haptics.impact(.rigid)
            return
        }
        attemptedSubmission = false
        isAnswerFocused = false
        Haptics.success()
        onCompleted()
    }
}

struct KoalaWakeSecondaryAction {
    let title: String
    let detail: String?
    let systemImage: String
    let isPending: Bool
    let accessibilityLabel: String
    let accessibilityIdentifier: String
    let action: () -> Void
}

struct KoalaWakeFooterAction {
    let title: String
    let accessibilityIdentifier: String
    let action: () -> Void
}

struct KoalaWakeMomentScaffold: View {
    let isPreparingMission: Bool
    let actionsDisabled: Bool
    let startAccessibilityIdentifier: String
    let onStartMission: () -> Void
    let secondaryAction: KoalaWakeSecondaryAction?
    let footerAction: KoalaWakeFooterAction?
    let statusMessage: String?
    let accessibilityIdentifier: String
    let mascotAccessibilityIdentifier: String

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 760

            ZStack {
                wakeBackground

                VStack(spacing: 0) {
                    Text("It's time to wake up")
                        .font(KoalaTypography.textStyle(.displayTitle))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .shadow(
                            color: KoalaTheme.ink.opacity(0.78),
                            radius: 2,
                            y: 1
                        )
                        .shadow(
                            color: KoalaTheme.ink.opacity(0.42),
                            radius: 10,
                            y: 4
                        )
                        .padding(.top, compact ? 16 : 22)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("wake-moment.title")

                    Spacer(minLength: compact ? 40 : 56)

                    mascotStage(compact: compact)

                    Spacer(minLength: compact ? 18 : 26)

                    if let statusMessage {
                        Label(
                            statusMessage,
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(KoalaTypography.textStyle(.caption))
                        .foregroundStyle(KoalaTheme.coral)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(.white.opacity(0.88), in: Capsule())
                        .padding(.bottom, 10)
                    }

                    actionButtons(compact: compact)
                }
                .padding(.horizontal, compact ? 16 : 22)
                .padding(
                    .bottom,
                    proxy.safeAreaInsets.bottom + (compact ? 30 : 50)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .preferredColorScheme(.light)
        .interactiveDismissDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private func mascotStage(compact: Bool) -> some View {
        let width: CGFloat = compact ? 278 : 330
        let height: CGFloat = compact ? 198 : 236

        return ZStack(alignment: .bottom) {
            Ellipse()
                .fill(Color(hex: 0x173F35).opacity(0.52))
                .frame(width: width * 0.44, height: 18)
                .blur(radius: 5)
                .offset(y: -10)

            KoalaRiveTransientViewport(
                mood: .wakeUp,
                contentScale: compact ? 1.8 : 1.82,
                verticalOffset: 0.05
            )
            .frame(width: width, height: height)
            .shadow(color: Color.black.opacity(0.15), radius: 12, y: 8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityElement()
        .accessibilityIdentifier(mascotAccessibilityIdentifier)
    }

    private func actionButtons(compact: Bool) -> some View {
        VStack(spacing: compact ? 9 : 11) {
            if let secondaryAction {
                secondaryButton(secondaryAction)
            }

            startButton(compact: compact)

            if let footerAction {
                Button(action: footerAction.action) {
                    Text(footerAction.title)
                        .font(KoalaTypography.textStyle(.supporting))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .padding(.horizontal, 17)
                        .frame(height: 44)
                        .background(.white.opacity(0.88), in: Capsule())
                        .overlay {
                            Capsule()
                                .stroke(.white.opacity(0.72), lineWidth: 1)
                        }
                }
                .buttonStyle(WakeAlarmPressButtonStyle(pressedScale: 0.975))
                .disabled(actionsDisabled)
                .accessibilityIdentifier(footerAction.accessibilityIdentifier)
            }
        }
    }

    private func startButton(compact: Bool) -> some View {
        Button(action: onStartMission) {
            HStack(spacing: 12) {
                if isPreparingMission {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "figure.run")
                        .font(KoalaTypography.symbol(size: 21, weight: .bold))
                }

                Text(isPreparingMission ? "Preparing Morning Quest" : "Start Morning Quest")
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Spacer(minLength: 4)

                if !isPreparingMission {
                    Image(systemName: "arrow.right")
                        .font(KoalaTypography.symbol(size: 19, weight: .bold))
                        .foregroundStyle(KoalaTheme.iris)
                        .frame(width: compact ? 42 : 48, height: compact ? 42 : 48)
                        .background(.white, in: Circle())
                }
            }
            .font(KoalaTypography.textStyle(.control))
            .foregroundStyle(.white)
            .padding(.leading, compact ? 18 : 20)
            .padding(.trailing, compact ? 8 : 9)
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 58 : 66)
            .background(
                LinearGradient(
                    colors: [KoalaTheme.iris, KoalaTheme.deepBar],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .shadow(color: KoalaTheme.iris.opacity(0.28), radius: 18, y: 9)
        }
        .buttonStyle(WakeAlarmPressButtonStyle())
        .disabled(actionsDisabled)
        .accessibilityIdentifier(startAccessibilityIdentifier)
    }

    private func secondaryButton(_ action: KoalaWakeSecondaryAction) -> some View {
        Button(action: action.action) {
            HStack(spacing: 7) {
                if action.isPending {
                    ProgressView()
                        .tint(KoalaTheme.iris)
                } else {
                    Image(systemName: action.systemImage)
                        .font(KoalaTypography.symbol(size: 14, weight: .semibold))
                }

                Text(action.title)
                    .font(KoalaTypography.style(.footnote, weight: .semibold))

                if let detail = action.detail {
                    Text("· \(detail)")
                        .font(KoalaTypography.style(.caption2))
                        .foregroundStyle(KoalaTheme.inkSub)
                }
            }
            .foregroundStyle(KoalaTheme.iris)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(.white.opacity(0.88), in: Capsule())
            .overlay {
                Capsule()
                    .stroke(.white.opacity(0.72), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.10), radius: 12, y: 5)
        }
        .frame(minHeight: 44)
        .buttonStyle(WakeAlarmPressButtonStyle(pressedScale: 0.975))
        .disabled(actionsDisabled)
        .accessibilityLabel(action.accessibilityLabel)
        .accessibilityIdentifier(action.accessibilityIdentifier)
    }

    private var wakeBackground: some View {
        ZStack {
            Color(hex: 0x244D43)

            Image("WakeMorningBackground")
                .resizable()
                .scaledToFill()
        }
        .ignoresSafeArea()
    }
}

private struct WakeAlarmPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.985

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

#Preview("Wake alarm ringing") {
    WakeAlarmRingingView(
        presentation: .snapshot,
        pendingAction: nil,
        onStartMission: {},
        onSnooze: {}
    )
}

#Preview("Wake Check") {
    WakeCheckView(
        presentation: .snapshot,
        onCompleted: {},
        onEmergency: {}
    )
}
