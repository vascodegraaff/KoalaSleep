import SwiftUI

@main
struct KoalaApp: App {
    @StateObject private var store = KoalaStore.makeForLaunch()
    @StateObject private var audioRecorder = SleepAudioRecorder()
    @StateObject private var sleepSoundPlayer = SleepSoundPlayer()
    @StateObject private var reminders = ReminderService()
    @StateObject private var subscriptions = SubscriptionStore()
    @StateObject private var paywalls = PaywallCoordinator()
    @StateObject private var analyticsConsent = AnalyticsConsentController()
    @StateObject private var progression = ProgressionStore.makeForLaunch()
    @StateObject private var wakeAlarms = WakeAlarmStore.makeForLaunch()
    @StateObject private var wakeAlarmCoordinator = WakeAlarmCoordinator()
    @StateObject private var wakeMissionAlarmPlayer = AlarmPlayer()
    @StateObject private var wakeCompletions = WakeCompletionStore()
    @StateObject private var accountSession = AccountSessionController()
    @StateObject private var liveLeaderboard = LiveLeaderboardStore()

    var body: some Scene {
        WindowGroup {
            if let questSnapshot = AppConfiguration.questSnapshotRoute {
                QuestSnapshotHost(route: questSnapshot)
            } else if let achievement = AppConfiguration.achievementSnapshot(in: store) {
                AchievementUnlockView(
                    achievement: achievement,
                    onClose: {},
                    onOpenChallenges: {}
                )
                .preferredColorScheme(.dark)
            } else {
                ContentView()
                    .environmentObject(store)
                    .environmentObject(audioRecorder)
                    .environmentObject(sleepSoundPlayer)
                    .environmentObject(reminders)
                    .environmentObject(subscriptions)
                    .environmentObject(paywalls)
                    .environmentObject(analyticsConsent)
                    .environmentObject(progression)
                    .environmentObject(wakeAlarms)
                    .environmentObject(wakeAlarmCoordinator)
                    .environmentObject(wakeMissionAlarmPlayer)
                    .environmentObject(wakeCompletions)
                    .environmentObject(accountSession)
                    .environmentObject(liveLeaderboard)
                    .preferredColorScheme(
                        !store.onboardingComplete || AppConfiguration.forceOnboarding ? .light : .dark
                    )
                    .task {
                        AnalyticsService.shared.configureForLaunch()
                        subscriptions.configureForLaunch()
                        await accountSession.restoreSession()
                        await subscriptions.updateAccountIdentity(accountSession.user?.id)
                    }
                    .onChange(of: accountSession.user?.id) { _, userID in
                        Task {
                            await subscriptions.updateAccountIdentity(userID)
                        }
                    }
                    .onOpenURL { url in
                        _ = accountSession.handleGoogleRedirect(url)
                    }
            }
        }
    }
}

enum QuestSnapshotRoute: String, Hashable {
    case configuration
    case makeBedConfiguration
    case camera
    case checking
    case failure
    case success
    case makeBedCamera
    case makeBedChecking
    case makeBedFailure
    case makeBedSuccess
    case handstandReady
    case handstandPreparing
    case handstandRecording
    case handstandChecking
    case handstandFailure
    case handstandSuccess

    var missionState: ObjectHuntMissionSnapshotState? {
        switch self {
        case .configuration, .makeBedConfiguration,
             .handstandReady, .handstandPreparing, .handstandRecording,
             .handstandChecking, .handstandFailure, .handstandSuccess:
            nil
        case .camera, .makeBedCamera:
            .camera
        case .checking, .makeBedChecking:
            .checking
        case .failure, .makeBedFailure:
            .failure
        case .success, .makeBedSuccess:
            .success
        }
    }

    var handstandState: HandstandMissionSnapshotState? {
        switch self {
        case .handstandReady:
            .ready
        case .handstandPreparing:
            .preparing
        case .handstandRecording:
            .recording
        case .handstandChecking:
            .checking
        case .handstandFailure:
            .failure
        case .handstandSuccess:
            .success
        case .configuration, .makeBedConfiguration, .camera, .checking,
             .failure, .success, .makeBedCamera, .makeBedChecking,
             .makeBedFailure, .makeBedSuccess:
            nil
        }
    }

    var target: ObjectHuntTarget {
        switch self {
        case .makeBedCamera, .makeBedChecking, .makeBedFailure, .makeBedSuccess:
            .madeBed
        case .configuration, .makeBedConfiguration, .camera, .checking,
             .failure, .success, .handstandReady, .handstandPreparing,
             .handstandRecording, .handstandChecking, .handstandFailure,
             .handstandSuccess:
            .book
        }
    }
}

@MainActor
private struct QuestSnapshotHost: View {
    let route: QuestSnapshotRoute
    @State private var selectedTargets = Set(ObjectHuntTarget.objectHuntCases)
    @State private var missionKind = WakeAlarmMissionKind.makeBed

