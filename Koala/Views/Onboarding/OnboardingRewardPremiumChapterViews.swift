import SwiftUI

// MARK: - Shared display models

enum OnboardingFirstObjectFoundRewardState: String, CaseIterable, Equatable {
    case locked
    case revealing
    case earned

    var statusTitle: String {
        switch self {
        case .locked: "Locked"
        case .revealing: "Object matched"
        case .earned: "Earned"
        }
    }

    var accessibilityDescription: String {
        switch self {
        case .locked:
            "The achievement is locked."
        case .revealing:
            "The first object has been found and the achievement is being revealed."
        case .earned:
            "The achievement is earned."
        }
    }
}

struct OnboardingPremiumValueItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let tint: Color

    init(
        id: String,
        title: String,
        detail: String,
        systemImage: String,
        tint: Color
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.tint = tint
    }

    static let koalaPlusDefaults: [OnboardingPremiumValueItem] = [
        OnboardingPremiumValueItem(
            id: "insights",
            title: "Complete sleep insights",
            detail: "See sleep phases, patterns, and progress across your tracked nights.",
            systemImage: "chart.xyaxis.line",
            tint: OnboardingTheme.brand
        ),
        OnboardingPremiumValueItem(
            id: "tools",
            title: "Every sleep tool",
            detail: "Use the full sound library, Smart Wake controls, and guided challenges.",
            systemImage: "moon.stars.fill",
            tint: OnboardingTheme.brand
        ),
        OnboardingPremiumValueItem(
            id: "privacy",
            title: "Private by design",
            detail: "Sleep notes and recordings stay on this device.",
            systemImage: "lock.shield.fill",
            tint: OnboardingTheme.brand
        )
    ]
}

struct OnboardingTrialTimelineStep: Identifiable {
    let id: String
    let eyebrow: String
    let title: String
    let detail: String
    let systemImage: String
    let tint: Color

    init(
        id: String,
        eyebrow: String,
        title: String,
        detail: String,
        systemImage: String,
        tint: Color
    ) {
        self.id = id
        self.eyebrow = eyebrow
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.tint = tint
    }
}

struct OnboardingPremiumUnlockItem: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let tint: Color

    init(id: String, title: String, systemImage: String, tint: Color) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    static let koalaPlusDefaults: [OnboardingPremiumUnlockItem] = [
        OnboardingPremiumUnlockItem(
            id: "tracking",
            title: "Sleep tracking",
            systemImage: "moon.stars.fill",
            tint: OnboardingTheme.success
        ),
        OnboardingPremiumUnlockItem(
            id: "insights",
            title: "Complete insights",
            systemImage: "chart.xyaxis.line",
            tint: OnboardingTheme.success
        ),
        OnboardingPremiumUnlockItem(
            id: "smart-wake",
            title: "Smart Wake",
            systemImage: "sparkles",
            tint: OnboardingTheme.success
        ),
        OnboardingPremiumUnlockItem(
            id: "challenges",
            title: "Guided challenges",
            systemImage: "rosette",
            tint: OnboardingTheme.success
        )
    ]
}

// MARK: - First Object Found

struct OnboardingFirstObjectFoundRewardView: View {
    let achievement: Achievement
    let state: OnboardingFirstObjectFoundRewardState
    let rewardXP: Int
    let primaryActionTitle: String
    let onPrimaryAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPresented = false

    var body: some View {
        OnboardingChapterScaffold(
            background: rewardBackground,
            primaryActionTitle: primaryActionTitle,
            primaryActionAccessibilityIdentifier: "onboarding.first-object-found.continue",
            onPrimaryAction: onPrimaryAction
        ) {
            VStack(spacing: 22) {
                OnboardingChapterHeader(
                    eyebrow: "FIRST WAKE QUEST",
                    title: rewardTitle,
                    subtitle: rewardSubtitle,
                    eyebrowColor: stateTint,
                    textColor: KoalaTheme.ink,
                    secondaryTextColor: KoalaTheme.inkSub
                )

                rewardMedallion
                rewardDetails
            }
        }
        .onAppear(perform: present)
        .onChange(of: state) { _, _ in present() }
        .onChange(of: reduceMotion) { _, _ in present() }
    }

