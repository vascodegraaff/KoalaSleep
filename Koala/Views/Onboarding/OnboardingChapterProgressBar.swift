import SwiftUI

/// A compact onboarding progress indicator made of a few meaningful sections.
/// Hosts provide a one-based section position and a zero-to-one within-section
/// progress value.
struct OnboardingSectionProgressBar: View {
    let sectionTitle: String
    let currentSection: Int
    let sectionCount: Int
    let withinSectionProgress: Double

    init(
        sectionTitle: String,
        currentSection: Int,
        sectionCount: Int,
        withinSectionProgress: Double
    ) {
        self.sectionTitle = sectionTitle
        self.currentSection = currentSection
        self.sectionCount = sectionCount
        self.withinSectionProgress = withinSectionProgress
    }

    var body: some View {
        OnboardingSectionProgressFill(
            progress: CGFloat(normalizedWithinSectionProgress)
        )
        .id(normalizedSection)
        .frame(maxWidth: .infinity)
        .frame(height: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityValue("\(percentage)%")
    }

    private var normalizedSectionCount: Int {
        max(sectionCount, 1)
    }

    private var normalizedSection: Int {
        min(max(currentSection, 1), normalizedSectionCount)
    }

    private var normalizedWithinSectionProgress: Double {
        min(max(withinSectionProgress, 0), 1)
    }

    private var percentage: Int {
        Int((normalizedWithinSectionProgress * 100).rounded())
    }

    private var accessibilityDescription: String {
        let name = sectionTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let readableTitle = name.isEmpty ? "Onboarding" : name
        return "\(readableTitle), section \(normalizedSection) of \(normalizedSectionCount)"
    }
}

private struct OnboardingSectionProgressFill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: CGFloat

    @State private var renderedProgress: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Color.white.opacity(0.62))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(OnboardingTheme.brand)
                        .frame(width: proxy.size.width * renderedProgress)
                }
                .clipShape(Capsule())
        }
        .onAppear {
            updateProgress(to: progress)
        }
        .onChange(of: progress) { _, newProgress in
            updateProgress(to: newProgress)
        }
    }

    private func updateProgress(to newProgress: CGFloat) {
        let clampedProgress = min(max(newProgress, 0), 1)
        guard !reduceMotion else {
            renderedProgress = clampedProgress
            return
        }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
            renderedProgress = clampedProgress
        }
    }
}

#Preview("Section progress") {
    VStack(spacing: 20) {
        OnboardingSectionProgressBar(
            sectionTitle: "Try the system",
            currentSection: 2,
            sectionCount: 3,
            withinSectionProgress: 0.45
        )
        OnboardingSectionProgressBar(
            sectionTitle: "",
            currentSection: 9,
            sectionCount: 3,
            withinSectionProgress: 2
        )
    }
    .padding()
    .background(OnboardingTheme.canvas)
}
