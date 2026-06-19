import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var reminders: ReminderService
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("Today", systemImage: "moon.stars.fill")
                }

            StatisticsView()
                .tabItem {
                    Label("Stats", systemImage: "chart.bar.fill")
                }

            ChallengesView()
                .tabItem {
                    Label("Challenges", systemImage: "star.hexagon.fill")
                }
        }
        .tint(KoalaTheme.teal)
        // Single source of truth for alarm scheduling: whenever the user edits their
        // wake time / sleep goal / smart window / enable toggle from ANY screen
        // (the Today bedtime sheet or the in-session Sleep Mode picker), re-arm the
        // wake alarm and the evening wind-down reminder so the notifications always
        // track the latest settings. scheduleWakeAlarm cancels itself when disabled.
        .onChange(of: store.alarmSettings) { _, settings in
            Task {
                await reminders.scheduleWakeAlarm(settings)
                await reminders.scheduleBedtimeReminder(for: settings)
            }
        }
        // Coming back to the app: if a session was left running past its wake time
        // (backgrounded overnight and reopened), save that night so its data isn't lost.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.finalizeAbandonedSessionIfNeeded()
            }
        }
    }
}

struct ChallengesView: View {
    @EnvironmentObject private var store: KoalaStore

    private var dailyChallenges: [SleepChallenge] {
        let completedHabits = store.habits.filter { $0.isDone() }.count
        let habitGoal = max(1, min(3, store.habits.count))

        return [
            SleepChallenge(
                title: "Start tonight",
                detail: "Open sleep mode before bed",
                symbol: "moon.zzz.fill",
                progress: store.activeSession == nil ? 0 : 1,
                goal: 1,
                reward: 20,
                tint: KoalaTheme.lavender
            ),
            SleepChallenge(
                title: "Wind down",
                detail: "Complete \(habitGoal) routine steps",
                symbol: "sparkles",
                progress: min(completedHabits, habitGoal),
                goal: habitGoal,
                reward: 25,
                tint: KoalaTheme.teal
            ),
            SleepChallenge(
                title: "Set the alarm",
                detail: "Keep a smart wake window on",
                symbol: "alarm.fill",
                progress: store.alarmSettings.isEnabled ? 1 : 0,
                goal: 1,
                reward: 15,
                tint: KoalaTheme.amber
            ),
            SleepChallenge(
                title: "Check yesterday",
                detail: "Review your latest sleep score",
                symbol: "chart.line.uptrend.xyaxis",
                progress: store.lastNight == nil ? 0 : 1,
                goal: 1,
                reward: 20,
                tint: KoalaTheme.sky
            )
        ]
    }

    private var weeklyChallenges: [SleepChallenge] {
        let recent = store.recentNights
        let highScoreNights = recent.filter { $0.quality >= 80 }.count

        return [
            SleepChallenge(
                title: "Track 3 nights",
                detail: "Save three sleep sessions or logs",
                symbol: "bed.double.fill",
                progress: min(recent.count, 3),
                goal: 3,
                reward: 50,
                tint: KoalaTheme.moss
            ),
            SleepChallenge(
                title: "Protect your streak",
                detail: "Keep your wake time consistent",
                symbol: "flame.fill",
                progress: min(store.nightStreak, 7),
                goal: 7,
                reward: 75,
                tint: KoalaTheme.coral
            ),
            SleepChallenge(
                title: "Score 80+",
                detail: "Reach 80 on three nights",
                symbol: "heart.fill",
                progress: min(highScoreNights, 3),
                goal: 3,
                reward: 60,
                tint: KoalaTheme.heart
            )
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header

                    challengeSection(
                        title: "Daily",
                        remaining: "8h left",
                        challenges: dailyChallenges
                    )

                    challengeSection(
                        title: "Weekly",
                        remaining: "3d left",
                        challenges: weeklyChallenges
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .background(challengeBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Challenges")
                .font(.system(size: 36, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Spacer(minLength: 12)

            HStack(spacing: 9) {
                Image(systemName: "seal.fill")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(KoalaTheme.gold)
                Text("\(challengeBalance)")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(.white)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(challengeBalance) challenge points")
        }
        .padding(.top, 8)
    }

    private var challengeBalance: Int {
        dailyChallenges.filter(\.isComplete).map(\.reward).reduce(15, +) +
        weeklyChallenges.filter(\.isComplete).map(\.reward).reduce(0, +)
    }

    private var challengeBackground: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0x4bad63), Color(hex: 0x3fa85c), Color(hex: 0x2f8552)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func challengeSection(title: String, remaining: String, challenges: [SleepChallenge]) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Text("\(challenges.filter(\.isComplete).count)/\(challenges.count)")
                        .font(.callout.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(KoalaTheme.inkMuted.opacity(0.35), in: Capsule())
                }

                Spacer()

                Text(remaining)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }

            VStack(spacing: 0) {
                ForEach(Array(challenges.enumerated()), id: \.element.id) { index, challenge in
                    ChallengeRow(challenge: challenge)

                    if index < challenges.count - 1 {
                        Divider()
                            .overlay(KoalaTheme.cardTrack)
                            .padding(.leading, 92)
                    }
                }
            }
        }
        .padding(24)
        .background(KoalaTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 18, y: 10)
    }
}

private struct SleepChallenge: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let progress: Int
    let goal: Int
    let reward: Int
    let tint: Color

    init(title: String, detail: String, symbol: String, progress: Int, goal: Int, reward: Int, tint: Color) {
        self.id = title
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.progress = max(0, progress)
        self.goal = max(1, goal)
        self.reward = reward
        self.tint = tint
    }

    var isComplete: Bool {
        progress >= goal
    }

    var progressValue: Double {
        min(1, Double(progress) / Double(goal))
    }

    var progressText: String {
        "\(min(progress, goal)) / \(goal)"
    }
}

private struct ChallengeRow: View {
    let challenge: SleepChallenge

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(challenge.tint.opacity(challenge.isComplete ? 0.22 : 0.10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(challenge.tint.opacity(challenge.isComplete ? 0.55 : 0.20), lineWidth: 2)
                    }
                Image(systemName: challenge.symbol)
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(challenge.isComplete ? challenge.tint : KoalaTheme.inkMuted)
            }
            .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: 8) {
                Text(challenge.title)
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(KoalaTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(challenge.detail)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .lineLimit(2)

                ProgressView(value: challenge.progressValue)
                    .tint(challenge.tint)
                    .accessibilityLabel(challenge.title)
                    .accessibilityValue(challenge.progressText)

                Text(challenge.progressText)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }

            VStack(spacing: 4) {
                Text("\(challenge.reward)")
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(KoalaTheme.inkSub)
                Image(systemName: "seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(KoalaTheme.gold)
            }
            .frame(width: 42)
        }
        .padding(.vertical, 18)
    }
}
