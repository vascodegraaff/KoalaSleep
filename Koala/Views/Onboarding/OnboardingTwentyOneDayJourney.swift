import SwiftUI

struct OnboardingJourneyMilestone: Identifiable {
    let day: Int
    let title: String
    let detail: String
    let systemImage: String
    let tint: Color

    var id: Int { day }
}

struct OnboardingTwentyOneDayPlan {
    let selectedGoal: String
    let firstHabit: String
    let milestones: [OnboardingJourneyMilestone]

    init(selectedGoal: String, firstHabit: String) {
        let normalizedGoal = selectedGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedHabit = firstHabit.trimmingCharacters(in: .whitespacesAndNewlines)
        self.selectedGoal = normalizedGoal.isEmpty ? "Build a steadier sleep rhythm" : normalizedGoal
        self.firstHabit = normalizedHabit.isEmpty ? "Start bedtime on time" : normalizedHabit
        milestones = [
            OnboardingJourneyMilestone(
                day: 1,
                title: "Start small",
                detail: self.firstHabit,
                systemImage: "sparkles",
                tint: KoalaTheme.teal
            ),
            OnboardingJourneyMilestone(
                day: 7,
                title: "Review",
                detail: "Notice what made \(self.selectedGoal.lowercased()) feel easier.",
                systemImage: "magnifyingglass",
                tint: KoalaTheme.lavender
            ),
            OnboardingJourneyMilestone(
                day: 14,
                title: "Adjust",
                detail: "Keep what works and simplify what doesn’t.",
                systemImage: "slider.horizontal.3",
                tint: KoalaTheme.sky
            ),
            OnboardingJourneyMilestone(
                day: 21,
                title: "Keep your rhythm",
                detail: "Choose the steps worth carrying forward.",
                systemImage: "checkmark.seal.fill",
                tint: KoalaTheme.goodGreen
            )
        ]
    }

    static func personalized(from profile: SleepProfile) -> OnboardingTwentyOneDayPlan {
        OnboardingTwentyOneDayPlan(
            selectedGoal: profile.primaryGoal?.label ?? "Build a steadier sleep rhythm",
            firstHabit: profile.recommendedHabitTitle ?? "Start bedtime on time"
        )
    }
}

struct OnboardingTwentyOneDayJourney: View {
    let mascotName: String
    let plan: OnboardingTwentyOneDayPlan
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedDay: Int? = 1
    @State private var hasAppeared = false

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 18) {
                header
                    .padding(.horizontal, 24)

                directionPill
                    .padding(.horizontal, 24)

                milestoneRail(cardWidth: max(250, min(420, proxy.size.width - 56)))

                pageIndicator
            }
            .padding(.top, 24)
            .padding(.bottom, 112)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(background)
        .safeAreaInset(edge: .bottom) {
            primaryAction
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.58, dampingFraction: 0.76)) {
                hasAppeared = true
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Text("Your 21-day practice")
                .font(KoalaTypography.system(size: 38, weight: .black, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)

            Text("Swipe through four simple checkpoints.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }

    private var directionPill: some View {
        HStack(spacing: 9) {
            Image(systemName: "scope")
                .foregroundStyle(KoalaTheme.iris)
            Text(plan.selectedGoal)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "hand.draw.fill")
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.82), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Selected direction: \(plan.selectedGoal). Swipe the checkpoints left or right.")
    }

    private func milestoneRail(cardWidth: CGFloat) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(Array(plan.milestones.enumerated()), id: \.element.id) { index, milestone in
                    milestoneCard(milestone, index: index)
                        .frame(width: cardWidth)
                        .id(milestone.day)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 28)
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $selectedDay)
        .accessibilityLabel("21-day checkpoint cards")
    }

    private func milestoneCard(
        _ milestone: OnboardingJourneyMilestone,
        index: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("DAY \(milestone.day)")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1)
                    .foregroundStyle(milestone.tint)

                Spacer()

                Image(systemName: milestone.systemImage)
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .foregroundStyle(milestone.tint)
                    .frame(width: 46, height: 46)
                    .background(milestone.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 7) {
                Text(milestone.title)
                    .font(KoalaTypography.system(size: 27, weight: .black, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)

                Text(milestone.detail)
                    .font(KoalaTypography.style(.title3, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack(spacing: 7) {
                Image(systemName: index == 0 ? "play.fill" : "arrow.right")
                Text(index == 0 ? "Your first step" : "A planned check-in")
            }
            .font(KoalaTypography.style(.caption, weight: .bold))
            .foregroundStyle(milestone.tint)
        }
        .padding(22)
        .frame(maxHeight: 270)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(milestone.tint.opacity(0.18), lineWidth: 1.2)
        }
        .shadow(color: milestone.tint.opacity(0.12), radius: 18, y: 10)
        .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.94)
        .opacity(hasAppeared ? 1 : 0)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.38).delay(Double(index) * 0.045),
            value: hasAppeared
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Day \(milestone.day), \(milestone.title). \(milestone.detail)")
    }

    private var pageIndicator: some View {
        HStack(spacing: 7) {
            ForEach(plan.milestones) { milestone in
                Capsule()
                    .fill(selectedDay == milestone.day ? milestone.tint : KoalaTheme.cardTrack)
                    .frame(width: selectedDay == milestone.day ? 24 : 7, height: 7)
                    .animation(reduceMotion ? nil : .spring(response: 0.3), value: selectedDay)
            }
        }
        .accessibilityHidden(true)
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
        .accessibilityIdentifier("onboarding.twenty-one-day-journey.continue")
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.teal.opacity(0.13),
                KoalaTheme.sky.opacity(0.10)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

#Preview("21-day journey") {
    OnboardingTwentyOneDayJourney(
        mascotName: "Kobi",
        plan: OnboardingTwentyOneDayPlan(
            selectedGoal: "Make my timing more consistent",
            firstHabit: "Same wake time"
        ),
        continueTitle: "Build my plan",
        onContinue: {}
    )
}