    private var rewardTitle: String {
        switch state {
        case .locked:
            "Your first object reward"
        case .revealing:
            "First object found"
        case .earned:
            "Achievement earned"
        }
    }

    private var rewardSubtitle: String {
        switch state {
        case .locked:
            "Complete your first Object Hunt."
        case .revealing:
            "Object found. Morning Quest complete."
        case .earned:
            "You completed your first Morning Quest."
        }
    }

    private var stateTint: Color {
        switch state {
        case .locked: KoalaTheme.inkMuted
        case .revealing, .earned: OnboardingTheme.success
        }
    }

    private var rewardBackground: AnyShapeStyle {
        AnyShapeStyle(
            LinearGradient(
                colors: [
                    KoalaTheme.gamifiedCanvas,
                    stateTint.opacity(0.14),
                    KoalaTheme.gamifiedCanvas
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var rewardMedallion: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.65), lineWidth: 16)
                .frame(width: 230, height: 230)

            Circle()
                .trim(from: 0, to: medallionProgress)
                .stroke(
                    AngularGradient(
                        colors: [
                            stateTint.opacity(0.45),
                            stateTint,
                            stateTint.opacity(0.70),
                            stateTint
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 230, height: 230)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.85),
                    value: medallionProgress
                )

            Circle()
                .fill(
                    RadialGradient(
                        colors: [stateTint.opacity(0.22), Color.white.opacity(0.9)],
                        center: .center,
                        startRadius: 6,
                        endRadius: 105
                    )
                )
                .frame(width: 190, height: 190)

            Image(achievement.assetName)
                .resizable()
                .scaledToFit()
                .saturation(state == .locked ? 0.06 : 1)
                .opacity(state == .locked ? 0.42 : 1)
                .frame(width: 168, height: 168)
                .scaleEffect(isPresented ? 1 : 0.82)
                .animation(
                    reduceMotion ? nil : .spring(response: 0.62, dampingFraction: 0.72),
                    value: isPresented
                )

            if state == .earned {
                Image(systemName: "checkmark.circle.fill")
                    .font(KoalaTypography.system(size: 38, weight: .black))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .background(Circle().fill(Color.white).padding(3))
                    .offset(x: 87, y: 86)
                    .scaleEffect(isPresented ? 1 : 0.65)
            }

            if state != .locked {
                ForEach(0..<7, id: \.self) { index in
                    Image(systemName: "sparkle")
                        .font(KoalaTypography.system(size: index.isMultiple(of: 2) ? 16 : 11, weight: .bold))
                        .foregroundStyle(
                            index.isMultiple(of: 2)
                                ? OnboardingTheme.success
                                : OnboardingTheme.brand
                        )
                        .offset(
                            x: CGFloat(cos(Double(index) * .pi * 2 / 7)) * 132,
                            y: CGFloat(sin(Double(index) * .pi * 2 / 7)) * 118
                        )
                        .opacity(isPresented ? 1 : 0)
                        .scaleEffect(isPresented ? 1 : 0.4)
                        .rotationEffect(.degrees(isPresented ? 25 : -25))
                        .animation(
                            reduceMotion
                                ? nil
                                : .spring(response: 0.58, dampingFraction: 0.62)
                                    .delay(Double(index) * 0.045),
                            value: isPresented
                        )
                }
            }
        }
        .frame(height: 272)
        .scaleEffect(isPresented && !reduceMotion ? 1 : 0.96)
        .animation(.spring(response: 0.62, dampingFraction: 0.76), value: isPresented)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(achievement.title) achievement. \(state.accessibilityDescription) Reward: \(rewardXP) Rest experience points."
        )
    }

    private var medallionProgress: CGFloat {
        guard isPresented else { return state == .locked ? 0.12 : 0 }
        return switch state {
        case .locked: 0.12
        case .revealing, .earned: 1
        }
    }

    private var rewardDetails: some View {
        HStack(spacing: 12) {
            rewardDetail(
                symbol: state == .locked ? "lock.fill" : "checkmark.seal.fill",
                title: state.statusTitle,
                tint: stateTint
            )
            rewardDetail(
                symbol: "sparkles",
                title: "+\(rewardXP) Rest XP",
                tint: OnboardingTheme.brand
            )
        }
    }

    private func rewardDetail(symbol: String, title: String, tint: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(KoalaTypography.style(.subheadline, weight: .black))
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.8), in: Capsule())
            .accessibilityElement(children: .combine)
    }

    private func present() {
        isPresented = false
        if reduceMotion {
            isPresented = true
        } else {
            withAnimation(.spring(response: 0.62, dampingFraction: 0.76)) {
                isPresented = true
            }
        }
    }
}

