import SwiftUI

struct AchievementUnlockView: View {
    let achievement: Achievement
    let onClose: () -> Void
    let onOpenChallenges: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var badgeSpin = 0.0

    var body: some View {
        ZStack {
            background
            UnlockSparkField(tint: achievement.tint, lightBackground: usesLightBackground, active: appeared && !reduceMotion)

            VStack(spacing: 0) {
                topBar

                Spacer(minLength: 8)

                VStack(spacing: 20) {
                    hero

                    VStack(spacing: usesLightBackground ? 2 : 6) {
                        Text(eyebrowText)
                            .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(secondaryText)
                            .textCase(.uppercase)

                        Text(metricText)
                            .font(KoalaTypography.system(size: usesLightBackground ? 112 : 74, weight: .black, design: .rounded))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .contentTransition(.numericText())

                        Text(metricSuffix)
                            .font(KoalaTypography.system(size: usesLightBackground ? 34 : 30, weight: .black, design: .rounded))
                            .foregroundStyle(primaryText)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.62)

                        Text(supportingText)
                            .font(KoalaTypography.system(size: 17, weight: .semibold))
                            .foregroundStyle(secondaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, usesLightBackground ? 8 : 4)
                    }
                    .padding(.horizontal, 18)

                    if achievement.kind.isStreak {
                        InteractiveStreakTrail(achievement: achievement, lightBackground: usesLightBackground)
                            .padding(.top, 4)
                    } else {
                        InteractiveChallengeBadge(achievement: achievement)
                            .padding(.top, 2)
                    }
                }

                Spacer(minLength: 14)

                actionButtons
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .onAppear {
            appeared = true
            Haptics.impact(.rigid)
            guard !reduceMotion else { return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.72).delay(0.08)) {
                badgeSpin = 1
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(eyebrowText). \(achievement.title). \(supportingText).")
    }

    private var usesLightBackground: Bool { achievement.kind.isStreak }

    @ViewBuilder
    private var background: some View {
        if usesLightBackground {
            LinearGradient(
                colors: [Color(hex: 0xf9fbf4), Color(hex: 0xf0f6eb), Color(hex: 0xe8f3e4)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        } else {
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x51b96b), location: 0),
                    .init(color: Color(hex: 0x43a960), location: 0.46),
                    .init(color: Color(hex: 0x2f8552), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        HStack {
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(KoalaTypography.system(size: 15, weight: .heavy))
                    .foregroundStyle(usesLightBackground ? KoalaTheme.ink : .white)
                    .frame(width: 42, height: 42)
                    .background(closeButtonBackground, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("achievement.close")
        }
    }

    private var closeButtonBackground: Color {
        usesLightBackground ? .white.opacity(0.88) : .white.opacity(0.16)
    }

    private var hero: some View {
        ZStack {
            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: usesLightBackground ? 178 : 204, height: usesLightBackground ? 178 : 204)
                .shadow(color: heroShadow, radius: usesLightBackground ? 16 : 24, y: 12)
                .offset(y: appeared && !reduceMotion ? -8 : 4)
                .opacity(appeared ? 1 : 0)

            UnlockAchievementMedallion(achievement: achievement, spin: badgeSpin, size: usesLightBackground ? 112 : 126)
                .scaleEffect(appeared ? 1 : 0.72)
                .opacity(appeared ? 1 : 0)
                .offset(x: usesLightBackground ? 68 : 74, y: usesLightBackground ? 54 : 62)
        }
        .frame(height: usesLightBackground ? 210 : 226)
        .animation(.spring(response: 0.72, dampingFraction: 0.74), value: appeared)
    }

    private var heroShadow: Color {
        usesLightBackground ? .black.opacity(0.10) : KoalaTheme.nightDeep.opacity(0.26)
    }

    private var primaryText: Color {
        usesLightBackground ? KoalaTheme.ink : .white
    }

    private var secondaryText: Color {
        usesLightBackground ? KoalaTheme.inkSub : .white.opacity(0.82)
    }

    private var eyebrowText: String {
        achievement.kind.isStreak ? "Streak unlocked" : "Challenge complete"
    }

    private var metricText: String {
        switch achievement.kind {
        case .sleepStreak, .habitStreak:
            return "\(max(achievement.clampedCurrentValue, 1))"
        case .challenge:
            switch achievement.id {
            case "score-90":
                return "\(max(achievement.currentValue, achievement.targetValue))"
            case "deep-1h":
                return "1h"
            case "goal-5", "nights-30", "early-bedtime-3", "wake-rhythm-5", "quiet-3":
                return "\(achievement.targetValue)"
            case "marathon":
                return "9h"
            default:
                return "Done"
            }
        }
    }

    private var metricSuffix: String {
        switch achievement.kind {
        case .sleepStreak:
            return "night streak!"
        case .habitStreak:
            return "habit streak!"
        case .challenge:
            return achievement.title
        }
    }

    private var supportingText: String {
        switch achievement.id {
        case "first-wake-quest":
            return "You completed your first verified Morning Quest."
        case "score-90":
            return "Great sleep quality. Keep the rhythm going."
        case "deep-1h":
            return "You logged at least one hour of deep sleep."
        case "goal-5":
            return "You hit your sleep goal across five nights."
        case "restful":
            return "Less awake time, more real rest."
        case "marathon":
            return "You finished a long recovery night."
        case "nights-30":
            return "Thirty tracked nights are now in your history."
        case "early-bedtime-3":
            return "You reached your target bedtime across three nights."
        case "wake-rhythm-5":
            return "Five wake-ups landed in the same gentle morning window."
        case "quiet-3":
            return "Three low-disturbance nights made room for deeper rest."
        default:
            return achievement.kind == .habitStreak
                ? "Building a calmer bedtime routine with Koala Sleep."
                : "Building consistent sleep habits with Koala Sleep."
        }
    }

    private var shareText: String {
        "I unlocked \(achievement.title) in Koala Sleep."
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ShareLink(item: shareText) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.black, in: Capsule())
                }

                Button(action: onOpenChallenges) {
                    Label("Challenges", systemImage: "rosette")
                        .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(usesLightBackground ? KoalaTheme.ink : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(secondaryButtonBackground, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("achievement.open-challenges")
            }

            Button(action: onClose) {
                Text("Continue")
                    .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("achievement.continue")
        }
    }

    private var secondaryButtonBackground: Color {
        usesLightBackground ? .white.opacity(0.92) : .white.opacity(0.18)
    }
}

private struct UnlockAchievementMedallion: View {
    let achievement: Achievement
    let spin: Double
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.14))
                .frame(width: size, height: size)
                .scaleEffect(1.06)

            Circle()
                .stroke(.white.opacity(0.22), lineWidth: 3)
                .frame(width: size * 0.94, height: size * 0.94)

            Image(achievement.assetName)
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.92, height: size * 0.92)
                .shadow(color: achievement.tint.opacity(0.28), radius: 14, y: 9)

            Image(systemName: "checkmark.seal.fill")
                .font(KoalaTypography.system(size: size * 0.20, weight: .heavy))
                .foregroundStyle(KoalaTheme.goodGreen)
                .background(Circle().fill(.white).padding(4))
                .offset(x: size * 0.31, y: size * 0.29)
        }
        .rotation3DEffect(.degrees(spin * 360), axis: (x: 0, y: 1, z: 0))
    }
}