    var body: some View {
        if route == .configuration {
            ObjectHuntMissionConfigurationView(selectedTargets: $selectedTargets)
                .preferredColorScheme(.dark)
        } else if route == .makeBedConfiguration {
            NavigationStack {
                WakeMissionConfigurationView(
                    missionKind: $missionKind,
                    objectHuntTargets: $selectedTargets
                )
            }
            .preferredColorScheme(.dark)
        } else if let handstandState = route.handstandState {
            HandstandMissionView(snapshotting: handstandState)
                .preferredColorScheme(.light)
        } else if let missionState = route.missionState {
            ObjectHuntMissionView(snapshotting: missionState, target: route.target)
                .preferredColorScheme(.light)
        }
    }
}

enum AppConfiguration {
    static var forceOnboarding: Bool {
        if uiTestFlags.contains("-KOALA_FORCE_ONBOARDING") { return true }
        #if DEBUG
        return Bundle.main.object(forInfoDictionaryKey: "DEBUG_FORCE_ONBOARDING") as? Bool == true
        #else
        return false
        #endif
    }

    // MARK: - UI test / screenshot harness hooks
    //
    // These are driven entirely by launch arguments that only the `figma-app-flow`
    // screenshot harness (KoalaUITests) passes. With no arguments present every flag
    // below is false, so production launches are byte-for-byte unchanged. Keeping the
    // flags here means there is a single, auditable place where the harness can touch
    // app behavior (skip the splash, force/skip onboarding, seed deterministic data).

    private static let uiTestFlags = ProcessInfo.processInfo.arguments

    /// True when the screenshot harness is driving the app.
    static let isUITest = uiTestFlags.contains("-KOALA_UITEST")

    /// Skip the 1.15s splash so the first frame is immediately captureable.
    static var skipSplash: Bool { isUITest && uiTestFlags.contains("-KOALA_SKIP_SPLASH") }

    /// Holds the transient launch artwork for the focused app-flow screenshot.
    /// This is inert unless the UI-test harness explicitly supplies the flag.
    static var holdSplashForSnapshot: Bool {
        isUITest && uiTestFlags.contains("-KOALA_HOLD_SPLASH")
    }

    /// Force the main tab shell (mark onboarding complete) so the live app is reachable.
    static var skipOnboarding: Bool { isUITest && uiTestFlags.contains("-KOALA_SKIP_ONBOARDING") }

    /// Populate deterministic demo nights/habits so data-driven screens render full.
    static var seedDemo: Bool { isUITest && uiTestFlags.contains("-KOALA_SEED_DEMO") }

    /// Freezes Home's time-of-day presentation for deterministic app-flow captures.
    /// Production always returns `nil`, so `DashboardView` continues to follow real time.
    static func homeSnapshotDate(relativeTo date: Date) -> Date? {
        guard isUITest,
              let flagIndex = uiTestFlags.firstIndex(of: "-KOALA_HOME_PHASE"),
              uiTestFlags.indices.contains(flagIndex + 1)
        else {
            return nil
        }

        let hour: Int
        switch uiTestFlags[flagIndex + 1].lowercased() {
        case "day":
            hour = 9
        case "night":
            hour = 21
        default:
            return nil
        }

        return Calendar.current.date(
            bySettingHour: hour,
            minute: 0,
            second: 0,
            of: date
        )
    }

    /// Backdates a newly-started sleep session so the UI harness can exercise the
    /// complete overnight journey without waiting in real time.
    static var sleepJourneyTest: Bool {
        isUITest && uiTestFlags.contains("-KOALA_SLEEP_JOURNEY")
    }

    static var sleepJourneySessionStart: Date {
        Date().addingTimeInterval(-8 * 60 * 60)
    }

    /// Opens the Koala Plus paywall directly for App Store subscription review captures.
    static var paywallSnapshot: Bool {
        isUITest && (
            uiTestFlags.contains("-KOALA_PAYWALL_SNAPSHOT") ||
            uiTestFlags.contains("-KOALA_ONBOARDING_PAYWALL_SNAPSHOT")
        )
    }

    /// Opens the non-dismissible onboarding paywall directly for UI verification.
    static var onboardingPaywallSnapshot: Bool {
        isUITest && uiTestFlags.contains("-KOALA_ONBOARDING_PAYWALL_SNAPSHOT")
    }

    /// Exercises the production subscription-only root gate with deterministic free access.
    static var subscriptionGateTest: Bool {
        isUITest && uiTestFlags.contains("-KOALA_SUBSCRIPTION_GATE_TEST")
    }

    /// Renders deterministic Object Hunt states for the app-flow capture harness.
    /// The production quest still uses the physical rear camera and never enters here.
    static var questSnapshotRoute: QuestSnapshotRoute? {
        guard isUITest,
              let flagIndex = uiTestFlags.firstIndex(of: "-KOALA_QUEST_SNAPSHOT"),
              uiTestFlags.indices.contains(flagIndex + 1)
        else {
            return nil
        }

        return QuestSnapshotRoute(rawValue: uiTestFlags[flagIndex + 1])
    }

    @MainActor
    static func achievementSnapshot(in store: KoalaStore) -> Achievement? {
        guard isUITest,
              let flagIndex = uiTestFlags.firstIndex(of: "-KOALA_ACHIEVEMENT_SNAPSHOT"),
              uiTestFlags.indices.contains(flagIndex + 1)
        else {
            return nil
        }

        let id = uiTestFlags[flagIndex + 1]
        return Achievement.all(for: store).first { $0.id == id }
    }
}
