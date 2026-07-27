import Foundation
import SwiftUI

/// A personalized direction-of-travel screen for onboarding.
///
/// The view deliberately describes practice and intention rather than predicting
/// a health outcome. All labels are supplied by the person's earlier choices.
struct PersonalizedTransformationView: View {
    let mascotName: String
    let currentMorningPattern: String
    let desiredMorningBenefit: String
    let selectedGoal: String
    let firstHabit: String
    let bedtime: String
    let wakeTime: String
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var mascotSize: CGFloat = 92
    @State private var revealPhase = 0

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 22) {
                header
                journeyGraphic
                practiceNote
            }
            .frame(maxWidth: 560)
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
            await revealJourney()
        }
    }

    private var header: some View {
        VStack(spacing: 9) {
            Text("YOUR DIRECTION")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1.35)
                .foregroundStyle(KoalaTheme.iris)

            Text("From today’s pattern to a rhythm you can practice")
                .font(KoalaTypography.system(.largeTitle, design: .rounded, weight: .heavy))
                .tracking(-0.55)
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text("\(displayMascotName)’s plan doesn’t predict perfect mornings. It gives you repeatable steps toward what matters to you.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var journeyGraphic: some View {
        VStack(spacing: 0) {
            transformationStep(
                phase: 1,
                eyebrow: "WHAT MORNINGS FEEL LIKE NOW",
                title: currentMorningPattern,
                detail: "This is the pattern you chose—not a diagnosis.",
                symbol: "alarm.waves.left.and.right.fill",
                tint: KoalaTheme.coral
            )

            journeyConnector(
                isVisible: revealPhase >= 2,
                label: "Your first repeatable practice"
            )

            transformationStep(
                phase: 2,
                eyebrow: "YOUR STARTING PRACTICE",
                title: firstHabit,
                detail: "\(bedtime) – \(wakeTime) · the window you chose",
                symbol: "figure.walk.motion",
                tint: KoalaTheme.iris
            )

            journeyConnector(
                isVisible: revealPhase >= 3,
                label: "A direction, not a guaranteed result"
            )

            transformationStep(
                phase: 3,
                eyebrow: "WHAT YOU’RE WORKING TOWARD",
                title: desiredMorningBenefit,
                detail: selectedGoal,
                symbol: "sunrise.fill",
                tint: KoalaTheme.goodGreen
            )

            directionMascot
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color.white.opacity(0.94),
                    KoalaTheme.iris.opacity(0.055),
                    KoalaTheme.amber.opacity(0.08)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(journeyAccessibilityLabel)
    }

    private var directionMascot: some View {
        HStack(spacing: 13) {
            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: mascotSize, height: mascotSize)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("\(displayMascotName.uppercased())’S ROLE")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(KoalaTheme.iris)

                Text("Keep the next step clear and help you begin again after a rough night.")
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .opacity(revealPhase >= 3 ? 1 : 0)
        .offset(y: revealPhase >= 3 || reduceMotion ? 0 : 8)
        .accessibilityElement(children: .combine)
    }

    private var practiceNote: some View {
        Label {
            Text("This is a plan to try and adjust. Your experience—not a promise—shows what feels workable.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                .accessibilityHidden(true)
        }
        .font(KoalaTypography.style(.subheadline, weight: .semibold))
        .foregroundStyle(KoalaTheme.inkSub)
        .multilineTextAlignment(.center)
        .symbolRenderingMode(.hierarchical)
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
        .accessibilityIdentifier("onboarding.transformation.continue")
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                Color(hex: 0xF3ECF7),
                KoalaTheme.gamifiedCanvas,
                Color(hex: 0xF7EEDC)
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

    private var journeyAccessibilityLabel: String {
        """
        Your direction. Current morning pattern: \(currentMorningPattern). \
        Starting practice: \(firstHabit), within your chosen window from \(bedtime) to \(wakeTime). \
        What you are working toward: \(desiredMorningBenefit). Goal: \(selectedGoal). \
        This is a direction and not a guaranteed result. \
        \(displayMascotName) keeps the next step clear and helps you begin again after a rough night.
        """
    }

    private func transformationStep(
        phase: Int,
        eyebrow: String,
        title: String,
        detail: String,
        symbol: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.13))

                Image(systemName: symbol)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow)
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.75)
                    .foregroundStyle(tint)

                Text(title)
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(detail)
                    .font(KoalaTypography.style(.subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.055), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .stroke(tint.opacity(0.14), lineWidth: 1)
        }
        .opacity(revealPhase >= phase ? 1 : 0)
        .offset(y: revealPhase >= phase || reduceMotion ? 0 : 12)
    }

    private func journeyConnector(isVisible: Bool, label: String) -> some View {
        HStack(spacing: 10) {
            VStack(spacing: 3) {
                Capsule()
                    .fill(KoalaTheme.iris.opacity(0.25))
                    .frame(width: 3, height: 17)
                Image(systemName: "chevron.down")
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .foregroundStyle(KoalaTheme.iris)
            }
            .frame(width: 48)

            Text(label)
                .font(KoalaTypography.style(.caption, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
        .opacity(isVisible ? 1 : 0.18)
        .scaleEffect(y: isVisible || reduceMotion ? 1 : 0.5, anchor: .top)
        .accessibilityHidden(true)
    }

    @MainActor
    private func revealJourney() async {
        if reduceMotion {
            revealPhase = 3
            return
        }

        revealPhase = 0
        guard await pause(for: .milliseconds(140)) else { return }

        withAnimation(.easeOut(duration: 0.42)) {
            revealPhase = 1
        }
        guard await pause(for: .milliseconds(520)) else { return }

        withAnimation(.easeInOut(duration: 0.52)) {
            revealPhase = 2
        }
        guard await pause(for: .milliseconds(640)) else { return }

        withAnimation(.easeOut(duration: 0.54)) {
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

#Preview("Personalized transformation") {
    PersonalizedTransformationView(
        mascotName: "Kobi",
        currentMorningPattern: "I keep hitting snooze",
        desiredMorningBenefit: "More trust in myself",
        selectedGoal: "Make wake-up feel less automatic",
        firstHabit: "Screen-free wind-down",
        bedtime: "11:30 PM",
        wakeTime: "7:30 AM",
        continueTitle: "Build my plan",
        onContinue: {}
    )
}
