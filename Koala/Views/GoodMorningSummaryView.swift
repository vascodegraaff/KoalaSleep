import SwiftUI

/// Display-only values for the Good Morning summary.
///
/// The integration layer owns sleep persistence, completion state, and XP awards.
/// In particular, `earnedXP` must be the exact award returned by the progression
/// flow rather than an estimate derived from the sleep score.
struct GoodMorningSummary: Equatable {
    struct Reaction: Equatable {
        let title: String
        let message: String
    }

    let mascotName: String
    let reaction: Reaction
    let sleepScore: Int?
    let sleepDuration: TimeInterval?
    let bedtime: Date?
    let wakeTime: Date?
    let earnedXP: Int
    let sessionOutcome: SleepSessionOutcome?
}

/// A small, typed scale that can be bridged to the existing 1–5 morning check-in.
enum MorningFeeling: Int, CaseIterable, Identifiable {
    case exhausted = 1
    case tired
    case okay
    case refreshed
    case energized

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .exhausted: "Exhausted"
        case .tired: "Tired"
        case .okay: "Okay"
        case .refreshed: "Refreshed"
        case .energized: "Energized"
        }
    }

    var emoji: String {
        switch self {
        case .exhausted: "😴"
        case .tired: "🥱"
        case .okay: "🙂"
        case .refreshed: "😊"
        case .energized: "⚡️"
        }
    }

    var accessibilityLabel: String {
        "\(title), \(rawValue) out of 5"
    }
}

