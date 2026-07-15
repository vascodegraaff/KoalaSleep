import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var reminders: ReminderService
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab: MainTab = .home
    @State private var completedForcedOnboardingThisLaunch = false
    @State private var showingSplash = !AppConfiguration.skipSplash
    @State private var seenUnlockedAchievementIDs: Set<String> = []
    @State private var pendingAchievementUnlocks: [Achievement] = []
    @State private var activeAchievementUnlock: Achievement?
    @State private var didPresentPaywallSnapshot = false

    private var shouldShowOnboarding: Bool {
        !completedForcedOnboardingThisLaunch && (!store.onboardingComplete || AppConfiguration.forceOnboarding)
    }

    private var unlockedAchievements: [Achievement] {
        Achievement.all(for: store).filter(\.isUnlocked)
    }

    private var unlockedAchievementIDs: Set<String> {
        Set(unlockedAchievements.map(\.id))
    }

    private var unlockedAchievementToken: String {
        unlockedAchievements.map(\.id).joined(separator: "|")
    }

    var body: some View {
        ZStack {
            Group {
                if shouldShowOnboarding {
                    OnboardingView {
                        selectedTab = .home
                        completedForcedOnboardingThisLaunch = true
                    }
                } else {
                    mainTabShell
                }
            }
            .opacity(showingSplash ? 0 : 1)

            if showingSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .fullScreenCover(item: $activeAchievementUnlock, onDismiss: presentNextAchievementUnlock) { achievement in
            AchievementUnlockView(
                achievement: achievement,
                onClose: { finishAchievementUnlock(openChallenges: false) },
                onOpenChallenges: { finishAchievementUnlock(openChallenges: true) }
            )
        }
        .sheet(item: $paywalls.activePaywall, onDismiss: {
            Task { await subscriptions.refreshCustomerInfo() }
        }) { context in
            KoalaPaywallView(context: context)
                .environmentObject(subscriptions)
                .environmentObject(paywalls)
        }
        .onAppear {
            seedAchievementUnlockBaselineIfNeeded()
            presentPaywallSnapshotIfNeeded()
        }
        .task {
            guard !AppConfiguration.skipSplash else {
                presentPaywallSnapshotIfNeeded()
                return
            }
            try? await Task.sleep(for: .seconds(1.15))
            withAnimation(.easeInOut(duration: 0.32)) {
                showingSplash = false
            }
            presentPaywallSnapshotIfNeeded()
        }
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
        .onChange(of: subscriptions.hasKoalaPlus) { _, hasKoalaPlus in
            if hasKoalaPlus {
                paywalls.dismiss()
            }
        }
        .onChange(of: unlockedAchievementToken) { _, _ in
            queueNewAchievementUnlocks()
        }
    }

    private func seedAchievementUnlockBaselineIfNeeded() {
        guard seenUnlockedAchievementIDs.isEmpty,
              pendingAchievementUnlocks.isEmpty,
              activeAchievementUnlock == nil
        else {
            return
        }

        seenUnlockedAchievementIDs = unlockedAchievementIDs
    }

    private func presentPaywallSnapshotIfNeeded() {
        guard AppConfiguration.paywallSnapshot,
              !didPresentPaywallSnapshot,
              !shouldShowOnboarding,
              !showingSplash
        else {
            return
        }

        didPresentPaywallSnapshot = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            if AppConfiguration.onboardingPaywallSnapshot {
                paywalls.present(.onboarding, source: .onboarding)
            } else {
                paywalls.present(nil, source: .profile)
            }
        }
    }

    private func queueNewAchievementUnlocks() {
        let newUnlocks = unlockedAchievements.filter { !seenUnlockedAchievementIDs.contains($0.id) }
        guard !newUnlocks.isEmpty else { return }

        seenUnlockedAchievementIDs.formUnion(newUnlocks.map(\.id))
        pendingAchievementUnlocks.append(contentsOf: newUnlocks)
        presentNextAchievementUnlock()
    }

    private func presentNextAchievementUnlock() {
        guard activeAchievementUnlock == nil, !pendingAchievementUnlocks.isEmpty else { return }
        activeAchievementUnlock = pendingAchievementUnlocks.removeFirst()
    }

    private func finishAchievementUnlock(openChallenges: Bool) {
        if openChallenges {
            selectedTab = .profile
        }
        activeAchievementUnlock = nil
    }

    private var mainTabShell: some View {
        ZStack {
            selectedTabView
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear
                .frame(height: 68)
        }
        .overlay(alignment: .bottom) {
            MainPillTabBar(selectedTab: $selectedTab)
                .padding(.horizontal, 24)
                .padding(.bottom, 0)
                .offset(y: 10)
                .transaction { transaction in
                    transaction.animation = nil
                }
        }
    }

    @ViewBuilder
    private var selectedTabView: some View {
        switch selectedTab {
        case .stats:
            StatisticsView()
        case .home:
            DashboardView()
        case .profile:
            AccountView()
        }
    }
}

private enum MainTab: Hashable, CaseIterable {
    case stats
    case home
    case profile

    var title: String {
        switch self {
        case .home: "Home"
        case .stats: "Stats"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "bed.double.fill"
        case .stats: "chart.bar.fill"
        case .profile: "person.crop.circle.fill"
        }
    }
}

private struct MainPillTabBar: View {
    @Binding var selectedTab: MainTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Button {
                    guard selectedTab != tab else { return }
                    Haptics.impact(.light)
                    selectedTab = tab
                } label: {
                    Image(systemName: tab.systemImage)
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(tab == selectedTab ? Color(hex: 0x202124) : Color(hex: 0xc3c4cb))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityIdentifier("tab.\(tab.title)")
                .accessibilityAddTraits(tab == selectedTab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: 272)
        .frame(height: 58)
        .background {
            Capsule(style: .continuous)
                .fill(Color(hex: 0xf1f1f6))
                .shadow(color: .black.opacity(0.12), radius: 14, x: 0, y: 6)
        }
        .overlay {
            Capsule(style: .continuous)
                .stroke(Color.black.opacity(0.07), lineWidth: 1)
        }
    }
}

private struct SplashView: View {
    @State private var isVisible = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    KoalaTheme.nightDeep,
                    KoalaTheme.nightMid,
                    KoalaTheme.background
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                Image("KoalaCharacter")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 180, height: 180)
                    .shadow(color: KoalaTheme.lavender.opacity(0.34), radius: 26, y: 14)
                    .scaleEffect(isVisible ? 1 : 0.94)

                VStack(spacing: 6) {
                    Text("Koala Sleep")
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text("Rest starts here")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
            }
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 10)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.45)) {
                isVisible = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Koala Sleep")
    }
}
