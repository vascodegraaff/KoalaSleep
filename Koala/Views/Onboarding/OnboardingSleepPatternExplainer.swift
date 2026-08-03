import SwiftUI

/// A deliberately non-clinical bedtime-rhythm visual. It compares an inconsistent
/// week with a regular sleep window; the values are examples, never a representation
/// of the user's data or a medical measurement.
struct OnboardingSleepPatternExplainer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedDotCount = 0

    private let inconsistentExamples: [NightExample] = [
        NightExample(day: "M", minuteOffset: -29, status: .moderateMiss),
        NightExample(day: "T", minuteOffset: 18, status: .nearMiss),
        NightExample(day: "W", minuteOffset: -7, status: .inWindow),
        NightExample(day: "T", minuteOffset: 31, status: .farMiss),
        NightExample(day: "F", minuteOffset: -22, status: .moderateMiss),
        NightExample(day: "S", minuteOffset: 8, status: .inWindow),
        NightExample(day: "S", minuteOffset: -31, status: .farMiss)
    ]

    private let consistentExamples: [NightExample] = [
        NightExample(day: "M", minuteOffset: -2, status: .inWindow),
        NightExample(day: "T", minuteOffset: 2, status: .inWindow),
        NightExample(day: "W", minuteOffset: -1, status: .inWindow),
        NightExample(day: "T", minuteOffset: 3, status: .inWindow),
        NightExample(day: "F", minuteOffset: 0, status: .inWindow),
        NightExample(day: "S", minuteOffset: -2, status: .inWindow),
        NightExample(day: "S", minuteOffset: 1, status: .inWindow)
    ]

    var body: some View {
        VStack(spacing: 12) {
            routineSection(
                title: "BEFORE KOALA SLEEP",
                status: "INCONSISTENT",
                examples: inconsistentExamples,
                tint: SleepWindowPalette.neutral,
                isConsistent: false,
                revealOffset: 0
            )

            routineSection(
                title: "AFTER KOALA SLEEP",
                status: "REGULAR",
                examples: consistentExamples,
                tint: OnboardingTheme.success,
                isConsistent: true,
                revealOffset: inconsistentExamples.count
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sleep window comparison. Before Koala Sleep, bedtimes vary and red, orange, and yellow markers show nights outside the regular time. After Koala Sleep, seven nights stay inside a consistent 23:30 window. Example only, not user data or a medical measurement.")
        .task(id: reduceMotion) {
            await revealNights()
        }
    }

    private func routineSection(
        title: String,
        status: String,
        examples: [NightExample],
        tint: Color,
        isConsistent: Bool,
        revealOffset: Int
    ) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(title)
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(isConsistent ? OnboardingTheme.success : KoalaTheme.ink)

                Spacer()

                Text(status)
                    .font(KoalaTypography.style(.caption2, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(isConsistent ? OnboardingTheme.success : KoalaTheme.inkSub)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        (isConsistent ? OnboardingTheme.success : KoalaTheme.inkMuted).opacity(0.10),
                        in: Capsule()
                    )
            }

            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height
                let horizontalInset: CGFloat = 14
                let targetY = height * 0.46
                let step = (width - horizontalInset * 2) / CGFloat(max(examples.count - 1, 1))
                let visibleCount = max(0, min(revealedDotCount - revealOffset, examples.count))

                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    isConsistent
                                        ? OnboardingTheme.success.opacity(0.08)
                                        : Color.white.opacity(0.84),
                                    isConsistent
                                        ? OnboardingTheme.guide.opacity(0.08)
                                        : KoalaTheme.cardTrack.opacity(0.66)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    Rectangle()
                        .fill(tint.opacity(isConsistent ? 0.13 : 0.09))
                        .frame(height: 26)
                        .position(x: width / 2, y: targetY)

                    Path { path in
                        path.move(to: CGPoint(x: 10, y: targetY))
                        path.addLine(to: CGPoint(x: width - 10, y: targetY))
                    }
                    .stroke(
                        tint.opacity(0.42),
                        style: StrokeStyle(lineWidth: 2, dash: [5, 6])
                    )

                    Path { path in
                        guard visibleCount > 0 else { return }
                        for index in 0..<visibleCount {
                            let point = chartPoint(
                                examples: examples,
                                index: index,
                                step: step,
                                inset: horizontalInset,
                                targetY: targetY
                            )
                            if index == 0 {
                                path.move(to: point)
                            } else {
                                path.addLine(to: point)
                            }
                        }
                    }
                    .stroke(
                        isConsistent ? tint.opacity(0.78) : KoalaTheme.inkSub.opacity(0.30),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                    )

                    ForEach(Array(examples.enumerated()), id: \.offset) { index, example in
                        let isVisible = visibleCount > index
                        let markerColor = example.status.color(inWindow: tint)

                        SleepRoutineDot(color: markerColor, isVisible: isVisible)
                            .position(
                                chartPoint(
                                    examples: examples,
                                    index: index,
                                    step: step,
                                    inset: horizontalInset,
                                    targetY: targetY
                                )
                            )
                    }
                }
            }
            .frame(height: 78)

            HStack {
                ForEach(Array(examples.enumerated()), id: \.offset) { _, example in
                    Text(example.day)
                        .font(KoalaTypography.style(.caption2, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(14)
        .background(Color.white.opacity(0.90), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.96), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.055), radius: 13, y: 7)
    }

    private func chartPoint(
        examples: [NightExample],
        index: Int,
        step: CGFloat,
        inset: CGFloat,
        targetY: CGFloat
    ) -> CGPoint {
        CGPoint(
            x: inset + CGFloat(index) * step,
            y: targetY + CGFloat(examples[index].minuteOffset) * 0.9
        )
    }

    @MainActor
    private func revealNights() async {
        let totalDotCount = inconsistentExamples.count + consistentExamples.count

        if reduceMotion {
            revealedDotCount = totalDotCount
            return
        }

        revealedDotCount = 0
        for count in 1...totalDotCount {
            let delay: Duration
            if count == 1 {
                delay = .milliseconds(160)
            } else if count == inconsistentExamples.count + 1 {
                delay = .milliseconds(210)
            } else {
                delay = .milliseconds(85)
            }
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.34, dampingFraction: 0.66)) {
                revealedDotCount = count
            }
        }
    }
}

