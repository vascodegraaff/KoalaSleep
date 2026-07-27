import SwiftUI

/// Establishes the problem before Koala explains the loop. The changing alarm
/// time and compressed morning timeline make the cost of repeated snoozes visible
/// without relying on a static quote card.
struct OnboardingMorningPainAnimation: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var snoozeCount = 0

    private let times = ["7:00", "7:09", "7:18"]

    var body: some View {
        NarrativeChapterCard(accent: KoalaTheme.coral) {
            VStack(spacing: 20) {
                HStack(alignment: .center, spacing: 18) {
                    ZStack {
                        Circle()
                            .fill(KoalaTheme.coral.opacity(0.13))
                            .frame(width: 104, height: 104)

                        Image(systemName: "alarm.waves.left.and.right.fill")
                            .font(KoalaTypography.system(size: 45, weight: .black))
                            .foregroundStyle(KoalaTheme.coral)
                            .rotationEffect(
                                .degrees(reduceMotion ? 0 : (snoozeCount.isMultiple(of: 2) ? -5 : 5))
                            )
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(times[snoozeCount])
                            .font(KoalaTypography.system(size: 42, weight: .black, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                            .monospacedDigit()
                            .contentTransition(.numericText())

                        Text(snoozeCount == 0 ? "Alarm" : "Snoozed again")
                            .font(KoalaTypography.style(.subheadline, weight: .heavy))
                            .foregroundStyle(snoozeCount == 0 ? KoalaTheme.inkSub : KoalaTheme.coral)
                            .contentTransition(.opacity)
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    painBeat(
                        title: "Wake",
                        symbol: "bell.fill",
                        tint: KoalaTheme.coral,
                        isActive: true
                    )
                    connector
                    painBeat(
                        title: "Snooze",
                        symbol: "repeat",
                        tint: KoalaTheme.amber,
                        isActive: snoozeCount > 0
                    )
                    connector
                    painBeat(
                        title: "Rush",
                        symbol: "figure.run",
                        tint: KoalaTheme.iris,
                        isActive: snoozeCount > 1
                    )
                }

                Text("The morning gets shorter while the pressure gets louder.")
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("An alarm moves from 7:00 to 7:18 after repeated snoozes, leaving less time and creating a rushed morning.")
        .task(id: reduceMotion) {
            snoozeCount = reduceMotion ? 2 : 0
            guard !reduceMotion else { return }
            for count in 1...2 {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) {
                    snoozeCount = count
                }
                Haptics.impact(.light)
            }
        }
    }

    private func painBeat(
        title: String,
        symbol: String,
        tint: Color,
        isActive: Bool
    ) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .black))
                .foregroundStyle(isActive ? tint : KoalaTheme.inkMuted)
                .frame(width: 38, height: 38)
                .background(
                    (isActive ? tint : KoalaTheme.cardTrack).opacity(isActive ? 0.14 : 0.65),
                    in: Circle()
                )
            Text(title)
                .font(KoalaTypography.style(.caption2, weight: .heavy))
                .foregroundStyle(isActive ? KoalaTheme.ink : KoalaTheme.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .opacity(isActive ? 1 : 0.42)
    }

    private var connector: some View {
        Image(systemName: "chevron.right")
            .font(KoalaTypography.style(.caption2, weight: .black))
            .foregroundStyle(KoalaTheme.inkMuted)
    }
}

/// Opening chapter visual: a compassionate, editorial illustration of the familiar
/// snooze-and-rush loop. It represents a common experience, never user data.
struct OnboardingCurrentMorningLoopChapter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed = false

    var body: some View {
        NarrativeChapterCard(accent: KoalaTheme.coral) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle()
                        .fill(KoalaTheme.coral.opacity(0.14))
                        .frame(width: 112, height: 112)

                    Image(systemName: "alarm.waves.left.and.right.fill")
                        .font(KoalaTypography.system(size: 47, weight: .bold))
                        .foregroundStyle(KoalaTheme.coral)
                        .rotationEffect(.degrees(isRevealed && !reduceMotion ? -4 : 0))
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 9) {
                    Text("The morning loop")
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Alarm. Snooze. Rush. Promise tomorrow will be different.")
                        .font(KoalaTypography.style(.subheadline, weight: .medium))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 0) {
                NarrativeLoopNode(symbol: "bed.double.fill", label: "Tired", tint: KoalaTheme.lavender)
                NarrativeLoopConnector(tint: KoalaTheme.coral)
                NarrativeLoopNode(symbol: "bell.fill", label: "Snooze", tint: KoalaTheme.coral)
                NarrativeLoopConnector(tint: KoalaTheme.coral)
                NarrativeLoopNode(symbol: "figure.run", label: "Rush", tint: KoalaTheme.amber)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("The morning loop: tired, snooze, then rush. A common pattern, not a judgment.")
        .onAppear { isRevealed = true }
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.68), value: isRevealed)
    }
}