private struct InteractiveStreakTrail: View {
    let achievement: Achievement
    let lightBackground: Bool
    @State private var activeStep = 0

    private var target: Int { min(max(achievement.targetValue, 1), 10) }

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let spacing: CGFloat = 7
                let availableWidth = max(geo.size.width - CGFloat(target - 1) * spacing, 1)
                let itemWidth = max(availableWidth / CGFloat(target), 34)

                HStack(spacing: spacing) {
                    ForEach(1...target, id: \.self) { step in
                        streakNode(step, width: itemWidth)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            updateStep(at: value.location.x, width: geo.size.width)
                        }
                )
            }
            .frame(height: 78)

            HStack(spacing: 10) {
                Image(systemName: achievement.kind == .habitStreak ? "checklist" : "moon.fill")
                    .font(KoalaTypography.system(size: 17, weight: .heavy))
                    .foregroundStyle(achievement.tint)
                Text("\(activeStep) / \(achievement.targetValue)")
                    .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(lightBackground ? KoalaTheme.ink : .white)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(trailChipBackground, in: Capsule())
        }
        .padding(.horizontal, 2)
        .onAppear {
            activeStep = min(achievement.clampedCurrentValue, target)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(achievement.title), \(achievement.valueLabel)")
    }

    private var trailChipBackground: Color {
        lightBackground ? .white.opacity(0.90) : .white.opacity(0.18)
    }

    private func streakNode(_ step: Int, width: CGFloat) -> some View {
        let lit = step <= activeStep
        let isCurrent = step == activeStep

        return VStack(spacing: 7) {
            Text(dayLabel(for: step))
                .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(lightBackground ? KoalaTheme.inkSub : .white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(lit ? achievement.tint : emptyNodeFill)
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(lit ? .white.opacity(0.24) : emptyNodeStroke, lineWidth: 1)
                    }
                    .shadow(color: lit ? achievement.tint.opacity(lightBackground ? 0.30 : 0.42) : .clear, radius: 10, y: 6)

                Image(systemName: lit ? "checkmark" : "circle.fill")
                    .font(KoalaTypography.system(size: lit ? 15 : 8, weight: .heavy))
                    .foregroundStyle(lit ? .white : emptyNodeIcon)
            }
            .frame(width: width, height: isCurrent ? 48 : 44)
        }
        .frame(width: width, height: 78, alignment: .bottom)
        .animation(.spring(response: 0.25, dampingFraction: 0.68), value: activeStep)
    }

    private var emptyNodeFill: Color {
        lightBackground ? .white.opacity(0.88) : .white.opacity(0.18)
    }

    private var emptyNodeStroke: Color {
        lightBackground ? Color(hex: 0xdce5d8) : .white.opacity(0.18)
    }

    private var emptyNodeIcon: Color {
        lightBackground ? KoalaTheme.inkMuted.opacity(0.56) : .white.opacity(0.46)
    }

    private func dayLabel(for step: Int) -> String {
        guard target == 7 else { return "D\(step)" }
        return ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][step - 1]
    }

    private func updateStep(at x: CGFloat, width: CGFloat) {
        let clampedX = min(max(x, 0), max(width, 1))
        let next = min(max(Int((clampedX / max(width, 1)) * CGFloat(target)) + 1, 1), target)
        guard next != activeStep else { return }
        activeStep = next
        Haptics.impact(.light)
    }
}

