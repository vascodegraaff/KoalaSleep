import SwiftUI

/// A sheet-sized view of the user's real sleep-rhythm progress.
///
/// Presentation configuration and dismissal live here so callers only need to
/// supply the latest `RhythmProgress` value from the Home screen.
struct HomeStreakSheet: View {
    @Environment(\.dismiss) private var dismiss

    let progress: RhythmProgress

    @State private var visibleMonth: Date

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 4),
        count: 7
    )

    init(progress: RhythmProgress, initialDate: Date = .now) {
        self.progress = progress
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: initialDate)
        _visibleMonth = State(initialValue: calendar.date(from: components) ?? initialDate)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                sheetHeader
                streakHero
                currentWeekCard
                calendarCard
                rhythmRuleCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(KoalaTheme.gamifiedCanvas.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.fraction(0.72), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .presentationContentInteraction(.scrolls)
        .accessibilityIdentifier("home.streak.sheet")
    }

    private var sheetHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Sleep rhythm")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 28,
                        relativeTo: .title,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(KoalaTheme.ink)

                Text("Your real tracked progress")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 14,
                        relativeTo: .subheadline,
                        weight: .medium
                    ))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(KoalaTypography.system(size: 15, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.76), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close sleep rhythm")
            .accessibilityIdentifier("home.streak.sheet.close")
        }
    }

    private var streakHero: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(progress.weekStreak)")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 64,
                        relativeTo: .largeTitle,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()

                Text("week streak")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 25,
                        relativeTo: .title2,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(KoalaTheme.ink)

                Text(streakSupportText)
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 14,
                        relativeTo: .subheadline,
                        weight: .medium
                    ))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Image(systemName: "flame.fill")
                .font(KoalaTypography.system(size: 78, weight: .black))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: 0xffb13b), Color(hex: 0xff5a3d)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: Color(hex: 0xff8b2c).opacity(0.22), radius: 14, y: 8)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Rhythm streak, \(progress.weekStreak) "
                + "\(progress.weekStreak == 1 ? "week" : "weeks"). \(streakSupportText)"
        )
    }

    private var currentWeekCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(progress.isWeeklyGoalComplete ? "Week complete" : "This week")
                        .font(KoalaTypography.replacingCustom(
                            KoalaTypography.bodyFamilyName,
                            size: 19,
                            relativeTo: .headline,
                            weight: .semibold,
                            role: .display
                        ))
                        .foregroundStyle(KoalaTheme.ink)

                    Text(currentWeekDetail)
                        .font(KoalaTypography.replacingCustom(
                            KoalaTypography.bodyFamilyName,
                            size: 14,
                            relativeTo: .subheadline,
                            weight: .medium
                        ))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Text("\(min(progress.currentWeekCount, RhythmProgress.weeklyGoal)) / \(RhythmProgress.weeklyGoal)")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 18,
                        relativeTo: .headline,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(
                        progress.isWeeklyGoalComplete
                            ? KoalaTheme.goodGreen
                            : KoalaTheme.heart
                    )
                    .monospacedDigit()
            }

            HStack(spacing: 8) {
                ForEach(0..<RhythmProgress.weeklyGoal, id: \.self) { index in
                    Image(systemName: index < progress.currentWeekCount ? "heart.fill" : "heart")
                        .font(KoalaTypography.system(size: 22, weight: .bold))
                        .foregroundStyle(
                            index < progress.currentWeekCount
                                ? KoalaTheme.heart
                                : KoalaTheme.inkMuted.opacity(0.45)
                        )
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(18)
        .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 14, y: 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(progress.currentWeekCount) of \(RhythmProgress.weeklyGoal) rhythm nights this week. "
                + currentWeekDetail
        )
    }

    private var calendarCard: some View {
        VStack(spacing: 18) {
            HStack {
                Text(visibleMonth.formatted(.dateTime.month(.wide).year()))
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 22,
                        relativeTo: .title2,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer()

                monthButton(symbol: "chevron.left", delta: -1)
                monthButton(symbol: "chevron.right", delta: 1)
            }

            LazyVGrid(columns: columns, spacing: 9) {
                ForEach(weekdayHeaders, id: \.self) { symbol in
                    Text(symbol)
                        .font(KoalaTypography.replacingCustom(
                            KoalaTypography.bodyFamilyName,
                            size: 12,
                            relativeTo: .caption,
                            weight: .semibold
                        ))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }

                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear
                            .frame(height: 38)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(20)
        .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 16, y: 8)
    }

    private var rhythmRuleCard: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: "checkmark.seal.fill")
                .font(KoalaTypography.system(size: 21, weight: .bold))
                .foregroundStyle(KoalaTheme.goodGreen)
                .frame(width: 42, height: 42)
                .background(KoalaTheme.goodGreen.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("What fills a heart?")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 17,
                        relativeTo: .headline,
                        weight: .semibold,
                        role: .display
                    ))
                    .foregroundStyle(KoalaTheme.ink)

                Text("Track sleep close to your plan or complete your scheduled wake-up alarm. Five rhythm nights complete a week.")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 14,
                        relativeTo: .subheadline,
                        weight: .medium
                    ))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(17)
        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var streakSupportText: String {
        if progress.isWeeklyGoalComplete {
            return "You completed this week’s five rhythm nights."
        }
        if progress.weekStreak == 0 {
            return "Complete five rhythm nights to begin a weekly streak."
        }
        return "Complete five rhythm nights this week to keep it going."
    }

    private var currentWeekDetail: String {
        let remaining = max(0, RhythmProgress.weeklyGoal - progress.currentWeekCount)
        if remaining == 0 {
            return "A fresh set of hearts starts next week."
        }
        if progress.isBehindPace {
            return "\(remaining) \(remaining == 1 ? "night" : "nights") left — tonight is a good chance to catch up."
        }
        return "\(remaining) more \(remaining == 1 ? "night completes" : "nights complete") your week."
    }

    private func monthButton(symbol: String, delta: Int) -> some View {
        Button {
            guard let next = calendar.date(byAdding: .month, value: delta, to: visibleMonth) else {
                return
            }
            Haptics.impact(.light)
            withAnimation(.snappy(duration: 0.25)) {
                visibleMonth = next
            }
        } label: {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 14, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .frame(width: 42, height: 42)
                .background(KoalaTheme.cardTrack, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta < 0 ? "Previous month" : "Next month")
    }

    private func dayCell(_ day: Date) -> some View {
        let isRhythmNight = rhythmDays.contains(calendar.startOfDay(for: day))
        let isToday = calendar.isDateInToday(day)

        return Text(day.formatted(.dateTime.day()))
            .font(KoalaTypography.replacingCustom(
                KoalaTypography.bodyFamilyName,
                size: 14,
                relativeTo: .body,
                weight: .semibold
            ))
            .foregroundStyle(isRhythmNight ? .white : KoalaTheme.inkSub)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background {
                if isRhythmNight {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xffb13b), Color(hex: 0xff7a32)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                } else if isToday {
                    Circle()
                        .stroke(KoalaTheme.iris.opacity(0.55), lineWidth: 2)
                }
            }
            .accessibilityLabel(
                "\(day.formatted(date: .long, time: .omitted))"
                    + "\(isRhythmNight ? ", rhythm night complete" : "")"
                    + "\(isToday ? ", today" : "")"
            )
    }

    private var calendar: Calendar {
        var value = Calendar.current
        value.firstWeekday = 2
        return value
    }

    private var rhythmDays: Set<Date> {
        Set(progress.qualifyingDays.map { calendar.startOfDay(for: $0) })
    }

    private var weekdayHeaders: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
    }

    private var monthDays: [Date?] {
        let components = calendar.dateComponents([.year, .month], from: visibleMonth)
        guard let first = calendar.date(from: components),
              let range = calendar.range(of: .day, in: .month, for: first)
        else {
            return []
        }

        let weekday = calendar.component(.weekday, from: first)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: leading)
        days.append(
            contentsOf: range.compactMap {
                calendar.date(byAdding: .day, value: $0 - 1, to: first)
            }
        )
        return days
    }
}