// MARK: - Personalized plan bridge

struct OnboardingPersonalizedPlanBridgeView: View {
    let mascotName: String
    let selectedGoal: String
    let firstHabit: String
    let sleepWindow: String
    let wakeQuest: String
    let primaryActionTitle: String
    let onPrimaryAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var mascotSize = 120.0
    @State private var isPresented = false

    var body: some View {
        OnboardingChapterScaffold(
            background: AnyShapeStyle(planBackground),
            primaryActionTitle: primaryActionTitle,
            primaryActionAccessibilityIdentifier: "onboarding.plan-bridge.continue",
            onPrimaryAction: onPrimaryAction
        ) {
            VStack(spacing: 22) {
                OnboardingChapterHeader(
                    eyebrow: "YOUR STARTING PLAN",
                    title: "Here’s what \(displayMascotName) heard",
                    subtitle: "Your choices shaped a practical starting point—not a prediction or perfect-sleep promise.",
                    eyebrowColor: KoalaTheme.iris,
                    textColor: KoalaTheme.ink,
                    secondaryTextColor: KoalaTheme.inkSub
                )

                planHero
                planSummaryCard
                planBridgeNote
            }
        }
        .onAppear(perform: present)
        .onChange(of: reduceMotion) { _, _ in present() }
    }

    private var displayMascotName: String {
        let trimmed = mascotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kobi" : trimmed
    }

    private var planBackground: LinearGradient {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.teal.opacity(0.15),
                KoalaTheme.iris.opacity(0.09)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var planHero: some View {
        ZStack {
            Circle()
                .fill(KoalaTheme.iris.opacity(0.1))
                .frame(width: mascotSize + 84, height: mascotSize + 84)
                .scaleEffect(isPresented ? 1 : 0.92)

            Circle()
                .stroke(KoalaTheme.teal.opacity(0.3), lineWidth: 2)
                .frame(width: mascotSize + 54, height: mascotSize + 54)

            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: mascotSize, height: mascotSize)
                .offset(y: isPresented || reduceMotion ? 0 : 8)

            planToken("scope", tint: KoalaTheme.iris)
                .offset(x: -(mascotSize * 0.76), y: -(mascotSize * 0.48))
            planToken("moon.stars.fill", tint: KoalaTheme.lavender)
                .offset(x: mascotSize * 0.76, y: -(mascotSize * 0.44))
            planToken("camera.viewfinder", tint: KoalaTheme.coral)
                .offset(x: mascotSize * 0.75, y: mascotSize * 0.5)
        }
        .frame(maxWidth: .infinity, minHeight: mascotSize + 108, alignment: .center)
        .accessibilityHidden(true)
    }

