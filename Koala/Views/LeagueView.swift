import SwiftUI

enum KoalaLeagueRules {
    static let unlockXP = 10
    static let promotionRank = 10
    static let firstLeagueName = "Moonbeam League"

    private static let competitors: [(name: String, xp: Int)] = [
        ("Mara", 560), ("Jun", 530), ("Pip", 500), ("Sana", 470),
        ("Theo", 440), ("Wren", 410), ("Ivo", 380), ("Nia", 350),
        ("Ollie", 320), ("Bea", 290), ("Ravi", 260), ("Luz", 230),
        ("Ken", 200), ("Aya", 170), ("Noor", 140), ("Felix", 110),
        ("Gia", 90), ("Tomi", 70), ("Elsa", 40), ("Dan", 10)
    ]

    private static let previewBadgePool = [
        "first-wake-quest",
        "first-night",
        "top-marks",
        "first-spark",
        "week-streak",
        "rhythm-keeper",
        "moon-keeper",
        "deep-diver",
        "goal-getter",
        "well-rested",
        "marathon",
        "routine-pro",
        "dedicated",
        "early-bedtime",
        "consistent-wake-time",
        "quiet-night"
    ]

    static func standings(
        weeklyXP: Int,
        userName: String = "You",
        userBadgeIDs: [String] = []
    ) -> [KoalaLeaderboardRow] {
        var rows = competitors.enumerated().map { index, competitor in
            KoalaLeaderboardRow(
                name: competitor.name,
                xp: competitor.xp,
                isUser: false,
                badgeIDs: previewBadgeIDs(for: index, xp: competitor.xp)
            )
        }
        let trimmedName = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        rows.append(
            KoalaLeaderboardRow(
                name: trimmedName.isEmpty ? "You" : trimmedName,
                xp: max(0, weeklyXP),
                isUser: true,
                badgeIDs: userBadgeIDs
            )
        )
        rows.sort { lhs, rhs in
            if lhs.xp != rhs.xp { return lhs.xp > rhs.xp }
            if lhs.isUser != rhs.isUser { return lhs.isUser }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return rows.enumerated().map { index, row in
            KoalaLeaderboardRow(
                rank: index + 1,
                name: row.name,
                xp: row.xp,
                isUser: row.isUser,
                isOnline: row.isOnline,
                updatedAt: row.updatedAt,
                badgeIDs: row.badgeIDs
            )
        }
    }

    private static func previewBadgeIDs(for index: Int, xp: Int) -> [String] {
        let count = min(4, max(1, 1 + xp / 180))
        return (0..<count).map { offset in
            previewBadgePool[(index * 3 + offset * 5) % previewBadgePool.count]
        }
    }

    static func focusedRows(in rows: [KoalaLeaderboardRow], count: Int = 5) -> [KoalaLeaderboardRow] {
        guard let userIndex = rows.firstIndex(where: \.isUser), !rows.isEmpty else { return [] }
        let windowCount = min(count, rows.count)
        let start = max(0, min(userIndex - 2, rows.count - windowCount))
        return Array(rows[start..<(start + windowCount)])
    }

    static func daysRemaining(in calendar: Calendar = .current, from date: Date = Date()) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (8 - weekday) % 7
    }
}

struct KoalaLeaderboardRow: Identifiable, Equatable {
    let id: String
    let rank: Int
    let name: String
    let xp: Int
    let isUser: Bool
    let isOnline: Bool
    let updatedAt: Date?
    let badgeIDs: [String]

    init(
        id: String? = nil,
        rank: Int = 0,
        name: String,
        xp: Int,
        isUser: Bool,
        isOnline: Bool = false,
        updatedAt: Date? = nil,
        badgeIDs: [String] = []
    ) {
        self.id = id ?? (isUser ? "current-user" : name)
        self.rank = rank
        self.name = name
        self.xp = xp
        self.isUser = isUser
        self.isOnline = isOnline
        self.updatedAt = updatedAt
        self.badgeIDs = badgeIDs
    }
}

private enum LeagueStorageKeys {
    static let optedIn = "koala.league.opted-in.v1"
    static let tierIndex = "koala.league.tier-index.v1"
    static let evaluatedWeekStart = "koala.league.evaluated-week-start.v1"
}

private enum KoalaLeagueTier: Int, CaseIterable, Identifiable {
    case seedling
    case sprout
    case canopy
    case moonlight

    var id: Int { rawValue }

    var apiValue: String {
        switch self {
        case .seedling: "seedling"
        case .sprout: "sprout"
        case .canopy: "canopy"
        case .moonlight: "moonlight"
        }
    }

    var title: String {
        switch self {
        case .seedling: "Moonbeam"
        case .sprout: "Stardust"
        case .canopy: "Dreamscape"
        case .moonlight: "Aurora"
        }
    }

    var symbol: String {
        switch self {
        case .seedling: "moon.fill"
        case .sprout: "sparkles"
        case .canopy: "cloud.moon.fill"
        case .moonlight: "star.fill"
        }
    }

    var tint: Color {
        switch self {
        case .seedling: Color(hex: 0x5aaee8)
        case .sprout: Color(hex: 0x19a9aa)
        case .canopy: Color(hex: 0x7656b6)
        case .moonlight: Color(hex: 0xd5a72e)
        }
    }

    var next: KoalaLeagueTier? {
        KoalaLeagueTier(rawValue: rawValue + 1)
    }

    var badge: LeagueCollectibleBadge {
        switch self {
        case .seedling: .moonbeamLeague
        case .sprout: .stardustLeague
        case .canopy: .dreamscapeLeague
        case .moonlight: .auroraLeague
        }
    }
}

private enum LeagueCollectibleBadge: String, CaseIterable, Identifiable {
    case firstWakeQuest = "first-wake-quest"
    case firstNight = "first-night"
    case topMarks = "top-marks"
    case firstSpark = "first-spark"
    case weekStreak = "week-streak"
    case rhythmKeeper = "rhythm-keeper"
    case moonKeeper = "moon-keeper"
    case deepDiver = "deep-diver"
    case goalGetter = "goal-getter"
    case wellRested = "well-rested"
    case marathon
    case routinePro = "routine-pro"
    case dedicated
    case earlyBedtime = "early-bedtime"
    case consistentWakeTime = "consistent-wake-time"
    case quietNight = "quiet-night"
    case moonbeamLeague = "league-moonbeam"
    case stardustLeague = "league-stardust"
    case dreamscapeLeague = "league-dreamscape"
    case auroraLeague = "league-aurora"

    init?(achievementID: String) {
        let badgeID = switch achievementID {
        case "first-wake-quest": "first-wake-quest"
        case "first-night": "first-night"
        case "streak-3": "first-spark"
        case "streak-7": "week-streak"
        case "streak-14": "rhythm-keeper"
        case "streak-30": "moon-keeper"
        case "score-90": "top-marks"
        case "deep-1h": "deep-diver"
        case "goal-5": "goal-getter"
        case "restful": "well-rested"
        case "marathon": "marathon"
        case "habit-7": "routine-pro"
        case "nights-30": "dedicated"
        case "early-bedtime-3": "early-bedtime"
        case "wake-rhythm-5": "consistent-wake-time"
        case "quiet-3": "quiet-night"
        default: achievementID
        }
        self.init(rawValue: badgeID)
    }

