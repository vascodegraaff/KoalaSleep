import SwiftUI

struct OnboardingXPActionExample: Identifiable {
    let kind: XPRewardKind
    let title: String
    let systemImage: String
    let tint: Color

    var id: XPRewardKind { kind }

    static let routineHabit = OnboardingXPActionExample(
        kind: .quest,
        title: "Routine habit",
        systemImage: "checklist.checked",
        tint: OnboardingTheme.brand
    )

    static let sleepTracking = OnboardingXPActionExample(
        kind: .sleepTracking,
        title: "Track sleep",
        systemImage: "moon.stars.fill",
        tint: OnboardingTheme.brand
    )

    static let standard: [OnboardingXPActionExample] = [
        routineHabit,
        sleepTracking,
        OnboardingXPActionExample(
            kind: .wakeMission,
            title: "Morning Quest",
            systemImage: "sunrise.fill",
            tint: OnboardingTheme.brand
        ),
        OnboardingXPActionExample(
            kind: .morningCheckIn,
            title: "Morning check-in",
            systemImage: "checkmark.bubble.fill",
            tint: OnboardingTheme.brand
        ),
        OnboardingXPActionExample(
            kind: .completeNightBonus,
            title: "Complete night",
            systemImage: "sparkles",
            tint: OnboardingTheme.success
        )
    ]
}

struct OnboardingXPUnlockExample {
    let title: String
    let detail: String
    let systemImage: String
    let currentXPBeforeAward: Int
    let requiredXP: Int

    static func weeklyLeague(currentXP: Int) -> OnboardingXPUnlockExample {
        OnboardingXPUnlockExample(
            title: "Weekly leagues",
            detail: "Optional, positive competition based on earned XP—not sleep quality.",
            systemImage: "trophy.fill",
            currentXPBeforeAward: currentXP,
            requiredXP: KoalaLeagueRules.unlockXP
        )
    }
}

/// Teaches the actual XP ledger and level rules with a deterministic example.
/// This view never awards XP or reads persistence; the host supplies the example.
struct OnboardingXPLevelsExplainer: View {
    let exampleAction: OnboardingXPActionExample
    let actionRewards: [OnboardingXPActionExample]
    let startingTotalXP: Int
    let unlock: OnboardingXPUnlockExample
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var phase: AwardPhase = .ready

    private var normalizedStartingXP: Int {
        max(0, startingTotalXP)
    }

    private var awardXP: Int {
        exampleAction.kind.xpValue
    }

    private var beforeLevel: XPLevelProgress {
        XPLevelRules.progress(for: normalizedStartingXP)
    }

    private var afterLevel: XPLevelProgress {
        XPLevelRules.progress(for: normalizedStartingXP + awardXP)
    }

    private var displayedLevel: XPLevelProgress {
        phase.hasAppliedAward ? afterLevel : beforeLevel
    }

    private var unlockBeforeXP: Int {
        max(0, unlock.currentXPBeforeAward)
    }

    private var unlockAfterXP: Int {
        min(max(1, unlock.requiredXP), unlockBeforeXP + awardXP)
    }

    private var displayedUnlockXP: Int {
        phase.hasRevealedUnlock ? unlockAfterXP : unlockBeforeXP
    }

    private var unlockIsEarned: Bool {
        displayedUnlockXP >= max(1, unlock.requiredXP)
    }

