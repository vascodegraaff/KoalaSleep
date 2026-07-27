import SwiftUI

/// A self-contained onboarding screen that demonstrates Koala's positive
/// progression loop without reading or mutating the user's real XP ledger.
struct OnboardingProgressLoopExplainer: View {
    let mascotName: String
    let exampleActionTitle: String
    let rewardXP: Int
    let startingLevelProgress: Double
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var mascotSize = 116.0
    @State private var phase: DemoPhase = .action

    private var normalizedStartingProgress: Double {
        min(max(startingLevelProgress, 0), 0.88)
    }

    private var demonstratedProgress: Double {
        phase.hasReachedGrowth
            ? min(normalizedStartingProgress + 0.1, 0.98)
            : normalizedStartingProgress
    }

    private var mascotMood: KoalaCharacterMood {
        switch phase {
        case .action:
            .crying
        case .feedback, .growth:
            .proud
        case .momentum, .rest:
            .victory
        }
    }

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 24) {
                header
                progressLoopCard
                reassurance
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .background(background)
        .safeAreaInset(edge: .bottom) {
            primaryAction
        }
        .task(id: reduceMotion) {
            await runDemonstration()
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Text("Tiny wins add up")
                .font(KoalaTypography.system(size: 38, weight: .black, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.78)

            Text("One small sleep action gives you clear feedback, helps \(mascotName) grow, and makes the next win easier to see.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var progressLoopCard: some View {
        VStack(spacing: 18) {
            actionExample
            feedbackConnector
            growthExample
            momentumExample
        }
        .padding(20)
        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 22, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Example progress loop. Complete \(exampleActionTitle), get \(rewardXP) experience points right away, help \(mascotName) grow, and build momentum for the next small action."
        )
    }

    private var actionExample: some View {
        HStack(spacing: 14) {
            loopIcon(
                symbol: "moon.stars.fill",
                tint: KoalaTheme.iris,
                isActive: phase == .action
            )

            VStack(alignment: .leading, spacing: 3) {
                Text("SMALL ACTION")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1.1)
                    .foregroundStyle(KoalaTheme.iris)

                Text(exampleActionTitle)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
            }

            Spacer(minLength: 8)

            Image(systemName: phase.hasReachedFeedback ? "checkmark.circle.fill" : "circle")
                .font(KoalaTypography.style(.title2, weight: .bold))
                .foregroundStyle(phase.hasReachedFeedback ? KoalaTheme.goodGreen : KoalaTheme.inkMuted.opacity(0.45))
                .contentTransition(.symbolEffect(.replace))
        }
        .padding(15)
        .background(
            KoalaTheme.iris.opacity(phase == .action ? 0.12 : 0.055),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .scaleEffect(phase == .action && !reduceMotion ? 1.015 : 1)
        .animation(.easeInOut(duration: 0.28), value: phase)
    }

    private var feedbackConnector: some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(KoalaTheme.goodGreen.opacity(0.28))
                .frame(maxWidth: .infinity)
                .frame(height: 3)

            Label("+\(rewardXP) XP", systemImage: "sparkles")
                .font(KoalaTypography.style(.subheadline, weight: .black))
                .foregroundStyle(KoalaTheme.goodGreen)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(KoalaTheme.goodGreen.opacity(0.12), in: Capsule())
                .opacity(phase.hasReachedFeedback ? 1 : 0.28)
                .scaleEffect(phase == .feedback && !reduceMotion ? 1.08 : 1)

            Capsule()
                .fill(KoalaTheme.goodGreen.opacity(0.28))
                .frame(maxWidth: .infinity)
                .frame(height: 3)
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.7), value: phase)
    }

    private var growthExample: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(KoalaTheme.cardTrack, lineWidth: 10)

                Circle()
                    .trim(from: 0, to: demonstratedProgress)
                    .stroke(
                        AngularGradient(
                            colors: [KoalaTheme.teal, KoalaTheme.iris, KoalaTheme.teal],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(
                        reduceMotion ? nil : .easeOut(duration: 0.72),
                        value: demonstratedProgress
                    )

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                KoalaTheme.teal.opacity(phase.hasReachedGrowth ? 0.25 : 0.08),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: mascotSize * 0.66
                        )
                    )

                KoalaRiveCharacter(mood: mascotMood)
                    .frame(width: mascotSize * 1.34, height: mascotSize * 0.96)
                    .scaleEffect(2.15)
                    .offset(y: mascotSize * 0.04)
                    .id(mascotMood)
                    .transition(.opacity)
                    .scaleEffect(phase == .growth && !reduceMotion ? 1.035 : 1)

                Image(systemName: "leaf.fill")
                    .font(KoalaTypography.system(size: 18, weight: .bold))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .padding(9)
                    .background(Color.white, in: Circle())
                    .shadow(color: KoalaTheme.goodGreen.opacity(0.2), radius: 7, y: 3)
                    .offset(x: mascotSize * 0.48, y: -mascotSize * 0.42)
                    .opacity(phase.hasReachedGrowth ? 1 : 0)
                    .scaleEffect(phase.hasReachedGrowth ? 1 : 0.45)
            }
            .frame(width: mascotSize + 22, height: mascotSize + 22)
            .clipped()

            VStack(alignment: .leading, spacing: 6) {
                Text("HELP \(mascotName.uppercased()) GROW")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(KoalaTheme.goodGreen)

                Text("Every bit of XP moves growth forward.")
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(Int(demonstratedProgress * 100))% to the next level")
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .animation(.spring(response: 0.48, dampingFraction: 0.72), value: phase)
    }

    private var momentumExample: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("BUILD MOMENTUM", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(KoalaTheme.iris)

                Spacer()

                Text("One win today")
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            HStack(spacing: 8) {
                momentumDay("Today", isComplete: phase.hasReachedMomentum)
                momentumArrow(isVisible: phase.hasReachedMomentum)
                momentumDay("Next", isComplete: false)
                momentumArrow(isVisible: false)
                momentumDay("Repeat", isComplete: false)
            }

            Text("No perfect streak required—each completed action is a fresh step forward.")
                .font(KoalaTypography.style(.footnote, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(15)
        .background(KoalaTheme.iris.opacity(0.065), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var reassurance: some View {
        Label("Small and repeatable beats all-or-nothing.", systemImage: "heart.fill")
            .font(KoalaTypography.style(.subheadline, weight: .bold))
            .foregroundStyle(KoalaTheme.inkSub)
            .multilineTextAlignment(.center)
            .symbolRenderingMode(.hierarchical)
    }

    private var primaryAction: some View {
        Button(action: onContinue) {
            HStack {
                Text(continueTitle)
                    .font(KoalaTypography.style(.headline, weight: .bold))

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
        .accessibilityIdentifier("onboarding.progress-loop.continue")
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.teal.opacity(0.18),
                KoalaTheme.gamifiedCanvas
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private func loopIcon(symbol: String, tint: Color, isActive: Bool) -> some View {
        Image(systemName: symbol)
            .font(KoalaTypography.style(.title3, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 46, height: 46)
            .background(tint.opacity(isActive ? 0.18 : 0.1), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func momentumDay(_ title: String, isComplete: Bool) -> some View {
        VStack(spacing: 5) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle.dashed")
                .font(KoalaTypography.style(.title3, weight: .bold))
                .foregroundStyle(isComplete ? KoalaTheme.goodGreen : KoalaTheme.iris.opacity(0.45))
                .contentTransition(.symbolEffect(.replace))

            Text(title)
                .font(KoalaTypography.style(.caption2, weight: .bold))
                .foregroundStyle(KoalaTheme.inkSub)
        }
        .frame(maxWidth: .infinity)
    }

    private func momentumArrow(isVisible: Bool) -> some View {
        Image(systemName: "arrow.right")
            .font(KoalaTypography.style(.caption, weight: .black))
            .foregroundStyle(KoalaTheme.iris)
            .opacity(isVisible ? 1 : 0.25)
    }

    @MainActor
    private func runDemonstration() async {
        if reduceMotion {
            phase = .momentum
            return
        }

        while !Task.isCancelled {
            phase = .action
            guard await pause(for: .milliseconds(700)) else { return }

            phase = .feedback
            guard await pause(for: .milliseconds(800)) else { return }

            phase = .growth
            guard await pause(for: .milliseconds(950)) else { return }

            phase = .momentum
            guard await pause(for: .milliseconds(1_700)) else { return }

            phase = .rest
            guard await pause(for: .milliseconds(650)) else { return }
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

private enum DemoPhase: Equatable {
    case action
    case feedback
    case growth
    case momentum
    case rest

    var hasReachedFeedback: Bool {
        switch self {
        case .feedback, .growth, .momentum, .rest:
            true
        case .action:
            false
        }
    }

    var hasReachedGrowth: Bool {
        switch self {
        case .growth, .momentum, .rest:
            true
        case .action, .feedback:
            false
        }
    }

    var hasReachedMomentum: Bool {
        switch self {
        case .momentum, .rest:
            true
        case .action, .feedback, .growth:
            false
        }
    }
}

#Preview("Progress loop") {
    OnboardingProgressLoopExplainer(
        mascotName: "Kobi",
        exampleActionTitle: "Start a 10-minute wind-down",
        rewardXP: 10,
        startingLevelProgress: 0.42,
        continueTitle: "Keep building",
        onContinue: {}
    )
}