    private var planSummaryCard: some View {
        VStack(spacing: 0) {
            planRow(
                symbol: "scope",
                label: "Direction",
                value: selectedGoal,
                tint: KoalaTheme.iris
            )
            planDivider
            planRow(
                symbol: "checkmark.circle.fill",
                label: "First habit",
                value: firstHabit,
                tint: KoalaTheme.goodGreen
            )
            planDivider
            planRow(
                symbol: "clock.fill",
                label: "Sleep window",
                value: sleepWindow,
                tint: KoalaTheme.sky
            )
            planDivider
            planRow(
                symbol: "camera.viewfinder",
                label: "Morning Quest",
                value: wakeQuest,
                tint: KoalaTheme.coral
            )
        }
        .padding(.horizontal, 18)
        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private var planBridgeNote: some View {
        Label(
            "Next, see which Koala Plus tools can support this plan.",
            systemImage: "arrow.down.circle.fill"
        )
        .font(KoalaTypography.style(.subheadline, weight: .semibold))
        .foregroundStyle(KoalaTheme.inkSub)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var planDivider: some View {
        Divider()
            .padding(.leading, 54)
    }

    private func planToken(_ systemImage: String, tint: Color) -> some View {
        Image(systemName: systemImage)
            .font(KoalaTypography.style(.headline, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(Color.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: tint.opacity(0.17), radius: 8, y: 4)
            .opacity(isPresented ? 1 : 0)
            .scaleEffect(isPresented ? 1 : 0.7)
    }

    private func planRow(symbol: String, label: String, value: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkSub)
                Text(value)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 15)
        .accessibilityElement(children: .combine)
    }

    private func present() {
        if reduceMotion {
            isPresented = true
        } else {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) {
                isPresented = true
            }
        }
    }
}

// MARK: - Koala Plus value bridge

struct OnboardingKoalaPlusValueBridgeView: View {
    let title: String
    let subtitle: String
    let features: [OnboardingPremiumValueItem]
    let primaryActionTitle: String
    let onPrimaryAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPresented = false

    var body: some View {
        OnboardingChapterScaffold(
            background: AnyShapeStyle(KoalaTheme.nightSheetGradient),
            primaryActionTitle: primaryActionTitle,
            primaryActionAccessibilityIdentifier: "onboarding.koala-plus-value.continue",
            primaryButtonTint: KoalaTheme.iris,
            extendsBackgroundUnderChrome: true,
            onPrimaryAction: onPrimaryAction
        ) {
            VStack(spacing: 22) {
                premiumHero
                premiumFeatureCard
            }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: present)
        .onChange(of: reduceMotion) { _, _ in present() }
    }

    private var premiumHero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(KoalaTheme.iris.opacity(0.2))
                    .frame(width: 164, height: 164)
                    .blur(radius: isPresented && !reduceMotion ? 5 : 0)

                KoalaRiveTransientViewport(
                    mood: .victory,
                    contentScale: 2.18,
                    verticalOffset: 0.04
                )
                .frame(width: 228, height: 184)
                .shadow(color: KoalaTheme.lavender.opacity(0.32), radius: 24, y: 12)
                .scaleEffect(isPresented ? 1 : 0.94)

                Image(systemName: "sparkles")
                    .font(KoalaTypography.style(.title2, weight: .black))
                    .foregroundStyle(KoalaTheme.gold)
                    .offset(x: 74, y: -59)
                    .opacity(isPresented ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 176, alignment: .center)
            .accessibilityHidden(true)

            OnboardingChapterHeader(
                eyebrow: "KOALA PLUS",
                title: title,
                subtitle: "",
                eyebrowColor: KoalaTheme.lavender,
                textColor: .white,
                secondaryTextColor: KoalaTheme.secondaryText
            )
        }
    }

    private var premiumFeatureCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(features.enumerated()), id: \.element.id) { index, feature in
                premiumFeatureRow(feature, index: index)
                if index < features.count - 1 {
                    Divider()
                        .overlay(Color.white.opacity(0.1))
                        .padding(.leading, 58)
                }
            }
        }
        .padding(.horizontal, 18)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        }
    }

    private func premiumFeatureRow(
        _ feature: OnboardingPremiumValueItem,
        index: Int
    ) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: feature.systemImage)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(feature.tint)
                .frame(width: 40, height: 40)
                .background(feature.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(feature.title)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(.white)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 15)
        .opacity(isPresented ? 1 : 0)
        .offset(y: isPresented || reduceMotion ? 0 : 8)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.34).delay(Double(index) * 0.06),
            value: isPresented
        )
        .accessibilityElement(children: .combine)
    }

    private func present() {
        if reduceMotion {
            isPresented = true
        } else {
            withAnimation(.spring(response: 0.64, dampingFraction: 0.8)) {
                isPresented = true
            }
        }
    }
}

// MARK: - Trial timeline

struct OnboardingTrialTimelineView: View {
    let title: String
    let subtitle: String
    let steps: [OnboardingTrialTimelineStep]
    let termsText: String
    let primaryActionTitle: String
    let onPrimaryAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedStepCount = 0

