import SwiftUI

/// Explains the purpose of lightweight progress mechanics without teaching users
/// how streak counters work. The product promise is a visible next step and a
/// rewarding return, not perfect attendance.
struct OnboardingHabitMomentumExplainer: View {
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedStepCount = 0

    private let steps: [HabitMomentumStep] = [
        HabitMomentumStep(
            title: "See the next step",
            detail: "A small goal removes the morning decision.",
            symbol: "scope",
            tint: KoalaTheme.teal
        ),
        HabitMomentumStep(
            title: "Get an immediate win",
            detail: "XP and badges make effort visible right away.",
            symbol: "sparkles",
            tint: KoalaTheme.amber
        ),
        HabitMomentumStep(
            title: "Return after a miss",
            detail: "Progress gives you a reason to restart, not feel guilty.",
            symbol: "arrow.counterclockwise",
            tint: KoalaTheme.iris
        )
    ]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 22)

            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Text("Small wins make habits easier to repeat")
                        .font(KoalaTypography.system(size: 37, weight: .black, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.78)

                    Text("Koala turns the routine into a clear loop you can come back to.")
                        .font(KoalaTypography.style(.title3, weight: .medium))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 10) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                        momentumRow(step)
                            .opacity(revealedStepCount > index ? 1 : 0.22)
                            .offset(y: revealedStepCount > index || reduceMotion ? 0 : 9)
                    }
                }

                Label(
                    "The goal is another good return—not a perfect streak.",
                    systemImage: "heart.circle.fill"
                )
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.goodGreen)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 24)

            Spacer(minLength: 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(
                colors: [
                    KoalaTheme.gamifiedCanvas,
                    KoalaTheme.teal.opacity(0.13),
                    KoalaTheme.iris.opacity(0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onContinue) {
                HStack {
                    Text(continueTitle)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.12), in: Circle())
                }
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(.white)
                .padding(.leading, 22)
                .padding(.trailing, 10)
                .padding(.vertical, 9)
                .background(KoalaTheme.ink, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("onboarding.habit-momentum.continue")
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(.ultraThinMaterial)
        }
        .task(id: reduceMotion) {
            if reduceMotion {
                revealedStepCount = steps.count
                return
            }

            revealedStepCount = 0
            for count in 1...steps.count {
                try? await Task.sleep(for: count == 1 ? .milliseconds(180) : .milliseconds(260))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) {
                    revealedStepCount = count
                }
            }
        }
    }

    private func momentumRow(_ step: HabitMomentumStep) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: step.symbol)
                .font(KoalaTypography.style(.headline, weight: .black))
                .foregroundStyle(step.tint)
                .frame(width: 48, height: 48)
                .background(step.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .font(KoalaTypography.style(.headline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                Text(step.detail)
                    .font(KoalaTypography.style(.subheadline, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.96), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HabitMomentumStep: Identifiable {
    let title: String
    let detail: String
    let symbol: String
    let tint: Color

    var id: String { title }
}

#Preview("Habit momentum") {
    OnboardingHabitMomentumExplainer(
        continueTitle: "See my 21-day path",
        onContinue: {}
    )
}
