import Foundation
import SwiftUI

/// Display-ready checkpoints for the three onboarding plan phases.
///
/// Milestones should describe actions or reviews that the product can actually
/// support. They must not be predicted health outcomes.
struct OnboardingPlanMilestones: Equatable, Sendable {
    let reset: String
    let stabilize: String
    let lockIn: String
}

/// A self-contained phase-by-phase onboarding plan and measurement explainer.
///
/// Planned values are supplied explicitly. Measurement rows are fixed to the
/// current domain so this screen cannot accidentally advertise unsupported data.
struct OnboardingGoalPlanView: View {
    let mascotName: String
    let bedtime: String
    let wakeTime: String
    let firstHabit: String
    let wakeQuest: String
    let milestones: OnboardingPlanMilestones
    let microphoneTrackingEnabled: Bool
    let morningCheckInEnabled: Bool
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealPhase = 0

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 22) {
                header
                planAtAGlance
                phaseRoadmap
                measurementCard
            }
            .frame(maxWidth: 580)
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background(background)
        .safeAreaInset(edge: .bottom) {
            primaryAction
        }
        .task(id: reduceMotion) {
            await revealRoadmap()
        }
    }

    private var header: some View {
        VStack(spacing: 9) {
            Text("YOUR 21-DAY PRACTICE")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1.35)
                .foregroundStyle(KoalaTheme.iris)

            Text("Your plan, phase by phase")
                .font(KoalaTypography.system(.largeTitle, design: .rounded, weight: .heavy))
                .tracking(-0.55)
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("These are practices and checkpoints—not predicted results. \(displayMascotName) will keep tonight’s next step clear.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var planAtAGlance: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("YOUR STARTING SETUP")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1.0)
                .foregroundStyle(KoalaTheme.iris)

            planValueRow(
                symbol: "moon.fill",
                title: "Bedtime",
                value: bedtime,
                tint: KoalaTheme.lavender
            )
            planValueRow(
                symbol: "sunrise.fill",
                title: "Wake time",
                value: wakeTime,
                tint: KoalaTheme.amber
            )
            planValueRow(
                symbol: "checkmark.circle.fill",
                title: "First habit",
                value: firstHabit,
                tint: KoalaTheme.goodGreen
            )
            planValueRow(
                symbol: "camera.viewfinder",
                title: "Wake-up quest",
                value: wakeQuest,
                tint: KoalaTheme.coral
            )
        }
        .padding(20)
        .background(Color.white.opacity(0.90), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private var phaseRoadmap: some View {
        VStack(alignment: .leading, spacing: 0) {
            phaseCard(
                number: 1,
                title: "Reset",
                dayRange: "DAYS 1–7",
                focus: "Start \(firstHabit.lowercased()) and practice one complete sleep-to-wake loop.",
                milestone: milestones.reset,
                symbol: "arrow.counterclockwise",
                tint: KoalaTheme.sky
            )

            phaseConnector(isVisible: revealPhase >= 2)

            phaseCard(
                number: 2,
                title: "Stabilize",
                dayRange: "DAYS 8–14",
                focus: "Practice your \(bedtime)–\(wakeTime) window and compare a few tracked nights.",
                milestone: milestones.stabilize,
                symbol: "point.3.connected.trianglepath.dotted",
                tint: KoalaTheme.iris
            )

            phaseConnector(isVisible: revealPhase >= 3)

            phaseCard(
                number: 3,
                title: "Lock It In",
                dayRange: "DAYS 15–21",
                focus: "Keep the steps that feel workable and adjust the ones that do not.",
                milestone: milestones.lockIn,
                symbol: "arrow.trianglehead.2.clockwise.rotate.90",
                tint: KoalaTheme.goodGreen
            )
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color.white.opacity(0.93),
                    KoalaTheme.iris.opacity(0.06)
                ],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 30, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 22, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your three-phase plan")
    }

    private var measurementCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("WHAT KOALA CAN HELP YOU NOTICE")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.9)
                    .foregroundStyle(KoalaTheme.teal)

                Text("Real records and clearly labeled estimates")
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            measurementRow(
                symbol: "clock.badge.checkmark.fill",
                title: "Sleep window",
                detail: "Session start, stop, and duration",
                method: "RECORDED",
                tint: KoalaTheme.sky
            )

            measurementRow(
                symbol: "calendar.badge.clock",
                title: "Bedtime consistency",
                detail: "Timing drift across recent tracked nights",
                method: "CALCULATED",
                tint: KoalaTheme.iris
            )

            measurementRow(
                symbol: "chart.bar.xaxis",
                title: "Sleep-phase pattern",
                detail: "A non-clinical estimate from your sleep window and available signals",
                method: "ESTIMATED",
                tint: KoalaTheme.lavender
            )

            if microphoneTrackingEnabled {
                measurementRow(
                    symbol: "waveform",
                    title: "Sound patterns",
                    detail: "Estimated events from on-device microphone features",
                    method: "ESTIMATED",
                    tint: KoalaTheme.amber
                )
            }

            if morningCheckInEnabled {
                measurementRow(
                    symbol: "hand.tap.fill",
                    title: "Morning rating",
                    detail: "Your own sleep-quality check-in",
                    method: "YOU PROVIDE",
                    tint: KoalaTheme.goodGreen
                )
            }

            Divider()

            Label {
                Text(measurementTrustNote)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle.fill")
                    .foregroundStyle(KoalaTheme.teal)
                    .accessibilityHidden(true)
            }
            .font(KoalaTypography.style(.footnote, weight: .semibold))
            .foregroundStyle(KoalaTheme.inkSub)
        }
        .padding(20)
        .background(Color.white.opacity(0.90), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private var measurementTrustNote: String {
        if microphoneTrackingEnabled {
            return "Sleep-phase and sound labels are estimates, not medical measurements. Sleep audio recordings stay on this device."
        }
        return "Sleep-phase labels are estimates, not medical measurements. Microphone-based sound patterns are off for this plan."
    }

    private var primaryAction: some View {
        Button(action: onContinue) {
            HStack(spacing: 10) {
                Text(continueTitle)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)

                Spacer()

                Image(systemName: "arrow.right")
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.12), in: Circle())
            }
            .foregroundStyle(.white)
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .padding(.vertical, 9)
            .background(KoalaTheme.ink, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.goal-plan.continue")
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                Color(hex: 0xECF9F2),
                Color(hex: 0xEEF0FF),
                KoalaTheme.gamifiedCanvas
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var displayMascotName: String {
        let trimmed = mascotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kobi" : trimmed
    }

    private func planValueRow(
        symbol: String,
        title: String,
        value: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .center, spacing: 13) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)

            Spacer(minLength: 12)

            Text(value)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func phaseCard(
        number: Int,
        title: String,
        dayRange: String,
        focus: String,
        milestone: String,
        symbol: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.14))

                Image(systemName: symbol)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 50, height: 50)
            .overlay(alignment: .topLeading) {
                Text("\(number)")
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .foregroundStyle(.white)
                    .frame(width: 21, height: 21)
                    .background(tint, in: Circle())
                    .offset(x: -3, y: -3)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(KoalaTypography.style(.title3, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)

                    Spacer(minLength: 8)

                    Text(dayRange)
                        .font(KoalaTypography.style(.caption2, weight: .black))
                        .tracking(0.6)
                        .foregroundStyle(tint)
                }

                Text(focus)
                    .font(KoalaTypography.style(.subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)

                Label(milestone, systemImage: "flag.fill")
                    .font(KoalaTypography.style(.caption, weight: .semibold))
                    .foregroundStyle(tint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(tint.opacity(0.055), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(tint.opacity(0.14), lineWidth: 1)
        }
        .opacity(revealPhase >= number ? 1 : 0)
        .offset(y: revealPhase >= number || reduceMotion ? 0 : 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Phase \(number), \(title), \(dayRange). \(focus) Checkpoint: \(milestone)"
        )
    }

    private func phaseConnector(isVisible: Bool) -> some View {
        VStack(spacing: 2) {
            Capsule()
                .fill(KoalaTheme.iris.opacity(0.23))
                .frame(width: 3, height: 17)
            Image(systemName: "chevron.down")
                .font(KoalaTypography.style(.caption2, weight: .black))
                .foregroundStyle(KoalaTheme.iris)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .opacity(isVisible ? 1 : 0.16)
        .scaleEffect(y: isVisible || reduceMotion ? 1 : 0.45, anchor: .top)
        .accessibilityHidden(true)
    }

    private func measurementRow(
        symbol: String,
        title: String,
        detail: String,
        method: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)

                Text(detail)
                    .font(KoalaTypography.style(.subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Text(method)
                .font(KoalaTypography.style(.caption2, weight: .black))
                .tracking(0.45)
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(tint.opacity(0.10), in: Capsule())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(detail). \(method.lowercased()).")
    }

    @MainActor
    private func revealRoadmap() async {
        if reduceMotion {
            revealPhase = 3
            return
        }

        revealPhase = 0
        guard await pause(for: .milliseconds(140)) else { return }

        withAnimation(.easeOut(duration: 0.42)) {
            revealPhase = 1
        }
        guard await pause(for: .milliseconds(500)) else { return }

        withAnimation(.easeInOut(duration: 0.50)) {
            revealPhase = 2
        }
        guard await pause(for: .milliseconds(600)) else { return }

        withAnimation(.easeOut(duration: 0.52)) {
            revealPhase = 3
        }
    }

    private func pause(for duration: Duration) async -> Bool {
        do {
            try await Task.sleep(for: duration)
            return !Task.isCancelled
        } catch {
            return false
        }
    }
}

#Preview("Goal plan and data") {
    OnboardingGoalPlanView(
        mascotName: "Kobi",
        bedtime: "11:30 PM",
        wakeTime: "7:30 AM",
        firstHabit: "Screen-free wind-down",
        wakeQuest: "Object Hunt · Book",
        milestones: OnboardingPlanMilestones(
            reset: "Complete one sleep-to-wake loop",
            stabilize: "Review a few tracked nights",
            lockIn: "Choose the steps worth repeating"
        ),
        microphoneTrackingEnabled: true,
        morningCheckInEnabled: true,
        continueTitle: "Review tonight",
        onContinue: {}
    )
}