    var id: String { rawValue }
    var assetName: String {
        switch self {
        case .moonbeamLeague: "League-moonbeam"
        case .stardustLeague: "League-stardust"
        case .dreamscapeLeague: "League-dreamscape"
        case .auroraLeague: "League-aurora"
        default: "Achievement-\(rawValue)"
        }
    }

    var title: String {
        switch self {
        case .firstWakeQuest: "First wake quest"
        case .firstNight: "First night"
        case .topMarks: "Top marks"
        case .firstSpark: "First spark"
        case .weekStreak: "Week streak"
        case .rhythmKeeper: "Rhythm keeper"
        case .moonKeeper: "Moon keeper"
        case .deepDiver: "Deep diver"
        case .goalGetter: "Goal getter"
        case .wellRested: "Well rested"
        case .marathon: "Marathon"
        case .routinePro: "Routine pro"
        case .dedicated: "Dedicated"
        case .earlyBedtime: "Early bedtime"
        case .consistentWakeTime: "Morning rhythm"
        case .quietNight: "Quiet night"
        case .moonbeamLeague: "Moonbeam League"
        case .stardustLeague: "Stardust League"
        case .dreamscapeLeague: "Dreamscape League"
        case .auroraLeague: "Aurora League"
        }
    }

    var detail: String {
        switch self {
        case .firstWakeQuest: "Your first verified Morning Quest proved you were up."
        case .firstNight: "The first tracked night starts your sleep story."
        case .topMarks: "A sleep score of 90 or higher deserves a little gold."
        case .firstSpark: "Three tracked nights in a row lit your first spark."
        case .weekStreak: "Seven tracked nights in a row built a real rhythm."
        case .rhythmKeeper: "Fourteen nights in a row turned rhythm into routine."
        case .moonKeeper: "Thirty consecutive nights made you a true moon keeper."
        case .deepDiver: "One full hour of deep sleep, banked in a single night."
        case .goalGetter: "You met your sleep goal across five different nights."
        case .wellRested: "A peaceful night with no recorded wake-ups."
        case .marathon: "Nine hours of sleep made room for serious recovery."
        case .routinePro: "A seven-day habit streak turned intention into routine."
        case .dedicated: "Thirty tracked nights made your patterns easier to see."
        case .earlyBedtime: "You made space for rest before the night got away."
        case .consistentWakeTime: "A steady wake time keeps your body clock grounded."
        case .quietNight: "A calm, low-disturbance night earned the softest badge."
        case .moonbeamLeague: "A bright first step into Koala’s weekly sleep-rhythm leagues."
        case .stardustLeague: "Steady habits leave a trail bright enough to climb higher."
        case .dreamscapeLeague: "A seasoned rhythm earns a place among the dream clouds."
        case .auroraLeague: "Koala’s highest league, reserved for truly luminous consistency."
        }
    }

    var eyebrow: String {
        switch self {
        case .firstWakeQuest: "Morning quest"
        case .firstNight, .dedicated: "Sleep journey"
        case .firstSpark, .weekStreak, .rhythmKeeper, .moonKeeper, .routinePro, .consistentWakeTime: "Consistency"
        case .topMarks, .deepDiver, .wellRested, .marathon, .quietNight: "Night quality"
        case .goalGetter, .earlyBedtime: "Healthy rhythm"
        case .moonbeamLeague, .stardustLeague, .dreamscapeLeague, .auroraLeague: "Weekly league crest"
        }
    }

    var tint: Color {
        switch self {
        case .firstWakeQuest: KoalaTheme.goodGreen
        case .firstNight, .dedicated: KoalaTheme.sky
        case .topMarks, .consistentWakeTime: KoalaTheme.gold
        case .firstSpark, .rhythmKeeper: KoalaTheme.coral
        case .weekStreak: KoalaTheme.teal
        case .moonKeeper: KoalaTheme.gold
        case .deepDiver, .marathon: KoalaTheme.deepBar
        case .goalGetter: KoalaTheme.goodGreen
        case .wellRested: KoalaTheme.heart
        case .routinePro: KoalaTheme.lavender
        case .earlyBedtime: KoalaTheme.awakeBar
        case .quietNight: KoalaTheme.night
        case .moonbeamLeague: Color(hex: 0x5aaee8)
        case .stardustLeague: Color(hex: 0x19a9aa)
        case .dreamscapeLeague: Color(hex: 0x7656b6)
        case .auroraLeague: Color(hex: 0xd5a72e)
        }
    }

    var collectionLabel: String {
        switch self {
        case .moonbeamLeague, .stardustLeague, .dreamscapeLeague, .auroraLeague:
            "Koala weekly league crest"
        default:
            "Koala achievement badge"
        }
    }

    var isLeagueCrest: Bool {
        switch self {
        case .moonbeamLeague, .stardustLeague, .dreamscapeLeague, .auroraLeague:
            true
        default:
            false
        }
    }

    static func forRank(_ rank: Int) -> LeagueCollectibleBadge {
        let badges: [LeagueCollectibleBadge] = [
            .firstNight,
            .topMarks,
            .firstSpark,
            .weekStreak,
            .rhythmKeeper,
            .moonKeeper,
            .deepDiver,
            .goalGetter,
            .wellRested,
            .marathon,
            .routinePro,
            .dedicated,
            .earlyBedtime,
            .consistentWakeTime,
            .quietNight
        ]
        let normalizedRank = max(0, rank - 1)
        return badges[(normalizedRank * 11) % badges.count]
    }
}

private enum LeagueSheetDestination: Identifiable {
    case account
    case member(KoalaLeaderboardRow)

    var id: String {
        switch self {
        case .account:
            "account"
        case .member(let member):
            "member:\(member.id)"
        }
    }
}

/// Compact entry point used anywhere the full leaderboard benefits from a preview card.
struct LeaguePreviewCard: View {
    @EnvironmentObject private var progression: ProgressionStore
    @AppStorage(LeagueStorageKeys.optedIn) private var optedIn = false
    @AppStorage(LeagueStorageKeys.tierIndex) private var tierIndex = 0

    private var weeklyXP: Int { progression.currentWeekXP }
    private var tier: KoalaLeagueTier {
        KoalaLeagueTier(rawValue: min(max(tierIndex, 0), KoalaLeagueTier.allCases.count - 1)) ?? .seedling
    }
    private var userRank: Int {
        KoalaLeagueRules.standings(weeklyXP: weeklyXP).first(where: \.isUser)?.rank ?? 21
    }

    var body: some View {
        NavigationLink {
            KoalaLeagueView()
        } label: {
            HomeCard(padding: 20) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        LeagueMiniBadge(tier: tier)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Weekly league")
                                .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(KoalaTheme.inkMuted)
                                .textCase(.uppercase)
                            Text("\(tier.title) League")
                                .font(KoalaTypography.system(size: 21, weight: .heavy, design: .rounded))
                                .foregroundStyle(KoalaTheme.ink)
                        }

                        Spacer(minLength: 8)

                        Image(systemName: "chevron.right")
                            .font(KoalaTypography.system(size: 15, weight: .heavy))
                            .foregroundStyle(KoalaTheme.inkMuted.opacity(0.75))
                    }