private struct NightExample {
    let day: String
    let minuteOffset: Int
    let status: SleepWindowStatus
}

private struct SleepRoutineDot: View {
    let color: Color
    let isVisible: Bool

    var body: some View {
        Circle()
            .fill(isVisible ? color : Color.clear)
            .frame(width: 14, height: 14)
            .overlay {
                Circle()
                    .stroke(Color.white, lineWidth: 2.5)
            }
            .shadow(color: color.opacity(isVisible ? 0.24 : 0), radius: 4, y: 2)
            .scaleEffect(isVisible ? 1 : 0.25)
            .opacity(isVisible ? 1 : 0)
    }
}

private enum SleepWindowStatus {
    case inWindow
    case nearMiss
    case moderateMiss
    case farMiss

    func color(inWindow: Color) -> Color {
        switch self {
        case .inWindow:
            inWindow
        case .nearMiss:
            SleepWindowPalette.nearMiss
        case .moderateMiss:
            SleepWindowPalette.moderateMiss
        case .farMiss:
            SleepWindowPalette.farMiss
        }
    }
}

private enum SleepWindowPalette {
    static let neutral = KoalaTheme.inkSub
    static let nearMiss = KoalaTheme.sky
    static let moderateMiss = KoalaTheme.lavender
    static let farMiss = KoalaTheme.plum
}

#Preview {
    OnboardingSleepPatternExplainer()
        .padding()
        .background(KoalaTheme.gamifiedCanvas)
}
