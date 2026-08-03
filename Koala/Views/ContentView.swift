import SwiftUI

private struct SaferObjectHuntHandoff: Equatable {
    let runID: WakeRunID
    let target: ObjectHuntTarget
}

enum WakeMissionAudioPolicy {
    static let supervisionInterval: Duration = .milliseconds(750)

    static func shouldRing(for state: WakeRunState) -> Bool {
        state == .mission
    }
}

extension WakeQuestVerificationOutcome {
    init(handstandCompletion: HandstandMissionCompletion) {
        switch handstandCompletion.verificationMethod {
        case .manualAttestation:
            self = .manualAttestation
        case .geminiVideo:
            self = .verifiedOnline
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var reminders: ReminderService
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator
    @EnvironmentObject private var analyticsConsent: AnalyticsConsentController
    @EnvironmentObject private var progression: ProgressionStore
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @EnvironmentObject private var wakeAlarmCoordinator: WakeAlarmCoordinator
    @EnvironmentObject private var wakeMissionAlarmPlayer: AlarmPlayer
    @EnvironmentObject private var wakeCompletions: WakeCompletionStore
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var wakeFlowRouter = WakeFlowRouter()
    @StateObject private var achievementPresentations = AchievementPresentationStore.makeForLaunch()
    @State private var selectedTab: MainTab = AppConfiguration.typographyStudyScreen == .profile
        ? .profile
        : .home
    @State private var completedForcedOnboardingThisLaunch = false
    @State private var showingSplash = !AppConfiguration.skipSplash
    @State private var activeAchievementUnlock: Achievement?
    @State private var shouldOpenChallengesBoard = false
    @State private var didPresentPaywallSnapshot = false
    @State private var activeWakeGateway: WakeAlarmRingingPresentation?
    @State private var wakeGatewayAction: WakeAlarmRingingAction?
    @State private var activeWakeMission: WakeRun?
    @State private var activeWakeCheck: WakeCheckPresentation?
    @State private var saferObjectHuntHandoff: SaferObjectHuntHandoff?
    @State private var wakeCompletionPrompt: WakeCompletionPrompt? =
        AppConfiguration.morningCheckInSnapshot ? .snapshot : nil
    @State private var wakeFlowErrorMessage: String?
    @State private var didPrepareWakeAlarms = false
    @State private var isHandlingWakeActivation = false
    @State private var missionGuardWasExpedited = false

    private let subscriptionAccessContext = KoalaPaywallContext(
        source: .subscriptionAccess,
        feature: .onboarding
    )

    private var shouldShowOnboarding: Bool {
        !completedForcedOnboardingThisLaunch && (!store.onboardingComplete || AppConfiguration.forceOnboarding)
    }

    var body: some View {
        ZStack {
            Group {
                if shouldShowOnboarding {
                    OnboardingView {
                        selectedTab = .home
                        completedForcedOnboardingThisLaunch = true
                        presentNextAchievementUnlock()
                    }
                } else if shouldRequireSubscription && !subscriptions.isAccessStatusReady {
                    SubscriptionAccessLoadingView()
                } else if shouldRequireSubscription && !subscriptions.hasKoalaPlus {
                    KoalaPaywallView(context: subscriptionAccessContext)
                } else {
                    mainTabShell
                        .environmentObject(wakeFlowRouter)
                }
            }
            .opacity(showingSplash ? 0 : 1)

            if showingSplash {
                SplashView()
                    .zIndex(1)
            }

            if let wakeGateway = activeWakeGateway {
                WakeAlarmRingingView(
                    presentation: wakeGateway,
                    pendingAction: wakeGatewayAction,
                    onStartMission: {
                        Task { await startWakeMission(from: wakeGateway) }
                    },
                    onSnooze: {
                        Task { await snoozeWakeAlarm(from: wakeGateway) }
                    }
                )
                .task(id: wakeGateway.id) {
                    await superviseWakeGatewayAudio(for: wakeGateway)
                }
                .transition(.opacity)
                .zIndex(3)
            }
        }
        .fullScreenCover(item: $activeAchievementUnlock, onDismiss: presentNextAchievementUnlock) { achievement in
            AchievementUnlockView(
                achievement: achievement,
                onClose: { finishAchievementUnlock(openChallenges: false) },
                onOpenChallenges: { finishAchievementUnlock(openChallenges: true) }
            )
        }
        .fullScreenCover(item: $activeWakeMission) { wakeRun in
            wakeMissionView(for: wakeRun)
                .task(id: wakeRun.id) {
                    await superviseWakeMissionAudio(for: wakeRun)
                }
        }
        .fullScreenCover(item: $activeWakeCheck) { wakeCheck in
            WakeCheckView(
                presentation: wakeCheck,
                onCompleted: {
                    completeWakeCheck(wakeCheck)
                },
                onEmergency: {
                    endWakeCheckWithEmergency(wakeCheck)
                }
            )
            .task(id: wakeCheck.id) {
                await superviseWakeCheckAudio(for: wakeCheck)
            }
        }
        .sheet(item: $wakeCompletionPrompt) { prompt in
            MorningCheckInSheet(
                prompt: prompt,
                onCheckIn: { energy in
                    completeMorningCheckIn(prompt: prompt, energy: energy)
                },
                onSkip: {
                    skipMorningCheckIn(prompt)
                }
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
            presentPaywallSnapshotIfNeeded()
        }
        .alert(
            "Wake-up alarm",
            isPresented: Binding(
                get: { wakeFlowErrorMessage != nil },
                set: { if !$0 { wakeFlowErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { wakeFlowErrorMessage = nil }
        } message: {
            Text(wakeFlowErrorMessage ?? "Please try again.")
        }
        .task {
            guard !AppConfiguration.skipSplash else {
                analyticsConsent.prepareForLaunch()
                presentPaywallSnapshotIfNeeded()
                return
            }
            // The app-flow capture harness holds this transient state long enough to
            // take a deterministic screenshot. Production never receives this flag.
            guard !AppConfiguration.holdSplashForSnapshot else { return }
            try? await Task.sleep(for: .seconds(1.15))
            showingSplash = false
            analyticsConsent.prepareForLaunch()
            presentPaywallSnapshotIfNeeded()
        }
        .alert("Share app analytics?", isPresented: $analyticsConsent.shouldShowPrompt) {
            Button("Don’t Allow", role: .cancel) {
                analyticsConsent.decline()
            }
            Button("Allow") {
                analyticsConsent.accept()
            }
        } message: {
            Text("Help improve Koala by sharing optional product analytics. With your permission, Koala includes category-only answers used for attribution, such as how you found Koala and optional gender. It never sends sleep notes, times, free-text answers, names, or audio to Mixpanel.")
        }
        .task {
            await prepareWakeAlarmsIfNeeded()
        }
        .task(id: subscriptions.shouldDisableAlarmsForExpiredSubscription) {
            await disableWakeAlarmsForExpiredSubscriptionIfNeeded()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await subscriptions.refreshCustomerInfo()
            await disableWakeAlarmsForExpiredSubscriptionIfNeeded()
        }
        // The legacy sleep settings now own only the optional bedtime reminder.
        // Morning wake-ups are registered through AlarmKit from WakeAlarmStore.
        .onChange(of: store.alarmSettings) { _, settings in
            Task {
                await reminders.scheduleBedtimeReminder(for: settings)
            }
        }
        // Coming back to the app: if a session was left running past its wake time
        // (backgrounded overnight and reopened), save that night so its data isn't lost.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    resumeActiveWakeAudioIfNeeded()
                    if missionGuardWasExpedited, let wakeGateway = activeWakeGateway {
                        missionGuardWasExpedited = false
                        await wakeAlarmCoordinator.renewMissionGuardLease(
                            for: wakeGateway.alarm
                        )
                    } else if missionGuardWasExpedited,
                              let wakeCheck = activeWakeCheck {
                        missionGuardWasExpedited = false
                        await wakeAlarmCoordinator.renewWakeCheckGuardLease(
                            for: wakeCheck.run
                        )
                    } else if missionGuardWasExpedited,
                              let run = activeWakeMission ?? wakeAlarms.activeWakeRun {
                        missionGuardWasExpedited = false
                        await wakeAlarmCoordinator.restoreMissionGuard(for: run)
                    }
                    await handleWakeActivation()
                    if activeWakeMission == nil,
                       activeWakeGateway == nil,
                       activeWakeCheck == nil {
                        let activeSessionStartedAt = store.activeSession?.startDate
                        let unlockedAchievementIDsBefore = currentUnlockedAchievementIDs
                        store.finalizeAbandonedSessionIfNeeded()
                        reconcileWakeRewardsAndPresentation()
                        if let activeSessionStartedAt, store.activeSession == nil {
                            recordCompletedNightAchievements(
                                completionID: XPSourceEventID.sleepSession(
                                    startedAt: activeSessionStartedAt
                                ).rawValue,
                                unlockedAchievementIDsBefore: unlockedAchievementIDsBefore,
                                unlockedAchievementIDsAfter: currentUnlockedAchievementIDs
                            )
                        }
                        await wakeAlarmCoordinator.synchronize(wakeAlarms.alarms)
                        await restorePendingWakeChecks()
                        await handleWakeActivation()
                    }
                }
            } else if let wakeCheck = activeWakeCheck {
                wakeMissionAlarmPlayer.resumeRingingIfNeeded()
                if !missionGuardWasExpedited {
                    missionGuardWasExpedited = true
                    Task {
                        await wakeAlarmCoordinator.expediteWakeCheckGuard(
                            for: wakeCheck.run
                        )
                    }
                }
            } else if let wakeGateway = activeWakeGateway {
                wakeMissionAlarmPlayer.resumeRingingIfNeeded()
                if !missionGuardWasExpedited {
                    missionGuardWasExpedited = true
                    Task {
                        await wakeAlarmCoordinator.expediteMissionGuard(
                            for: wakeGateway.alarm
                        )
                    }
                }
            } else if let run = activeWakeMission ?? wakeAlarms.activeWakeRun {
                // Reassert playback during the active-to-background transition. With
                // Koala's audio background mode this keeps the alarm audible after the
                // user leaves the app, while the persisted quest remains unfinished.
                wakeMissionAlarmPlayer.resumeRingingIfNeeded()
                if !missionGuardWasExpedited {
                    missionGuardWasExpedited = true
                    Task {
                        await wakeAlarmCoordinator.expediteMissionGuard(for: run)
                    }
                }
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: PendingWakeRouteSignalStore.didChangeNotification
            )
        ) { _ in
            Task { await handleWakeActivation() }
        }
        .onChange(of: subscriptions.hasKoalaPlus) { _, hasKoalaPlus in
            if hasKoalaPlus {
                paywalls.dismiss()
                presentNextAchievementUnlock()
            }
        }
        .onChange(of: showingSplash) { _, isShowingSplash in
            if !isShowingSplash {
                presentNextAchievementUnlock()
            }
        }
        .onChange(of: wakeFlowRouter.completedNightAchievementRequest) { _, request in
            guard let request else { return }
            recordCompletedNightAchievements(
                completionID: request.completionID,
                unlockedAchievementIDsBefore: request.unlockedAchievementIDsBefore,
                unlockedAchievementIDsAfter: request.unlockedAchievementIDsAfter
            )
            wakeFlowRouter.consumeCompletedNightAchievementRequest()
            presentNextAchievementUnlock()
        }
        .onChange(of: wakeFlowRouter.sleepFlowDismissalCount) { _, _ in
            presentNextAchievementUnlock()
        }
    }

    private var shouldRequireSubscription: Bool {
        // UI tests have explicit paywall launch flags and otherwise need deterministic
        // access to the screens they verify. Production builds always enforce access.
        !AppConfiguration.isUITest || AppConfiguration.subscriptionGateTest
    }

    private func disableWakeAlarmsForExpiredSubscriptionIfNeeded() async {
        guard subscriptions.shouldDisableAlarmsForExpiredSubscription else { return }

        let disabledAlarms: [WakeAlarm]
        do {
            disabledAlarms = try wakeAlarms.disableAllEnabledAlarms()
        } catch {
            wakeFlowErrorMessage =
                "Koala Plus ended, but Koala could not disable your saved alarms. \(error.localizedDescription)"
            return
        }

        guard !disabledAlarms.isEmpty else { return }

        var systemCancellationFailed = false
        for alarm in disabledAlarms {
            do {
                try await wakeAlarmCoordinator.apply(alarm)
            } catch {
                systemCancellationFailed = true
            }
        }

        // A failed individual cancellation gets one full reconciliation retry. The
        // local definitions are already disabled, so this can only remove stale system
        // registrations; it cannot recreate the expired subscriber's alarms.
        if systemCancellationFailed {
            await wakeAlarmCoordinator.synchronize(wakeAlarms.alarms)
            if let message = wakeAlarmCoordinator.lastErrorMessage {
                wakeFlowErrorMessage =
                    "Koala Plus ended. Your alarms are disabled in Koala, but a system alarm could not be removed. \(message)"
            }
        }
    }

    private func prepareWakeAlarmsIfNeeded() async {
        guard !didPrepareWakeAlarms else { return }
        didPrepareWakeAlarms = true

        // Remove any notification-era wake requests left by a previous build. Bedtime
        // reminders remain separate and continue to use ReminderService.
        reminders.cancelWakeAlarm()

        do {
            try wakeAlarms.migrateLegacyAlarmIfNeeded(from: store.alarmSettings)
        } catch {
            wakeFlowErrorMessage = error.localizedDescription
        }

        await wakeAlarmCoordinator.synchronize(wakeAlarms.alarms)
        await restorePendingWakeChecks()
        await handleWakeActivation()
        await restorePendingWakeChecks()
    }

    private func handleWakeActivation() async {
        guard !isHandlingWakeActivation,
              activeWakeMission == nil,
              activeWakeGateway == nil,
              activeWakeCheck == nil
        else {
            return
        }
        isHandlingWakeActivation = true
        defer { isHandlingWakeActivation = false }

        if let pendingRun = wakeAlarms.activeWakeRun {
            do {
                await wakeAlarmCoordinator.ensureMissionGuard(for: pendingRun)
                try presentWakeMission(for: pendingRun)
            } catch {
                wakeFlowErrorMessage = error.localizedDescription
            }
            return
        }

        do {
            while let signal = try await PendingWakeRouteSignalStore.shared.peekNext() {
                if let runID = WakeCheckRoute.runID(from: signal.missionID) {
                    guard let run = wakeAlarms.wakeRun(withID: runID),
                          let completion = wakeCompletions.record(for: runID),
                          let wakeCheck = completion.wakeCheck,
                          wakeCheck.state == .pending
                    else {
                        if let run = wakeAlarms.wakeRun(withID: runID) {
                            await wakeAlarmCoordinator.endWakeCheck(for: run)
                        }
                        try await PendingWakeRouteSignalStore.shared.acknowledge(
                            signalID: signal.id
                        )
                        continue
                    }

                    _ = await wakeAlarmCoordinator.renewWakeCheckGuardLease(for: run)
                    presentWakeCheck(
                        WakeCheckPresentation(
                            signalID: signal.id,
                            run: run,
                            record: wakeCheck
                        )
                    )
                    return
                }

                let alarmID = AlarmID(signal.alarmID)
                guard let alarm = wakeAlarms.alarm(withID: alarmID) else {
                    try await PendingWakeRouteSignalStore.shared.acknowledge(signalID: signal.id)
                    continue
                }
                if wakeAlarms.recentlyFinishedWakeRun(
                    for: alarmID,
                    near: signal.createdAt
                ) != nil {
                    await wakeAlarmCoordinator.endMissionGuard(for: alarmID)
                    await wakeAlarmCoordinator.stopAlertingOccurrence(id: alarmID)
                    try await PendingWakeRouteSignalStore.shared.acknowledge(signalID: signal.id)
                    continue
                }
                presentWakeGateway(
                    WakeAlarmRingingPresentation(
                        alarm: alarm,
                        signal: signal
                    )
                )
                return
            }
        } catch {
            wakeFlowErrorMessage = error.localizedDescription
            return
        }

        await wakeAlarmCoordinator.refreshAuthorizationStatus()
        for registration in await wakeAlarmCoordinator.alertingWakeChecks() {
            guard let run = wakeAlarms.wakeRun(withID: registration.runID),
                  let completion = wakeCompletions.record(for: registration.runID),
                  let wakeCheck = completion.wakeCheck,
                  wakeCheck.state == .pending
            else {
                continue
            }
            _ = await wakeAlarmCoordinator.renewWakeCheckGuardLease(for: run)
            presentWakeCheck(
                WakeCheckPresentation(
                    signalID: nil,
                    run: run,
                    record: wakeCheck
                )
            )
            return
        }

        if let alertingAlarmID = await wakeAlarmCoordinator.alertingAlarmIDs().first,
           let alarm = wakeAlarms.alarm(withID: alertingAlarmID) {
            presentWakeGateway(
                WakeAlarmRingingPresentation(
                    recovering: alarm,
                    alertAlarmID: alertingAlarmID.rawValue
                )
            )
            return
        }

        reconcileWakeRewardsAndPresentation()
    }

    private func resumeActiveWakeAudioIfNeeded() {
        let soundID: String
        if let wakeCheck = activeWakeCheck {
            soundID = wakeCheck.run.sound.soundID.rawValue
        } else if let wakeGateway = activeWakeGateway {
            soundID = wakeGateway.alarm.sound.soundID.rawValue
        } else if let run = activeWakeMission ?? wakeAlarms.activeWakeRun {
            soundID = run.sound.soundID.rawValue
        } else {
            return
        }
        let sound = AlarmSound.option(for: soundID)
        wakeMissionAlarmPlayer.start(sound: sound)
    }

    private func restorePendingWakeChecks() async {
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        let pendingCompletions = wakeCompletions.pendingWakeChecks(since: cutoff)
        await wakeAlarmCoordinator.reconcileWakeCheckRegistrations(
            keeping: Set(pendingCompletions.map(\.runID))
        )

        for completion in pendingCompletions {
            guard let wakeCheck = completion.wakeCheck,
                  let run = wakeAlarms.wakeRun(withID: completion.runID)
            else {
                wakeCompletions.markWakeCheckSchedulingFailed(runID: completion.runID)
                continue
            }

            do {
                try await wakeAlarmCoordinator.scheduleWakeCheck(
                    for: run,
                    record: wakeCheck
                )
            } catch {
                wakeFlowErrorMessage = error.localizedDescription
            }
        }
    }

    private func superviseWakeGatewayAudio(
        for presentation: WakeAlarmRingingPresentation
    ) async {
        let sound = AlarmSound.option(
            for: presentation.alarm.sound.soundID.rawValue
        )
        let clock = ContinuousClock()
        let renewalInterval = Duration.seconds(
            WakeMissionGuardController.foregroundLeaseRenewalInterval
        )
        var nextGuardRenewal = clock.now

        while !Task.isCancelled,
              activeWakeGateway?.id == presentation.id {
            wakeMissionAlarmPlayer.start(sound: sound)

            if scenePhase == .active, clock.now >= nextGuardRenewal {
                _ = await wakeAlarmCoordinator.renewMissionGuardLease(
                    for: presentation.alarm
                )
                nextGuardRenewal = clock.now.advanced(by: renewalInterval)
            }

            do {
                try await Task.sleep(
                    for: WakeMissionAudioPolicy.supervisionInterval
                )
            } catch {
                return
            }
        }
    }

    /// The AlarmKit presentation hands audio ownership to Koala when the quest opens.
    /// Keep checking the real AVAudioPlayer while that persisted run remains in
    /// `.mission`; this recovers from an interruption or route reset that does not
    /// deliver a usable resume notification. The task is cancelled with the cover.
    private func superviseWakeMissionAudio(for wakeRun: WakeRun) async {
        let sound = AlarmSound.option(for: wakeRun.sound.soundID.rawValue)
        let clock = ContinuousClock()
        let renewalInterval = Duration.seconds(
            WakeMissionGuardController.foregroundLeaseRenewalInterval
        )
        var nextGuardRenewal = clock.now.advanced(by: renewalInterval)

        while !Task.isCancelled {
            guard let persistedRun = wakeAlarms.wakeRun(withID: wakeRun.id),
                  WakeMissionAudioPolicy.shouldRing(for: persistedRun.state)
            else {
                return
            }

            wakeMissionAlarmPlayer.start(sound: sound)

            if scenePhase == .active, clock.now >= nextGuardRenewal {
                _ = await wakeAlarmCoordinator.renewMissionGuardLease(
                    for: persistedRun
                )
                nextGuardRenewal = clock.now.advanced(by: renewalInterval)
            }

            do {
                try await Task.sleep(
                    for: WakeMissionAudioPolicy.supervisionInterval
                )
            } catch {
                return
            }
        }
    }

    private func superviseWakeCheckAudio(
        for presentation: WakeCheckPresentation
    ) async {
        let sound = AlarmSound.option(for: presentation.run.sound.soundID.rawValue)
        let clock = ContinuousClock()
        let renewalInterval = Duration.seconds(
            WakeMissionGuardController.foregroundLeaseRenewalInterval
        )
        var nextGuardRenewal = clock.now

        while !Task.isCancelled,
              activeWakeCheck?.id == presentation.id,
              wakeCompletions.record(for: presentation.run.id)?.wakeCheck?.state == .pending {
            wakeMissionAlarmPlayer.start(sound: sound)

            if scenePhase == .active, clock.now >= nextGuardRenewal {
                _ = await wakeAlarmCoordinator.renewWakeCheckGuardLease(
                    for: presentation.run
                )
                nextGuardRenewal = clock.now.advanced(by: renewalInterval)
            }

            do {
                try await Task.sleep(
                    for: WakeMissionAudioPolicy.supervisionInterval
                )
            } catch {
                return
            }
        }
    }

    private func presentWakeMission(for pendingRun: WakeRun) throws {
        let run: WakeRun
        switch pendingRun.state {
        case .scheduled, .ringing:
            run = try wakeAlarms.beginMission(
                for: pendingRun.alarmID,
                scheduledFor: pendingRun.scheduledFor
            )
        case .mission:
            run = pendingRun
        case .complete, .emergency:
            return
        }

        selectedTab = .home
        activeAchievementUnlock = nil
        activeWakeGateway = nil
        wakeGatewayAction = nil
        wakeCompletionPrompt = nil
        paywalls.dismiss()
        let sound = AlarmSound.option(for: run.sound.soundID.rawValue)
        wakeMissionAlarmPlayer.start(sound: sound)
        saferObjectHuntHandoff = nil
        activeWakeMission = run
    }

    private func presentWakeGateway(
        _ presentation: WakeAlarmRingingPresentation
    ) {
        showingSplash = false
        selectedTab = .home
        activeAchievementUnlock = nil
        wakeCompletionPrompt = nil
        paywalls.dismiss()
        saferObjectHuntHandoff = nil
        wakeGatewayAction = nil
        let sound = AlarmSound.option(
            for: presentation.alarm.sound.soundID.rawValue
        )
        wakeMissionAlarmPlayer.start(sound: sound)
        activeWakeGateway = presentation
    }

    private func presentWakeCheck(_ presentation: WakeCheckPresentation) {
        showingSplash = false
        selectedTab = .home
        activeAchievementUnlock = nil
        activeWakeGateway = nil
        wakeGatewayAction = nil
        wakeCompletionPrompt = nil
        paywalls.dismiss()
        saferObjectHuntHandoff = nil
        let sound = AlarmSound.option(for: presentation.run.sound.soundID.rawValue)
        wakeMissionAlarmPlayer.start(sound: sound)
        activeWakeCheck = presentation
    }

    private func startWakeMission(
        from presentation: WakeAlarmRingingPresentation
    ) async {
        guard activeWakeGateway?.id == presentation.id,
              wakeGatewayAction == nil
        else {
            return
        }

        wakeGatewayAction = .startingMission
        do {
            let run = try wakeAlarms.beginMission(
                for: presentation.alarm.id,
                scheduledFor: presentation.firedAt,
                at: Date()
            )
            await wakeAlarmCoordinator.ensureMissionGuard(for: run)
            if let signalID = presentation.signalID {
                _ = try? await PendingWakeRouteSignalStore.shared.acknowledge(
                    signalID: signalID
                )
            }
            missionGuardWasExpedited = false
            try presentWakeMission(for: run)
        } catch {
            wakeGatewayAction = nil
            wakeFlowErrorMessage = error.localizedDescription
        }
    }

    private func snoozeWakeAlarm(
        from presentation: WakeAlarmRingingPresentation
    ) async {
        guard activeWakeGateway?.id == presentation.id,
              wakeGatewayAction == nil,
              let snoozesRemaining = presentation.snoozesRemaining
        else {
            return
        }

        wakeGatewayAction = .snoozing
        do {
            try await wakeAlarmCoordinator.snoozeFromWakeScreen(
                alarm: presentation.alarm,
                alertAlarmID: presentation.alertAlarmID,
                missionID: presentation.missionID,
                snoozesRemaining: snoozesRemaining
            )
            if let signalID = presentation.signalID {
                _ = try? await PendingWakeRouteSignalStore.shared.acknowledge(
                    signalID: signalID
                )
            }
            wakeMissionAlarmPlayer.stop()
            activeWakeGateway = nil
            wakeGatewayAction = nil
            missionGuardWasExpedited = false
            await handleWakeActivation()
        } catch {
            wakeGatewayAction = nil
            wakeFlowErrorMessage = error.localizedDescription
        }
    }

    @ViewBuilder
    private func wakeMissionView(for wakeRun: WakeRun) -> some View {
        switch wakeRun.wakeMission {
        case .objectHunt, .makeBed:
            ObjectHuntMissionView(
                wakeRun: wakeRun,
                onMissionCompleted: { verificationOutcome in
                    finishWakeMission(
                        runID: wakeRun.id,
                        verificationOutcome: verificationOutcome
                    )
                }
            )

        case let .handstand(configuration):
            if let handoff = saferObjectHuntHandoff,
               handoff.runID == wakeRun.id {
                ObjectHuntMissionView(
                    saferFallbackFor: wakeRun.id,
                    target: handoff.target,
                    onMissionCompleted: { verificationOutcome in
                        finishWakeMission(
                            runID: wakeRun.id,
                            verificationOutcome: verificationOutcome
                        )
                    }
                )
            } else {
                HandstandMissionView(
                    configuration: configuration,
                    onCompleted: { completion in
                        finishWakeMission(
                            runID: wakeRun.id,
                            verificationOutcome: WakeQuestVerificationOutcome(
                                handstandCompletion: completion
                            )
                        )
                    },
                    onSaferMissionRequested: {
                        requestSaferObjectHunt(for: wakeRun)
                    }
                )
            }
        }
    }

    private func requestSaferObjectHunt(for wakeRun: WakeRun) {
        guard activeWakeMission?.id == wakeRun.id,
              case .handstand = wakeRun.wakeMission else {
            return
        }

        // Product has not added a persisted handstand fallback pool yet. Keep this
        // provisional policy local: Book is stable and familiar, the original run
        // remains in `.mission`, and its alarm continues until this fallback succeeds.
        let sound = AlarmSound.option(for: wakeRun.sound.soundID.rawValue)
        wakeMissionAlarmPlayer.start(sound: sound)
        saferObjectHuntHandoff = SaferObjectHuntHandoff(
            runID: wakeRun.id,
            target: .book
        )
    }

    private func finishWakeMission(
        runID: WakeRunID,
        verificationOutcome: WakeQuestVerificationOutcome
    ) {
        do {
            let run = try wakeAlarms.completeMission(
                runID: runID,
                verificationOutcome: verificationOutcome
            )
            wakeMissionAlarmPlayer.stop()
            saferObjectHuntHandoff = nil

            let sourceEventID = XPSourceEventID.wakeMission(runID: runID)
            let previouslyAwardedXP = progression.awardedXP(sourceEventID: sourceEventID)
            let missionAwardedXP: Int
            if verificationOutcome.awardsQuestXP {
                let award = progression.award(
                    .wakeMission,
                    sourceEventID: sourceEventID,
                    at: run.finishedAt ?? Date()
                )
                missionAwardedXP = previouslyAwardedXP ?? award.awardedXP
            } else {
                missionAwardedXP = previouslyAwardedXP ?? 0
            }
            let finishedAt = run.finishedAt ?? Date()
            let wakeCheck = run.wakeCheckDelay.map { delay in
                WakeCheckRecord(
                    scheduledFor: finishedAt.addingTimeInterval(delay.duration),
                    challenge: WakeCheckChallenge.make(for: run.id)
                )
            }
            let completion = wakeCompletions.recordCompletion(
                runID: run.id,
                missionAwardedXP: missionAwardedXP,
                shouldOpenSleepSummary: run.isSleepTrackingEnabled && store.activeSession != nil,
                wakeCheck: wakeCheck,
                at: finishedAt
            )

            Task { @MainActor in
                if let wakeCheck = completion.wakeCheck,
                   wakeCheck.state == .pending {
                    do {
                        try await wakeAlarmCoordinator.scheduleWakeCheck(
                            for: run,
                            record: wakeCheck
                        )
                    } catch {
                        wakeCompletions.markWakeCheckSchedulingFailed(runID: run.id)
                        wakeFlowErrorMessage =
                            "Your quest is complete, but Wake Check could not be scheduled. "
                            + error.localizedDescription
                    }
                }
                await wakeAlarmCoordinator.endMissionGuard(for: run.alarmID)
                await wakeAlarmCoordinator.stopAlertingOccurrence(id: run.alarmID)
                activeWakeMission = nil
                try? await Task.sleep(for: .milliseconds(300))
                // Alarm missions always outrank the optional morning prompt. Drain a
                // second simultaneous alarm immediately; reconciliation will restore
                // this persisted prompt after all required missions are complete.
                await handleWakeActivation()
            }
        } catch {
            wakeFlowErrorMessage = error.localizedDescription
        }
    }

    private func completeWakeCheck(_ presentation: WakeCheckPresentation) {
        guard activeWakeCheck?.id == presentation.id else { return }
        wakeCompletions.completeWakeCheck(runID: presentation.run.id)
        progression.award(
            .wakeCheck,
            sourceEventID: .wakeCheck(runID: presentation.run.id)
        )
        finishWakeCheck(presentation)
    }

    private func endWakeCheckWithEmergency(
        _ presentation: WakeCheckPresentation
    ) {
        guard activeWakeCheck?.id == presentation.id else { return }
        wakeCompletions.endWakeCheckWithEmergency(runID: presentation.run.id)
        finishWakeCheck(presentation)
    }

    private func finishWakeCheck(_ presentation: WakeCheckPresentation) {
        wakeMissionAlarmPlayer.stop()
        activeWakeCheck = nil
        missionGuardWasExpedited = false
        selectedTab = .home

        Task { @MainActor in
            if let signalID = presentation.signalID {
                _ = try? await PendingWakeRouteSignalStore.shared.acknowledge(
                    signalID: signalID
                )
            }
            await wakeAlarmCoordinator.endWakeCheck(for: presentation.run)
            try? await Task.sleep(for: .milliseconds(300))
            await handleWakeActivation()
        }
    }

    private func completeMorningCheckIn(
        prompt: WakeCompletionPrompt,
        energy: Int
    ) {
        guard (1...5).contains(energy) else { return }
        wakeCompletions.answerCheckIn(runID: prompt.run.id, energy: energy)
        progression.award(
            .morningCheckIn,
            sourceEventID: .morningCheckIn(runID: prompt.run.id)
        )
        finishWakeCompletionPrompt(prompt)
    }

    private func skipMorningCheckIn(_ prompt: WakeCompletionPrompt) {
        wakeCompletions.skipCheckIn(runID: prompt.run.id)
        finishWakeCompletionPrompt(prompt)
    }

    private func finishWakeCompletionPrompt(_ prompt: WakeCompletionPrompt) {
        wakeCompletionPrompt = nil
        selectedTab = .home

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            await handleWakeActivation()
            guard activeWakeMission == nil,
                  activeWakeGateway == nil,
                  activeWakeCheck == nil
            else {
                return
            }
            if prompt.shouldOpenSleepSummary {
                wakeFlowRouter.requestSleepSummary(for: prompt.run.id)
            } else {
                reconcileWakeRewardsAndPresentation()
            }
        }
    }

    private func reconcileWakeRewardsAndPresentation() {
        let now = Date()
        let recentCutoff = now.addingTimeInterval(-24 * 60 * 60)

        for run in wakeAlarms.state.wakeRuns where run.state == .complete {
            let existingRecord = wakeCompletions.record(for: run.id)
            guard let finishedAt = run.finishedAt,
                  finishedAt >= recentCutoff || existingRecord != nil
            else {
                continue
            }

            let missionSource = XPSourceEventID.wakeMission(runID: run.id)
            let priorMissionXP = progression.awardedXP(sourceEventID: missionSource)
            let missionAwardedXP: Int
            if run.awardsQuestXP {
                let missionResult = progression.award(
                    .wakeMission,
                    sourceEventID: missionSource,
                    at: finishedAt
                )
                missionAwardedXP = priorMissionXP ?? missionResult.awardedXP
            } else {
                missionAwardedXP = priorMissionXP ?? 0
            }

            let record: WakeCompletionRecord?
            if finishedAt >= recentCutoff {
                record = wakeCompletions.recordCompletion(
                    runID: run.id,
                    missionAwardedXP: missionAwardedXP,
                    shouldOpenSleepSummary: run.isSleepTrackingEnabled && store.activeSession != nil,
                    wakeCheck: run.wakeCheckDelay.map { delay in
                        WakeCheckRecord(
                            scheduledFor: finishedAt.addingTimeInterval(delay.duration),
                            challenge: WakeCheckChallenge.make(for: run.id)
                        )
                    },
                    at: finishedAt
                )
            } else {
                record = existingRecord
            }

            let didAnswerCheckIn: Bool
            if let record, case .answered = record.checkInState {
                didAnswerCheckIn = true
            } else {
                didAnswerCheckIn = false
            }

            if didAnswerCheckIn {
                progression.award(
                    .morningCheckIn,
                    sourceEventID: .morningCheckIn(runID: run.id)
                )
            }

            if record?.wakeCheck?.state == .completed {
                progression.award(
                    .wakeCheck,
                    sourceEventID: .wakeCheck(runID: run.id)
                )
            }

            guard run.isSleepTrackingEnabled,
                  let night = matchingTrackedNight(for: run)
            else {
                continue
            }

            progression.award(
                .sleepTracking,
                sourceEventID: .sleepSession(startedAt: night.bedtime),
                at: night.wakeTime
            )
            if didAnswerCheckIn {
                progression.award(
                    .completeNightBonus,
                    sourceEventID: .completeNight(runID: run.id),
                    at: night.wakeTime
                )
            }
        }

        if let firstVerifiedWakeQuest = wakeAlarms.state.wakeRuns
            .filter({ $0.state == .complete && $0.awardsQuestXP })
            .min(by: {
                ($0.finishedAt ?? $0.createdAt) < ($1.finishedAt ?? $1.createdAt)
            }) {
            achievementPresentations.recordUnlockEvent(
                eventID: "wake-quest:\(firstVerifiedWakeQuest.id.rawValue.uuidString)",
                achievementIDs: ["first-wake-quest"]
            )
        }

        guard activeWakeMission == nil,
              activeWakeGateway == nil,
              activeWakeCheck == nil,
              wakeCompletionPrompt == nil
        else {
            return
        }

        if let record = wakeCompletions.pendingCheckIn(since: recentCutoff),
           let run = wakeAlarms.wakeRun(withID: record.runID) {
            paywalls.dismiss()
            wakeCompletionPrompt = makeWakeCompletionPrompt(record: record, run: run)
            return
        }

        if let record = wakeCompletions.pendingSleepSummary(since: recentCutoff) {
            selectedTab = .home
            wakeFlowRouter.requestSleepSummary(for: record.runID)
            return
        }

        presentNextAchievementUnlock()
    }

    private func makeWakeCompletionPrompt(
        record: WakeCompletionRecord,
        run: WakeRun
    ) -> WakeCompletionPrompt {
        let availableCheckInXP = min(
            XPRewardKind.morningCheckIn.xpValue,
            max(0, XPProgressionRules.maximumXPPerDay - progression.xp(on: Date()))
        )
        return WakeCompletionPrompt(
            run: run,
            missionAwardedXP: record.missionAwardedXP,
            checkInAvailableXP: availableCheckInXP,
            shouldOpenSleepSummary: record.sleepSummaryState == .pending
        )
    }

    private func matchingTrackedNight(for run: WakeRun) -> SleepNight? {
        guard let finishedAt = run.finishedAt else { return nil }
        return store.nights
            .filter { night in
                night.bedtime <= finishedAt
                    && abs(night.wakeTime.timeIntervalSince(finishedAt)) <= 6 * 60 * 60
            }
            .min {
                abs($0.wakeTime.timeIntervalSince(finishedAt))
                    < abs($1.wakeTime.timeIntervalSince(finishedAt))
            }
    }

    private var currentUnlockedAchievementIDs: [String] {
        Achievement.all(for: store, wakeRuns: wakeAlarms.state.wakeRuns)
            .filter(\.isUnlocked)
            .map(\.id)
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
                paywalls.present(
                    .onboarding,
                    source: .onboarding,
                    personalization: KoalaPaywallPersonalization(
                        goal: "Wake up easier",
                        bedtime: "23:15",
                        wakeTime: "07:15",
                        firstHabit: "Put my phone away before bed",
                        wakeQuest: "Object Hunt · Book"
                    )
                )
            } else {
                paywalls.present(nil, source: .profile)
            }
        }
    }