    var body: some View {
        OnboardingChapterScaffold(
            background: AnyShapeStyle(KoalaTheme.nightSheetGradient),
            primaryActionTitle: primaryActionTitle,
            primaryActionAccessibilityIdentifier: "onboarding.trial-timeline.continue",
            primaryButtonTint: KoalaTheme.iris,
            onPrimaryAction: onPrimaryAction
        ) {
            VStack(spacing: 22) {
                OnboardingChapterHeader(
                    eyebrow: "YOUR OFFER TIMELINE",
                    title: title,
                    subtitle: subtitle,
                    eyebrowColor: KoalaTheme.lavender,
                    textColor: .white,
                    secondaryTextColor: KoalaTheme.secondaryText
                )

                timelineCard
                termsNote
            }
        }
        .preferredColorScheme(.dark)
        .task(id: reduceMotion) {
            await revealTimeline()
        }
    }

    private var timelineCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                timelineRow(step, index: index)
            }
        }
        .padding(.horizontal, 18)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }

    private var termsNote: some View {
        Text(termsText)
            .font(KoalaTypography.style(.footnote, weight: .semibold))
            .foregroundStyle(KoalaTheme.secondaryText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .accessibilityLabel("Offer terms. \(termsText)")
    }

    private func timelineRow(
        _ step: OnboardingTrialTimelineStep,
        index: Int
    ) -> some View {
        let isVisible = revealedStepCount > index
        let isLast = index == steps.count - 1

        return HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(isVisible ? step.tint : Color.white.opacity(0.12))
                    Image(systemName: step.systemImage)
                        .font(KoalaTypography.style(.subheadline, weight: .black))
                        .foregroundStyle(isVisible ? .white : KoalaTheme.mutedText)
                }
                .frame(width: 42, height: 42)

                if !isLast {
                    Capsule()
                        .fill(isVisible ? step.tint.opacity(0.5) : Color.white.opacity(0.1))
                        .frame(width: 3, height: 54)
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(step.eyebrow)
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(step.tint)
                Text(step.title)
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(.white)
                Text(step.detail)
                    .font(KoalaTypography.style(.subheadline, weight: .medium))
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
            .padding(.bottom, isLast ? 16 : 8)

            Spacer(minLength: 0)
        }
        .padding(.top, index == 0 ? 18 : 4)
        .opacity(isVisible ? 1 : 0.28)
        .offset(y: isVisible || reduceMotion ? 0 : 7)
        .animation(.easeOut(duration: 0.32), value: isVisible)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(step.eyebrow). \(step.title). \(step.detail)")
    }

    @MainActor
    private func revealTimeline() async {
        if reduceMotion {
            revealedStepCount = steps.count
            return
        }

        revealedStepCount = 0
        guard !steps.isEmpty else { return }

        for count in 1...steps.count {
            do {
                try await Task.sleep(for: count == 1 ? .milliseconds(180) : .milliseconds(380))
                guard !Task.isCancelled else { return }
                revealedStepCount = count
            } catch {
                return
            }
        }
    }
}

// MARK: - Purchase success

