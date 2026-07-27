import SwiftUI

struct OnboardingChallengeSuggestion {
    let achievementID: String
    let eyebrow: String
    let reason: String

    static func first(from profile: SleepProfile) -> OnboardingChallengeSuggestion {
        if let habitTitle = profile.recommendedHabitTitle {
            return OnboardingChallengeSuggestion(
                achievementID: "habit-7",
                eyebrow: "BASED ON YOUR FIRST HABIT",
                reason: "Check off \(habitTitle) for seven consecutive days to work toward Routine pro."
            )
        }

        return OnboardingChallengeSuggestion(
            achievementID: "first-night",
            eyebrow: "A CLEAR FIRST MILESTONE",
            reason: "Your first tracked sleep session works directly toward the First night badge."
        )
    }
}

/// Previews deterministic achievements from `Achievement.all(for:)`. The caller
/// supplies the real snapshots so progress and unlock labels cannot drift from
/// the production challenge board.
struct OnboardingBadgesChallengesExplainer: View {
    let achievements: [Achievement]
    let suggestion: OnboardingChallengeSuggestion
    let previewAchievementIDs: [String]
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isRevealed = false

    private var suggestedAchievement: Achievement? {
        achievements.first { $0.id == suggestion.achievementID }
            ?? achievements.first { $0.id == "first-night" }
            ?? achievements.first
    }

    private var previewAchievements: [Achievement] {
        let byID = Dictionary(uniqueKeysWithValues: achievements.map { ($0.id, $0) })
        return previewAchievementIDs.compactMap { byID[$0] }
    }