    private func recordCompletedNightAchievements(
        completionID: String,
        unlockedAchievementIDsBefore: [String],
        unlockedAchievementIDsAfter: [String]
    ) {
        achievementPresentations.recordCompletedNight(
            completionID: completionID,
            unlockedAchievementIDsBefore: unlockedAchievementIDsBefore,
            unlockedAchievementIDsAfter: unlockedAchievementIDsAfter
        )
    }

    private func presentNextAchievementUnlock() {
        guard activeAchievementUnlock == nil,
              activeWakeMission == nil,
              activeWakeGateway == nil,
              activeWakeCheck == nil,
              wakeCompletionPrompt == nil,
              wakeFlowRouter.sleepSummaryRequest == nil,
              paywalls.activePaywall == nil,
              !shouldShowOnboarding,
              !showingSplash,
              !shouldRequireSubscription
                || (subscriptions.isAccessStatusReady && subscriptions.hasKoalaPlus)
        else {
            return
        }

        let achievementsByID = Dictionary(
            uniqueKeysWithValues: Achievement.all(
                for: store,
                wakeRuns: wakeAlarms.state.wakeRuns
            )
                .filter(\.isUnlocked)
                .map { ($0.id, $0) }
        )
        while let achievementID = achievementPresentations.takeNextAchievementID() {
            if let achievement = achievementsByID[achievementID] {
                activeAchievementUnlock = achievement
                return
            }
        }
    }

