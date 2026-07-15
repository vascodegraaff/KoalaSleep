import SwiftUI

@main
struct KoalaApp: App {
    @StateObject private var store = KoalaStore.makeForLaunch()
    @StateObject private var audioRecorder = SleepAudioRecorder()
    @StateObject private var sleepSoundPlayer = SleepSoundPlayer()
    @StateObject private var reminders = ReminderService()
    @StateObject private var subscriptions = SubscriptionStore()
    @StateObject private var paywalls = PaywallCoordinator()

    var body: some Scene {
        WindowGroup {
            if let achievement = AppConfiguration.achievementSnapshot(in: store) {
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
                    .preferredColorScheme(.dark)
                    .task {
                        subscriptions.configureForLaunch()
                    }
            }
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

    /// Force the main tab shell (mark onboarding complete) so the live app is reachable.
    static var skipOnboarding: Bool { isUITest && uiTestFlags.contains("-KOALA_SKIP_ONBOARDING") }

    /// Populate deterministic demo nights/habits so data-driven screens render full.
    static var seedDemo: Bool { isUITest && uiTestFlags.contains("-KOALA_SEED_DEMO") }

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
