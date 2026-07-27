import SwiftUI

/// A deliberately non-clinical bedtime-rhythm visual. It shows how a cluster of
/// ordinary nights can be more useful than a single score; the values are examples,
/// never a representation of the user's data or a medical measurement.
struct OnboardingSleepPatternExplainer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealedNightCount = 0

    private let examples: [NightExample] = [
        NightExample(day: "M", minuteOffset: -18),
        NightExample(day: "T", minuteOffset: -6),
        NightExample(day: "W", minuteOffset: 13),
        NightExample(day: "T", minuteOffset: -10),
        NightExample(day: "F", minuteOffset: 7),
        NightExample(day: "S", minuteOffset: 3),
        NightExample(day: "S", minuteOffset: 0)
    ]

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                    .frame(width: 44, height: 44)
                    .background(KoalaTheme.iris.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("A rhythm starts to appear")
                        .font(KoalaTypography.style(.headline, weight: .heavy, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Seven ordinary bedtimes tell a clearer story together.")
                        .font(KoalaTypography.style(.subheadline, weight: .medium))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            rhythmChart

            HStack(spacing: 9) {
                Image(systemName: "sparkles")
                    .foregroundStyle(KoalaTheme.goodGreen)
                Text("Look for the repeatable window—not a perfect night.")
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                Spacer(minLength: 0)
            }
            .padding(13)
            .background(KoalaTheme.goodGreen.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(18)
        .background(Color.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.96), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.06), radius: 16, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example bedtime rhythm. Seven nights cluster around 11:30 PM. Look for a repeatable window rather than a perfect score. Example only, not user data or a medical measurement.")
        .task(id: reduceMotion) {
            await revealNights()
        }
    }

    private var rhythmChart: some View {
        VStack(spacing: 8) {
            HStack {
                Label("EXAMPLE WEEK", systemImage: "moon.stars.fill")
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(KoalaTheme.iris)
                Spacer()
                Text("11:30 PM window")
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height
                let horizontalInset: CGFloat = 14
                let targetY = height * 0.46
                let step = (width - horizontalInset * 2) / CGFloat(max(examples.count - 1, 1))

                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    KoalaTheme.lavender.opacity(0.10),
                                    KoalaTheme.teal.opacity(0.08)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    Rectangle()
                        .fill(KoalaTheme.iris.opacity(0.10))
                        .frame(height: 42)
                        .position(x: width / 2, y: targetY)

                    Path { path in
                        path.move(to: CGPoint(x: 10, y: targetY))
                        path.addLine(to: CGPoint(x: width - 10, y: targetY))
                    }
                    .stroke(
                        KoalaTheme.iris.opacity(0.42),
                        style: StrokeStyle(lineWidth: 2, dash: [5, 6])
                    )

                    Path { path in
                        guard revealedNightCount > 0 else { return }
                        for index in 0..<min(revealedNightCount, examples.count) {
                            let point = chartPoint(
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
                        LinearGradient(
                            colors: [KoalaTheme.lavender, KoalaTheme.iris, KoalaTheme.teal],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                    )

                    ForEach(Array(examples.enumerated()), id: \.offset) { index, _ in
                        let isVisible = revealedNightCount > index
                        Circle()
                            .fill(isVisible ? KoalaTheme.iris : Color.clear)
                            .frame(width: 15, height: 15)
                            .overlay {
                                Circle().stroke(Color.white, lineWidth: 3)
                            }
                            .shadow(color: KoalaTheme.iris.opacity(isVisible ? 0.24 : 0), radius: 5, y: 2)
                            .position(
                                chartPoint(
                                    index: index,
                                    step: step,
                                    inset: horizontalInset,
                                    targetY: targetY
                                )
                            )
                            .scaleEffect(isVisible ? 1 : 0.2)
                    }
                }
            }
            .frame(height: 142)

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
    }

    private func chartPoint(
        index: Int,
        step: CGFloat,
        inset: CGFloat,
        targetY: CGFloat
    ) -> CGPoint {
        CGPoint(
            x: inset + CGFloat(index) * step,
            y: targetY + CGFloat(examples[index].minuteOffset) * 1.35
        )
    }

    @MainActor
    private func revealNights() async {
        if reduceMotion {
            revealedNightCount = examples.count
            return
        }

        revealedNightCount = 0
        for count in 1...examples.count {
            try? await Task.sleep(for: count == 1 ? .milliseconds(160) : .milliseconds(95))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                revealedNightCount = count
            }
        }
    }
}

private struct NightExample {
    let day: String
    let minuteOffset: Int
}

#Preview {
    OnboardingSleepPatternExplainer()
        .padding()
        .background(KoalaTheme.gamifiedCanvas)
}