    private var previewColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ]
    }

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 22) {
                header
                suggestedChallengeCard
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
            await revealBadges()
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Text("Your first badge")
                .font(KoalaTypography.system(size: 37, weight: .black, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.76)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var suggestedChallengeCard: some View {
        if let achievement = suggestedAchievement {
            VStack(spacing: 17) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 14) {
                        badgeMedallion(achievement, size: 108, emphasized: true)
                        suggestedText(achievement)
                    }
                } else {
                    HStack(spacing: 18) {
                        badgeMedallion(achievement, size: 108, emphasized: true)
                        suggestedText(achievement)
                    }
                }

            }
            .padding(20)
            .background(Color.white.opacity(0.93), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.08), radius: 22, y: 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(achievementAccessibilityLabel(achievement, prefix: "Suggested first challenge. "))
        } else {
            Text("Challenge details will appear after your setup choices are available.")
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .padding(20)
                .frame(maxWidth: .infinity)
                .background(Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    @ViewBuilder
    private func suggestedText(_ achievement: Achievement) -> some View {
        VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .center : .leading, spacing: 7) {
            Text(achievement.title)
                .font(KoalaTypography.style(.title2, weight: .black))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .center : .leading)

            Label(
                achievement.isUnlocked ? "Unlocked" : achievement.valueLabel,
                systemImage: achievement.isUnlocked ? "checkmark.circle.fill" : "chart.bar.fill"
            )
            .font(KoalaTypography.style(.subheadline, weight: .black))
            .foregroundStyle(achievement.isUnlocked ? KoalaTheme.goodGreen : achievement.tint)
        }
        .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .center : .leading)
    }

    private var challengePreviewGrid: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("MORE ACHIEVABLE EXAMPLES")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1)
                    .foregroundStyle(KoalaTheme.inkSub)

                Text("Progress comes from the condition printed on each badge.")
                    .font(KoalaTypography.style(.subheadline, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            LazyVGrid(columns: previewColumns, spacing: 10) {
                ForEach(Array(previewAchievements.enumerated()), id: \.element.id) { index, achievement in
                    previewTile(achievement, index: index)
                }
            }
        }
    }

    private var rulesNote: some View {
        Label {
            Text("Challenges track automatically; this suggestion does not activate or unlock anything. Koala updates progress only from tracked nights and completed habit check-ins.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark.shield.fill")
                .foregroundStyle(KoalaTheme.goodGreen)
        }
        .font(KoalaTypography.style(.footnote, weight: .semibold))
        .foregroundStyle(KoalaTheme.inkSub)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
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
        .accessibilityIdentifier("onboarding.badges-challenges.continue")
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.goodGreen.opacity(0.13),
                KoalaTheme.gold.opacity(0.1)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private func previewTile(_ achievement: Achievement, index: Int) -> some View {
        HStack(spacing: 11) {
            badgeMedallion(achievement, size: 66, emphasized: false)

            VStack(alignment: .leading, spacing: 3) {
                Text(achievement.title)
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(achievement.detail)
                    .font(KoalaTypography.style(.caption, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                Text(achievement.isUnlocked ? "Unlocked" : achievement.valueLabel)
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .foregroundStyle(achievement.isUnlocked ? KoalaTheme.goodGreen : achievement.tint)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .opacity(isRevealed ? 1 : 0)
        .scaleEffect(isRevealed ? 1 : 0.96)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.32).delay(Double(index) * 0.055),
            value: isRevealed
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(achievementAccessibilityLabel(achievement))
    }

    private func badgeMedallion(
        _ achievement: Achievement,
        size: CGFloat,
        emphasized: Bool
    ) -> some View {
        let displayedProgress = isRevealed ? achievement.ringProgress : 0

        return ZStack {
            Circle()
                .stroke(KoalaTheme.cardTrack, lineWidth: emphasized ? 7 : 5)

            Circle()
                .trim(from: 0, to: displayedProgress)
                .stroke(
                    achievement.tint,
                    style: StrokeStyle(lineWidth: emphasized ? 7 : 5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Image(achievement.assetName)
                .resizable()
                .scaledToFit()
                .padding(emphasized ? 10 : 7)
        }
        .frame(width: size, height: size)
        .background(achievement.tint.opacity(0.08), in: Circle())
        .overlay(alignment: .bottomTrailing) {
            if achievement.isUnlocked {
                Image(systemName: "checkmark.circle.fill")
                    .font(KoalaTypography.system(size: size * 0.25, weight: .bold))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .background(Circle().fill(Color.white).padding(2))
            }
        }
        .scaleEffect(emphasized && isRevealed && !reduceMotion ? 1.025 : 1)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.68),
            value: displayedProgress
        )
        .accessibilityHidden(true)
    }

    private func achievementAccessibilityLabel(
        _ achievement: Achievement,
        prefix: String = ""
    ) -> String {
        "\(prefix)\(achievement.title). \(achievement.detail). "
            + (achievement.isUnlocked ? "Unlocked." : "Current progress, \(achievement.valueLabel).")
    }

    @MainActor
    private func revealBadges() async {
        if reduceMotion {
            isRevealed = true
            return
        }

        isRevealed = false
        do {
            try await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            isRevealed = true
        } catch {
            return
        }
    }
}

#Preview("Badges and challenges") {
    let previewAchievements = [
        Achievement(
            id: "first-night",
            title: "First night",
            detail: "Track your first sleep session",
            symbol: "moon.stars.fill",
            assetName: "Achievement-first-night",
            tint: KoalaTheme.lightBar,
            progress: 0,
            valueLabel: "0 / 1",
            currentValue: 0,
            targetValue: 1
        ),
        Achievement(
            id: "habit-7",
            title: "Routine pro",
            detail: "Keep a 7-day habit streak",
            symbol: "checklist",
            assetName: "Achievement-routine-pro",
            tint: KoalaTheme.lavender,
            progress: 2.0 / 7.0,
            valueLabel: "2 / 7",
            kind: .habitStreak,
            currentValue: 2,
            targetValue: 7
        ),
        Achievement(
            id: "streak-7",
            title: "Week streak",
            detail: "Track 7 nights in a row",
            symbol: "flame.fill",
            assetName: "Achievement-week-streak",
            tint: KoalaTheme.coral,
            progress: 3.0 / 7.0,
            valueLabel: "3 / 7",
            kind: .sleepStreak,
            currentValue: 3,
            targetValue: 7
        ),
        Achievement(
            id: "nights-30",
            title: "Dedicated",
            detail: "Track 30 nights with Koala",
            symbol: "calendar",
            assetName: "Achievement-dedicated",
            tint: KoalaTheme.sky,
            progress: 4.0 / 30.0,
            valueLabel: "4 / 30",
            currentValue: 4,
            targetValue: 30
        )
    ]

    OnboardingBadgesChallengesExplainer(
        achievements: previewAchievements,
        suggestion: OnboardingChallengeSuggestion(
            achievementID: "habit-7",
            eyebrow: "BASED ON YOUR FIRST HABIT",
            reason: "Check off Screen-free wind-down for seven consecutive days to work toward Routine pro."
        ),
        previewAchievementIDs: ["first-night", "streak-7", "habit-7", "nights-30"],
        continueTitle: "Keep going",
        onContinue: {}
    )
}
