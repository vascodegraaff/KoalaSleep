import SwiftUI

/// Introduces Koala's single weekly rhythm loop: fill five hearts through sleep
/// tracking or wake-up alarms, then extend the week streak.
struct OnboardingRecoveryHeartsExplainer: View {
    let mascotName: String
    let exampleStartingHearts: Int
    let heartCapacity: Int
    let continueTitle: String
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var mascotSize = 128.0
    @State private var displayedHeartCount = 0

    private var capacity: Int {
        min(max(heartCapacity, 1), 7)
    }

    private var startingHeartCount: Int {
        min(max(exampleStartingHearts, 0), capacity)
    }

    var body: some View {
        OnboardingVerticalFit {
            VStack(spacing: 20) {
                header
                weeklyProgressCard
                waysToFillCard
                flexibilityNote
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
            await demonstrateWeeklyGoal()
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Text("Five rhythm nights.\nOne weekly win.")
                .font(KoalaTypography.system(size: 37, weight: .black, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.78)

            Text("Fill five hearts in seven days to grow your rhythm streak.")
                .font(KoalaTypography.style(.title3, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var weeklyProgressCard: some View {
        VStack(spacing: 18) {
            HStack {
                Text("THIS WEEK")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1)
                    .foregroundStyle(KoalaTheme.heart)

                Spacer()

                Text("\(displayedHeartCount) of \(capacity)")
                    .font(KoalaTypography.style(.subheadline, weight: .black))
                    .foregroundStyle(KoalaTheme.heart)
                    .contentTransition(.numericText())
            }

            mascotAndMessage

            HStack(spacing: 9) {
                ForEach(0..<capacity, id: \.self) { index in
                    Image(
                        systemName: index < displayedHeartCount
                            ? "heart.fill"
                            : "heart"
                    )
                    .font(KoalaTypography.system(size: 27, weight: .bold))
                    .foregroundStyle(
                        index < displayedHeartCount
                            ? KoalaTheme.heart
                            : KoalaTheme.inkMuted.opacity(0.42)
                    )
                    .frame(maxWidth: .infinity)
                    .scaleEffect(
                        index == displayedHeartCount - 1 && !reduceMotion
                            ? 1.08
                            : 1
                    )
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                }
            }
            .animation(
                .spring(response: 0.42, dampingFraction: 0.7),
                value: displayedHeartCount
            )

            Text(
                displayedHeartCount >= capacity
                    ? "Week complete — streak extended!"
                    : "Each steady night fills one heart"
            )
            .font(KoalaTypography.style(.subheadline, weight: .bold))
            .foregroundStyle(
                displayedHeartCount >= capacity
                    ? KoalaTheme.goodGreen
                    : KoalaTheme.inkSub
            )
            .contentTransition(.opacity)
        }
        .padding(20)
        .background(
            Color.white.opacity(0.93),
            in: RoundedRectangle(cornerRadius: 30, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 22, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(displayedHeartCount) of \(capacity) rhythm nights complete this week"
        )
    }

    @ViewBuilder
    private var mascotAndMessage: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                mascot
                mascotMessage
            }
        } else {
            HStack(spacing: 16) {
                mascot
                mascotMessage
            }
        }
    }

    private var mascot: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            KoalaTheme.heart.opacity(0.18),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: mascotSize * 0.68
                    )
                )

            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: mascotSize, height: mascotSize)

            if displayedHeartCount >= capacity {
                Image(systemName: "sparkles")
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.amber)
                    .offset(x: mascotSize * 0.43, y: -mascotSize * 0.35)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: mascotSize + 18, height: mascotSize + 18)
        .animation(.spring(response: 0.48, dampingFraction: 0.75), value: displayedHeartCount)
        .accessibilityHidden(true)
    }

    private var mascotMessage: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("\(mascotName) grows with your rhythm")
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)

            Text("No perfect seven-day streak needed.")
                .font(KoalaTypography.style(.subheadline, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)

            Label("Two flexible days every week", systemImage: "calendar.badge.checkmark")
                .font(KoalaTypography.style(.caption, weight: .bold))
                .foregroundStyle(KoalaTheme.goodGreen)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            KoalaTheme.goodGreen.opacity(0.07),
            in: RoundedRectangle(cornerRadius: 19, style: .continuous)
        )
    }

    private var waysToFillCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("TWO WAYS TO FILL A HEART")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1)
                .foregroundStyle(KoalaTheme.iris)

            rhythmPath(
                title: "Track your sleep",
                detail: "Keep bedtime and wake-up close to your plan.",
                symbol: "moon.stars.fill",
                tint: KoalaTheme.lavender
            )

            rhythmPath(
                title: "Complete your alarm",
                detail: "Finish your wake-up quest near its scheduled time.",
                symbol: "alarm.fill",
                tint: KoalaTheme.amber
            )
        }
        .padding(18)
        .background(
            Color.white.opacity(0.76),
            in: RoundedRectangle(cornerRadius: 25, style: .continuous)
        )
    }

    private var flexibilityNote: some View {
        Label {
            Text("Use either path—or mix both. Koala counts at most one heart each day.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark.shield.fill")
                .foregroundStyle(KoalaTheme.goodGreen)
        }
        .font(KoalaTypography.style(.footnote, weight: .semibold))
        .foregroundStyle(KoalaTheme.inkSub)
        .padding(.horizontal, 4)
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
            .background(
                KoalaTheme.ink,
                in: RoundedRectangle(cornerRadius: 25, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.recovery-hearts.continue")
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var background: some View {
        LinearGradient(
            colors: [
                KoalaTheme.gamifiedCanvas,
                KoalaTheme.rose.opacity(0.13),
                KoalaTheme.teal.opacity(0.11)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private func rhythmPath(
        title: String,
        detail: String,
        symbol: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.style(.caption, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @MainActor
    private func demonstrateWeeklyGoal() async {
        displayedHeartCount = startingHeartCount
        guard !reduceMotion else {
            displayedHeartCount = capacity
            return
        }

        guard displayedHeartCount < capacity else { return }
        for heartCount in (displayedHeartCount + 1)...capacity {
            do {
                try await Task.sleep(for: .milliseconds(720))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            displayedHeartCount = heartCount
        }
    }
}

#Preview("Weekly rhythm hearts") {
    OnboardingRecoveryHeartsExplainer(
        mascotName: "Kobi",
        exampleStartingHearts: 3,
        heartCapacity: 5,
        continueTitle: "Build my rhythm",
        onContinue: {}
    )
}

#Preview("Weekly rhythm hearts — accessibility") {
    OnboardingRecoveryHeartsExplainer(
        mascotName: "Kobi",
        exampleStartingHearts: 3,
        heartCapacity: 5,
        continueTitle: "Build my rhythm",
        onContinue: {}
    )
    .environment(\.dynamicTypeSize, .accessibility3)
}
