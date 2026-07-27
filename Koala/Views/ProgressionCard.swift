import SwiftUI

/// A compact XP summary intended for high-priority surfaces such as the Home hero.
///
/// The caller supplies a value snapshot so the view stays reusable and previews do
/// not depend on persisted progression state.
struct CompactProgressionStatus: View {
    let progress: XPLevelProgress

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var levelXPGoal: Int {
        max(1, progress.nextLevelXP - progress.levelStartXP)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityLayout
            } else {
                compactLayout
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            KoalaTheme.cardSurface,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(KoalaTheme.iris.opacity(0.18), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Level \(progress.level) progress")
        .accessibilityValue(
            "\(progress.xpIntoLevel) of \(levelXPGoal) XP in this level, "
                + "\(progress.totalXP) XP total, "
                + "\(progress.xpNeededForNextLevel) XP to level \(progress.level + 1)"
        )
    }

    private var compactLayout: some View {
        HStack(alignment: .center, spacing: 12) {
            levelBadge

            VStack(alignment: .leading, spacing: 6) {
                titleRow
                levelProgressBar

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(progress.xpIntoLevel) / \(levelXPGoal) XP")
                    Spacer(minLength: 8)
                    Text("\(progress.xpNeededForNextLevel) XP to Level \(progress.level + 1)")
                }
                .font(KoalaTypography.style(.caption, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
            }
        }
    }

    private var accessibilityLayout: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                levelBadge

                VStack(alignment: .leading, spacing: 2) {
                    Text("Level \(progress.level)")
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("\(progress.totalXP) XP total")
                        .font(KoalaTypography.style(.subheadline, weight: .bold))
                        .foregroundStyle(KoalaTheme.iris)
                }
            }

            levelProgressBar

            VStack(alignment: .leading, spacing: 2) {
                Text("\(progress.xpIntoLevel) / \(levelXPGoal) XP in this level")
                Text("\(progress.xpNeededForNextLevel) XP to Level \(progress.level + 1)")
            }
            .font(KoalaTypography.style(.caption, weight: .semibold))
            .foregroundStyle(KoalaTheme.inkSub)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var levelBadge: some View {
        ZStack {
            Circle()
                .fill(KoalaTheme.iris.opacity(0.14))
            Image(systemName: "sparkles")
                .font(KoalaTypography.style(.headline, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)
        }
        .frame(width: 42, height: 42)
        .accessibilityHidden(true)
    }

    private var titleRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Level \(progress.level)")
                .font(KoalaTypography.style(.headline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
            Spacer(minLength: 8)
            Text("\(progress.totalXP) XP total")
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)
        }
    }

    private var levelProgressBar: some View {
        ProgressView(value: progress.fraction)
            .tint(KoalaTheme.iris)
            .background(KoalaTheme.cardTrack, in: Capsule())
            .accessibilityHidden(true)
    }
}

struct ProgressionCard: View {
    @EnvironmentObject private var progression: ProgressionStore

    private var level: XPLevelProgress {
        progression.levelProgress
    }

    var body: some View {
        HomeCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KoalaTheme.iris.opacity(0.14))
                        Image(systemName: "sparkles")
                            .font(KoalaTypography.system(size: 20, weight: .heavy))
                            .foregroundStyle(KoalaTheme.iris)
                    }
                    .frame(width: 46, height: 46)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Level \(level.level)")
                            .font(KoalaTypography.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Text("\(level.totalXP) XP total")
                            .font(KoalaTypography.system(size: 14, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }

                    Spacer(minLength: 8)

                    Text("\(level.xpNeededForNextLevel) XP to go")
                        .font(KoalaTypography.system(size: 13, weight: .bold))
                        .foregroundStyle(KoalaTheme.iris)
                }

                ProgressView(value: level.fraction)
                    .tint(KoalaTheme.iris)
                    .background(KoalaTheme.cardTrack, in: Capsule())

                Text("Complete your wake quest and morning routine to level up your Koala.")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "Level \(level.level), \(level.totalXP) experience points, \(level.xpNeededForNextLevel) to the next level"
            )
        }
    }
}

#Preview("Compact progression") {
    CompactProgressionStatus(progress: XPLevelRules.progress(for: 165))
        .padding()
        .background(KoalaTheme.night)
}

#Preview("Compact progression — accessibility") {
    CompactProgressionStatus(progress: XPLevelRules.progress(for: 165))
        .padding()
        .background(KoalaTheme.night)
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Level one") {
    ProgressionCard()
        .environmentObject(ProgressionStore(defaults: UserDefaults(suiteName: "progression-preview") ?? .standard))
        .padding()
        .background(KoalaTheme.background)
}