/// Live XP balance, level progress, and award history for presentation from Home.
///
/// The leaderboard remains owned by the app shell. The sheet dismisses itself
/// before invoking `onOpenLeaderboard`, avoiding navigation state inside this view.
struct HomeXPSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var progression: ProgressionStore

    let onOpenLeaderboard: () -> Void

    init(
        progression: ProgressionStore,
        onOpenLeaderboard: @escaping () -> Void
    ) {
        self.progression = progression
        self.onOpenLeaderboard = onOpenLeaderboard
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                sheetHeader
                levelCard
                earningActionsSection
                historySection
                earningRule
                leaderboardButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(KoalaTheme.gamifiedCanvas.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.fraction(0.76), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .presentationContentInteraction(.scrolls)
        .accessibilityIdentifier("home.xp.sheet")
    }

    private var level: XPLevelProgress {
        progression.levelProgress
    }

    private var recentTransactions: [XPTransaction] {
        Array(progression.transactions.reversed().prefix(12))
    }

    private var sheetHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your XP")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.displayFamilyName, size: 28, relativeTo: .title, weight: .heavy, role: .display))
                    .foregroundStyle(KoalaTheme.ink)

                Text("Progress from completed actions")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 14, relativeTo: .subheadline, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(KoalaTypography.system(size: 15, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.76), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close XP")
            .accessibilityIdentifier("home.xp.sheet.close")
        }
    }

    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(KoalaTheme.iris.opacity(0.12))

                    Image(systemName: "sparkles")
                        .font(KoalaTypography.system(size: 28, weight: .heavy))
                        .foregroundStyle(KoalaTheme.iris)
                }
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(level.totalXP) XP")
                        .font(KoalaTypography.replacingCustom(KoalaTypography.displayFamilyName, size: 36, relativeTo: .largeTitle, weight: .heavy, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                        .monospacedDigit()

                    Text("Level \(level.level)")
                        .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 17, relativeTo: .headline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.iris)
                }

                Spacer(minLength: 0)
            }

            VStack(spacing: 9) {
                ProgressView(value: level.fraction)
                    .tint(KoalaTheme.iris)
                    .scaleEffect(x: 1, y: 1.7, anchor: .center)
                    .accessibilityLabel("Level \(level.level) progress")
                    .accessibilityValue(
                        "\(level.xpIntoLevel) of \(level.nextLevelXP - level.levelStartXP) experience points"
                    )

                HStack {
                    Text("\(level.xpIntoLevel) XP in this level")
                    Spacer()
                    Text("\(level.xpNeededForNextLevel) to level \(level.level + 1)")
                }
                .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 12, relativeTo: .caption, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .monospacedDigit()
            }
        }
        .padding(20)
        .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.07), radius: 18, y: 9)
        .accessibilityElement(children: .contain)
    }

    private var leaderboardButton: some View {
        Button {
            Haptics.impact(.light)
            dismiss()
            onOpenLeaderboard()
        } label: {
            HStack(spacing: 13) {
                Image(systemName: "trophy.fill")
                    .font(KoalaTypography.system(size: 19, weight: .bold))
                    .foregroundStyle(KoalaTheme.gold)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Open leaderboard")
                        .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 17, relativeTo: .headline, weight: .semibold))
                    Text("\(progression.currentWeekXP) XP earned this week")
                        .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 13, relativeTo: .subheadline, weight: .medium))
                        .opacity(0.78)
                        .monospacedDigit()
                }

                Spacer()

                Image(systemName: "arrow.right")
                    .font(KoalaTypography.system(size: 15, weight: .black))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(KoalaTheme.ink, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Closes this sheet and shows the XP leaderboard")
        .accessibilityIdentifier("home.xp.sheet.leaderboard")
    }

    private var earningActionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("WAYS TO EARN XP")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1)
                .foregroundStyle(KoalaTheme.inkSub)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(XPRewardKind.allCases, id: \.self) { rewardKind in
                        earningActionCard(rewardKind)
                    }
                }
                .padding(.vertical, 2)
            }
            .contentMargins(.horizontal, 0, for: .scrollContent)
        }
        .accessibilityElement(children: .contain)
    }

    private func earningActionCard(_ rewardKind: XPRewardKind) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: rewardKind.homeSymbol)
                    .font(KoalaTypography.system(size: 17, weight: .bold))
                    .foregroundStyle(rewardKind.homeTint)
                    .frame(width: 38, height: 38)
                    .background(
                        rewardKind.homeTint.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                    .accessibilityHidden(true)

                Spacer()

                Text("+\(rewardKind.xpValue)")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 14, relativeTo: .subheadline, weight: .heavy))
                    .foregroundStyle(rewardKind.homeTint)
                    .monospacedDigit()
            }

            Text(rewardKind.homeTitle)
                .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 14, relativeTo: .subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 142, height: 96, alignment: .topLeading)
        .padding(14)
        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rewardKind.homeTitle), \(rewardKind.xpValue) experience points")
    }

    @ViewBuilder
    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("RECENT XP")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1)
                    .foregroundStyle(KoalaTheme.inkSub)

                Spacer()

                if !recentTransactions.isEmpty {
                    Text("\(recentTransactions.count) \(recentTransactions.count == 1 ? "action" : "actions")")
                        .font(KoalaTypography.style(.caption, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }

            if recentTransactions.isEmpty {
                emptyHistory
            } else {
                LazyVStack(spacing: 9) {
                    ForEach(recentTransactions) { transaction in
                        XPTransactionRow(transaction: transaction)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var emptyHistory: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: "sparkles")
                .font(KoalaTypography.system(size: 20, weight: .bold))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 42, height: 42)
                .background(KoalaTheme.iris.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text("Your first XP will appear here")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 16, relativeTo: .headline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.ink)

                Text("Complete a quest, track sleep, or finish your wake-up routine.")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 14, relativeTo: .subheadline, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(17)
        .background(.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var earningRule: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.shield.fill")
                .font(KoalaTypography.system(size: 18, weight: .bold))
                .foregroundStyle(KoalaTheme.goodGreen)
                .accessibilityHidden(true)

            Text(
                "XP comes from completed actions, with a daily limit of "
                    + "\(XPProgressionRules.maximumXPPerDay) XP."
            )
                .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 13, relativeTo: .footnote, weight: .medium))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct XPTransactionRow: View {
    let transaction: XPTransaction

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: transaction.rewardKind.homeSymbol)
                .font(KoalaTypography.system(size: 17, weight: .bold))
                .foregroundStyle(transaction.rewardKind.homeTint)
                .frame(width: 42, height: 42)
                .background(
                    transaction.rewardKind.homeTint.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(transaction.rewardKind.homeTitle)
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 16, relativeTo: .headline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.ink)

                Text(formattedDay)
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 12, relativeTo: .caption, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer(minLength: 8)

            Text(transaction.awardedXP > 0 ? "+\(transaction.awardedXP) XP" : "Daily cap")
                .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 14, relativeTo: .subheadline, weight: .heavy))
                .foregroundStyle(
                    transaction.awardedXP > 0
                        ? transaction.rewardKind.homeTint
                        : KoalaTheme.inkMuted
                )
                .monospacedDigit()
        }
        .padding(14)
        .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(transaction.rewardKind.homeTitle), "
                + "\(transaction.awardedXP > 0 ? "\(transaction.awardedXP) experience points" : "no experience points, daily cap reached"), "
                + formattedDay
        )
    }

    private var formattedDay: String {
        guard let date = Self.dayFormatter.date(from: transaction.dayID.rawValue) else {
            return transaction.dayID.rawValue
        }
        if Calendar.current.isDateInToday(date) {
            return "Today"
        }
        if Calendar.current.isDateInYesterday(date) {
            return "Yesterday"
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

private extension XPRewardKind {
    var homeTitle: String {
        switch self {
        case .quest:
            "Quest completed"
        case .sleepTracking:
            "Sleep tracked"
        case .wakeMission:
            "Wake-up mission"
        case .morningCheckIn:
            "Morning check-in"
        case .completeNightBonus:
            "Complete night bonus"
        }
    }

    var homeSymbol: String {
        switch self {
        case .quest:
            "flag.checkered"
        case .sleepTracking:
            "moon.zzz.fill"
        case .wakeMission:
            "alarm.fill"
        case .morningCheckIn:
            "sun.max.fill"
        case .completeNightBonus:
            "star.fill"
        }
    }

    var homeTint: Color {
        switch self {
        case .quest:
            KoalaTheme.iris
        case .sleepTracking:
            KoalaTheme.lavender
        case .wakeMission:
            KoalaTheme.coral
        case .morningCheckIn:
            KoalaTheme.amber
        case .completeNightBonus:
            KoalaTheme.goodGreen
        }
    }
}
