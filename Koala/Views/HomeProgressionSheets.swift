import SwiftUI

/// A single-purpose Home cover for the koala's heart balance.
///
/// Hearts are intentionally presented apart from the weekly rhythm streak so
/// the two systems cannot read as one combined meter.
struct HomeLivesScreen: View {
    @Environment(\.dismiss) private var dismiss

    let lives: Int
    let mascotName: String

    private var remainingLives: Int {
        min(max(lives, 0), KoalaStore.maximumLives)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                KoalaTheme.gamifiedCanvas
                    .ignoresSafeArea()

                softBackdrop

                VStack(spacing: 0) {
                    Spacer(minLength: max(24, geometry.size.height * 0.045))

                    message

                    Spacer(minLength: 28)

                    heartMeter

                    mascotStage
                        .frame(
                            height: min(
                                max(geometry.size.height * 0.38, 270),
                                390
                            )
                        )

                    Spacer(minLength: 18)

                    dismissButton
                }
                .padding(.horizontal, 24)
                .padding(.bottom, max(18, geometry.safeAreaInsets.bottom + 10))
            }
        }
        .preferredColorScheme(.light)
    }

    private var softBackdrop: some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.22))
                .frame(width: 330, height: 330)
                .blur(radius: 12)
                .offset(x: 150, y: -290)

            Circle()
                .fill(KoalaTheme.heart.opacity(0.07))
                .frame(width: 280, height: 280)
                .blur(radius: 18)
                .offset(x: -150, y: 250)
        }
        .accessibilityHidden(true)
    }

    private var message: some View {
        VStack(spacing: 14) {
            Text("Now take care of \(mascotName)")
                .font(KoalaTypography.replacingCustom(
                    KoalaTypography.displayFamilyName,
                    size: 46,
                    relativeTo: .largeTitle,
                    weight: .heavy,
                    role: .display
                ))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.72)
                .fixedSize(horizontal: false, vertical: true)

            Text(
                "Hearts show \(mascotName)'s energy. "
                    + "Your sleep streak grows separately."
            )
            .font(KoalaTypography.replacingCustom(
                KoalaTypography.bodyFamilyName,
                size: 17,
                relativeTo: .body,
                weight: .semibold
            ))
            .foregroundStyle(KoalaTheme.inkSub)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 390)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.lives.screen")
    }

    private var heartMeter: some View {
        HStack(spacing: 12) {
            ForEach(0..<KoalaStore.maximumLives, id: \.self) { index in
                Image(systemName: index < remainingLives ? "heart.fill" : "heart")
                    .font(KoalaTypography.system(size: 34, weight: .bold))
                    .foregroundStyle(
                        index < remainingLives
                            ? KoalaTheme.heart
                            : KoalaTheme.inkMuted.opacity(0.38)
                    )
                    .shadow(
                        color: index < remainingLives
                            ? KoalaTheme.heart.opacity(0.18)
                            : .clear,
                        radius: 8,
                        y: 4
                    )
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(remainingLives) of \(KoalaStore.maximumLives) hearts remaining"
        )
    }

    private var mascotStage: some View {
        ZStack(alignment: .bottom) {
            Ellipse()
                .fill(KoalaTheme.ink.opacity(0.08))
                .frame(width: 220, height: 28)
                .blur(radius: 5)
                .offset(y: -14)
                .accessibilityHidden(true)

            KoalaRiveTransientViewport(
                mood: mascotMood,
                contentScale: 1.72,
                verticalOffset: 0.04
            )
            .frame(maxWidth: 390)
            .shadow(color: KoalaTheme.lavender.opacity(0.18), radius: 22, y: 12)
        }
        .frame(maxWidth: .infinity)
    }

    private var dismissButton: some View {
        Button {
            Haptics.impact(.light)
            dismiss()
        } label: {
            Text("Got it")
                .font(KoalaTypography.replacingCustom(
                    KoalaTypography.bodyFamilyName,
                    size: 17,
                    relativeTo: .headline,
                    weight: .heavy
                ))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 56)
                .background(
                    KoalaTheme.ink,
                    in: Capsule(style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 240)
        .accessibilityHint("Returns to Home")
        .accessibilityIdentifier("home.lives.screen.dismiss")
    }

    private var mascotMood: KoalaCharacterMood {
        switch remainingLives {
        case 5: .victory
        case 4: .proud
        case 3: .idle
        case 2: .sleepy
        default: .tired
        }
    }
}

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
                            : KoalaTheme.amber
                    )
                    .monospacedDigit()
            }

            HStack(spacing: 8) {
                ForEach(0..<RhythmProgress.weeklyGoal, id: \.self) { index in
                    Image(systemName: index < progress.currentWeekCount ? "moon.stars.fill" : "circle.dashed")
                        .font(KoalaTypography.system(size: 20, weight: .bold))
                        .foregroundStyle(
                            index < progress.currentWeekCount
                                ? KoalaTheme.amber
                                : KoalaTheme.inkMuted.opacity(0.45)
                        )
                        .frame(height: 28)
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
                Text("What builds the streak?")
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
            return "A fresh rhythm week starts next week."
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

/// Personal XP balance, level progress, and a small activity trace from Home.
///
/// The later League experience remains owned by the app shell and only appears
/// when its launch gate is enabled.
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
            VStack(spacing: 16) {
                sheetHeader
                levelCard
                historySection
                if AppConfiguration.leaguesEnabled {
                    leaderboardButton
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(KoalaTheme.gamifiedCanvas.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.fraction(0.52)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .presentationContentInteraction(.scrolls)
        .accessibilityIdentifier("home.xp.sheet")
    }

    private var level: XPLevelProgress {
        progression.levelProgress
    }

    private var recentTransactions: [XPTransaction] {
        Array(progression.transactions.reversed().prefix(2))
    }

    private var sheetHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Rest XP")
                .font(KoalaTypography.replacingCustom(KoalaTypography.displayFamilyName, size: 28, relativeTo: .title, weight: .heavy, role: .display))
                .foregroundStyle(KoalaTheme.ink)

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
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Level \(level.level)")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.displayFamilyName, size: 30, relativeTo: .title, weight: .heavy, role: .display))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer()

                Text("\(level.totalXP) XP")
                    .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 17, relativeTo: .headline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.iris)
                    .monospacedDigit()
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
                    Text("\(level.xpNeededForNextLevel) XP to Level \(level.level + 1)")
                    Spacer()
                    Text("\(Int((level.fraction * 100).rounded()))%")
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

    @ViewBuilder
    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Latest")
                .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 17, relativeTo: .headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)

            if recentTransactions.isEmpty {
                emptyHistory
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(recentTransactions.enumerated()), id: \.element.id) { index, transaction in
                        XPTransactionRow(transaction: transaction)
                        if index < recentTransactions.count - 1 {
                            Divider()
                                .padding(.leading, 70)
                        }
                    }
                }
                .background(.white.opacity(0.88), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var emptyHistory: some View {
        Text("Complete your first Morning Quest to earn XP.")
            .font(KoalaTypography.replacingCustom(KoalaTypography.bodyFamilyName, size: 14, relativeTo: .subheadline, weight: .medium))
            .foregroundStyle(KoalaTheme.inkSub)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(17)
            .background(.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
            "Morning Quest completed"
        case .sleepTracking:
            "Sleep tracked"
        case .wakeMission:
            "Morning Quest"
        case .wakeCheck:
            "Wake Check"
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
        case .wakeCheck:
            "text.cursor"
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
        case .wakeCheck:
            KoalaTheme.iris
        case .morningCheckIn:
            KoalaTheme.amber
        case .completeNightBonus:
            KoalaTheme.goodGreen
        }
    }
}
