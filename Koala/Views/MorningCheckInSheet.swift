import SwiftUI

struct WakeCompletionPrompt: Identifiable {
    var id: WakeRunID { run.id }

    let run: WakeRun
    let missionAwardedXP: Int
    let checkInAvailableXP: Int
    let shouldOpenSleepSummary: Bool
}

extension WakeCompletionPrompt {
    /// Deterministic completed run used only by the app-flow screenshot harness.
    static var snapshot: WakeCompletionPrompt {
        let alarmID = AlarmID()
        let alarm = WakeAlarm(
            id: alarmID,
            label: "Morning reset",
            schedule: .oneTime(OneTimeAlarmSchedule(fireDate: .now)),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("low-pulse")),
            wakeMission: .objectHunt(.allV1Targets),
            isSleepTrackingEnabled: true
        )
        var state = try! AlarmDomainState(alarms: [alarm])
        let runID = WakeRunID()
        let scheduledAt = Date.now.addingTimeInterval(-90)
        _ = try! state.scheduleWakeRun(
            for: alarmID,
            id: runID,
            scheduledFor: scheduledAt,
            createdAt: scheduledAt
        )
        _ = try! state.transitionWakeRun(
            withID: runID,
            to: .ringing,
            at: scheduledAt.addingTimeInterval(10)
        )
        _ = try! state.transitionWakeRun(
            withID: runID,
            to: .mission,
            at: scheduledAt.addingTimeInterval(20)
        )
        _ = try! state.completeWakeRun(
            withID: runID,
            verificationOutcome: .verifiedOnline,
            at: scheduledAt.addingTimeInterval(70)
        )

        return WakeCompletionPrompt(
            run: state.wakeRun(withID: runID)!,
            missionAwardedXP: 20,
            checkInAvailableXP: 5,
            shouldOpenSleepSummary: true
        )
    }
}

struct MorningCheckInSheet: View {
    let prompt: WakeCompletionPrompt
    let onCheckIn: (Int) -> Void
    let onSkip: () -> Void

    @State private var selectedEnergy: Int?

    private let canvas = Color(hex: 0xF6F6F8)
    private let optionSurface = Color.white
    private let disabledFill = Color(hex: 0xE4E4E9)
    private let disabledText = Color(hex: 0x9898A2)

    var body: some View {
        NavigationStack {
            VStack(spacing: 26) {
                Spacer(minLength: 12)

                ZStack {
                    Circle()
                        .fill(KoalaTheme.goodGreen.opacity(0.16))
                        .frame(width: 104, height: 104)
                    Image(systemName: "checkmark.circle.fill")
                        .font(KoalaTypography.system(size: 58, weight: .bold))
                        .foregroundStyle(KoalaTheme.goodGreen)
                }

                VStack(spacing: 8) {
                    Text("Morning Quest complete")
                        .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("+\(prompt.missionAwardedXP) XP")
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.iris)
                }

                VStack(spacing: 14) {
                    Text("How awake do you feel?")
                        .font(KoalaTypography.style(.title3, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)

                    HStack(spacing: 10) {
                        ForEach(1...5, id: \.self) { value in
                            Button {
                                selectedEnergy = value
                                Haptics.impact(.light)
                            } label: {
                                VStack(spacing: 7) {
                                    Text(energyEmoji(value))
                                        .font(KoalaTypography.system(size: 28))
                                    Text("\(value)")
                                        .font(KoalaTypography.style(.caption, weight: .bold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    selectedEnergy == value
                                        ? KoalaTheme.iris.opacity(0.12)
                                        : optionSurface,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(
                                            selectedEnergy == value
                                                ? KoalaTheme.iris
                                                : Color.clear,
                                            lineWidth: 2
                                        )
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Energy \(value) out of 5")
                            .accessibilityAddTraits(selectedEnergy == value ? .isSelected : [])
                        }
                    }
                }

                if prompt.shouldOpenSleepSummary {
                    Label("Your tracked night will be saved when you continue", systemImage: "moon.stars.fill")
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }

                Spacer()

                VStack(spacing: 10) {
                    Button {
                        guard let selectedEnergy else { return }
                        onCheckIn(selectedEnergy)
                    } label: {
                        Text(continueButtonTitle)
                            .font(KoalaTypography.style(.headline, weight: .heavy))
                            .foregroundStyle(selectedEnergy == nil ? disabledText : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                selectedEnergy == nil ? disabledFill : KoalaTheme.iris,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedEnergy == nil)

                    Button("Not now", action: onSkip)
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .buttonStyle(.plain)
                        .padding(.vertical, 6)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
            .background(canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled()
        .preferredColorScheme(.light)
    }

    private func energyEmoji(_ value: Int) -> String {
        switch value {
        case 1: "😴"
        case 2: "🥱"
        case 3: "🙂"
        case 4: "😊"
        default: "⚡️"
        }
    }

    private var continueButtonTitle: String {
        guard selectedEnergy != nil else { return "Choose how you feel" }
        return prompt.checkInAvailableXP > 0
            ? "Continue · +\(prompt.checkInAvailableXP) XP"
            : "Continue · daily XP cap reached"
    }
}