/// A calm-morning illustration built from layered vector shapes so it stays sharp
/// at every device scale.
struct OnboardingDesiredMorningChapter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sunIsUp = false

    var body: some View {
        NarrativeChapterCard(accent: KoalaTheme.amber) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xF6E7FF), Color(hex: 0xFFF4D8), Color(hex: 0xDDF6F1)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 194)

                Circle()
                    .fill(KoalaTheme.amber.opacity(0.92))
                    .frame(width: 62, height: 62)
                    .offset(x: sunIsUp ? 82 : 64, y: sunIsUp ? -94 : -68)
                    .shadow(color: KoalaTheme.amber.opacity(0.34), radius: 20)

                NarrativeHill(color: KoalaTheme.goodGreen.opacity(0.64), height: 76, offset: -22)
                NarrativeHill(color: KoalaTheme.teal.opacity(0.72), height: 62, offset: 20)

                HStack(spacing: 12) {
                    ZStack {
                        Image(systemName: "window.ceiling")
                            .foregroundStyle(KoalaTheme.sky)
                        Image(systemName: "sun.max.fill")
                            .font(KoalaTypography.style(.caption2))
                            .foregroundStyle(KoalaTheme.amber)
                            .offset(x: 8, y: -7)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("A calmer first ten minutes")
                            .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        Text("Light, water, and one clear next step")
                            .font(KoalaTypography.style(.caption, weight: .medium))
                            .foregroundStyle(KoalaTheme.inkSub)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(KoalaTheme.ink)
                .padding(14)
                .background(Color.white.opacity(0.90), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .padding(12)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("A calm sunrise scene representing a slower first ten minutes with light, water, and one clear next step.")
        .onAppear { sunIsUp = true }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: sunIsUp)
    }
}

/// Placeholder for the system-level shift from an exhausting loop to a repeatable
/// evening-and-morning rhythm. It has no claim about a user's outcome.
struct OnboardingLoopTransformationChapter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTransformed = false

    var body: some View {
        NarrativeChapterCard(accent: KoalaTheme.iris) {
            HStack(spacing: 12) {
                NarrativeTransformationColumn(
                    title: "Old loop",
                    symbol: "arrow.triangle.2.circlepath",
                    tint: KoalaTheme.coral,
                    detail: "React when the alarm rings",
                    isHighlighted: !isTransformed
                )

                Image(systemName: "arrow.right")
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .foregroundStyle(KoalaTheme.iris)
                    .scaleEffect(isTransformed ? 1.08 : 0.82)
                    .accessibilityHidden(true)

                NarrativeTransformationColumn(
                    title: "New rhythm",
                    symbol: "moon.stars.fill",
                    tint: KoalaTheme.goodGreen,
                    detail: "Make the next night easier",
                    isHighlighted: isTransformed
                )
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Move from reacting to the alarm to building a repeatable night-and-morning rhythm.")
        .onAppear { isTransformed = true }
        .animation(reduceMotion ? nil : .spring(response: 0.56, dampingFraction: 0.72), value: isTransformed)
    }
}

/// Kobi's first partner-reveal chapter. A future character asset can replace the
/// code-generated koala mark while retaining the same accessible message.
struct OnboardingKobiPartnerRevealChapter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed = false

    let name: String

    init(name: String = "Kobi") {
        self.name = name
    }

    var body: some View {
        NarrativeChapterCard(accent: KoalaTheme.iris) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(KoalaTheme.iris.opacity(0.14))
                        .frame(width: 108, height: 108)
                    NarrativeKoalaMark()
                        .scaleEffect(isRevealed ? 1 : 0.72)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Meet \(name)")
                        .font(KoalaTypography.style(.title3, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("A small sleep partner for your next doable step—not another voice telling you to be perfect.")
                        .font(KoalaTypography.style(.subheadline, weight: .medium))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Meet \(name), your sleep partner for the next doable step.")
        .onAppear { isRevealed = true }
        .animation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.62), value: isRevealed)
    }
}