struct OnboardingPurchaseSuccessUnlockView: View {
    let mascotName: String
    let title: String
    let subtitle: String
    let unlockedItems: [OnboardingPremiumUnlockItem]
    let primaryActionTitle: String
    let onPrimaryAction: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title) private var mascotSize = 132.0
    @State private var isPresented = false

    var body: some View {
        OnboardingChapterScaffold(
            background: AnyShapeStyle(successBackground),
            primaryActionTitle: primaryActionTitle,
            primaryActionAccessibilityIdentifier: "onboarding.purchase-success.continue",
            primaryButtonTint: KoalaTheme.goodGreen,
            onPrimaryAction: onPrimaryAction
        ) {
            VStack(spacing: 22) {
                successHero
                unlockedGrid
            }
        }
        .onAppear(perform: present)
        .onChange(of: reduceMotion) { _, _ in present() }
    }

    private var displayMascotName: String {
        let trimmed = mascotName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kobi" : trimmed
    }

    private var successBackground: LinearGradient {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.goodGreen.opacity(0.17),
                KoalaTheme.teal.opacity(0.13)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var successHero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(KoalaTheme.goodGreen.opacity(0.14))
                    .frame(width: mascotSize + 88, height: mascotSize + 88)
                    .scaleEffect(isPresented ? 1 : 0.9)

                Circle()
                    .trim(from: 0, to: isPresented ? 1 : 0)
                    .stroke(
                        LinearGradient(
                            colors: [KoalaTheme.goodGreen, KoalaTheme.teal],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: mascotSize + 52, height: mascotSize + 52)

                Image("KoalaCharacterSitting")
                    .resizable()
                    .scaledToFit()
                    .frame(width: mascotSize, height: mascotSize)

                Image(systemName: "checkmark.seal.fill")
                    .font(KoalaTypography.system(size: 39, weight: .black))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .background(Circle().fill(Color.white).padding(4))
                    .offset(x: mascotSize * 0.63, y: mascotSize * 0.55)
                    .scaleEffect(isPresented ? 1 : 0.55)

                if !reduceMotion {
                    ForEach(0..<5, id: \.self) { index in
                        Image(systemName: "sparkle")
                            .font(KoalaTypography.system(size: index.isMultiple(of: 2) ? 15 : 10, weight: .bold))
                            .foregroundStyle(index.isMultiple(of: 2) ? KoalaTheme.goodGreen : KoalaTheme.iris)
                            .offset(
                                x: CGFloat(cos(Double(index) * 1.256)) * 112,
                                y: CGFloat(sin(Double(index) * 1.256)) * 98
                            )
                            .opacity(isPresented ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: mascotSize + 104, alignment: .center)
            .accessibilityHidden(true)

            OnboardingChapterHeader(
                eyebrow: "KOALA PLUS UNLOCKED",
                title: title,
                subtitle: subtitle,
                eyebrowColor: KoalaTheme.goodGreen,
                textColor: KoalaTheme.ink,
                secondaryTextColor: KoalaTheme.inkSub
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Koala Plus unlocked for \(displayMascotName). \(title). \(subtitle)")
    }

    private var unlockedGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ],
            spacing: 10
        ) {
            ForEach(Array(unlockedItems.enumerated()), id: \.element.id) { index, item in
                unlockTile(item, index: index)
            }
        }
    }

    private func unlockTile(
        _ item: OnboardingPremiumUnlockItem,
        index: Int
    ) -> some View {
        VStack(spacing: 10) {
            Image(systemName: item.systemImage)
                .font(KoalaTypography.style(.title3, weight: .bold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(item.tint)
                .frame(width: 46, height: 46)
                .background(item.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            Text(item.title)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Image(systemName: "checkmark.circle.fill")
                .font(KoalaTypography.style(.caption, weight: .black))
                .foregroundStyle(KoalaTheme.goodGreen)
                .accessibilityHidden(true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 142)
        .background(Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .opacity(isPresented ? 1 : 0)
        .scaleEffect(isPresented ? 1 : 0.94)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.34).delay(Double(index) * 0.055),
            value: isPresented
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title), unlocked")
    }

    private func present() {
        if reduceMotion {
            isPresented = true
        } else {
            withAnimation(.spring(response: 0.66, dampingFraction: 0.75)) {
                isPresented = true
            }
        }
    }
}

// MARK: - Shared chapter components

private struct OnboardingChapterScaffold<Content: View>: View {
    let background: AnyShapeStyle
    let primaryActionTitle: String
    let primaryActionAccessibilityIdentifier: String
    let primaryButtonTint: Color
    let extendsBackgroundUnderChrome: Bool
    let onPrimaryAction: () -> Void
    let content: Content

    init(
        background: AnyShapeStyle,
        primaryActionTitle: String,
        primaryActionAccessibilityIdentifier: String,
        primaryButtonTint: Color = KoalaTheme.ink,
        extendsBackgroundUnderChrome: Bool = false,
        onPrimaryAction: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.background = background
        self.primaryActionTitle = primaryActionTitle
        self.primaryActionAccessibilityIdentifier = primaryActionAccessibilityIdentifier
        self.primaryButtonTint = primaryButtonTint
        self.extendsBackgroundUnderChrome = extendsBackgroundUnderChrome
        self.onPrimaryAction = onPrimaryAction
        self.content = content()
    }

    var body: some View {
        OnboardingVerticalFit {
            content
                .frame(maxWidth: 560)
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity)
        }
        .background {
            Rectangle()
                .fill(background)
                .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onPrimaryAction) {
                HStack {
                    Text(primaryActionTitle)
                        .font(KoalaTypography.style(.headline, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()

                    Image(systemName: "arrow.right")
                        .font(KoalaTypography.style(.headline, weight: .black))
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.13), in: Circle())
                }
                .foregroundStyle(.white)
                .padding(.leading, 22)
                .padding(.trailing, 10)
                .padding(.vertical, 9)
                .background(primaryButtonTint, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(primaryActionAccessibilityIdentifier)
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background {
                if extendsBackgroundUnderChrome {
                    Rectangle()
                        .fill(KoalaTheme.background)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                }
            }
        }
    }
}

private struct OnboardingChapterHeader: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let eyebrowColor: Color
    let textColor: Color
    let secondaryTextColor: Color

    var body: some View {
        VStack(spacing: 9) {
            Text(eyebrow)
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1.25)
                .foregroundStyle(eyebrowColor)

            Text(title)
                .font(KoalaTypography.system(size: 37, weight: .black, design: .rounded))
                .foregroundStyle(textColor)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.76)
                .fixedSize(horizontal: false, vertical: true)

            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(KoalaTypography.style(.title3, weight: .medium))
                    .foregroundStyle(secondaryTextColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Previews

#Preview("First Object Found — reveal") {
    OnboardingFirstObjectFoundRewardView(
        achievement: .firstWakeQuest(completedCount: 1),
        state: .revealing,
        rewardXP: 10,
        primaryActionTitle: "Continue",
        onPrimaryAction: {}
    )
}

#Preview("Personalized plan bridge") {
    OnboardingPersonalizedPlanBridgeView(
        mascotName: "Kobi",
        selectedGoal: "Make my timing more consistent",
        firstHabit: "Same wake time",
        sleepWindow: "23:30 – 07:30",
        wakeQuest: "Object Hunt · Book",
        primaryActionTitle: "Continue",
        onPrimaryAction: {}
    )
}

#Preview("Koala Plus value") {
    OnboardingKoalaPlusValueBridgeView(
        title: "Keep your full plan moving",
        subtitle: "Koala Plus brings the tracking, insights, and guided tools together.",
        features: OnboardingPremiumValueItem.koalaPlusDefaults,
        primaryActionTitle: "Continue",
        onPrimaryAction: {}
    )
}

#Preview("Trial timeline") {
    OnboardingTrialTimelineView(
        title: "Know what happens next",
        subtitle: "Use the verified offer details supplied by StoreKit for each step.",
        steps: [
            OnboardingTrialTimelineStep(
                id: "today",
                eyebrow: "TODAY",
                title: "Start full access",
                detail: "Explore every included Koala Plus feature.",
                systemImage: "lock.open.fill",
                tint: KoalaTheme.goodGreen
            ),
            OnboardingTrialTimelineStep(
                id: "reminder",
                eyebrow: "BEFORE RENEWAL",
                title: "Keep the date visible",
                detail: "Show a verified reminder or renewal date supplied by the offer.",
                systemImage: "bell.fill",
                tint: KoalaTheme.amber
            ),
            OnboardingTrialTimelineStep(
                id: "renewal",
                eyebrow: "THEN",
                title: "Continue or cancel",
                detail: "Manage the subscription in App Store settings.",
                systemImage: "calendar",
                tint: KoalaTheme.iris
            )
        ],
        termsText: "Example only. Replace with localized StoreKit eligibility, price, period, and renewal terms.",
        primaryActionTitle: "Continue",
        onPrimaryAction: {}
    )
}

#Preview("Purchase success") {
    OnboardingPurchaseSuccessUnlockView(
        mascotName: "Kobi",
        title: "Your full plan is ready",
        subtitle: "Koala Plus access is active and the included tools are available.",
        unlockedItems: OnboardingPremiumUnlockItem.koalaPlusDefaults,
        primaryActionTitle: "Start tonight’s plan",
        onPrimaryAction: {}
    )
}