/// Reusable, persistence-free presentation for the completed sleep experience.
///
/// The host passes the exact XP award, owns the morning-feeling binding, and
/// decides what the primary action does.
struct GoodMorningSummaryView: View {
    let summary: GoodMorningSummary
    @Binding var morningFeeling: MorningFeeling?
    let primaryActionTitle: String
    let onPrimaryAction: () -> Void

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .largeTitle) private var mascotSize = 150.0
    @ScaledMetric(relativeTo: .title) private var scoreRingSize = 116.0

    private let feelingColumns = [
        GridItem(.adaptive(minimum: 76, maximum: 128), spacing: 10)
    ]

    init(
        summary: GoodMorningSummary,
        morningFeeling: Binding<MorningFeeling?>,
        primaryActionTitle: String = "See sleep insights",
        onPrimaryAction: @escaping () -> Void
    ) {
        self.summary = summary
        _morningFeeling = morningFeeling
        self.primaryActionTitle = primaryActionTitle
        self.onPrimaryAction = onPrimaryAction
    }

    var body: some View {
        ZStack {
            SleepTrackingBackground(.morning)

            ScrollView {
                LazyVStack(spacing: 18) {
                    reactionHero
                    overviewCard
                    if let outcome = summary.sessionOutcome,
                       outcome != .usableRecording {
                        SleepSessionOutcomeNotice(outcome: outcome)
                    }
                    sleepWindowCard
                    feelingCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 22)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actionBar
        }
        .preferredColorScheme(.light)
        .accessibilityIdentifier("good-morning.summary")
    }

    private var reactionHero: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                KoalaTheme.cardSurface.opacity(0.96),
                                KoalaTheme.starGlow.opacity(0.42),
                                .clear
                            ],
                            center: .center,
                            startRadius: 1,
                            endRadius: mascotSize * 0.66
                        )
                    )
                    .frame(width: mascotSize * 1.22, height: mascotSize * 1.22)
                    .accessibilityHidden(true)

                Image("KoalaCharacterSitting")
                    .resizable()
                    .scaledToFit()
                    .frame(width: mascotSize, height: mascotSize)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)

            Text("Good morning!")
                .font(KoalaTypography.style(.largeTitle, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)

            Text(summary.reaction.title)
                .font(KoalaTypography.style(.title3, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(summary.reaction.message)
                .font(KoalaTypography.style(.body, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Good morning. \(summary.mascotName) is here. "
                + "\(summary.reaction.title). \(summary.reaction.message)"
        )
    }

    private var overviewCard: some View {
        MorningSummaryCard {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) {
                    scoreView
                    overviewCopy
                }

                VStack(spacing: 20) {
                    scoreView
                    overviewCopy
                }
            }
        }
    }

    private var scoreView: some View {
        ZStack {
            Circle()
                .stroke(KoalaTheme.cardTrack, lineWidth: 11)

            if let sleepScore = summary.sleepScore {
                Circle()
                    .trim(from: 0, to: scoreProgress(sleepScore))
                    .stroke(
                        scoreTint(sleepScore),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }

            VStack(spacing: 1) {
                Text(scoreLabel)
                    .font(KoalaTypography.style(.title, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                    .contentTransition(.numericText())
                Text("SCORE")
                    .font(KoalaTypography.style(.caption2, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }
        }
        .frame(width: scoreRingSize, height: scoreRingSize)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sleep score")
        .accessibilityValue(
            summary.sleepScore.map { "\($0) out of 100" } ?? "Not available"
        )
        .accessibilityIdentifier("good-morning.score")
    }

    private var overviewCopy: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Last night")
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .textCase(.uppercase)
                Text(durationLabel)
                    .font(KoalaTypography.style(.title2, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("good-morning.duration")
                Text("Time asleep")
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Label {
                Text("+\(summary.earnedXP) XP earned")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "sparkles")
            }
            .font(KoalaTypography.style(.headline, weight: .heavy))
            .foregroundStyle(KoalaTheme.iris)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(KoalaTheme.iris.opacity(0.12), in: Capsule())
            .accessibilityLabel("\(summary.earnedXP) experience points earned")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sleepWindowCard: some View {
        MorningSummaryCard {
            VStack(alignment: .leading, spacing: 16) {
                Label("Your sleep window", systemImage: "moon.stars.fill")
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        sleepWindowMetric(
                            title: "Bedtime",
                            value: timeLabel(summary.bedtime),
                            symbol: "moon.fill"
                        )
                        sleepWindowMetric(
                            title: "Wake time",
                            value: timeLabel(summary.wakeTime),
                            symbol: "sun.max.fill"
                        )
                    }

                    VStack(spacing: 12) {
                        sleepWindowMetric(
                            title: "Bedtime",
                            value: timeLabel(summary.bedtime),
                            symbol: "moon.fill"
                        )
                        sleepWindowMetric(
                            title: "Wake time",
                            value: timeLabel(summary.wakeTime),
                            symbol: "sun.max.fill"
                        )
                    }
                }
            }
        }
    }

    private var feelingCard: some View {
        MorningSummaryCard {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("How do you feel this morning?")
                        .font(KoalaTypography.style(.headline, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Choose the answer that feels closest.")
                        .font(KoalaTypography.style(.subheadline))
                        .foregroundStyle(KoalaTheme.inkSub)
                }

                LazyVGrid(columns: feelingColumns, spacing: 10) {
                    ForEach(MorningFeeling.allCases) { feeling in
                        feelingButton(feeling)
                    }
                }
            }
        }
    }

    private var actionBar: some View {
        VStack(spacing: 0) {
            Button(action: onPrimaryAction) {
                HStack(spacing: 8) {
                    Text(primaryActionTitle)
                    Image(systemName: "arrow.right")
                        .accessibilityHidden(true)
                }
                .font(KoalaTypography.style(.headline, weight: .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(KoalaTheme.iris, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Continues from the morning summary.")
            .accessibilityIdentifier("good-morning.primary-action")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }

    private func sleepWindowMetric(
        title: String,
        value: String,
        symbol: String
    ) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 38, height: 38)
                .background(KoalaTheme.iris.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                Text(value)
                    .font(KoalaTypography.style(.headline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KoalaTheme.cardTrack.opacity(0.72))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private func feelingButton(_ feeling: MorningFeeling) -> some View {
        let isSelected = morningFeeling == feeling

        return Button {
            morningFeeling = feeling
            Haptics.impact(.light)
        } label: {
            VStack(spacing: 7) {
                Text(feeling.emoji)
                    .font(KoalaTypography.style(.title))
                    .accessibilityHidden(true)
                Text(feeling.title)
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isSelected ? .white : KoalaTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 74)
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .background(
                isSelected ? KoalaTheme.iris : KoalaTheme.cardTrack,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isSelected ? KoalaTheme.iris : KoalaTheme.inkMuted.opacity(0.22),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(feeling.accessibilityLabel)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint("Sets how you feel this morning.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("good-morning.feeling.\(feeling.title.lowercased())")
    }

    private var scoreLabel: String {
        summary.sleepScore.map(String.init) ?? "–"
    }

    private var durationLabel: String {
        guard let sleepDuration = summary.sleepDuration else {
            return "Not recorded"
        }

        let totalMinutes = max(0, Int(sleepDuration / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours == 0 {
            return "\(minutes) min"
        }
        if minutes == 0 {
            return "\(hours) hr"
        }
        return "\(hours) hr \(minutes) min"
    }

    private func timeLabel(_ date: Date?) -> String {
        guard let date else { return "Not recorded" }
        return date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened)
                .locale(locale)
        )
    }

    private func scoreProgress(_ score: Int) -> CGFloat {
        CGFloat(min(max(score, 0), 100)) / 100
    }

    private func scoreTint(_ score: Int) -> Color {
        switch score {
        case 85...:
            KoalaTheme.goodGreen
        case 70..<85:
            KoalaTheme.teal
        case 55..<70:
            KoalaTheme.amber
        default:
            KoalaTheme.coral
        }
    }
}

private struct MorningSummaryCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(KoalaTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: KoalaTheme.ink.opacity(0.10), radius: 16, y: 8)
    }
}

private struct GoodMorningSummaryPreview: View {
    let summary: GoodMorningSummary
    let actionTitle: String
    @State private var feeling: MorningFeeling?

    init(
        summary: GoodMorningSummary,
        feeling: MorningFeeling?,
        actionTitle: String = "See sleep insights"
    ) {
        self.summary = summary
        self.actionTitle = actionTitle
        _feeling = State(initialValue: feeling)
    }

    var body: some View {
        GoodMorningSummaryView(
            summary: summary,
            morningFeeling: $feeling,
            primaryActionTitle: actionTitle,
            onPrimaryAction: {}
        )
    }
}

private extension GoodMorningSummary {
    static let previewBedtime = Date(timeIntervalSince1970: 1_767_308_400)
    static let previewWakeTime = Date(timeIntervalSince1970: 1_767_336_300)

    static let highScorePreview = GoodMorningSummary(
        mascotName: "Koa",
        reaction: Reaction(
            title: "You gave yourself a strong start.",
            message: "A steady night and a consistent wake time are worth celebrating."
        ),
        sleepScore: 91,
        sleepDuration: 7 * 60 * 60 + 45 * 60,
        bedtime: previewBedtime,
        wakeTime: previewWakeTime,
        earnedXP: 35,
        sessionOutcome: .usableRecording
    )

    static let lowScorePreview = GoodMorningSummary(
        mascotName: "Koa",
        reaction: Reaction(
            title: "Let’s take today gently.",
            message: "One rough night does not undo your progress. A calmer evening can help."
        ),
        sleepScore: 48,
        sleepDuration: 5 * 60 * 60 + 12 * 60,
        bedtime: previewBedtime,
        wakeTime: previewWakeTime,
        earnedXP: 20,
        sessionOutcome: .manuallyEnded
    )

    static let incompletePreview = GoodMorningSummary(
        mascotName: "Koa",
        reaction: Reaction(
            title: "Your morning is still ready.",
            message: "Koala could not capture the full sleep window, but you can keep moving forward."
        ),
        sleepScore: nil,
        sleepDuration: nil,
        bedtime: previewBedtime,
        wakeTime: nil,
        earnedXP: 10,
        sessionOutcome: .incompleteData
    )
}

#Preview("High score") {
    GoodMorningSummaryPreview(
        summary: .highScorePreview,
        feeling: .refreshed
    )
}

#Preview("Low score") {
    GoodMorningSummaryPreview(
        summary: .lowScorePreview,
        feeling: .tired
    )
}

#Preview("Incomplete summary · Accessibility") {
    GoodMorningSummaryPreview(
        summary: .incompletePreview,
        feeling: nil,
        actionTitle: "Return home"
    )
    .environment(\.dynamicTypeSize, .accessibility3)
}
