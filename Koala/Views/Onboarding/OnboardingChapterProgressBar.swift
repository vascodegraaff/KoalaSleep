import SwiftUI

/// A compact, chapter-aware onboarding progress indicator. Hosts provide a
/// one-based chapter position and a zero-to-one within-chapter progress value.
struct OnboardingChapterProgressBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let chapterTitle: String
    let currentChapter: Int
    let chapterCount: Int
    let withinChapterProgress: Double

    init(
        chapterTitle: String,
        currentChapter: Int,
        chapterCount: Int,
        withinChapterProgress: Double
    ) {
        self.chapterTitle = chapterTitle
        self.currentChapter = currentChapter
        self.chapterCount = chapterCount
        self.withinChapterProgress = withinChapterProgress
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<normalizedChapterCount, id: \.self) { index in
                GeometryReader { proxy in
                    Capsule()
                        .fill(Color.white.opacity(0.62))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [KoalaTheme.iris, KoalaTheme.teal],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: proxy.size.width * segmentProgress(at: index))
                        }
                }
            }
        }
        .frame(height: 7)
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.84), value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityValue("\(percentage)%")
    }

    private var normalizedChapterCount: Int {
        max(chapterCount, 1)
    }

    private var normalizedChapter: Int {
        min(max(currentChapter, 1), normalizedChapterCount)
    }

    private var normalizedWithinChapterProgress: Double {
        min(max(withinChapterProgress, 0), 1)
    }

    private var progress: CGFloat {
        let completedChapters = Double(normalizedChapter - 1)
        return CGFloat((completedChapters + normalizedWithinChapterProgress) / Double(normalizedChapterCount))
    }

    private var percentage: Int {
        Int((Double(progress) * 100).rounded())
    }

    private func segmentProgress(at index: Int) -> CGFloat {
        let currentIndex = normalizedChapter - 1
        if index < currentIndex {
            return 1
        }
        if index == currentIndex {
            return CGFloat(normalizedWithinChapterProgress)
        }
        return 0
    }

    private var accessibilityDescription: String {
        let name = chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let readableTitle = name.isEmpty ? "Onboarding" : name
        return "\(readableTitle), chapter \(normalizedChapter) of \(normalizedChapterCount)"
    }
}

#Preview("Chapter progress") {
    VStack(spacing: 20) {
        OnboardingChapterProgressBar(
            chapterTitle: "Build your reset",
            currentChapter: 2,
            chapterCount: 4,
            withinChapterProgress: 0.45
        )
        OnboardingChapterProgressBar(
            chapterTitle: "",
            currentChapter: 9,
            chapterCount: 4,
            withinChapterProgress: 2
        )
    }
    .padding()
    .background(KoalaTheme.gamifiedCanvas)
}