private struct InteractiveChallengeBadge: View {
    let achievement: Achievement
    @State private var dragOffset: CGFloat = 0
    @State private var spin = 0.0

    var body: some View {
        VStack(spacing: 10) {
            Button {
                Haptics.impact(.light)
                withAnimation(.spring(response: 0.45, dampingFraction: 0.58)) {
                    spin += 1
                }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(.white.opacity(0.15))
                    HStack(spacing: 14) {
                        Image(achievement.assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 54, height: 54)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Completed")
                                .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white.opacity(0.60))
                                .textCase(.uppercase)
                            Text(achievement.detail)
                                .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white.opacity(0.72))
                                .lineLimit(2)
                                .minimumScaleFactor(0.78)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "sparkles")
                            .font(KoalaTypography.system(size: 19, weight: .heavy))
                            .foregroundStyle(.white.opacity(0.84))
                    }
                    .padding(18)
                }
                .frame(maxWidth: .infinity)
                .rotation3DEffect(.degrees(Double(dragOffset / 10) + spin * 180), axis: (x: 0, y: 1, z: 0))
                .offset(x: dragOffset)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragOffset = min(max(value.translation.width, -38), 38)
                        }
                        .onEnded { _ in
                            Haptics.impact(.light)
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.66)) {
                                dragOffset = 0
                                spin += 1
                            }
                        }
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(achievement.title), \(achievement.valueLabel)")
    }
}

private struct UnlockSparkField: View {
    let tint: Color
    let lightBackground: Bool
    let active: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(Self.sparks) { spark in
                    Image(systemName: spark.symbol)
                        .font(KoalaTypography.system(size: spark.size, weight: .heavy))
                        .foregroundStyle(sparkColor(for: spark))
                        .position(x: geo.size.width * spark.x, y: geo.size.height * spark.y)
                        .offset(y: active ? spark.rise : 20)
                        .opacity(active ? spark.opacity : 0)
                        .animation(
                            .easeOut(duration: 0.9)
                            .delay(spark.delay),
                            value: active
                        )
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sparkColor(for spark: UnlockSpark) -> Color {
        if spark.usesTint {
            return tint.opacity(lightBackground ? 0.52 : 0.76)
        }

        return lightBackground ? KoalaTheme.ink.opacity(0.14) : .white.opacity(0.72)
    }

    private static let sparks: [UnlockSpark] = [
        .init(x: 0.12, y: 0.18, size: 15, delay: 0.03, rise: -24, opacity: 0.72, symbol: "sparkle", usesTint: false),
        .init(x: 0.84, y: 0.16, size: 20, delay: 0.10, rise: -34, opacity: 0.62, symbol: "star.fill", usesTint: true),
        .init(x: 0.18, y: 0.40, size: 12, delay: 0.16, rise: -22, opacity: 0.58, symbol: "sparkle", usesTint: true),
        .init(x: 0.78, y: 0.44, size: 13, delay: 0.22, rise: -26, opacity: 0.66, symbol: "sparkle", usesTint: false),
        .init(x: 0.16, y: 0.66, size: 15, delay: 0.28, rise: -30, opacity: 0.52, symbol: "star.fill", usesTint: true),
        .init(x: 0.86, y: 0.66, size: 12, delay: 0.34, rise: -24, opacity: 0.56, symbol: "sparkle", usesTint: false),
        .init(x: 0.50, y: 0.10, size: 13, delay: 0.40, rise: -20, opacity: 0.50, symbol: "sparkle", usesTint: true),
        .init(x: 0.92, y: 0.62, size: 11, delay: 0.46, rise: -28, opacity: 0.48, symbol: "star.fill", usesTint: false)
    ]
}

private struct UnlockSpark: Identifiable {
    let id = UUID()
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let delay: Double
    let rise: CGFloat
    let opacity: Double
    let symbol: String
    let usesTint: Bool
}

#if DEBUG
#Preview("Achievement Unlock") {
    AchievementUnlockView(
        achievement: Achievement(
            id: "preview-streak",
            title: "Week streak",
            detail: "Track 7 nights in a row",
            symbol: "flame.fill",
            assetName: "Achievement-week-streak",
            tint: KoalaTheme.coral,
            progress: 1,
            valueLabel: "Unlocked",
            kind: .sleepStreak,
            currentValue: 7,
            targetValue: 7
        ),
        onClose: {},
        onOpenChallenges: {}
    )
}
#endif