                    if optedIn {
                        HStack(spacing: 10) {
                            leagueStat(value: "#\(userRank)", label: "This week")
                            leagueStat(value: "\(weeklyXP)", label: "Rest XP")
                            leagueStat(
                                value: userRank <= KoalaLeagueRules.promotionRank ? "Up" : "\(max(0, userRank - KoalaLeagueRules.promotionRank))",
                                label: userRank <= KoalaLeagueRules.promotionRank ? "Promotion" : "Places to go"
                            )
                        }
                    } else {
                        let remaining = max(0, KoalaLeagueRules.unlockXP - weeklyXP)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(remaining == 0 ? "Your league is ready" : "Earn \(remaining) more XP to unlock")
                                    .font(KoalaTypography.system(size: 14, weight: .bold))
                                    .foregroundStyle(KoalaTheme.inkSub)
                                Spacer()
                                Text("\(min(weeklyXP, KoalaLeagueRules.unlockXP)) / \(KoalaLeagueRules.unlockXP)")
                                    .font(KoalaTypography.system(size: 13, weight: .heavy))
                                    .foregroundStyle(KoalaTheme.goodGreen)
                            }
                            ProgressView(value: Double(min(weeklyXP, KoalaLeagueRules.unlockXP)), total: Double(KoalaLeagueRules.unlockXP))
                                .tint(KoalaTheme.goodGreen)
                                .background(KoalaTheme.cardTrack, in: Capsule())
                        }
                    }

                    Text("Friendly competition for the habits you control. Sleep scores and hours stay private.")
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(tier.title) weekly league")
    }

    private func leagueStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(KoalaTypography.system(size: 19, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
            Text(label)
                .font(KoalaTypography.system(size: 11, weight: .bold))
                .foregroundStyle(KoalaTheme.inkMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(KoalaTheme.cardTrack.opacity(0.75), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct KoalaLeagueView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var progression: ProgressionStore
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @EnvironmentObject private var accountSession: AccountSessionController
    @EnvironmentObject private var liveLeaderboard: LiveLeaderboardStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(LeagueStorageKeys.optedIn) private var optedIn = false
    @AppStorage(LeagueStorageKeys.tierIndex) private var tierIndex = 0
    @AppStorage(LeagueStorageKeys.evaluatedWeekStart) private var evaluatedWeekStart = 0.0
    @AppStorage("koala.community.display-name.v1") private var communityDisplayName = ""
    @State private var selectedDestination: LeagueSheetDestination?
    @State private var isJoining = false

    let showsBackButton: Bool

    init(showsBackButton: Bool = true) {
        self.showsBackButton = showsBackButton
    }

    private var weeklyXP: Int { progression.currentWeekXP }
    private var displayName: String {
        let communityName = communityDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !communityName.isEmpty { return communityName }
        let accountName = accountSession.user?.displayName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let accountName, !accountName.isEmpty { return accountName }
        return "You"
    }
    private var unlockedBadgeIDs: [String] {
        Achievement.all(for: store, wakeRuns: wakeAlarms.state.wakeRuns)
            .filter(\.isUnlocked)
            .compactMap { LeagueCollectibleBadge(achievementID: $0.id)?.rawValue }
    }
    private var rows: [KoalaLeaderboardRow] {
        if accountSession.isSignedIn,
           let snapshot = liveLeaderboard.snapshot,
           snapshot.tier == tier.apiValue,
           let viewerID = snapshot.viewerMemberID,
           !snapshot.members.isEmpty {
            return snapshot.members.map { member in
                KoalaLeaderboardRow(
                    id: member.id,
                    rank: member.rank,
                    name: member.displayName,
                    xp: member.xp,
                    isUser: member.id == viewerID,
                    isOnline: member.online,
                    updatedAt: member.updatedAt,
                    badgeIDs: member.badgeIDs
                )
            }
        }
        return KoalaLeagueRules.standings(
            weeklyXP: weeklyXP,
            userName: displayName,
            userBadgeIDs: unlockedBadgeIDs
        )
    }
    private var visibleRows: [KoalaLeaderboardRow] { KoalaLeagueRules.focusedRows(in: rows) }
    private var userRow: KoalaLeaderboardRow {
        rows.first(where: \.isUser)
            ?? KoalaLeaderboardRow(
                rank: max(1, rows.count),
                name: displayName,
                xp: weeklyXP,
                isUser: true,
                badgeIDs: unlockedBadgeIDs
            )
    }
    private var tier: KoalaLeagueTier {
        KoalaLeagueTier(rawValue: min(max(tierIndex, 0), KoalaLeagueTier.allCases.count - 1)) ?? .seedling
    }
    private var daysLeft: Int { KoalaLeagueRules.daysRemaining() }
    private var isUITestPreview: Bool {
        AppConfiguration.isUITest && !accountSession.isSignedIn
    }
    private var hasActiveLeague: Bool {
        optedIn && (accountSession.isSignedIn || isUITestPreview)
    }
    private var hasLiveSnapshot: Bool {
        accountSession.isSignedIn
            && liveLeaderboard.snapshot?.tier == tier.apiValue
            && liveLeaderboard.snapshot?.viewerMemberID != nil
    }
    private var connectionTaskID: String {
        [
            accountSession.user?.id.uuidString ?? "signed-out",
            optedIn.description,
            scenePhase == .active ? "active" : "inactive",
            tier.apiValue,
            displayName,
            unlockedBadgeIDs.joined(separator: ",")
        ].joined(separator: ":")
    }

    var body: some View {
        ZStack {
            KoalaTheme.gamifiedCanvas.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    leagueHero

                    VStack(spacing: 14) {
                        if hasActiveLeague {
                            activeLeague
                        } else {
                            joinLeague
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, -36)
                    .padding(.bottom, 36)
                }
            }
            .ignoresSafeArea(edges: .top)
            .blur(radius: selectedDestination == nil ? 0 : 2.5)
            .scaleEffect(selectedDestination == nil ? 1 : 0.985)
            .animation(.easeOut(duration: 0.22), value: selectedDestination?.id)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            if AppConfiguration.leagueJoinSnapshot {
                optedIn = false
            } else if AppConfiguration.leagueActiveSnapshot {
                optedIn = true
            }
            synchronizeLeagueWeek()
        }
        .task(id: connectionTaskID) {
            guard scenePhase == .active else {
                liveLeaderboard.stop(keepsSnapshot: true)
                return
            }
            guard optedIn, accountSession.isSignedIn else {
                liveLeaderboard.stop(keepsSnapshot: false)
                return
            }
            _ = await liveLeaderboard.connect(
                accountSession: accountSession,
                tier: tier.apiValue,
                displayName: displayName,
                badgeIDs: unlockedBadgeIDs,
                transactions: progression.transactions
            )
        }
        .onChange(of: progression.transactions.count) { _, _ in
            Task {
                await liveLeaderboard.sync(transactions: progression.transactions)
            }
        }
        .onDisappear {
            liveLeaderboard.stop()
        }
        .sheet(item: $selectedDestination) { destination in
            Group {
                switch destination {
                case .account:
                    AccountSignInSheet(authenticationMode: .createIfNeeded) {
                        Task {
                            await joinLiveLeague()
                        }
                    }
                case .member(let member):
                    LeagueMemberDetailSheet(
                        member: member,
                        tier: tier
                    )
                }
            }
                .presentationDetents([.fraction(0.64)])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(36)
                .presentationBackground(Color(hex: 0xf8faf7))
        }
    }

    private var leagueHero: some View {
        ZStack {
            Image("HomeBackgroundNight")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 356)
                .clipped()

            LinearGradient(
                colors: [
                    Color(hex: 0x081333).opacity(0.18),
                    Color(hex: 0x101d4b).opacity(0.02),
                    Color(hex: 0x111a3f).opacity(0.50),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if showsBackButton {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(KoalaTypography.symbol(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(.white.opacity(0.16), in: Circle())
                                .overlay {
                                    Circle().stroke(.white.opacity(0.28), lineWidth: 1)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back to Profile")
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("WEEKLY LEAGUE")
                            .font(KoalaTypography.system(size: 10, weight: .semibold))
                            .tracking(1.4)
                            .foregroundStyle(.white.opacity(0.72))
                        Text("\(tier.title) League")
                            .font(KoalaTypography.system(size: 24, weight: .black, role: .display))
                            .foregroundStyle(.white)
                    }

                    Spacer(minLength: 8)

                    Text(daysLeft == 0 ? "Ends today" : "\(daysLeft)d left")
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 38)
                        .background(.white.opacity(0.16), in: Capsule())
                        .overlay {
                            Capsule().stroke(.white.opacity(0.28), lineWidth: 1)
                        }
                }
                .padding(.horizontal, 18)
                .padding(.top, 58)

                Spacer(minLength: 4)

                HStack(alignment: .bottom, spacing: 0) {
                    Image("KoalaCharacterSitting")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 176, height: 176)
                        .offset(x: -4, y: 12)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(hasActiveLeague ? "Keep climbing" : "Ready to play?")
                            .font(KoalaTypography.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.74))

                        Text(hasActiveLeague ? "#\(userRow.rank) this week" : "Your first\nleague awaits")
                            .font(KoalaTypography.system(size: 28, weight: .black, role: .display))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(
                            hasActiveLeague
                                ? "\(userRow.xp) Rest XP"
                                : "\(KoalaLeagueRules.unlockXP) Rest XP unlocks the board"
                        )
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 44)
                }
                .padding(.horizontal, 14)
            }
        }
        .frame(height: 356)
        .accessibilityElement(children: .contain)
    }

    private var joinLeague: some View {
        let remaining = max(0, KoalaLeagueRules.unlockXP - weeklyXP)
        let unlocked = remaining == 0
        let requiresAccount = !accountSession.isSignedIn && !isUITestPreview

        return VStack(spacing: 12) {
            VStack(spacing: 18) {
                HStack(alignment: .top, spacing: 15) {
                    LeagueMiniBadge(tier: tier)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(tier.title.uppercased()) LEAGUE")
                            .font(KoalaTypography.system(size: 10, weight: .semibold))
                            .tracking(1.25)
                            .foregroundStyle(KoalaTheme.iris)
                        Text(
                            unlocked && requiresAccount
                                ? "Sign in to join live"
                                : unlocked
                                    ? "Your league is ready"
                                    : "Earn Rest XP to unlock"
                        )
                        .font(KoalaTypography.system(size: 24, weight: .black, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                        Text("A friendly weekly boost for the habits you control.")
                            .font(KoalaTypography.system(size: 14))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }

                VStack(spacing: 9) {
                    HStack {
                        Text(
                            unlocked && requiresAccount
                                ? "Koala account required"
                                : unlocked
                                    ? "Ready to join"
                                    : "\(weeklyXP) of \(KoalaLeagueRules.unlockXP) XP earned"
                        )
                        Spacer()
                        Text(
                            unlocked && requiresAccount
                                ? "Private"
                                : unlocked
                                    ? "Ready"
                                    : "\(remaining) to go"
                        )
                        .foregroundStyle(KoalaTheme.iris)
                    }
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)

                    ProgressView(
                        value: Double(min(weeklyXP, KoalaLeagueRules.unlockXP)),
                        total: Double(KoalaLeagueRules.unlockXP)
                    )
                    .tint(KoalaTheme.iris)
                    .background(KoalaTheme.cardTrack, in: Capsule())
                }

                Button {
                    requestLeagueJoin(unlocked: unlocked)
                } label: {
                    HStack(spacing: 9) {
                        if isJoining {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(
                            isJoining
                                ? "Joining live league…"
                                : unlocked && requiresAccount
                                    ? "Sign in to join live"
                                    : unlocked
                                        ? "Join this week’s league"
                                        : "Earn \(remaining) XP tonight"
                        )
                    }
                    .font(KoalaTypography.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .foregroundStyle(.white)
                    .background {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(KoalaTheme.iris)
                            .shadow(color: KoalaTheme.iris.opacity(0.28), radius: 0, y: 5)
                    }
                }
                .buttonStyle(.plain)
                .disabled(!unlocked || isJoining)
                .opacity(unlocked && !isJoining ? 1 : 0.5)
                .accessibilityIdentifier("leaderboard.join-live")

                if let errorMessage = liveLeaderboard.errorMessage,
                   liveLeaderboard.connectionState == .offline {
                    Label(errorMessage, systemImage: "wifi.exclamationmark")
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xa04f3e))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 7) {
                    Image(systemName: "lock.fill")
                        .font(KoalaTypography.symbol(size: 10, weight: .semibold))
                        .foregroundStyle(KoalaTheme.iris)
                    Text("Sleep scores and hours always stay private.")
                        .font(KoalaTypography.system(size: 11, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }
            .padding(20)
            .leagueSurface(radius: 30)

            leagueRulesCard
        }
    }

    private var leagueRulesCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("How leagues work")
                    .font(KoalaTypography.system(size: 17, weight: .semibold))
                    .foregroundStyle(KoalaTheme.ink)
                Spacer()
                Text("Resets weekly")
                    .font(KoalaTypography.system(size: 11, weight: .semibold))
                    .foregroundStyle(KoalaTheme.iris)
            }

            HStack(spacing: 8) {
                leagueRule(symbol: "sparkles", title: "Earn XP")
                leagueRule(symbol: "lock.fill", title: "Stay private")
                leagueRule(symbol: "arrow.up", title: "Top 10 rise")
            }
        }
        .padding(16)
        .leagueSurface(radius: 26)
    }

    private func leagueRule(symbol: String, title: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(KoalaTypography.symbol(size: 14, weight: .semibold))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 34, height: 34)
                .background(KoalaTheme.iris.opacity(0.10), in: Circle())
            Text(title)
                .font(KoalaTypography.system(size: 10, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private var activeLeague: some View {
        VStack(spacing: 12) {
            if hasLiveSnapshot || isUITestPreview {
                leagueSummaryCard
                standingsCard
            } else {
                liveConnectionCard
            }

            Button("Leave weekly league") {
                Haptics.impact(.light)
                optedIn = false
                Task {
                    await liveLeaderboard.leave(accountSession: accountSession)
                }
            }
            .font(KoalaTypography.system(size: 13, weight: .semibold))
            .foregroundStyle(KoalaTheme.inkSub)
            .padding(.vertical, 8)
        }
    }

    private var leagueSummaryCard: some View {
        HStack(spacing: 14) {
            LeagueMiniBadge(tier: tier)

            VStack(alignment: .leading, spacing: 4) {
                Text("\(tier.title.uppercased()) LEAGUE")
                    .font(KoalaTypography.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(KoalaTheme.iris)
                Text(
                    tier.next == nil
                        ? "Keep your place at the top"
                        : "Top \(KoalaLeagueRules.promotionRank) move up Sunday"
                )
                .font(KoalaTypography.system(size: 17, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                Text(tier.next.map { "Next stop: \($0.title)" } ?? "Koala’s top weekly league")
                    .font(KoalaTypography.system(size: 12))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer(minLength: 4)

            VStack(spacing: 0) {
                Text(
                    userRow.rank <= KoalaLeagueRules.promotionRank
                        ? "Up"
                        : "\(userRow.rank - KoalaLeagueRules.promotionRank)"
                )
                    .font(KoalaTypography.system(size: 24, weight: .semibold))
                    .foregroundStyle(KoalaTheme.ink)
                Text(
                    userRow.rank <= KoalaLeagueRules.promotionRank
                        ? "zone"
                        : "spots"
                )
                    .font(KoalaTypography.system(size: 10, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }
            .frame(width: 58, height: 58)
            .background(KoalaTheme.iris.opacity(0.12), in: Circle())
        }
        .padding(20)
        .leagueSurface(radius: 28)
    }

    private var liveConnectionCard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(liveStatusColor.opacity(0.16))
                        .frame(width: 48, height: 48)
                    Image(systemName: liveLeaderboard.connectionState == .connecting ? "arrow.triangle.2.circlepath" : "wifi.exclamationmark")
                        .font(KoalaTypography.system(size: 19, weight: .heavy))
                        .foregroundStyle(liveStatusColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(
                        liveLeaderboard.connectionState == .connecting
                            ? "Connecting to your league"
                            : "Live standings are offline"
                    )
                    .font(KoalaTypography.system(size: 17, weight: .semibold))
                    .foregroundStyle(KoalaTheme.ink)
                    Text(
                        liveLeaderboard.errorMessage
                            ?? "Your weekly place will appear as soon as Koala connects."
                    )
                    .font(KoalaTypography.system(size: 12))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if liveLeaderboard.connectionState == .connecting {
                ProgressView()
                    .tint(KoalaTheme.iris)
            } else {
                Button("Try live connection again") {
                    Task {
                        _ = await liveLeaderboard.connect(
                            accountSession: accountSession,
                            tier: tier.apiValue,
                            displayName: displayName,
                            badgeIDs: unlockedBadgeIDs,
                            transactions: progression.transactions
                        )
                    }
                }
                .font(KoalaTypography.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(KoalaTheme.iris, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .leagueSurface(radius: 28)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Leaderboard status: \(liveStatusLabel)")
    }

    private var standingsCard: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("THIS WEEK")
                        .font(KoalaTypography.system(size: 10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(KoalaTheme.iris)
                    Text("Sleep rhythm standings")
                        .font(KoalaTypography.system(size: 21, weight: .black, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 7) {
                    Text("\(userRow.xp) XP")
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.iris)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(KoalaTheme.iris.opacity(0.10), in: Capsule())

                    Button {
                        Task {
                            await liveLeaderboard.refresh(
                                badgeIDs: unlockedBadgeIDs,
                                transactions: progression.transactions
                            )
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(liveStatusColor)
                                .frame(width: 7, height: 7)
                            Text(liveStatusLabel)
                                .font(KoalaTypography.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(KoalaTheme.inkSub)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(KoalaTheme.cardTrack, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!accountSession.isSignedIn)
                    .accessibilityLabel("Leaderboard status: \(liveStatusLabel). Refresh")
                }
            }
            .padding(18)

            Divider().overlay(KoalaTheme.cardTrack)

            ForEach(Array(visibleRows.enumerated()), id: \.element.id) { index, row in
                let previousRank = index > 0 ? visibleRows[index - 1].rank : nil
                if row.rank == KoalaLeagueRules.promotionRank + 1,
                   previousRank == KoalaLeagueRules.promotionRank {
                    PromotionDivider()
                }
                LeagueStandingRow(row: row) {
                    selectMember(row)
                }
                if index < visibleRows.count - 1 {
                    Divider().overlay(KoalaTheme.cardTrack).padding(.leading, 62)
                }
            }
        }
        .leagueSurface(radius: 30)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sleep rhythm standings")
    }

    private var kobiNote: some View {
        let promoting = userRow.rank <= KoalaLeagueRules.promotionRank
        let userIndex = rows.firstIndex(where: \.isUser) ?? 0
        let rival = userIndex > 0 ? rows[userIndex - 1] : nil
        let xpToPass = rival.map { max(0, $0.xp - userRow.xp + 1) } ?? 0

        return HStack(spacing: 12) {
            Image("KoalaCharacter")
                .resizable()
                .scaledToFit()
                .frame(width: 76, height: 76)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(promoting ? "You’re moving up!" : "One small habit at a time")
                    .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x173e3b))
                Text(
                    promoting
                        ? "Keep your place with tonight’s wind-down and wake challenge."
                        : rival.map { "\(xpToPass) more XP passes \($0.name). A Morning Quest gets you closer." }
                            ?? "You’re leading the grove. Keep your rhythm gentle and steady."
                )
                .font(KoalaTypography.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(hex: 0x5b7b77))
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(hex: 0x80bfb4), lineWidth: 2)
        }
        .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func synchronizeLeagueWeek() {
        let calendar = Calendar.current
        guard let currentStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return }

        if evaluatedWeekStart == 0 {
            evaluatedWeekStart = currentStart.timeIntervalSince1970
            return
        }

        let storedStart = Date(timeIntervalSince1970: evaluatedWeekStart)
        guard currentStart > storedStart else { return }

        if optedIn {
            let previousXP = progression.xp(inWeekContaining: storedStart)
            let previousRank = KoalaLeagueRules.standings(weeklyXP: previousXP).first(where: \.isUser)?.rank ?? Int.max
            if previousRank <= KoalaLeagueRules.promotionRank {
                tierIndex = min(tierIndex + 1, KoalaLeagueTier.allCases.count - 1)
            }
        }
        evaluatedWeekStart = currentStart.timeIntervalSince1970
    }

    private func requestLeagueJoin(unlocked: Bool) {
        guard unlocked, !isJoining else { return }
        Haptics.impact(.medium)

        if isUITestPreview {
            optedIn = true
            synchronizeLeagueWeek()
            return
        }

        guard accountSession.isSignedIn else {
            selectedDestination = .account
            return
        }

        Task {
            await joinLiveLeague()
        }
    }

    @MainActor
    private func joinLiveLeague() async {
        guard accountSession.isSignedIn, !isJoining else { return }
        isJoining = true
        defer { isJoining = false }

        let joined = await liveLeaderboard.connect(
            accountSession: accountSession,
            tier: tier.apiValue,
            displayName: displayName,
            badgeIDs: unlockedBadgeIDs,
            transactions: progression.transactions
        )
        guard joined else { return }

        optedIn = true
        synchronizeLeagueWeek()
    }

    private func selectMember(_ member: KoalaLeaderboardRow) {
        Haptics.impact(.light)
        selectedDestination = .member(member)
    }

    private var liveStatusLabel: String {
        guard accountSession.isSignedIn else {
            return isUITestPreview ? "Preview" : "Sign in"
        }
        guard optedIn else { return "Preview" }
        return liveLeaderboard.connectionState.label
    }

    private var liveStatusColor: Color {
        let state: LiveLeaderboardStore.ConnectionState = accountSession.isSignedIn && optedIn
            ? liveLeaderboard.connectionState
            : .preview
        return switch state {
        case .preview:
            Color(hex: 0x9bb3ae)
        case .connecting:
            Color(hex: 0xd5a72e)
        case .live:
            Color(hex: 0x35a868)
        case .offline:
            Color(hex: 0xe58a73)
        }
    }
}

private struct BouncyBadgeButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if reduceMotion {
            configuration.label
                .onChange(of: configuration.isPressed) { _, isPressed in
                    if isPressed {
                        Haptics.prepare(.medium)
                    }
                }
        } else {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.86 : 1)
                .rotationEffect(.degrees(configuration.isPressed ? -2.5 : 0))
                .offset(y: configuration.isPressed ? 2 : 0)
                .animation(
                    .spring(response: 0.24, dampingFraction: 0.52),
                    value: configuration.isPressed
                )
                .onChange(of: configuration.isPressed) { _, isPressed in
                    if isPressed {
                        Haptics.prepare(.medium)
                    }
                }
        }
    }
}

private struct AnimatedBadgeButton<Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let action: () -> Void
    let label: Label

    @State private var isPopping = false
    @State private var presentationTask: Task<Void, Never>?

    init(
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: animateAndTrigger) {
            label
                .scaleEffect(isPopping && !reduceMotion ? 1.12 : 1)
                .rotationEffect(.degrees(isPopping && !reduceMotion ? 3 : 0))
                .animation(
                    reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.42),
                    value: isPopping
                )
        }
        .buttonStyle(BouncyBadgeButtonStyle())
        .onDisappear {
            presentationTask?.cancel()
        }
    }

    private func animateAndTrigger() {
        presentationTask?.cancel()
        Haptics.impact(.medium)

        guard !reduceMotion else {
            action()
            return
        }

        withAnimation(.spring(response: 0.2, dampingFraction: 0.4)) {
            isPopping = true
        }

        presentationTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 170_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) {
                isPopping = false
            }

            try? await Task.sleep(nanoseconds: 110_000_000)
            guard !Task.isCancelled else { return }
            action()
        }
    }
}

private struct LeagueMiniBadge: View {
    let tier: KoalaLeagueTier

    var body: some View {
        Image(tier.badge.assetName)
            .resizable()
            .scaledToFit()
            .frame(width: 58, height: 58)
            .shadow(color: tier.tint.opacity(0.25), radius: 8, y: 5)
            .accessibilityHidden(true)
    }
}

private struct LeagueBadgePair: View {
    let current: KoalaLeagueTier
    var compact = false

    var body: some View {
        HStack(spacing: -2) {
            LeagueBadgeArtwork(tier: current, size: compact ? 72 : 96)

            Rectangle()
                .fill(Color(hex: 0xacd3cc))
                .frame(width: compact ? 16 : 24, height: 3)

            if let next = current.next {
                LeagueBadgeArtwork(tier: next, size: compact ? 52 : 68, locked: true)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LeagueBadgeArtwork: View {
    let tier: KoalaLeagueTier
    let size: CGFloat
    var locked = false

    var body: some View {
        Image(tier.badge.assetName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .saturation(locked ? 0.08 : 1)
            .opacity(locked ? 0.46 : 1)
            .overlay(alignment: .bottomTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .font(KoalaTypography.system(size: size * 0.17, weight: .black))
                        .foregroundStyle(Color(hex: 0x5d7671))
                        .frame(width: size * 0.34, height: size * 0.34)
                        .background(.white.opacity(0.94), in: Circle())
                        .offset(x: 2, y: 2)
                }
            }
            .shadow(color: tier.tint.opacity(locked ? 0.08 : 0.22), radius: size * 0.10, y: size * 0.06)
            .contentShape(Rectangle())
    }
}

private struct LeagueProgressionTrail: View {
    let current: KoalaLeagueTier

    var body: some View {
        HStack(spacing: 4) {
            ForEach(KoalaLeagueTier.allCases) { tier in
                VStack(spacing: 6) {
                    Image(tier.badge.assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .saturation(tier.rawValue <= current.rawValue ? 1 : 0.05)
                        .opacity(tier.rawValue <= current.rawValue ? 1 : 0.42)
                        .overlay(alignment: .bottomTrailing) {
                            if tier.rawValue > current.rawValue {
                                Image(systemName: "lock.fill")
                                    .font(KoalaTypography.system(size: 8, weight: .black))
                                    .foregroundStyle(Color(hex: 0x5d7671))
                                    .frame(width: 18, height: 18)
                                    .background(.white.opacity(0.94), in: Circle())
                            } else if tier.rawValue < current.rawValue {
                                Image(systemName: "checkmark")
                                    .font(KoalaTypography.system(size: 8, weight: .black))
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(Color(hex: 0x2bb673), in: Circle())
                            }
                        }
                        .shadow(
                            color: tier.rawValue == current.rawValue ? tier.tint.opacity(0.28) : .clear,
                            radius: 7,
                            y: 4
                        )

                    Text(tier.title)
                        .font(KoalaTypography.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(tier.rawValue == current.rawValue ? Color(hex: 0x173e3b) : Color(hex: 0x5b7b77))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("League progression, currently \(current.title)")
    }
}

private struct LeagueStandingRow: View {
    let row: KoalaLeaderboardRow
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text("\(row.rank)")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(row.isUser ? KoalaTheme.iris : KoalaTheme.inkMuted)
                    .frame(width: 24)

                LeagueInitialAvatar(
                    name: row.name,
                    memberID: row.id,
                    isOnline: row.isOnline,
                    isUser: row.isUser,
                    size: 48
                )
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name)
                        .font(KoalaTypography.system(size: 15, weight: .semibold))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(row.isUser ? "That’s you" : (row.isOnline ? "Here now" : "Weekly sleeper"))
                        .font(KoalaTypography.system(size: 10))
                        .foregroundStyle(KoalaTheme.inkSub)
                }

                Spacer(minLength: 4)

                Text("\(row.xp) XP")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(row.isUser ? KoalaTheme.iris : KoalaTheme.inkSub)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(row.isUser ? KoalaTheme.iris.opacity(0.11) : .clear)
            .overlay(alignment: .leading) {
                if row.isUser {
                    Capsule().fill(KoalaTheme.iris).frame(width: 4).padding(.vertical, 8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BouncyLeaderboardRowButtonStyle())
        .accessibilityLabel(
            "Rank \(row.rank), \(row.name), \(row.xp) XP. View member details"
        )
    }
}

private struct BouncyLeaderboardRowButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                reduceMotion || !configuration.isPressed ? 1 : 0.97
            )
            .offset(y: reduceMotion || !configuration.isPressed ? 0 : 2)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.55),
                value: configuration.isPressed
            )
            .onChange(of: configuration.isPressed) { _, isPressed in
                if isPressed {
                    Haptics.prepare(.light)
                }
            }
    }
}

private struct LeagueInitialAvatar: View {
    let name: String
    let memberID: String
    let isOnline: Bool
    let isUser: Bool
    let size: CGFloat

    private let palette: [Color] = [
        Color(hex: 0x4b9fd6),
        Color(hex: 0x6f5bb6),
        Color(hex: 0xd17b68),
        Color(hex: 0x239a84),
        Color(hex: 0xc08b2f),
        Color(hex: 0x9a629a)
    ]

    private var initial: String {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.first.map { String($0).uppercased() } ?? "?"
    }

    private var tint: Color {
        if isUser { return KoalaTheme.iris }
        let value = memberID.unicodeScalars.reduce(0) {
            (($0 &* 31) &+ Int($1.value)) & 0x7fffffff
        }
        return palette[value % palette.count]
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.78), tint],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.6), lineWidth: max(1, size * 0.035))
                }

            Text(initial)
                .font(KoalaTypography.system(size: size * 0.38, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: size, height: size)

            if isOnline {
                Circle()
                    .fill(Color(hex: 0x35c978))
                    .frame(width: size * 0.25, height: size * 0.25)
                    .overlay {
                        Circle()
                            .stroke(Color(hex: 0xf8faf7), lineWidth: max(2, size * 0.045))
                    }
            }
        }
        .frame(width: size, height: size)
    }
}

private struct LeagueMemberDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let member: KoalaLeaderboardRow
    let tier: KoalaLeagueTier

    @State private var entered = false
    @State private var tapped = false
    @State private var presentedBadge: LeagueCollectibleBadge?

    private var showcaseBadges: [LeagueCollectibleBadge] {
        var seen = Set<String>()
        return member.badgeIDs
            .compactMap(LeagueCollectibleBadge.init(rawValue:))
            .filter { !$0.isLeagueCrest }
            .filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("LEAGUE MEMBER")
                    .font(KoalaTypography.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.3)
                    .foregroundStyle(KoalaTheme.inkMuted)

                Spacer()

                Button {
                    Haptics.impact(.light)
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(KoalaTypography.system(size: 13, weight: .black))
                        .foregroundStyle(KoalaTheme.ink)
                        .frame(width: 38, height: 38)
                        .background(.white.opacity(0.82), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close member details")
            }
            .padding(.top, 20)

            HStack(spacing: 16) {
                Button(action: bounceAvatar) {
                    LeagueInitialAvatar(
                        name: member.name,
                        memberID: member.id,
                        isOnline: member.isOnline,
                        isUser: member.isUser,
                        size: 88
                    )
                    .scaleEffect(tapped && !reduceMotion ? 1.12 : 1)
                    .rotationEffect(.degrees(tapped && !reduceMotion ? -3 : 0))
                    .scaleEffect(entered ? 1 : 0.62)
                    .offset(y: entered ? 0 : 20)
                    .opacity(entered ? 1 : 0)
                }
                .buttonStyle(BouncyBadgeButtonStyle())
                .accessibilityLabel("Bounce \(member.name)’s avatar")

                VStack(alignment: .leading, spacing: 5) {
                    Text(member.isUser ? "YOU" : tier.title.uppercased())
                        .font(KoalaTypography.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(tier.tint)

                    Text(member.name)
                        .font(KoalaTypography.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Label(
                        member.isOnline ? "In the grove now" : "Weekly league member",
                        systemImage: member.isOnline ? "circle.fill" : "moon.stars.fill"
                    )
                    .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(member.isOnline ? Color(hex: 0x247e69) : KoalaTheme.inkMuted)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)

            HStack(spacing: 10) {
                memberMetric(
                    value: "#\(member.rank)",
                    label: "Weekly rank",
                    symbol: "trophy.fill"
                )
                memberMetric(
                    value: "\(member.xp)",
                    label: "Rest XP",
                    symbol: "sparkles"
                )
            }
            .padding(.top, 10)

            if !showcaseBadges.isEmpty {
                badgeCase
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            ZStack {
                Color(hex: 0xf8faf7)
                RadialGradient(
                    colors: [tier.tint.opacity(0.14), .clear],
                    center: .top,
                    startRadius: 20,
                    endRadius: 360
                )
            }
            .ignoresSafeArea()
        }
        .sheet(item: $presentedBadge) { badge in
            LeagueBadgeDetailSheet(badge: badge)
                .presentationDetents([.fraction(0.64)])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(36)
                .presentationBackground(Color(hex: 0xf8faf7))
        }
        .task {
            guard !reduceMotion else {
                entered = true
                return
            }
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.44, dampingFraction: 0.5)) {
                entered = true
            }
            try? await Task.sleep(for: .milliseconds(210))
            guard !Task.isCancelled else { return }
            Haptics.impact(.rigid)
        }
        .accessibilityElement(children: .contain)
    }

    private var badgeCase: some View {
        VStack(spacing: 8) {
            HStack {
                Text("BADGE CASE")
                    .font(KoalaTypography.system(size: 10, weight: .black, design: .rounded))
                    .tracking(1.15)
                    .foregroundStyle(KoalaTheme.inkMuted)

                Spacer()

                Text("\(showcaseBadges.count) earned")
                    .font(KoalaTypography.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundStyle(tier.tint)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 9),
                    GridItem(.flexible(), spacing: 9),
                    GridItem(.flexible())
                ],
                spacing: 6
            ) {
                ForEach(showcaseBadges) { badge in
                    Button {
                        Haptics.impact(.medium)
                        presentedBadge = badge
                    } label: {
                        Image(badge.assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 3)
                            .background(
                                badge.tint.opacity(0.075),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(BouncyBadgeButtonStyle())
                    .accessibilityLabel("View \(badge.title) badge")
                    .accessibilityHint("Opens badge details")
                }
            }
        }
        .padding(12)
        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func memberMetric(
        value: String,
        label: String,
        symbol: String
    ) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 13, weight: .black))
                .foregroundStyle(tier.tint)
            Text(value)
                .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
            Text(label)
                .font(KoalaTypography.system(size: 10, weight: .bold))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Color(hex: 0xedf5f1), in: RoundedRectangle(cornerRadius: 16))
    }

    private func bounceAvatar() {
        Haptics.impact(.medium)
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.2, dampingFraction: 0.4)) {
            tapped = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.48)) {
                tapped = false
            }
        }
    }
}