private struct NarrativeChapterCard<Content: View>: View {
    let accent: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16, content: { content })
            .padding(18)
            .background(Color.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(accent.opacity(0.20), lineWidth: 1.2)
            }
            .shadow(color: accent.opacity(0.10), radius: 18, y: 9)
    }
}

private struct NarrativeLoopNode: View {
    let symbol: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.13), in: Circle())
            Text(label)
                .font(KoalaTypography.style(.caption2, weight: .bold))
                .foregroundStyle(KoalaTheme.inkSub)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct NarrativeLoopConnector: View {
    let tint: Color

    var body: some View {
        Image(systemName: "arrow.right")
            .font(KoalaTypography.style(.caption, weight: .black))
            .foregroundStyle(tint.opacity(0.72))
            .frame(width: 17)
            .accessibilityHidden(true)
    }
}

private struct NarrativeHill: View {
    let color: Color
    let height: CGFloat
    let offset: CGFloat

    var body: some View {
        Capsule()
            .fill(color)
            .frame(width: 300, height: height)
            .offset(x: offset, y: height / 2)
            .accessibilityHidden(true)
    }
}

private struct NarrativeTransformationColumn: View {
    let title: String
    let symbol: String
    let tint: Color
    let detail: String
    let isHighlighted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.title3, weight: .bold))
                .foregroundStyle(tint)
            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
            Text(detail)
                .font(KoalaTypography.style(.caption, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .background(isHighlighted ? tint.opacity(0.14) : KoalaTheme.cardTrack.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isHighlighted ? tint.opacity(0.38) : Color.clear, lineWidth: 1)
        }
    }
}

private struct NarrativeKoalaMark: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0xAFA8B5)).frame(width: 64, height: 64)
            Circle().fill(Color(hex: 0x8C8494)).frame(width: 28, height: 28).offset(x: -25, y: -26)
            Circle().fill(Color(hex: 0x8C8494)).frame(width: 28, height: 28).offset(x: 25, y: -26)
            Circle().fill(Color(hex: 0xF6EFF4)).frame(width: 38, height: 30).offset(y: 17)
            Circle().fill(Color(hex: 0x3A3740)).frame(width: 8, height: 8).offset(x: -13, y: -3)
            Circle().fill(Color(hex: 0x3A3740)).frame(width: 8, height: 8).offset(x: 13, y: -3)
            Circle().fill(Color(hex: 0x4B4750)).frame(width: 14, height: 17).offset(y: 9)
        }
        .frame(width: 90, height: 90)
    }
}

#Preview("Narrative chapters") {
    ScrollView {
        VStack(spacing: 18) {
            OnboardingCurrentMorningLoopChapter()
            OnboardingDesiredMorningChapter()
            OnboardingLoopTransformationChapter()
            OnboardingKobiPartnerRevealChapter()
        }
        .padding()
    }
    .background(KoalaTheme.gamifiedCanvas)
}
