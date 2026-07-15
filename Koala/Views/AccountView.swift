import SwiftUI

/// Profile screen — adopts the Home/Stats design language (navy background, white
/// rounded cards, heavy rounded typography, ring motifs). Shows the koala identity, a
/// quick stats strip, a 3-up Challenges preview that opens the full green Challenges
/// board, and a settings list.
struct AccountView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator
    @Environment(\.openURL) private var openURL

    @State private var bob = false
    @State private var activeSheet: ProfileSheet?

    private var nights: [SleepNight] { store.nights }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                KoalaTheme.night.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        header
                        overviewRow
                        subscriptionCard
                        challengesPreviewCard
                        sleepSettingsCard
                        koalaSettingsCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 36)
                }
                .safeAreaPadding(.top, 8)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .alarm:
                    AlarmEditSheet().environmentObject(store)
                case .sound:
                    SleepSoundPickerSheet()
                        .environmentObject(store)
                        .environmentObject(sleepSoundPlayer)
                case .rename:
                    KoalaNameSheet().environmentObject(store)
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                bob = true
            }
        }
    }

    // MARK: - Header (koala avatar + identity)

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            koalaAvatar

            VStack(alignment: .leading, spacing: 4) {
                Text("Profile")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(store.alarmSettings.mascotName)'s sleep journey")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 8)
        }
        .padding(.top, 4)
    }

    private var koalaAvatar: some View {
        Image("KoalaCharacter")
            .resizable()
            .scaledToFit()
            .frame(width: 62, height: 62)
            .offset(y: bob ? -3 : 3)
            .padding(9)
            .koalaGlass(in: Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 1)
            }
            .shadow(color: KoalaTheme.lavender.opacity(0.25), radius: 12, y: 6)
            .accessibilityHidden(true)
    }

    // MARK: - Overview stats (glass strip)

    private var overviewRow: some View {
        HStack(spacing: 8) {
            overviewStat(symbol: "moon.fill", tint: KoalaTheme.lavender, value: "\(nights.count)", label: nights.count == 1 ? "Night" : "Nights")
            overviewStat(symbol: "flame.fill", tint: KoalaTheme.coral, value: "\(store.nightStreak)", label: "Day streak")
            overviewStat(symbol: "star.fill", tint: KoalaTheme.gold, value: bestScore > 0 ? "\(bestScore)" : "--", label: "Best score")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .koalaGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func overviewStat(symbol: String, tint: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(tint)
                Text(value)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(label)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(KoalaTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Challenges preview (taps through to the full green board)

    private var subscriptionCard: some View {
        HomeCard(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 14) {
                    SettingIconBox(icon: "moon.stars.fill", tint: KoalaTheme.iris)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Koala Plus")
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Text(subscriptions.hasKoalaPlus ? "Koala Plus is active." : "Unlock Koala Plus with a monthly or annual subscription.")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    Text(subscriptions.statusLabel)
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(subscriptions.hasKoalaPlus ? .white : KoalaTheme.inkMuted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(subscriptions.hasKoalaPlus ? KoalaTheme.goodGreen : KoalaTheme.cardTrack, in: Capsule())
                }

                HStack(spacing: 10) {
                    Button {
                        if subscriptions.hasKoalaPlus {
                            openSubscriptionManagement()
                        } else {
                            paywalls.present(nil, source: .profile)
                        }
                    } label: {
                        Label(subscriptions.hasKoalaPlus ? "Manage" : "View", systemImage: subscriptions.hasKoalaPlus ? "gearshape.fill" : "sparkles")
                            .font(.system(size: 15, weight: .heavy))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(KoalaTheme.iris, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await subscriptions.restorePurchases() }
                    } label: {
                        if subscriptions.isRestoring {
                            ProgressView()
                                .tint(KoalaTheme.inkMuted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        } else {
                            Label("Restore", systemImage: "arrow.clockwise")
                                .font(.system(size: 15, weight: .heavy))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                    }
                    .background(KoalaTheme.cardTrack, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(KoalaTheme.ink)
                    .buttonStyle(.plain)
                    .disabled(subscriptions.isRestoring)
                }

                if let message = subscriptions.errorMessage {
                    Text(message)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KoalaTheme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func openSubscriptionManagement() {
        if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
            openURL(url)
        }
    }

    private var challengesPreviewCard: some View {
        let items = Achievement.all(for: store)
        let unlocked = items.filter(\.isUnlocked).count

        return NavigationLink {
            ChallengesBoardView()
        } label: {
            HomeCard {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Text("Challenges")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkMuted)
                        Text("\(unlocked) / \(items.count)")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(unlocked > 0 ? KoalaTheme.goodGreen : KoalaTheme.inkMuted, in: Capsule())
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(KoalaTheme.inkMuted.opacity(0.8))
                    }

                    Text(unlocked == items.count && unlocked > 0
                         ? "Every badge earned — see them all."
                         : "Track your nights to light up every badge.")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)

                    HStack(alignment: .top, spacing: 14) {
                        ForEach(featuredChallenges) { AchievementBadge(achievement: $0) }
                    }
                    .padding(.top, 22)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// One recent win + the next two closest to unlocking (falls back to fill three).
    private var featuredChallenges: [Achievement] {
        let items = Achievement.all(for: store)
        let unlocked = items.filter(\.isUnlocked)
        let inProgress = items.filter { !$0.isUnlocked }.sorted { $0.progress > $1.progress }

        var featured: [Achievement] = []
        if let recentWin = unlocked.last { featured.append(recentWin) }
        featured += inProgress.prefix(3 - featured.count)
        if featured.count < 3 {
            let used = Set(featured.map(\.id))
            featured += items.filter { !used.contains($0.id) }.prefix(3 - featured.count)
        }
        return Array(featured.prefix(3))
    }

    // MARK: - Settings

    private var sleepSettingsCard: some View {
        ProfileSettingsCard(title: "Sleep & alarm") {
            ProfileSettingRow(icon: store.alarmSettings.alarmSound.symbol, tint: store.alarmSettings.alarmSound.tint, title: "Alarm sound",
                              value: store.alarmSettings.alarmSound.title) { activeSheet = .alarm }
            settingsDivider
            ProfileSettingRow(icon: store.selectedSound.symbol, tint: KoalaTheme.sky, title: "Sleep sound",
                              value: store.selectedSound.title) { activeSheet = .sound }
        }
    }

    private var koalaSettingsCard: some View {
        ProfileSettingsCard(title: "Koala") {
            ProfileSettingRow(icon: "pawprint.fill", tint: KoalaTheme.lavender, title: "Koala's name",
                              value: store.alarmSettings.mascotName) { activeSheet = .rename }
        }
    }

    private var settingsDivider: some View {
        Divider().overlay(KoalaTheme.cardTrack).padding(.leading, 50)
    }

    // MARK: - Derived values

    private var bestScore: Int { nights.map(\.quality).max() ?? 0 }
}

private enum ProfileSheet: String, Identifiable {
    case alarm
    case sound
    case rename
    var id: String { rawValue }
}

// MARK: - Full green Challenges board

/// Full-screen list of every challenge badge on the shared green backdrop, reached by
/// tapping the Profile's Challenges card.
struct ChallengesBoardView: View {
    @EnvironmentObject private var store: KoalaStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let items = Achievement.all(for: store)
        let earned = items.filter(\.isUnlocked)
        let inProgress = items.filter { !$0.isUnlocked }.sorted { $0.progress > $1.progress }

        return ZStack(alignment: .top) {
            KoalaTheme.challengeGreenGradient.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    header(unlocked: earned.count, total: items.count)

                    if !earned.isEmpty {
                        section(title: "Earned", count: "\(earned.count)", items: earned)
                    }
                    if !inProgress.isEmpty {
                        section(title: "In progress", count: "\(inProgress.count)", items: inProgress)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 0)
                .padding(.bottom, 36)
            }
            .safeAreaPadding(.top, 4)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .tint(.white)
    }

    private func header(unlocked: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "rosette")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.gold)
                    Text("\(unlocked) / \(total)")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .koalaGlass(in: Capsule())
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Challenges")
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(unlocked) of \(total) unlocked")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }

    private func section(title: String, count: String, items: [Achievement]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(count)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.22), in: Capsule())
            }
            .padding(.leading, 4)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    AchievementRow(achievement: item)
                    if index < items.count - 1 {
                        Divider().overlay(KoalaTheme.cardTrack).padding(.leading, 76)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .background(KoalaTheme.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .shadow(color: Color.black.opacity(0.16), radius: 16, y: 9)
        }
    }
}

// MARK: - Achievement model

enum AchievementKind {
    case challenge
    case sleepStreak
    case habitStreak

    var isStreak: Bool {
        switch self {
        case .sleepStreak, .habitStreak:
            true
        case .challenge:
            false
        }
    }
}

struct Achievement: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color
    /// Raw progress toward the goal (may exceed 1 — clamp before drawing).
    let progress: Double
    let valueLabel: String
    var kind: AchievementKind = .challenge
    var currentValue: Int = 0
    var targetValue: Int = 1

    var isUnlocked: Bool { progress >= 1 }
    var ringProgress: CGFloat { CGFloat(min(1, max(0, progress))) }
    var clampedCurrentValue: Int { min(max(currentValue, 0), max(targetValue, 1)) }
}

extension Achievement {
    /// The full ordered set of challenge badges, computed from real store data.
    @MainActor
    static func all(for store: KoalaStore) -> [Achievement] {
        let nights = store.nights
        let count = nights.count
        let bestScore = nights.map(\.quality).max() ?? 0
        let bestStreak = longestStreak(nights)
        let goalHours = store.alarmSettings.sleepGoalHours
        let goalHits = nights.filter { $0.hours >= goalHours }.count
        let bestDeep = nights.map { $0.phaseSummary.deep }.max() ?? 0
        let longestSleep = nights.map(\.duration).max() ?? 0
        let bestHabitStreak = store.habits.map { $0.longestCheckInStreak() }.max() ?? 0
        let restful = nights.contains { $0.disturbances == 0 }

        return [
            Achievement(
                id: "first-night",
                title: "First night",
                detail: "Track your first sleep session",
                symbol: "moon.stars.fill",
                tint: KoalaTheme.lightBar,
                progress: Double(min(count, 1)),
                valueLabel: count >= 1 ? "Unlocked" : "0 / 1",
                currentValue: count,
                targetValue: 1
            ),
            Achievement(
                id: "score-90",
                title: "Top marks",
                detail: "Score 90 or higher on a night",
                symbol: "star.fill",
                tint: KoalaTheme.gold,
                progress: Double(bestScore) / 90,
                valueLabel: bestScore >= 90 ? "Unlocked" : "\(bestScore) / 90",
                currentValue: bestScore,
                targetValue: 90
            ),
            Achievement(
                id: "streak-7",
                title: "Week streak",
                detail: "Track 7 nights in a row",
                symbol: "flame.fill",
                tint: KoalaTheme.coral,
                progress: Double(bestStreak) / 7,
                valueLabel: bestStreak >= 7 ? "Unlocked" : "\(min(bestStreak, 7)) / 7",
                kind: .sleepStreak,
                currentValue: bestStreak,
                targetValue: 7
            ),
            Achievement(
                id: "deep-1h",
                title: "Deep diver",
                detail: "Bank an hour of deep sleep in a night",
                symbol: "moon.zzz.fill",
                tint: KoalaTheme.deepBar,
                progress: bestDeep / 3_600,
                valueLabel: bestDeep >= 3_600 ? "Unlocked" : "\(bestDeep.koalaDurationLabel) / 1h",
                currentValue: Int(bestDeep / 60),
                targetValue: 60
            ),
            Achievement(
                id: "goal-5",
                title: "Goal getter",
                detail: "Hit your sleep goal on 5 nights",
                symbol: "target",
                tint: KoalaTheme.goodGreen,
                progress: Double(goalHits) / 5,
                valueLabel: goalHits >= 5 ? "Unlocked" : "\(min(goalHits, 5)) / 5",
                currentValue: goalHits,
                targetValue: 5
            ),
            Achievement(
                id: "restful",
                title: "Well rested",
                detail: "Sleep a night with zero wake-ups",
                symbol: "heart.fill",
                tint: KoalaTheme.heart,
                progress: restful ? 1 : 0,
                valueLabel: restful ? "Unlocked" : "0 / 1",
                currentValue: restful ? 1 : 0,
                targetValue: 1
            ),
            Achievement(
                id: "marathon",
                title: "Marathon",
                detail: "Sleep nine hours in one night",
                symbol: "bed.double.fill",
                tint: KoalaTheme.iris,
                progress: longestSleep / (9 * 3_600),
                valueLabel: longestSleep >= 9 * 3_600 ? "Unlocked" : "\(longestSleep.koalaDurationLabel) / 9h",
                currentValue: Int(longestSleep / 3_600),
                targetValue: 9
            ),
            Achievement(
                id: "habit-7",
                title: "Routine pro",
                detail: "Keep a 7-day habit streak",
                symbol: "checklist",
                tint: KoalaTheme.lavender,
                progress: Double(bestHabitStreak) / 7,
                valueLabel: bestHabitStreak >= 7 ? "Unlocked" : "\(min(bestHabitStreak, 7)) / 7",
                kind: .habitStreak,
                currentValue: bestHabitStreak,
                targetValue: 7
            ),
            Achievement(
                id: "nights-30",
                title: "Dedicated",
                detail: "Track 30 nights with Koala",
                symbol: "calendar",
                tint: KoalaTheme.sky,
                progress: Double(count) / 30,
                valueLabel: count >= 30 ? "Unlocked" : "\(min(count, 30)) / 30",
                currentValue: count,
                targetValue: 30
            )
        ]
    }

    /// Longest run of consecutive calendar days that have a tracked night — used so a
    /// streak badge stays earned even after the current streak resets.
    private static func longestStreak(_ nights: [SleepNight]) -> Int {
        let calendar = Calendar.current
        let days = Set(nights.map { $0.sleepDay(calendar: calendar) }).sorted()
        guard !days.isEmpty else { return 0 }

        var best = 1
        var run = 1
        for index in 1..<days.count {
            if let next = calendar.date(byAdding: .day, value: 1, to: days[index - 1]), next == days[index] {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
        }
        return best
    }
}

// MARK: - Achievement views

/// Shared ring medallion: SF Symbol inside a progress ring (the app's signature motif),
/// with a check seal once earned.
private struct AchievementMedallion: View {
    let achievement: Achievement
    var size: CGFloat = 72
    var lineWidth: CGFloat = 6

    var body: some View {
        let unlocked = achievement.isUnlocked
        let tint = achievement.tint

        ZStack {
            Circle()
                .stroke(KoalaTheme.cardTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: achievement.ringProgress)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle()
                .fill(tint.opacity(unlocked ? 0.20 : 0.10))
                .padding(lineWidth + 5)
            Image(systemName: achievement.symbol)
                .font(.system(size: size * 0.31, weight: .heavy))
                .foregroundStyle(unlocked ? tint : KoalaTheme.inkMuted)
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if unlocked {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: size * 0.27, weight: .bold))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .background(Circle().fill(KoalaTheme.cardSurface).padding(2))
                    .offset(x: 3, y: 3)
            }
        }
    }
}

/// Compact badge used in the Profile's 3-up preview.
private struct AchievementBadge: View {
    let achievement: Achievement

    var body: some View {
        VStack(spacing: 9) {
            AchievementMedallion(achievement: achievement, size: 72)

            Text(achievement.title)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(achievement.valueLabel)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(achievement.isUnlocked ? KoalaTheme.goodGreen : KoalaTheme.inkMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(achievement.title). \(achievement.detail). \(achievement.isUnlocked ? "Unlocked" : achievement.valueLabel)")
    }
}

/// Full row used on the green Challenges board.
private struct AchievementRow: View {
    let achievement: Achievement

    var body: some View {
        HStack(spacing: 16) {
            AchievementMedallion(achievement: achievement, size: 60, lineWidth: 5)

            VStack(alignment: .leading, spacing: 6) {
                Text(achievement.title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(achievement.detail)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if achievement.isUnlocked {
                    Text("Unlocked")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.goodGreen)
                } else {
                    ProgressView(value: Double(achievement.ringProgress))
                        .tint(achievement.tint)
                    Text(achievement.valueLabel)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }

            Spacer(minLength: 4)
        }
        .padding(.vertical, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(achievement.title). \(achievement.detail). \(achievement.isUnlocked ? "Unlocked" : achievement.valueLabel)")
    }
}

// MARK: - Settings views

private struct ProfileSettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        HomeCard(padding: 20) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title.uppercased())
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .padding(.bottom, 2)
                content
            }
        }
    }
}

private struct SettingIconBox: View {
    let icon: String
    let tint: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.18))
            Image(systemName: icon)
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(tint)
        }
        .frame(width: 36, height: 36)
    }
}