    private var rewardColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            [GridItem(.flexible())]
        } else {
            [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ]
        }
    }

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 22) {
                header
                awardDemonstration
                realRewardGrid
                rulesNote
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
            await demonstrateAward()
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Text("Actions earn XP")
                .font(KoalaTypography.system(size: 38, weight: .black, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)

            Text("XP records the things you complete. It fills your level progress and can open optional challenges.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var awardDemonstration: some View {
        VStack(spacing: 16) {
            HStack {
                Text("ONE REAL EXAMPLE")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1)
                    .foregroundStyle(KoalaTheme.iris)

                Spacer()

                Text("Not your live balance")
                    .font(KoalaTypography.style(.caption, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            actionAwardRow
            levelProgress
            unlockProgress
        }
        .padding(20)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 22, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(awardAccessibilityLabel)
    }

    private var actionAwardRow: some View {
        HStack(spacing: 13) {
            Image(systemName: exampleAction.systemImage)
                .font(KoalaTypography.style(.title3, weight: .bold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(exampleAction.tint)
                .frame(width: 46, height: 46)
                .background(
                    exampleAction.tint.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(exampleAction.title)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)

                Text("Completed")
                    .font(KoalaTypography.style(.caption, weight: .semibold))
                    .foregroundStyle(KoalaTheme.goodGreen)
            }

            Spacer(minLength: 8)

            Label("+\(awardXP) XP", systemImage: "sparkles")
                .font(KoalaTypography.style(.subheadline, weight: .black))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(
                    LinearGradient(
                        colors: [KoalaTheme.iris, KoalaTheme.lavender],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: Capsule()
                )
                .shadow(
                    color: KoalaTheme.iris.opacity(phase == .token ? 0.35 : 0.12),
                    radius: phase == .token ? 12 : 5,
                    y: 4
                )
                .scaleEffect(phase == .token && !reduceMotion ? 1.1 : 1)
                .offset(y: phase == .ready && !reduceMotion ? 5 : 0)
                .opacity(phase == .ready ? 0.42 : 1)
        }
        .padding(14)
        .background(
            exampleAction.tint.opacity(0.07),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .animation(.spring(response: 0.42, dampingFraction: 0.72), value: phase)
    }

    private var levelProgress: some View {
        VStack(spacing: 11) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(KoalaTheme.iris.opacity(0.14))
                    Text("\(displayedLevel.level)")
                        .font(KoalaTypography.style(.headline, weight: .black))
                        .foregroundStyle(KoalaTheme.iris)
                        .contentTransition(.numericText())
                }
                .frame(width: 45, height: 45)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Level \(displayedLevel.level)")
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("\(displayedLevel.totalXP) XP total")
                        .font(KoalaTypography.style(.subheadline, weight: .bold))
                        .foregroundStyle(KoalaTheme.iris)
                        .contentTransition(.numericText())
                }

                Spacer(minLength: 8)

                Text("\(displayedLevel.xpNeededForNextLevel) to next level")
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.trailing)
                    .contentTransition(.numericText())
            }

            ProgressView(value: displayedLevel.fraction)
                .tint(KoalaTheme.iris)
                .background(KoalaTheme.cardTrack, in: Capsule())
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.72),
                    value: displayedLevel.fraction
                )

            if afterLevel.level > beforeLevel.level {
                Text(phase.hasAppliedAward ? "Level \(afterLevel.level) reached" : "This award reaches the next level")
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .contentTransition(.opacity)
            }
        }
        .padding(15)
        .background(KoalaTheme.iris.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .animation(.easeOut(duration: 0.28), value: phase)
    }

    private var unlockProgress: some View {
        HStack(spacing: 14) {
            Image(systemName: unlockIsEarned ? "trophy.fill" : unlock.systemImage)
                .font(KoalaTypography.style(.title3, weight: .bold))
                .foregroundStyle(unlockIsEarned ? KoalaTheme.amber : KoalaTheme.inkMuted)
                .frame(width: 44, height: 44)
                .background(
                    (unlockIsEarned ? KoalaTheme.amber : KoalaTheme.inkMuted).opacity(0.13),
                    in: Circle()
                )
                .contentTransition(.symbolEffect(.replace))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(unlock.title)
                        .font(KoalaTypography.style(.subheadline, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                    Spacer()
                    Text(unlockIsEarned ? "Unlocked" : "\(displayedUnlockXP) / \(max(1, unlock.requiredXP)) XP")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .foregroundStyle(unlockIsEarned ? KoalaTheme.goodGreen : KoalaTheme.inkSub)
                        .contentTransition(.numericText())
                }

                ProgressView(
                    value: Double(min(displayedUnlockXP, max(1, unlock.requiredXP))),
                    total: Double(max(1, unlock.requiredXP))
                )
                .tint(unlockIsEarned ? KoalaTheme.goodGreen : KoalaTheme.amber)
                .background(KoalaTheme.cardTrack, in: Capsule())
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.6),
                    value: displayedUnlockXP
                )

                Text(unlock.detail)
                    .font(KoalaTypography.style(.caption, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(15)
        .background(
            (unlockIsEarned ? KoalaTheme.goodGreen : KoalaTheme.amber).opacity(0.07),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .animation(.easeOut(duration: 0.3), value: unlockIsEarned)
    }

    private var realRewardGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WHAT EARNS XP")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1)
                .foregroundStyle(KoalaTheme.inkSub)

            LazyVGrid(
                columns: rewardColumns,
                spacing: 10
            ) {
                ForEach(actionRewards) { reward in
                    rewardTile(reward)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var rulesNote: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Earned, never bought", systemImage: "checkmark.shield.fill")
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.goodGreen)

            Text("XP comes from completed actions—not purchases, hours slept, or a sleep-quality score. The daily limit is \(XPProgressionRules.maximumXPPerDay) XP.")
                .font(KoalaTypography.style(.footnote, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
        .accessibilityIdentifier("onboarding.xp-levels.continue")
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.lavender.opacity(0.17),
                KoalaTheme.teal.opacity(0.12)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var awardAccessibilityLabel: String {
        let levelChange = afterLevel.level > beforeLevel.level
            ? "This reaches level \(afterLevel.level)."
            : "This moves level \(beforeLevel.level) progress from \(beforeLevel.xpIntoLevel) to \(afterLevel.xpIntoLevel) XP."
        let unlockChange = unlockAfterXP >= max(1, unlock.requiredXP)
            ? "\(unlock.title) unlocks at \(max(1, unlock.requiredXP)) earned XP."
            : "\(unlockAfterXP) of \(max(1, unlock.requiredXP)) XP toward \(unlock.title)."
        return "Example. Completing \(exampleAction.title) earns \(awardXP) XP. \(levelChange) \(unlockChange)"
    }

    @ViewBuilder
    private func rewardTile(_ reward: OnboardingXPActionExample) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: 12) {
                rewardIcon(reward)
                VStack(alignment: .leading, spacing: 2) {
                    rewardTitle(reward)
                    rewardXPText(reward)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(Color.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    rewardIcon(reward)
                    Spacer()
                    rewardXPText(reward)
                }
                rewardTitle(reward)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(Color.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func rewardIcon(_ reward: OnboardingXPActionExample) -> some View {
        Image(systemName: reward.systemImage)
            .font(KoalaTypography.style(.subheadline, weight: .bold))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(reward.tint)
            .frame(width: 34, height: 34)
            .background(reward.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
    }

    private func rewardTitle(_ reward: OnboardingXPActionExample) -> some View {
        Text(reward.title)
            .font(KoalaTypography.style(.subheadline, weight: .bold))
            .foregroundStyle(KoalaTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func rewardXPText(_ reward: OnboardingXPActionExample) -> some View {
        Text("+\(reward.kind.xpValue) XP")
            .font(KoalaTypography.style(.caption, weight: .black))
            .foregroundStyle(reward.tint)
    }

    @MainActor
    private func demonstrateAward() async {
        if reduceMotion {
            phase = .unlock
            return
        }

        phase = .ready
        guard await pause(for: .milliseconds(550)) else { return }
        phase = .token
        guard await pause(for: .milliseconds(650)) else { return }
        phase = .applied
        guard await pause(for: .milliseconds(780)) else { return }
        phase = .unlock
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

private enum AwardPhase: Equatable {
    case ready
    case token
    case applied
    case unlock

    var hasAppliedAward: Bool {
        self == .applied || self == .unlock
    }

    var hasRevealedUnlock: Bool {
        self == .unlock
    }
}

/// Shows the result of the XP already awarded on the previous screen. It does not
/// animate or imply a second reward.
struct OnboardingLeagueProgressExplainer: View {
    let currentXP: Int
    let requiredXP: Int
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayedProgress = 0.0
    @State private var hasRevealedUnlock = false

    private var progress: Double {
        Double(min(max(currentXP, 0), max(requiredXP, 1))) / Double(max(requiredXP, 1))
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Image(systemName: "trophy.fill")
                        .font(KoalaTypography.system(size: 54, weight: .black))
                        .foregroundStyle(KoalaTheme.amber)
                        .frame(width: 112, height: 112)
                        .background(KoalaTheme.amber.opacity(0.14), in: Circle())
                        .scaleEffect(hasRevealedUnlock && !reduceMotion ? 1 : 0.82)
                        .rotationEffect(.degrees(hasRevealedUnlock && !reduceMotion ? 0 : -8))

                    Text("Your first XP moves you up")
                        .font(KoalaTypography.system(size: 37, weight: .black, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 14) {
                    HStack {
                        Text(KoalaLeagueRules.firstLeagueName)
                            .font(KoalaTypography.style(.title3, weight: .heavy))
                            .foregroundStyle(KoalaTheme.ink)
                        Spacer()
                        Text("\(Int((Double(currentXP) * displayedProgress / max(progress, 0.0001)).rounded())) / \(requiredXP) XP")
                            .font(KoalaTypography.style(.headline, weight: .black))
                            .foregroundStyle(KoalaTheme.goodGreen)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }

                    ProgressView(value: displayedProgress)
                        .tint(KoalaTheme.goodGreen)
                        .background(KoalaTheme.cardTrack, in: Capsule())

                    Label("Weekly league unlocked", systemImage: "checkmark.seal.fill")
                        .font(KoalaTypography.style(.headline, weight: .bold))
                        .foregroundStyle(KoalaTheme.goodGreen)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(hasRevealedUnlock ? 1 : 0)
                        .offset(y: hasRevealedUnlock || reduceMotion ? 0 : 8)
                }
                .padding(22)
                .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 24)

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(
                colors: [
                    KoalaTheme.gamifiedCanvas,
                    KoalaTheme.goodGreen.opacity(0.14),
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
            .accessibilityIdentifier("onboarding.xp-levels.continue")
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(.ultraThinMaterial)
        }
        .task(id: reduceMotion) {
            if reduceMotion {
                displayedProgress = progress
                hasRevealedUnlock = true
                return
            }

            displayedProgress = 0
            hasRevealedUnlock = false
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.78)) {
                displayedProgress = progress
            }
            try? await Task.sleep(for: .milliseconds(720))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.48, dampingFraction: 0.62)) {
                hasRevealedUnlock = true
            }
            Haptics.success()
        }
    }
}

#Preview("XP and levels") {
    OnboardingXPLevelsExplainer(
        exampleAction: .sleepTracking,
        actionRewards: OnboardingXPActionExample.standard,
        startingTotalXP: 0,
        unlock: .weeklyLeague(currentXP: 0),
        continueTitle: "Continue",
        onContinue: {}
    )
}

#Preview("XP and levels — accessibility") {
    OnboardingXPLevelsExplainer(
        exampleAction: .sleepTracking,
        actionRewards: OnboardingXPActionExample.standard,
        startingTotalXP: 0,
        unlock: .weeklyLeague(currentXP: 0),
        continueTitle: "Continue",
        onContinue: {}
    )
    .environment(\.dynamicTypeSize, .accessibility3)
}