    private func finishAchievementUnlock(openChallenges: Bool) {
        if openChallenges {
            selectedTab = .profile
            shouldOpenChallengesBoard = true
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
        case .alarm:
            WakeAlarmManagementHost(showsDismissButton: false)
        case .home:
            DashboardView {
                guard AppConfiguration.leaguesEnabled else { return }
                selectedTab = .leaderboard
            }
        case .leaderboard:
            KoalaLeagueView(showsBackButton: false)
        case .profile:
            AccountView(shouldOpenChallengesBoard: $shouldOpenChallengesBoard)
        }
    }
}

private struct SubscriptionAccessLoadingView: View {
    var body: some View {
        ZStack {
            KoalaTheme.appCanvas.ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .tint(KoalaTheme.iris)
                Text("Checking your Koala Plus access")
                    .font(KoalaTypography.style(.headline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private enum MainTab: Hashable, CaseIterable {
    case stats
    case alarm
    case home
    case leaderboard
    case profile

    static var visibleCases: [Self] {
        allCases.filter { tab in
            tab != .leaderboard || AppConfiguration.leaguesEnabled
        }
    }

    var title: String {
        switch self {
        case .home: "Home"
        case .stats: "Stats"
        case .alarm: "Alarm"
        case .leaderboard: "Leaderboard"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "bed.double.fill"
        case .stats: "chart.bar.fill"
        case .alarm: "alarm.fill"
        case .leaderboard: "trophy.fill"
        case .profile: "person.crop.circle.fill"
        }
    }
}

private struct MainPillTabBar: View {
    @Binding var selectedTab: MainTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.visibleCases, id: \.self) { tab in
                Button {
                    guard selectedTab != tab else { return }
                    Haptics.impact(.light)
                    selectedTab = tab
                } label: {
                    Image(systemName: tab.systemImage)
                        .symbolRenderingMode(.monochrome)
                        .font(KoalaTypography.system(size: 24, weight: .semibold))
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
        .frame(maxWidth: 356)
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
    var body: some View {
        ZStack {
            Color("LaunchBackground")

            Image("SplashArtwork")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Koala Sleep")
        }
        .ignoresSafeArea()
    }
}