private struct ProfileSettingRow: View {
    let icon: String
    let tint: Color
    let title: String
    var value: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            action?()
        } label: {
            HStack(spacing: 14) {
                SettingIconBox(icon: icon, tint: tint)
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                Spacer(minLength: 8)
                if let value {
                    Text(value)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(KoalaTheme.inkMuted.opacity(0.7))
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
    }
}

// MARK: - Sleep sound picker (onboarding style)

private struct SleepSoundPickerSheet: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                header

                VStack(spacing: 12) {
                    ForEach(KoalaSeedData.soundscapes) { sound in
                        soundCard(sound)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .presentationDetents([.large])
        .presentationBackground(KoalaTheme.nightSheetGradient)
        .presentationDragIndicator(.visible)
        .onDisappear { sleepSoundPlayer.stop() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KoalaTheme.secondaryText)
                Spacer()
                KoalaSheetDoneButton { dismiss() }
            }
            Text("Sleep sound")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("Played while you drift off. Tap to preview.")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
        }
        .padding(.top, 8)
    }

    private func soundCard(_ sound: Soundscape) -> some View {
        let selected = sound.id == store.selectedSoundID
        return Button {
            store.selectSound(sound)
            preview(sound)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: sound.symbol)
                    .font(.headline)
                    .foregroundStyle(sound.tint)
                    .frame(width: 46, height: 46)
                    .background(sound.tint.opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(sound.title)
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(sound.detail)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(selected ? KoalaTheme.goodGreen : KoalaTheme.inkMuted.opacity(0.5))
            }
            .padding(16)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(selected ? sound.tint.opacity(0.5) : Color.black.opacity(0.05), lineWidth: selected ? 2 : 1)
            }
            .shadow(color: Color.black.opacity(0.12), radius: 10, y: 6)
        }
        .buttonStyle(.plain)
    }

    private func preview(_ sound: Soundscape) {
        if sound.id == KoalaSeedData.noSoundscapeID {
            sleepSoundPlayer.stop()
        } else {
            sleepSoundPlayer.play(sound, durationMinutes: nil)
        }
    }
}

// MARK: - Rename sheet

private struct KoalaNameSheet: View {
    @EnvironmentObject private var store: KoalaStore
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            KoalaTheme.night.ignoresSafeArea()

            VStack(spacing: 20) {
                HStack {
                    Button("Cancel") { dismiss() }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                    Spacer()
                    KoalaSheetDoneButton(title: "Save", action: save)
                }
                .padding(.top, 8)

                Image("KoalaCharacter")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 70, height: 70)
                    .padding(10)
                    .koalaGlass(in: Circle())
                    .shadow(color: KoalaTheme.lavender.opacity(0.25), radius: 12, y: 6)

                VStack(spacing: 6) {
                    Text("Name your koala")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("This is what we'll call your sleepy companion.")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HomeCard {
                    TextField("Kobi", text: $name)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .tint(KoalaTheme.iris)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .environment(\.colorScheme, .light)
                }

                Spacer()
            }
            .padding(.horizontal, 16)
        }
        .presentationDetents([.medium])
        .presentationBackground(KoalaTheme.night)
        .presentationDragIndicator(.visible)
        .onAppear {
            name = store.alarmSettings.mascotName
            focused = true
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            store.alarmSettings.mascotName = String(trimmed.prefix(20))
        }
        dismiss()
    }
}