private struct LeagueBadgeDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let badge: LeagueCollectibleBadge

    @State private var entered = false
    @State private var landingPulse = false
    @State private var heroTapPulse = false
    @State private var drifting = false
    @State private var heroTapTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            topBar

            badgeHero
                .padding(.top, 4)

            VStack(spacing: 9) {
                Text(badge.eyebrow.uppercased())
                    .font(KoalaTypography.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(badge.tint)

                Text(badge.title)
                    .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)

                Text(badge.detail)
                    .font(KoalaTypography.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
            }

            Label(badge.collectionLabel, systemImage: "sparkles")
                .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x397265))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color(hex: 0xe7f5ef), in: Capsule())
                .padding(.top, 18)
                .padding(.bottom, 26)
        }
        .padding(.horizontal, 20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            ZStack {
                Color(hex: 0xf8faf7)
                RadialGradient(
                    colors: [badge.tint.opacity(0.13), .clear],
                    center: .top,
                    startRadius: 20,
                    endRadius: 360
                )
            }
            .ignoresSafeArea()
        }
        .task {
            await animateEntrance()
        }
        .onDisappear {
            heroTapTask?.cancel()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(badge.title) badge. \(badge.detail)")
    }

    private var topBar: some View {
        HStack {
            Text("BADGE COLLECTION")
                .font(KoalaTypography.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.3)
                .foregroundStyle(KoalaTheme.inkMuted)

            Spacer()

            Button {
                Haptics.impact(.light)
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(KoalaTypography.system(size: 13, weight: .black))
                    .foregroundStyle(KoalaTheme.ink)
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.82), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close badge details")
        }
        .padding(.top, 8)
    }

    private var badgeHero: some View {
        ZStack {
            Circle()
                .fill(badge.tint.opacity(0.11))
                .frame(width: 250, height: 250)
                .scaleEffect(
                    heroTapPulse && !reduceMotion
                        ? 1.12
                        : (drifting && !reduceMotion ? 1.07 : 0.94)
                )

            Circle()
                .stroke(badge.tint.opacity(0.17), lineWidth: 2)
                .frame(width: 220, height: 220)
                .scaleEffect(
                    heroTapPulse && !reduceMotion
                        ? 0.97
                        : (drifting && !reduceMotion ? 0.96 : 1.06)
                )

            sparkle(size: 17, x: -112, y: -70, delay: 0.08)
            sparkle(size: 12, x: 112, y: -38, delay: 0.22)
            sparkle(size: 14, x: -104, y: 82, delay: 0.34)
            sparkle(size: 10, x: 104, y: 90, delay: 0.46)

            Button(action: bounceHero) {
                Image(badge.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 210, height: 210)
                    .overlay {
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.62), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(width: 54, height: 250)
                        .rotationEffect(.degrees(-18))
                        .offset(x: drifting && !reduceMotion ? 170 : -170)
                        .blendMode(.screen)
                        .mask {
                            Image(badge.assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 210, height: 210)
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(BouncyBadgeButtonStyle())
            .scaleEffect(heroScale)
            .rotationEffect(.degrees(heroRotation))
            .offset(y: entered ? 0 : 24)
            .opacity(entered ? 1 : 0)
            .shadow(color: badge.tint.opacity(0.22), radius: 22, y: 12)
            .accessibilityLabel("Bounce \(badge.title) badge")
        }
        .frame(height: 258)
        .animation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true), value: drifting)
    }

    private func sparkle(size: CGFloat, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        Image(systemName: "sparkle")
            .font(KoalaTypography.system(size: size, weight: .black))
            .foregroundStyle(badge.tint.opacity(0.72))
            .scaleEffect(
                entered
                    ? (heroTapPulse && !reduceMotion ? 1.28 : (drifting && !reduceMotion ? 1.15 : 0.88))
                    : 0.2
            )
            .opacity(entered ? (drifting && !reduceMotion ? 0.92 : 0.55) : 0)
            .offset(x: x, y: y)
            .animation(.spring(response: 0.55, dampingFraction: 0.66).delay(delay), value: entered)
    }

    private var heroScale: CGFloat {
        guard !reduceMotion else { return 1 }
        guard entered else { return 0.52 }
        if heroTapPulse { return 1.1 }
        if landingPulse { return 1.07 }
        return drifting ? 1.018 : 1
    }

    private var heroRotation: Double {
        guard !reduceMotion else { return 0 }
        guard entered else { return -9 }
        if heroTapPulse { return -3 }
        if landingPulse { return 2.2 }
        return drifting ? 1.2 : 0
    }

    private func bounceHero() {
        heroTapTask?.cancel()
        Haptics.impact(.medium)

        guard !reduceMotion else { return }

        withAnimation(.spring(response: 0.2, dampingFraction: 0.38)) {
            heroTapPulse = true
        }

        heroTapTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.32, dampingFraction: 0.46)) {
                heroTapPulse = false
            }
        }
    }

    @MainActor
    private func animateEntrance() async {
        guard !reduceMotion else {
            entered = true
            return
        }

        // Give SwiftUI one committed frame in the hidden state before starting
        // the spring, otherwise a newly presented sheet can skip the transition.
        try? await Task.sleep(nanoseconds: 80_000_000)
        guard !Task.isCancelled else { return }

        withAnimation(.spring(response: 0.46, dampingFraction: 0.52).delay(0.03)) {
            entered = true
            landingPulse = true
        }

        try? await Task.sleep(nanoseconds: 230_000_000)
        guard !Task.isCancelled else { return }

        Haptics.impact(.rigid)
        withAnimation(.spring(response: 0.36, dampingFraction: 0.48)) {
            landingPulse = false
        }

        guard !AppConfiguration.isUITest else { return }
        try? await Task.sleep(nanoseconds: 420_000_000)
        guard !Task.isCancelled else { return }

        withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true).delay(0.55)) {
            drifting = true
        }
    }
}

private struct PromotionDivider: View {
    var body: some View {
        HStack(spacing: 8) {
            line
            Text("Promotion line")
                .font(KoalaTypography.system(size: 8, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(KoalaTheme.iris)
                .textCase(.uppercase)
            line
        }
        .padding(.horizontal, 14)
        .frame(height: 22)
        .background(KoalaTheme.iris.opacity(0.08))
    }

    private var line: some View {
        Rectangle()
            .fill(KoalaTheme.iris.opacity(0.35))
            .frame(height: 1)
            .frame(maxWidth: .infinity)
    }
}

private struct LeagueSurfaceModifier: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(KoalaTheme.cardSurface)
                    .shadow(color: KoalaTheme.nightDeep.opacity(0.15), radius: 22, y: 10)
            }
    }
}

private extension View {
    func leagueSurface(radius: CGFloat) -> some View {
        modifier(LeagueSurfaceModifier(radius: radius))
    }
}
