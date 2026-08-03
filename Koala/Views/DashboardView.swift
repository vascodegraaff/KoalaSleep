import AVFoundation
import MetalKit
import class RiveRuntime.RiveModel
import class RiveRuntime.RiveView
import class RiveRuntime.RiveViewModel
import protocol RiveRuntime.RivePlayerDelegate
import SwiftUI
import UIKit

private struct CompletedNightAchievementContext {
    let completionID: String
    let unlockedAchievementIDsBefore: [String]
}

private enum HomeProgressionSheet: String, Identifiable {
    case streak
    case xp

    var id: String { rawValue }
}

struct DashboardView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @EnvironmentObject private var reminders: ReminderService
    @EnvironmentObject private var progression: ProgressionStore
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @EnvironmentObject private var wakeFlowRouter: WakeFlowRouter
    @EnvironmentObject private var wakeCompletions: WakeCompletionStore
    @State private var showingSleepMode = AppConfiguration.activeSleepSnapshot
    @State private var showingPlacementReminder = AppConfiguration.placementReminderSnapshot
    @State private var showingMicrophonePermissionHelp =
        AppConfiguration.microphonePermissionHelpSnapshot
    @State private var showingAlarmEditor = false
    @State private var showingLivesScreen = false
    @State private var presentedProgressionSheet: HomeProgressionSheet? =
        AppConfiguration.typographyStudyScreen == .streaks ? .streak : nil
    @State private var mascotReaction: HomeMascotReaction?
    @State private var completedNightAchievementContext: CompletedNightAchievementContext?
    @State private var homeCardsTopY: CGFloat?
    @StateObject private var sleepingKoalaDriver = KoalaRiveDriver(mood: .sleeping)
    @AppStorage("koala.home-mascot.last-presented-night-id") private var lastPresentedMascotNightID = ""

    let onXPSelected: () -> Void

    private var nights: [SleepNight] { store.nightsNewestFirst }

    private var selectedNight: SleepNight? {
        nights.first
    }

    private var completedHabitCount: Int {
        store.habits.filter { $0.isDone() }.count
    }

    private var rhythmProgress: RhythmProgress {
        RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: wakeAlarms.state.wakeRuns,
            settings: store.alarmSettings
        )
    }

    private var nextAlarm: (alarm: WakeAlarm, fireDate: Date)? {
        WakeAlarmPresentation.nextEnabledAlarm(
            in: wakeAlarms.alarms,
            after: .now
        )
    }

    private var consistencySnapshot: HomeConsistencySnapshot? {
        HomeConsistencySnapshot.make(from: nights)
    }

    private var weeklySleepSnapshot: HomeWeeklySleepSnapshot {
        HomeWeeklySleepSnapshot.make(
            from: nights,
            goalHours: store.alarmSettings.sleepGoalHours
        )
    }

    private var wakeLineSnapshot: HomeWakeLineSnapshot? {
        HomeWakeLineSnapshot.make(from: weeklySleepSnapshot.days)
    }

    private var weeklyQuestSnapshot: HomeWeeklyQuestSnapshot {
        HomeWeeklyQuestSnapshot.make(from: wakeAlarms.state.wakeRuns)
    }

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 5 * 60)) { context in
            let displayDate = AppConfiguration.homeSnapshotDate(relativeTo: context.date)
                ?? context.date
            let phase = HomeBackgroundPhase(date: displayDate)

            GeometryReader { geometry in
                ZStack(alignment: .top) {
                    HomeSceneBackground(phase: phase)
                    homeMascotBackdrop(
                        phase: phase,
                        date: displayDate
                    )
                    if !showingSleepMode {
                        KoalaRivePreloader(
                            mood: .sleeping,
                            driver: sleepingKoalaDriver
                        )
                        .frame(width: 64, height: 64)
                        .position(x: 32, y: 32)
                    }

                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            homeHeroSpacer(
                                topSafeArea: 0,
                                // Let the first card sit closer to the mascot so the
                                // complete daily-action stack reads above the tab bar.
                                heightReduction: 18
                            )
                            self.foldingCardSections(
                                // Fold against the ScrollView's real leading edge.
                                // This lets cards travel over the fixed hero HUD
                                // before they leave the viewport.
                                clipTopY: geometry.frame(in: .global).minY
                            )
                                // A short feed must still have enough travel for its
                                // leading card to cover the fixed hero, like BitePal.
                                .frame(
                                    minHeight: geometry.size.height
                                        + (KoalaFoldingCardLayout.foldedHeaderHeight / 2),
                                    alignment: .top
                                )
                                .onGeometryChange(
                                    for: CGFloat.self,
                                    of: { proxy in
                                        proxy.frame(in: .global).minY
                                    },
                                    action: { topY in
                                        homeCardsTopY = topY
                                    }
                                )
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Remember", isPresented: $showingPlacementReminder) {
            Button("Cancel", role: .cancel) { }
            Button("OK") { beginSleepFromToday() }
        } message: {
            Text("Place the device near your bed. Keep the charger connected.")
        }
        .sheet(isPresented: $showingAlarmEditor) {
            WakeAlarmManagementHost()
        }
        .sheet(item: $presentedProgressionSheet) { destination in
            switch destination {
            case .streak:
                HomeStreakSheet(progress: rhythmProgress)
            case .xp:
                HomeXPSheet(
                    progression: progression,
                    onOpenLeaderboard: onXPSelected
                )
            }
        }
        .fullScreenCover(isPresented: $showingLivesScreen) {
            HomeLivesScreen(
                lives: store.lives,
                mascotName: store.alarmSettings.mascotName
            )
        }
        .fullScreenCover(isPresented: $showingMicrophonePermissionHelp) {
            MicrophonePermissionHelpView()
        }
        .fullScreenCover(isPresented: $showingSleepMode, onDismiss: {
            presentMorningMascotReactionIfNeeded()
            publishCompletedNightAchievementsIfNeeded()
            wakeFlowRouter.notifySleepFlowDismissed()
        }) {
            SleepModeView(
                isPresented: $showingSleepMode,
                sleepingKoalaDriver: sleepingKoalaDriver
            ) { quality, endReason in
                finishSleepFromToday(quality: quality, endReason: endReason)
            }
            .environmentObject(store)
            .environmentObject(audioRecorder)
            .environmentObject(sleepSoundPlayer)
        }
        .onAppear {
            presentMorningMascotReactionIfNeeded()
            if AppConfiguration.activeSleepSnapshot, store.activeSession != nil {
                showingSleepMode = true
                resumeMicrophoneSamplingIfNeeded()
            }
        }
        .onChange(of: selectedNight?.id) { _, _ in
            presentMorningMascotReactionIfNeeded()
        }
        .onChange(of: wakeAlarms.alarms) { oldAlarms, newAlarms in
            guard HomeMascotReactionResolver.didCreateOrEnableAlarm(from: oldAlarms, to: newAlarms) else {
                return
            }
            mascotReaction = .proud(message: "Your wake-up plan is ready. Nice work.")
        }
        .onChange(of: completedHabitCount) { oldCount, newCount in
            guard newCount > oldCount else { return }
            mascotReaction = .proud(message: "Nice. One less thing between you and sleep.")
        }
        .onChange(of: rhythmProgress.currentWeekCount) { oldCount, newCount in
            guard newCount > oldCount else { return }
            if newCount >= RhythmProgress.weeklyGoal {
                mascotReaction = .victory(
                    message: "Five rhythm nights! Your week is complete."
                )
            } else {
                mascotReaction = .proud(
                    message: "\(newCount) of 5 rhythm nights. Keep going."
                )
            }
        }
        .onChange(of: progression.levelProgress.level) { oldLevel, newLevel in
            guard newLevel > oldLevel else { return }
            mascotReaction = .victory(message: "Level \(newLevel)! Your consistency is adding up.")
        }
        .onChange(of: wakeFlowRouter.sleepSummaryRequest) { _, request in
            guard let request else { return }
            let sleepModeWasPresented = showingSleepMode
            if store.activeSession != nil {
                _ = finishSleepFromToday(endReason: .expected)
                presentMorningMascotReactionIfNeeded()
                publishCompletedNightAchievementsIfNeeded()
            }
            wakeCompletions.markSleepSummaryDelivered(runID: request.runID)
            wakeFlowRouter.consumeSleepSummaryRequest()
            if !sleepModeWasPresented {
                wakeFlowRouter.notifySleepFlowDismissed()
            }
        }
    }

    // MARK: - Hero

    private func homeMascotBackdrop(
        phase: HomeBackgroundPhase,
        date: Date
    ) -> some View {
        let presentation = HomeMascotStateResolver.baseline(
            date: date,
            activeSession: store.activeSession,
            settings: store.alarmSettings,
            rhythmProgress: rhythmProgress,
            lives: store.lives
        )

        // This fixed layer is already laid out inside the top safe area.
        return HomeHeroLayout(topSafeArea: 0) {
            heroHUD(phase: phase)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            HomeMascotView(
                presentation: presentation,
                reaction: mascotReaction,
                phase: phase,
                occlusionEdgeY: homeCardsTopY,
                name: store.alarmSettings.mascotName,
                onTalkRequested: {
                    mascotReaction = .talking(
                        message: HomeMascotReactionResolver.talkingMessage(for: presentation.state),
                        while: presentation.state
                    )
                },
                onReactionCompleted: { completedReactionID in
                    guard mascotReaction?.id == completedReactionID else { return }
                    mascotReaction = nil
                }
            )
            .offset(y: -42)
        }
    }

    private func homeHeroSpacer(
        topSafeArea: CGFloat,
        heightReduction: CGFloat = 0
    ) -> some View {
        HomeHeroLayout(
            topSafeArea: topSafeArea,
            heightReduction: heightReduction
        ) {
            heroHUDHitTargets()

            // The animated Koala lives in the scene layer behind the ScrollView.
            // Reserving its viewport here lets status and cards begin below it,
            // then naturally pass over it as the user scrolls.
            Color.clear
                .accessibilityHidden(true)
        }
    }

    private func heroHUDHitTargets() -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.alarmSettings.mascotName)
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 34,
                        relativeTo: .largeTitle,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(.clear)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .accessibilityHidden(true)

                Button {
                    Haptics.impact(.light)
                    showingLivesScreen = true
                } label: {
                    Color.clear
                        .frame(width: 124, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "\(store.lives) of \(KoalaStore.maximumLives) lives remaining"
                )
                .accessibilityHint("Opens your koala's hearts")
                .accessibilityIdentifier("home.lives")
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                transparentStreakButton
                transparentXPButton
            }
            .padding(.top, 3)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var transparentStreakButton: some View {
        Button {
            Haptics.impact(.light)
            presentedProgressionSheet = .streak
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "flame.fill")
                    .font(KoalaTypography.system(size: 16, weight: .heavy))

                Text("\(rhythmProgress.weekStreak)")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 18,
                        relativeTo: .headline,
                        weight: .semibold
                    ))
                    .monospacedDigit()
            }
            .foregroundStyle(.clear)
            .padding(.horizontal, 11)
            .frame(minHeight: 44)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "Rhythm streak, \(rhythmProgress.weekStreak) "
                + "\(rhythmProgress.weekStreak == 1 ? "week" : "weeks")"
        )
        .accessibilityHint("Opens your sleep rhythm")
        .accessibilityIdentifier("home.streak-details")
    }

    private var transparentXPButton: some View {
        Button {
            Haptics.impact(.light)
            presentedProgressionSheet = .xp
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(KoalaTypography.system(size: 15, weight: .heavy))

                Text("\(progression.levelProgress.totalXP) XP")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 16,
                        relativeTo: .headline,
                        weight: .semibold
                    ))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.clear)
            .padding(.horizontal, 11)
            .frame(minHeight: 44)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(progression.levelProgress.totalXP) experience points")
        .accessibilityHint("Opens your XP details")
        .accessibilityIdentifier("home.xp-details")
    }

    private func heroHUD(
        phase: HomeBackgroundPhase
    ) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.alarmSettings.mascotName)
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 34,
                        relativeTo: .largeTitle,
                        weight: .heavy,
                        role: .display
                    ))
                    .foregroundStyle(phase.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .shadow(color: phase.textShadow, radius: 8, y: 3)

                LifeRow(
                    remaining: store.lives,
                    phase: phase
                )
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                streakPill(phase: phase)
                xpPill(phase: phase)
            }
            .padding(.top, 3)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func streakPill(phase: HomeBackgroundPhase) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaTheme.amber)

                Text("\(rhythmProgress.weekStreak)")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 18,
                        relativeTo: .headline,
                        weight: .semibold
                    ))
                .monospacedDigit()
                .foregroundStyle(phase.primaryText)
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 44)
        .koalaGlass(
            in: Capsule(style: .continuous),
            tint: .white.opacity(0.18),
            interactive: false
        )
        .overlay {
            Capsule(style: .continuous)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: phase.bannerShadow.opacity(0.38), radius: 7, y: 3)
    }

    private func xpPill(phase: HomeBackgroundPhase) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(KoalaTypography.system(size: 15, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)

                Text("\(progression.levelProgress.totalXP) XP")
                    .font(KoalaTypography.replacingCustom(
                        KoalaTypography.bodyFamilyName,
                        size: 16,
                        relativeTo: .headline,
                        weight: .semibold
                    ))
                .monospacedDigit()
                .foregroundStyle(phase.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 44)
        .koalaGlass(
            in: Capsule(style: .continuous),
            tint: .white.opacity(0.18),
            interactive: false
        )
        .overlay {
            Capsule(style: .continuous)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: phase.bannerShadow.opacity(0.38), radius: 7, y: 3)
    }

    // MARK: - Above-fold progression

    private func foldingCardSections(clipTopY: CGFloat) -> some View {
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            KoalaFoldingCard(
                title: "Alarm",
                trailing: store.activeSession == nil ? "Tonight" : "Tracking",
                clipTopY: clipTopY
            ) {
                tonightFoldBody
            }
            .accessibilityIdentifier("home.card.alarm")

            KoalaFoldingCard(
                title: "Weekly sleep",
                trailing: weeklySleepSnapshot.trailingLabel,
                clipTopY: clipTopY
            ) {
                HomeWeeklySleepTargetBand(snapshot: weeklySleepSnapshot)
            }
            .accessibilityIdentifier("home.card.weekly-sleep")

            KoalaFoldingCard(
                title: "Consistency",
                trailing: wakeLineSnapshot?.spreadLabel ?? "This week",
                clipTopY: clipTopY
            ) {
                HomeWakeLineCard(snapshot: wakeLineSnapshot)
            }
            .accessibilityIdentifier("home.card.consistency")

            KoalaFoldingCard(
                title: "Weekly quests",
                trailing: weeklyQuestSnapshot.trailingLabel,
                clipTopY: clipTopY
            ) {
                HomeWeeklyQuestStrip(snapshot: weeklyQuestSnapshot)
            }
            .accessibilityIdentifier("home.card.weekly-quests")
        }
    }

    private var tonightFoldBody: some View {
        VStack(spacing: 16) {
            alarmFoldBody
            trackingFoldBody
        }
    }

    @ViewBuilder
    private var alarmFoldBody: some View {
        if let nextAlarm {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WAKE UP")
                            .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(KoalaTheme.inkMuted)

                        Text(nextAlarm.fireDate.koalaTimeLabel())
                            .font(KoalaTypography.system(
                                size: 42,
                                weight: .heavy,
                                design: .rounded,
                                role: .display
                            ))
                            .foregroundStyle(KoalaTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                    }

                    Spacer(minLength: 8)

                    Button {
                        Haptics.impact(.light)
                        showingAlarmEditor = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(KoalaTypography.system(size: 15, weight: .heavy))
                            .foregroundStyle(KoalaTheme.ink)
                            .frame(width: 44, height: 44)
                            .background(KoalaTheme.cardTrack, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change alarm")
                }

                HStack(spacing: 8) {
                    Text(WakeAlarmPresentation.missionTitle(for: nextAlarm.alarm.wakeMission))
                        .foregroundStyle(KoalaTheme.ink)
                    Spacer(minLength: 8)
                    Text(nextAlarm.fireDate.formatted(.relative(presentation: .numeric)))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
                .font(KoalaTypography.system(size: 13, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }
            .accessibilityElement(children: .contain)
        } else {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("WAKE UP")
                        .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Text("No alarm")
                        .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                }

                Spacer(minLength: 8)

                Button {
                    Haptics.impact(.light)
                    showingAlarmEditor = true
                } label: {
                    Text("Set alarm")
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(KoalaTheme.ink, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens alarm setup.")
            }
        }
    }

    private var trackingFoldBody: some View {
        Button {
            Haptics.impact(.light)
            startOrOpenSleepFromToday()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: store.activeSession == nil ? "moon.zzz.fill" : "waveform.path.ecg")
                    .font(KoalaTypography.system(size: 16, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.92))
                    .accessibilityHidden(true)

                Text(store.activeSession == nil ? "Track tonight’s sleep" : "Open sleep tracking")
                    .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded, role: .display))
                    .foregroundStyle(.white)

                Spacer(minLength: 8)

                Image(systemName: "arrow.right")
                    .font(KoalaTypography.system(size: 13, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.82))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(KoalaTheme.ink, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            store.activeSession == nil ? "Track tonight’s sleep" : "Open sleep tracking"
        )
        .accessibilityValue(
            store.activeSession == nil
                ? "Bedtime \(store.alarmSettings.formattedNextBedtime)"
                : "Tracking is active"
        )
        .accessibilityIdentifier("sleep-journey.start-open")
    }

    @ViewBuilder
    private var sleepSummaryFoldBody: some View {
        if let night = selectedNight {
            let mood = KoalaSleepMood(score: night.quality)

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Time asleep")
                            .font(KoalaTypography.style(.subheadline, weight: .bold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                        Text(night.duration.koalaDurationLabel)
                            .font(KoalaTypography.style(.largeTitle, weight: .heavy, role: .display))
                            .foregroundStyle(KoalaTheme.ink)
                        Text(goalDeltaText(night))
                            .font(KoalaTypography.style(.subheadline, weight: .heavy))
                            .foregroundStyle(goalDeltaColor(night))
                    }

                    Spacer(minLength: 8)
                    ScoreDial(score: night.quality)
                }

                Rectangle()
                    .fill(KoalaTheme.cardTrack)
                    .frame(height: 1)

                HStack(spacing: 0) {
                    sleepSummaryTime(
                        title: "Bedtime",
                        value: timeText(night.bedtime),
                        symbol: "moon.fill"
                    )

                    Rectangle()
                        .fill(KoalaTheme.cardTrack)
                        .frame(width: 1, height: 44)

                    sleepSummaryTime(
                        title: "Wake up",
                        value: timeText(night.wakeTime),
                        symbol: "sunrise.fill"
                    )
                    .padding(.leading, 20)
                }

                if !night.phaseSegments.isEmpty {
                    Rectangle()
                        .fill(KoalaTheme.cardTrack)
                        .frame(height: 1)

                    HomeSleepStageSummary(night: night)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                "Last night. Sleep score \(night.quality), \(mood.label). "
                    + "Time asleep \(night.duration.koalaDurationLabel)."
            )
        } else {
            VStack(spacing: 10) {
                Image(systemName: "moon.zzz.fill")
                    .font(KoalaTypography.system(size: 32, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                Text("Start sleep tonight to see your summary here tomorrow.")
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func latestSleepSummaryCard(_ night: SleepNight) -> some View {
        let mood = KoalaSleepMood(score: night.quality)

        return HomeCard(cornerRadius: 28, showsShadow: false) {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Last night")
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Spacer()
                    Text(mood.label)
                        .font(KoalaTypography.style(.subheadline, weight: .bold))
                        .foregroundStyle(KoalaTheme.goodGreen)
                }

                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Time asleep")
                            .font(KoalaTypography.style(.subheadline, weight: .bold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                        Text(night.duration.koalaDurationLabel)
                            .font(KoalaTypography.style(.largeTitle, weight: .heavy))
                            .foregroundStyle(KoalaTheme.ink)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text(goalDeltaText(night))
                            .font(KoalaTypography.style(.subheadline, weight: .heavy))
                            .foregroundStyle(goalDeltaColor(night))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)
                    ScoreDial(score: night.quality)
                }

                Rectangle()
                    .fill(KoalaTheme.cardTrack)
                    .frame(height: 1)

                HStack(spacing: 0) {
                    sleepSummaryTime(
                        title: "Bedtime",
                        value: timeText(night.bedtime),
                        symbol: "moon.fill"
                    )

                    Rectangle()
                        .fill(KoalaTheme.cardTrack)
                        .frame(width: 1, height: 44)

                    sleepSummaryTime(
                        title: "Wake up",
                        value: timeText(night.wakeTime),
                        symbol: "sunrise.fill"
                    )
                    .padding(.leading, 20)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "Last night. Sleep score \(night.quality), \(mood.label). "
                    + "Time asleep \(night.duration.koalaDurationLabel). "
                    + "Bedtime \(timeText(night.bedtime)). "
                    + "Wake up \(timeText(night.wakeTime))."
            )
        }
    }

    private func sleepSummaryTime(title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            cardLabel(title, symbol: symbol)
            Text(value)
                .font(KoalaTypography.style(.title3, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyStateCard: some View {
        HomeCard(cornerRadius: 28, showsShadow: false) {
            VStack(spacing: 14) {
                Image(systemName: "moon.zzz.fill")
                    .font(KoalaTypography.system(size: 40, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                Text("Not enough sleep data")
                    .font(KoalaTypography.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Tap Start sleep tonight and Koala will show your time asleep and score here in the morning.")
                    .font(KoalaTypography.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 280)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Not enough sleep data. Tap Start sleep tonight and Koala will show your time asleep and score here in the morning.")
        }
    }

    // MARK: - Small card helpers

    private func cardLabel(_ text: String, glyph: String) -> some View {
        HStack(spacing: 6) {
            Text(text)
            Image(systemName: glyph)
        }
        .font(KoalaTypography.system(size: 17, weight: .bold))
        .foregroundStyle(KoalaTheme.inkMuted)
    }

    private func cardLabel(_ text: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(KoalaTypography.system(size: 15, weight: .bold))
        .foregroundStyle(KoalaTheme.inkMuted)
    }

    // MARK: - Derived values

    private func presentMorningMascotReactionIfNeeded() {
        let now = Date()
        guard !showingSleepMode,
              store.activeSession == nil,
              let night = selectedNight,
              Calendar.current.isDate(night.wakeTime, inSameDayAs: now)
        else {
            return
        }

        let nightID = night.id.uuidString
        guard lastPresentedMascotNightID != nightID else { return }
        lastPresentedMascotNightID = nightID
        mascotReaction = HomeMascotReactionResolver.morning(
            night: night,
            rhythmProgress: rhythmProgress,
            settings: store.alarmSettings
        )
    }

    private func goalFraction(_ night: SleepNight) -> Double {
        let goal = max(1, store.alarmSettings.sleepGoalHours)
        return min(1, max(0, night.hours / goal))
    }

    private func goalDeltaText(_ night: SleepNight) -> String {
        let goal = store.alarmSettings.sleepGoalHours
        let deltaMinutes = Int(((night.hours - goal) * 60).rounded())
        let goalLabel = TimeInterval(goal * 3_600).koalaDurationLabel
        let magnitude = abs(deltaMinutes)
        let prefix = deltaMinutes >= 0 ? "+" : "−"
        return "\(prefix)\(TimeInterval(magnitude * 60).koalaDurationLabel) vs goal · \(goalLabel)"
    }

    private func goalDeltaColor(_ night: SleepNight) -> Color {
        night.hours >= store.alarmSettings.sleepGoalHours ? KoalaTheme.goodGreen : KoalaTheme.coral
    }

    private func timeText(_ date: Date) -> String {
        date.koalaTimeLabel()
    }

    // MARK: - Sleep flow (preserved)

    private func startOrOpenSleepFromToday() {
        Haptics.impact(.medium)
        if store.activeSession == nil {
            guard !microphonePermissionDenied else {
                showingMicrophonePermissionHelp = true
                return
            }
            showingPlacementReminder = true
        } else {
            showingSleepMode = true
            resumeMicrophoneSamplingIfNeeded()
        }
    }

    private var microphonePermissionDenied: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        AVAudioApplication.shared.recordPermission == .denied
        #endif
    }

    private func beginSleepFromToday() {
        sleepSoundPlayer.stop()
        store.startSleep(
            at: AppConfiguration.sleepJourneyTest
                ? AppConfiguration.sleepJourneySessionStart
                : Date()
        )
        showingSleepMode = true
        Task { await audioRecorder.start() }
    }

    private func resumeMicrophoneSamplingIfNeeded() {
        guard audioRecorder.state == .idle else { return }
        Task { await audioRecorder.start() }
    }

    private func finishSleepFromToday(
        quality: Int? = nil,
        endReason: SleepSessionEndReason = .userEnded
    ) -> SleepSessionCompletion {
        // The session ended (user woke up), so clear any pending wake-alarm nudges.
        reminders.cancelWakeAlarm()
        sleepSoundPlayer.stop()
        let sessionStartedAt = store.activeSession?.startDate
        let sessionEndedAt = Date()
        let recorderStateAtEnd = audioRecorder.state
        let capture = audioRecorder.stopCapture()
        let unlockedAchievementIDsBefore = Achievement.all(
            for: store,
            wakeRuns: wakeAlarms.state.wakeRuns
        )
            .filter(\.isUnlocked)
            .map(\.id)
        store.finishSleep(
            quality: max(1, quality ?? currentSleepQuality),
            disturbances: 1,
            factors: [],
            note: "Tracked from Today. Koala saved local sleep audio and estimated phases from microphone metrics when available.",
            audioSamples: capture.samples,
            audioRecording: capture.recording
        )
        guard let sessionStartedAt else {
            return SleepSessionCompletion(earnedXP: 0, outcome: .incompleteData)
        }

        let outcome = SleepSessionOutcomeClassifier.classify(
            SleepSessionOutcomeContext(
                sessionStart: sessionStartedAt,
                sessionEnd: sessionEndedAt,
                recorderStateAtEnd: recorderStateAtEnd,
                samples: capture.samples,
                recording: capture.recording,
                endReason: endReason
            )
        )

        let sleepTrackingSource = XPSourceEventID.sleepSession(startedAt: sessionStartedAt)
        let sleepTrackingXP: Int
        if let existingXP = progression.awardedXP(sourceEventID: sleepTrackingSource) {
            sleepTrackingXP = existingXP
        } else {
            sleepTrackingXP = progression.award(
                .sleepTracking,
                sourceEventID: sleepTrackingSource
            ).awardedXP
        }
        let completeNightXP = awardCompleteNightBonusIfEligible(sessionStartedAt: sessionStartedAt)
        completedNightAchievementContext = CompletedNightAchievementContext(
            completionID: sleepTrackingSource.rawValue,
            unlockedAchievementIDsBefore: unlockedAchievementIDsBefore
        )
        return SleepSessionCompletion(
            earnedXP: sleepTrackingXP + completeNightXP,
            outcome: outcome
        )
    }

    private func publishCompletedNightAchievementsIfNeeded() {
        guard let context = completedNightAchievementContext else { return }
        completedNightAchievementContext = nil
        wakeFlowRouter.recordCompletedNight(
            completionID: context.completionID,
            unlockedAchievementIDsBefore: context.unlockedAchievementIDsBefore,
            unlockedAchievementIDsAfter: Achievement.all(
                for: store,
                wakeRuns: wakeAlarms.state.wakeRuns
            )
                .filter(\.isUnlocked)
                .map(\.id)
        )
    }

    private func awardCompleteNightBonusIfEligible(sessionStartedAt: Date) -> Int {
        let now = Date()
        guard let run = wakeAlarms.state.wakeRuns
            .filter({ run in
                guard run.state == .complete,
                      run.isSleepTrackingEnabled,
                      let finishedAt = run.finishedAt
                else {
                    return false
                }
                return finishedAt >= sessionStartedAt && finishedAt <= now
            })
            .max(by: { ($0.finishedAt ?? .distantPast) < ($1.finishedAt ?? .distantPast) })
        else {
            return 0
        }

        guard progression.hasAward(sourceEventID: .wakeMission(runID: run.id)),
              progression.hasAward(sourceEventID: .morningCheckIn(runID: run.id))
        else {
            return 0
        }

        let sourceEventID = XPSourceEventID.completeNight(runID: run.id)
        if let existingXP = progression.awardedXP(sourceEventID: sourceEventID) {
            return existingXP
        }

        return progression.award(
            .completeNightBonus,
            sourceEventID: sourceEventID,
            at: now
        ).awardedXP
    }

    private var currentSleepQuality: Int {
        if let lastNight = store.lastNight {
            return lastNight.quality
        }
        return Int(store.insights.averageQuality.rounded())
    }
}

// MARK: - Home mascot state machine

enum HomeMascotState: String, Equatable, Sendable {
    case talking
    case idle
    case sleepy
    case tired
    case victory
    case crying
    case wakeUp
    case proud
    case sleeping
    case masterReference

    var artboardName: String {
        switch self {
        case .talking: "Koala_Talking"
        case .idle: "Koala_Idle"
        case .sleepy: "Koala_sleepy"
        case .tired: "Koala_Tired"
        case .victory: "Celebration_Victory"
        case .crying: "Koala_crying"
        case .wakeUp: "Wake_up_morning Scene"
        case .proud: "Proud_ scene"
        case .sleeping: "Sleeping_position"
        case .masterReference: "Koala_Master"
        }
    }

    var animationName: String {
        switch self {
        case .talking: "Talking State"
        case .idle: "Idle State"
        case .sleepy: "Sleeping State"
        case .tired: "Tired/Exgaysted State"
        case .victory: "Celebration/Victory"
        case .crying: "Koala_crying"
        case .wakeUp: "Wake_up_morning Scene"
        case .proud: "Proude_scene"
        case .sleeping: "Sleeping"
        case .masterReference: "Proud"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .talking: "talking"
        case .idle: "relaxed"
        case .sleepy: "getting sleepy"
        case .tired: "feeling tired"
        case .victory: "celebrating"
        case .crying: "crying"
        case .wakeUp: "waking up"
        case .proud: "feeling proud"
        case .sleeping: "sleeping"
        case .masterReference: "relaxed"
        }
    }

    var isTransient: Bool {
        switch self {
        case .idle, .sleeping, .masterReference:
            false
        case .talking, .sleepy, .tired, .victory, .crying, .wakeUp, .proud:
            true
        }
    }
}

enum HomeMascotHealthStateResolver {
    static func state(forLives lives: Int) -> HomeMascotState {
        switch min(max(lives, 0), KoalaStore.maximumLives) {
        case 5: .victory
        case 4: .proud
        case 3: .idle
        case 2: .sleepy
        case 1: .tired
        default: .tired
        }
    }
}

private struct HomeMascotPresentation: Equatable, Sendable {
    let state: HomeMascotState
    let message: String
}

private enum HomeMascotStateResolver {
    static func baseline(
        date: Date,
        activeSession: ActiveSleepSession?,
        settings: AlarmSettings,
        rhythmProgress: RhythmProgress,
        lives: Int,
        calendar: Calendar = .current
    ) -> HomeMascotPresentation {
        if activeSession != nil {
            return HomeMascotPresentation(
                state: .sleeping,
                message: "Sleep tracking is running. Rest easy."
            )
        }

        if isInWindDownWindow(date: date, settings: settings, calendar: calendar) {
            return HomeMascotPresentation(
                state: HomeMascotHealthStateResolver.state(forLives: lives),
                message: "Your wind-down window is here. Ready when you are."
            )
        }

        if rhythmProgress.isBehindPace {
            return HomeMascotPresentation(
                state: HomeMascotHealthStateResolver.state(forLives: lives),
                message: "A steady night tonight can still move your rhythm forward."
            )
        }

        let hour = calendar.component(.hour, from: date)
        let message: String
        switch hour {
        case 5..<12:
            message = "A new day, gently. Your plan for tonight is ready."
        case 12..<18:
            message = "Your plan for tonight is ready when you are."
        case 18..<22:
            message = "Small steps now can make bedtime easier."
        default:
            message = "No pressure. Start sleep whenever you're ready."
        }

        return HomeMascotPresentation(
            state: HomeMascotHealthStateResolver.state(forLives: lives),
            message: message
        )
    }

    private static func isInWindDownWindow(
        date: Date,
        settings: AlarmSettings,
        calendar: Calendar
    ) -> Bool {
        var bedtime = settings.nextBedtimeDate
        let endOfWindow = bedtime.addingTimeInterval(60 * 60)
        if date > endOfWindow {
            bedtime = calendar.date(byAdding: .day, value: 1, to: bedtime) ?? bedtime
        }

        let windDownStart = bedtime.addingTimeInterval(
            -TimeInterval(settings.windDownMinutesBeforeBedtime * 60)
        )
        return date >= windDownStart && date <= bedtime.addingTimeInterval(60 * 60)
    }
}

private struct HomeMascotReaction: Equatable, Identifiable, Sendable {
    struct Step: Equatable, Sendable {
        let presentation: HomeMascotPresentation
        let duration: TimeInterval
    }

    let id: UUID
    let steps: [Step]

    static func talking(message: String, while baseline: HomeMascotState) -> HomeMascotReaction {
        single(
            state: baseline == .sleeping ? .sleeping : .talking,
            message: message,
            duration: 3.2
        )
    }

    static func proud(message: String) -> HomeMascotReaction {
        single(state: .proud, message: message, duration: 3.4)
    }

    static func victory(message: String) -> HomeMascotReaction {
        single(state: .victory, message: message, duration: 4)
    }

    private static func single(
        state: HomeMascotState,
        message: String,
        duration: TimeInterval
    ) -> HomeMascotReaction {
        HomeMascotReaction(
            id: UUID(),
            steps: [
                Step(
                    presentation: HomeMascotPresentation(state: state, message: message),
                    duration: duration
                )
            ]
        )
    }
}

private enum HomeMascotReactionResolver {
    static func morning(
        night: SleepNight,
        rhythmProgress: RhythmProgress,
        settings: AlarmSettings
    ) -> HomeMascotReaction {
        var steps = [
            HomeMascotReaction.Step(
                presentation: HomeMascotPresentation(
                    state: .wakeUp,
                    message: "Good morning. I saved your night for you."
                ),
                duration: 2.8
            )
        ]

        let filledRhythmHeart = RhythmProgressEvaluator.qualifiesTrackedNight(
            night,
            settings: settings
        )

        if filledRhythmHeart
            && rhythmProgress.currentWeekCount == RhythmProgress.weeklyGoal {
            steps.append(
                HomeMascotReaction.Step(
                    presentation: HomeMascotPresentation(
                        state: .victory,
                        message: "Five rhythm nights! Your week is complete."
                    ),
                    duration: 4
                )
            )
        } else if filledRhythmHeart {
            steps.append(
                HomeMascotReaction.Step(
                    presentation: HomeMascotPresentation(
                        state: .proud,
                        message: "Another rhythm heart filled. Nice work."
                    ),
                    duration: 3.4
                )
            )
        } else {
            steps.append(
                HomeMascotReaction.Step(
                    presentation: HomeMascotPresentation(
                        state: .tired,
                        message: "No pressure. Your week still has room for another steady night."
                    ),
                    duration: 3.6
                )
            )
        }

        return HomeMascotReaction(id: UUID(), steps: steps)
    }

    static func talkingMessage(for baseline: HomeMascotState) -> String {
        switch baseline {
        case .sleeping:
            "Your sleep session is still running. Rest easy."
        case .sleepy:
            "Let's keep tonight gentle. Your plan is ready."
        case .tired:
            "One steady night can move your rhythm forward."
        default:
            "I'm here. Let's make tonight a little easier."
        }
    }

    static func didCreateOrEnableAlarm(from oldAlarms: [WakeAlarm], to newAlarms: [WakeAlarm]) -> Bool {
        if newAlarms.count > oldAlarms.count {
            return true
        }

        let oldByID = Dictionary(uniqueKeysWithValues: oldAlarms.map { ($0.id, $0) })
        return newAlarms.contains { alarm in
            alarm.isEnabled && oldByID[alarm.id]?.isEnabled != true
        }
    }
}

@MainActor
private final class HomeMascotController: ObservableObject {
    let riveViewModel: RiveViewModel

    private var currentState: HomeMascotState? = .idle
    private var requestedState: HomeMascotState?
    private var transitionTask: Task<Void, Never>?

    init() {
        // Keep the newest .riv as the single asset source. Its Koala_Master wrapper
        // includes a presentation matte and generous nested bounds, so production
        // playback selects the matching transparent artboard inside that same file.
        let initialState = HomeMascotState.idle
        let model = try! RiveModel(
            fileName: "project_koala",
            extension: ".riv",
            in: .main,
            loadCdn: false
        )
        riveViewModel = RiveViewModel(
            model,
            animationName: initialState.animationName,
            fit: .contain,
            alignment: .center,
            autoPlay: true,
            artboardName: initialState.artboardName
        )
    }

    func show(_ state: HomeMascotState) {
        if currentState == state, requestedState == nil {
            guard !riveViewModel.isPlaying else { return }
            startPlayback(for: state)
            return
        }

        requestedState = state
        transitionTask?.cancel()
        transitionTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self,
                  !Task.isCancelled,
                  requestedState == state else {
                return
            }
            do {
                try riveViewModel.configureModel(
                    artboardName: state.artboardName,
                    animationName: state.animationName
                )
            } catch {
                requestedState = nil
                restoreIdle()
                return
            }
            guard !Task.isCancelled, requestedState == state else {
                return
            }
            currentState = state
            requestedState = nil
            startPlayback(for: state)
        }
    }

    private func startPlayback(for state: HomeMascotState) {
        if state.isTransient {
            riveViewModel.reset()
            riveViewModel.play(loop: .oneShot)
        } else {
            riveViewModel.play(loop: .loop)
        }
    }

    private func restoreIdle() {
        do {
            try riveViewModel.configureModel(
                artboardName: HomeMascotState.idle.artboardName,
                animationName: HomeMascotState.idle.animationName
            )
            currentState = .idle
            requestedState = nil
            riveViewModel.play(loop: .loop)
        } catch {
            currentState = nil
        }
    }

    func preferEnergyEfficientFrameRate() {
        riveViewModel.riveView?.backgroundColor = .clear
        riveViewModel.riveView?.isOpaque = false
        riveViewModel.riveView?.layer.backgroundColor = UIColor.clear.cgColor
        riveViewModel.riveView?.layer.isOpaque = false
        riveViewModel.setPreferredFrameRateRange(
            preferredFrameRateRange: CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        )
    }
}

private struct TransparentRiveView: UIViewRepresentable {
    let viewModel: RiveViewModel
    let state: HomeMascotState
    let onOneShotCompleted: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            viewModel: viewModel,
            onOneShotCompleted: onOneShotCompleted
        )
    }

    func makeUIView(context: Context) -> RiveView {
        let view = RiveView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.layer.backgroundColor = UIColor.clear.cgColor
        view.layer.isOpaque = false
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.offscreenBehavior = .playAndNoDraw
        view.drawOptimization = .drawOnChanged
        viewModel.setView(view)
        context.coordinator.observe(state)
        view.playerDelegate = context.coordinator
        return view
    }

    func updateUIView(_ view: RiveView, context: Context) {
        view.backgroundColor = .clear
        view.isOpaque = false
        view.layer.backgroundColor = UIColor.clear.cgColor
        view.layer.isOpaque = false
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        viewModel.update(view: view)
        context.coordinator.onOneShotCompleted = onOneShotCompleted
        context.coordinator.observe(state)
        view.playerDelegate = context.coordinator
    }

    static func dismantleUIView(_ view: RiveView, coordinator: Coordinator) {
        guard coordinator.viewModel?.riveView === view else { return }
        coordinator.viewModel?.stop()
        coordinator.viewModel?.deregisterView()
    }

    @MainActor
    final class Coordinator: NSObject, RivePlayerDelegate {
        weak var viewModel: RiveViewModel?
        var onOneShotCompleted: @MainActor () -> Void
        private var observedState: HomeMascotState?
        private var deliveredCompletion = false

        init(
            viewModel: RiveViewModel,
            onOneShotCompleted: @escaping @MainActor () -> Void
        ) {
            self.viewModel = viewModel
            self.onOneShotCompleted = onOneShotCompleted
        }

        func observe(_ state: HomeMascotState) {
            guard observedState != state else { return }
            observedState = state
            deliveredCompletion = false
        }

        nonisolated func player(playedWithModel riveModel: RiveModel?) { }

        nonisolated func player(pausedWithModel riveModel: RiveModel?) {
            Task { @MainActor [weak self] in
                self?.handlePlaybackPause()
            }
        }

        private func handlePlaybackPause() {
            guard observedState?.isTransient == true,
                  !deliveredCompletion else {
                return
            }
            deliveredCompletion = true
            Task { @MainActor [weak self] in
                await Task.yield()
                self?.onOneShotCompleted()
            }
        }

        nonisolated func player(loopedWithModel riveModel: RiveModel?, type: Int) { }
        nonisolated func player(stoppedWithModel riveModel: RiveModel?) { }
        nonisolated func player(didAdvanceby seconds: Double, riveModel: RiveModel?) { }
    }
}

private struct HomeHeroLayout: Layout {
    private struct Metrics {
        let topSpacing: CGFloat
        let mascotSize: CGSize
    }

    let topSafeArea: CGFloat
    var heightReduction: CGFloat = 0

    private let horizontalPadding: CGFloat = 26
    private let compactWidth: CGFloat = 375
    private let regularWidth: CGFloat = 390
    private let expandedWidth: CGFloat = 430
    private let headerReserve: CGFloat = 46

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard subviews.count == 2 else { return .zero }

        let width = proposal.width ?? compactWidth
        let metrics = metrics(for: width)

        return CGSize(
            width: width,
            height: max(
                0,
                metrics.topSpacing + headerReserve + metrics.mascotSize.height
                    - heightReduction
            )
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard subviews.count == 2 else { return }

        let metrics = metrics(for: bounds.width)
        let titleProposal = ProposedViewSize(
            width: max(0, bounds.width - (horizontalPadding * 2)),
            height: nil
        )

        subviews[0].place(
            at: CGPoint(
                x: bounds.minX + horizontalPadding,
                y: bounds.minY + topSafeArea
            ),
            anchor: .topLeading,
            proposal: titleProposal
        )
        subviews[1].place(
            at: CGPoint(
                x: bounds.midX,
                y: bounds.minY + metrics.topSpacing + headerReserve
            ),
            anchor: .top,
            proposal: ProposedViewSize(
                width: metrics.mascotSize.width,
                height: metrics.mascotSize.height
            )
        )
    }

    private func metrics(for availableWidth: CGFloat) -> Metrics {
        // Ramp the header inset by regular-phone width, while scaling the mascot
        // across the full compact-to-Pro-Max range.
        let safeAreaProgress = min(
            1,
            max(0, (availableWidth - compactWidth) / (regularWidth - compactWidth))
        )
        let widthProgress = min(
            1,
            max(0, (availableWidth - compactWidth) / (expandedWidth - compactWidth))
        )
        let topSpacing = 64 + (12 * safeAreaProgress)
        let mascotWidth = 236 + (40 * widthProgress)

        return Metrics(
            topSpacing: topSpacing,
            mascotSize: CGSize(
                width: mascotWidth,
                height: mascotWidth / HomeMascotView.viewportAspectRatio
            )
        )
    }
}

private struct HomeMascotView: View {
    nonisolated static let viewportAspectRatio: CGFloat = 250 / 224
    nonisolated static let visualViewportHeight: CGFloat = 248

    let presentation: HomeMascotPresentation
    let reaction: HomeMascotReaction?
    let phase: HomeBackgroundPhase
    let occlusionEdgeY: CGFloat?
    let name: String
    let onTalkRequested: () -> Void
    let onReactionCompleted: (UUID) -> Void

    @StateObject private var controller = HomeMascotController()
    @State private var displayedPresentation: HomeMascotPresentation?

    private var currentPresentation: HomeMascotPresentation {
        displayedPresentation ?? presentation
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = max(
                0,
                min(proxy.size.width / 250, proxy.size.height / 224)
            )
            let viewportSize = CGSize(
                width: 250 * scale,
                height: Self.visualViewportHeight * scale
            )

            Button(action: onTalkRequested) {
                TransparentRiveView(
                    viewModel: controller.riveViewModel,
                    state: currentPresentation.state,
                    onOneShotCompleted: returnToRestingState
                )
                    // Render large inside Rive, then crop transparent artboard padding.
                    // This preserves vector sharpness instead of magnifying a small texture.
                    .frame(width: 560 * scale, height: 530 * scale)
                    // The source artboards carry more transparent space on the
                    // character's right. Compensate so the visible Koala—not merely
                    // the artboard bounds—lands on the physical screen center.
                    .offset(x: 24 * scale, y: 10 * scale)
                    .allowsHitTesting(false)
            }
            .buttonStyle(.plain)
            .frame(width: viewportSize.width, height: viewportSize.height)
            .clipped()
            .background(alignment: .bottom) {
                HomeMascotGroundingShadow(phase: phase)
                    .offset(y: -15)
            }
            .contentShape(Rectangle())
            // Apply the card curtain to the complete visual viewport rather
            // than HomeHeroLayout's shorter layout slot. The Rive artwork
            // intentionally overflows that slot at the top to reveal Kobi's
            // complete head.
            .mask(alignment: .top) {
                GeometryReader { maskProxy in
                    let frame = maskProxy.frame(in: .global)
                    let clippingEdgeY = occlusionEdgeY ?? frame.maxY
                    let visibleHeight = min(
                        max(clippingEdgeY - frame.minY, 0),
                        maskProxy.size.height
                    )

                    Rectangle()
                        .frame(height: visibleHeight)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            .position(
                x: proxy.size.width / 2,
                y: proxy.size.height - (viewportSize.height / 2)
            )
        }
        .accessibilityLabel("\(name) is \(currentPresentation.state.accessibilityLabel)")
        .accessibilityHint("Double tap to hear from \(name)")
        .onAppear {
            controller.preferEnergyEfficientFrameRate()
            apply(presentation)
        }
        .onChange(of: presentation) { _, newPresentation in
            guard reaction == nil else { return }
            apply(newPresentation)
        }
        .task(id: reaction?.id) {
            guard let reaction else {
                apply(presentation)
                return
            }

            for step in reaction.steps {
                guard !Task.isCancelled else { return }
                apply(step.presentation)
                do {
                    try await Task.sleep(for: .seconds(step.duration))
                } catch {
                    return
                }
            }

            guard !Task.isCancelled else { return }
            apply(restingPresentation)
            onReactionCompleted(reaction.id)
        }
    }

    private var restingPresentation: HomeMascotPresentation {
        guard presentation.state != .sleeping else { return presentation }
        return HomeMascotPresentation(
            state: .idle,
            message: presentation.message
        )
    }

    @MainActor
    private func returnToRestingState() {
        guard currentPresentation.state.isTransient else { return }
        apply(restingPresentation)
    }

    private func apply(_ newPresentation: HomeMascotPresentation) {
        controller.show(newPresentation.state)
        withAnimation(.easeInOut(duration: 0.2)) {
            displayedPresentation = newPresentation
        }
    }
}

// MARK: - Reusable home subviews

private struct HomeWeeklySleepSnapshot {
    struct Day: Identifiable {
        let id: Date
        let date: Date
        let night: SleepNight?

        var durationHours: Double? { night?.hours }
    }

    let days: [Day]
    let goalHours: Double

    var tracked: [Double] { days.compactMap(\.durationHours) }

    var averageHours: Double? {
        guard !tracked.isEmpty else { return nil }
        return tracked.reduce(0, +) / Double(tracked.count)
    }

    var onTargetCount: Int {
        tracked.filter { $0 >= goalHours && $0 <= goalHours + 0.5 }.count
    }

    var trailingLabel: String {
        tracked.isEmpty ? "This week" : "\(onTargetCount) on target"
    }

    var averageLabel: String {
        guard let averageHours else { return "—" }
        return (averageHours * 3_600).koalaDurationLabel
    }

    var deltaLabel: String? {
        guard let averageHours else { return nil }
        let minutes = Int(((averageHours - goalHours) * 60).rounded())
        if abs(minutes) < 5 { return "On goal" }
        return "\(minutes > 0 ? "+" : "−")\(abs(minutes))m"
    }

    static func make(
        from nights: [SleepNight],
        goalHours: Double,
        referenceDate: Date = .now
    ) -> HomeWeeklySleepSnapshot {
        let calendar = weekCalendar
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: referenceDate)?.start
            ?? calendar.startOfDay(for: referenceDate)
        let days = (0..<7).compactMap { offset -> Day? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                return nil
            }
            let night = nights.first {
                calendar.isDate($0.sleepDay(calendar: calendar), inSameDayAs: date)
            }
            return Day(id: date, date: date, night: night)
        }
        return HomeWeeklySleepSnapshot(
            days: days,
            goalHours: max(1, goalHours)
        )
    }

    static var weekCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }
}

private struct HomeWeeklySleepTargetBand: View {
    let snapshot: HomeWeeklySleepSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(snapshot.averageLabel)
                    .font(KoalaTypography.system(size: 38, weight: .heavy, design: .rounded, role: .display))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()

                if snapshot.averageHours != nil {
                    Text("avg")
                        .font(KoalaTypography.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }

                Spacer(minLength: 8)

                if let deltaLabel = snapshot.deltaLabel {
                    Text(deltaLabel)
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.iris)
                }
            }

            HomeTargetBandChart(snapshot: snapshot)
                .frame(height: 112)

            HStack {
                Text("\(Int(snapshot.goalHours.rounded(.down)))h")
                Spacer()
                Text("target \((snapshot.goalHours * 3_600).koalaDurationLabel)–\(((snapshot.goalHours + 0.5) * 3_600).koalaDurationLabel)")
                    .foregroundStyle(KoalaTheme.iris)
                Spacer()
                Text("\(Int((snapshot.goalHours + 1).rounded(.up)))h")
            }
            .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(KoalaTheme.inkMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            snapshot.tracked.isEmpty
                ? "Weekly sleep. No nights tracked this week."
                : "Weekly sleep average \(snapshot.averageLabel). \(snapshot.onTargetCount) nights on target."
        )
    }
}

private struct HomeTargetBandChart: View {
    let snapshot: HomeWeeklySleepSnapshot

    var body: some View {
        Canvas { context, size in
            let tracked = snapshot.tracked
            let lower = min(snapshot.goalHours - 1.25, (tracked.min() ?? snapshot.goalHours) - 0.35)
            let upper = max(snapshot.goalHours + 1.25, (tracked.max() ?? snapshot.goalHours) + 0.35)
            let range = max(1, upper - lower)

            func y(_ hours: Double) -> CGFloat {
                size.height * CGFloat(1 - min(1, max(0, (hours - lower) / range)))
            }

            let bandTop = y(snapshot.goalHours + 0.5)
            let bandBottom = y(snapshot.goalHours)
            let band = CGRect(
                x: 0,
                y: min(bandTop, bandBottom),
                width: size.width,
                height: max(8, abs(bandBottom - bandTop))
            )
            context.fill(
                Path(roundedRect: band, cornerRadius: 8),
                with: .color(KoalaTheme.iris.opacity(0.11))
            )

            var midline = Path()
            midline.move(to: CGPoint(x: 0, y: y(snapshot.goalHours)))
            midline.addLine(to: CGPoint(x: size.width, y: y(snapshot.goalHours)))
            context.stroke(
                midline,
                with: .color(KoalaTheme.inkMuted.opacity(0.18)),
                style: StrokeStyle(lineWidth: 1, dash: [3, 5])
            )

            let denominator = CGFloat(max(1, snapshot.days.count - 1))
            let points = snapshot.days.enumerated().compactMap { index, day -> CGPoint? in
                guard let hours = day.durationHours else { return nil }
                return CGPoint(
                    x: size.width * CGFloat(index) / denominator,
                    y: y(hours)
                )
            }

            if let first = points.first {
                var line = Path()
                line.move(to: first)
                for point in points.dropFirst() { line.addLine(to: point) }
                context.stroke(
                    line,
                    with: .color(KoalaTheme.iris),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                )
            }

            for (index, point) in points.enumerated() {
                let radius: CGFloat = index == points.count - 1 ? 5 : 4
                let dot = CGRect(
                    x: point.x - radius,
                    y: point.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(Path(ellipseIn: dot), with: .color(KoalaTheme.iris))
            }
        }
    }
}

private struct HomeWakeLineSnapshot {
    struct Point: Identifiable {
        let id: Date
        let dayIndex: Int
        let minute: Double
    }

    let points: [Point]
    let averageMinute: Double
    let earliestMinute: Double
    let latestMinute: Double

    var spreadMinutes: Int { Int((latestMinute - earliestMinute).rounded()) }
    var spreadLabel: String { "\(spreadMinutes)m spread" }
    var averageLabel: String { timeLabel(averageMinute) }
    var earliestLabel: String { timeLabel(earliestMinute) }
    var latestLabel: String { timeLabel(latestMinute) }

    static func make(from days: [HomeWeeklySleepSnapshot.Day]) -> HomeWakeLineSnapshot? {
        let calendar = HomeWeeklySleepSnapshot.weekCalendar
        let points = days.enumerated().compactMap { index, day -> Point? in
            guard let wakeTime = day.night?.wakeTime else { return nil }
            let components = calendar.dateComponents([.hour, .minute], from: wakeTime)
            let minute = Double((components.hour ?? 0) * 60 + (components.minute ?? 0))
            return Point(id: day.date, dayIndex: index, minute: minute)
        }
        guard let earliest = points.map(\.minute).min(),
              let latest = points.map(\.minute).max()
        else { return nil }
        let average = points.map(\.minute).reduce(0, +) / Double(points.count)
        return HomeWakeLineSnapshot(
            points: points,
            averageMinute: average,
            earliestMinute: earliest,
            latestMinute: latest
        )
    }

    private func timeLabel(_ minute: Double) -> String {
        let calendar = HomeWeeklySleepSnapshot.weekCalendar
        let day = calendar.startOfDay(for: .now)
        let date = calendar.date(byAdding: .minute, value: Int(minute.rounded()), to: day) ?? day
        return date.koalaTimeLabel()
    }
}

private struct HomeWakeLineCard: View {
    let snapshot: HomeWakeLineSnapshot?

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(snapshot.averageLabel)
                        .font(KoalaTypography.system(size: 38, weight: .heavy, design: .rounded, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                        .monospacedDigit()
                    Text("avg wake")
                        .font(KoalaTypography.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }

                HomeWakeLineChart(snapshot: snapshot)
                    .frame(height: 105)

                HStack {
                    Text(snapshot.earliestLabel)
                    Spacer()
                    Text(snapshot.spreadLabel)
                        .foregroundStyle(KoalaTheme.iris)
                    Spacer()
                    Text(snapshot.latestLabel)
                }
                .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(KoalaTheme.inkMuted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "Average wake time \(snapshot.averageLabel). \(snapshot.spreadLabel)."
            )
        } else {
            HomeQuietEmptyState(
                symbol: "waveform.path.ecg",
                title: "No wake pattern yet",
                detail: "Track one night to start the line."
            )
        }
    }
}

private struct HomeWakeLineChart: View {
    let snapshot: HomeWakeLineSnapshot

    var body: some View {
        Canvas { context, size in
            let padding = max(20, Double(snapshot.spreadMinutes) * 0.35)
            let lower = snapshot.earliestMinute - padding
            let upper = snapshot.latestMinute + padding
            let range = max(40, upper - lower)

            func y(_ minute: Double) -> CGFloat {
                size.height * CGFloat(1 - ((minute - lower) / range))
            }

            for fraction in [0.2, 0.8] {
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: size.height * fraction))
                grid.addLine(to: CGPoint(x: size.width, y: size.height * fraction))
                context.stroke(grid, with: .color(KoalaTheme.cardTrack), lineWidth: 1)
            }

            let points = snapshot.points.map { point in
                CGPoint(
                    x: size.width * CGFloat(point.dayIndex) / 6,
                    y: y(point.minute)
                )
            }
            if let first = points.first {
                var line = Path()
                line.move(to: first)
                for point in points.dropFirst() { line.addLine(to: point) }
                context.stroke(
                    line,
                    with: .color(KoalaTheme.iris),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                )
            }
            for (index, point) in points.enumerated() {
                let radius: CGFloat = index == points.count - 1 ? 5 : 4
                let rect = CGRect(
                    x: point.x - radius,
                    y: point.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(Path(ellipseIn: rect), with: .color(KoalaTheme.iris))
            }
        }
    }
}

private struct HomeWeeklyQuestSnapshot {
    struct Day: Identifiable {
        let id: Date
        let date: Date
        let isComplete: Bool
    }

    let days: [Day]

    var completedCount: Int { days.filter(\.isComplete).count }
    var trailingLabel: String { "\(completedCount) / 7" }

    static func make(
        from runs: [WakeRun],
        referenceDate: Date = .now
    ) -> HomeWeeklyQuestSnapshot {
        let calendar = HomeWeeklySleepSnapshot.weekCalendar
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: referenceDate)?.start
            ?? calendar.startOfDay(for: referenceDate)
        let days = (0..<7).compactMap { offset -> Day? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else {
                return nil
            }
            return Day(
                id: date,
                date: date,
                // A completed morning remains part of the user's history even when
                // cloud verification was unavailable. Verification still controls XP;
                // it no longer erases the recorded completion from Home.
                isComplete: !WakeAlarmPresentation.completedRuns(
                    on: date,
                    from: runs,
                    calendar: calendar
                ).isEmpty
            )
        }
        return HomeWeeklyQuestSnapshot(days: days)
    }
}

private struct HomeWeeklyQuestStrip: View {
    let snapshot: HomeWeeklyQuestSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(snapshot.completedCount)")
                    .font(KoalaTypography.system(size: 38, weight: .heavy, design: .rounded, role: .display))
                    .foregroundStyle(KoalaTheme.ink)
                Text("mornings complete")
                    .font(KoalaTypography.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }

            HStack(spacing: 8) {
                ForEach(snapshot.days) { day in
                    VStack(spacing: 7) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(day.isComplete ? KoalaTheme.ink : KoalaTheme.cardTrack)
                            Image(systemName: day.isComplete ? "checkmark" : "circle.fill")
                                .font(KoalaTypography.system(size: day.isComplete ? 13 : 5, weight: .heavy))
                                .foregroundStyle(day.isComplete ? Color.white : KoalaTheme.inkMuted.opacity(0.36))
                        }
                        .frame(height: 42)

                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(snapshot.completedCount) of 7 morning quests complete this week.")
    }
}

private struct HomeQuietEmptyState: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaTheme.inkMuted)
                .frame(width: 40, height: 40)
                .background(KoalaTheme.cardTrack, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.system(size: 12, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HomeConsistencySnapshot {
    struct Metric {
        let title: String
        let score: Int
        let averageTime: String
        let driftMinutes: Int
        let barValues: [Double]
        let tint: Color
    }

    let score: Int
    let status: String
    let scoreDelta: Int?
    let wake: Metric
    let bedtime: Metric

    static func make(
        from nights: [SleepNight],
        calendar: Calendar = .current
    ) -> HomeConsistencySnapshot? {
        let recent = Array(nights.prefix(7))
            .sorted { $0.wakeTime < $1.wakeTime }
        guard recent.count >= 3 else { return nil }

        let wake = metric(
            title: "Wake-up",
            dates: recent.map(\.wakeTime),
            treatsMorningAsNextDay: false,
            tint: KoalaTheme.goodGreen,
            calendar: calendar
        )
        let bedtime = metric(
            title: "Bedtime",
            dates: recent.map(\.bedtime),
            treatsMorningAsNextDay: true,
            tint: KoalaTheme.iris,
            calendar: calendar
        )
        let score = Int(((Double(wake.score) + Double(bedtime.score)) / 2).rounded())

        let previous = Array(nights.dropFirst(7).prefix(7))
        let scoreDelta: Int?
        if previous.count >= 3 {
            let previousWake = metric(
                title: "Wake-up",
                dates: previous.map(\.wakeTime),
                treatsMorningAsNextDay: false,
                tint: KoalaTheme.goodGreen,
                calendar: calendar
            )
            let previousBedtime = metric(
                title: "Bedtime",
                dates: previous.map(\.bedtime),
                treatsMorningAsNextDay: true,
                tint: KoalaTheme.iris,
                calendar: calendar
            )
            let previousScore = Int(
                ((Double(previousWake.score) + Double(previousBedtime.score)) / 2)
                    .rounded()
            )
            scoreDelta = score - previousScore
        } else {
            scoreDelta = nil
        }

        return HomeConsistencySnapshot(
            score: score,
            status: status(for: score),
            scoreDelta: scoreDelta,
            wake: wake,
            bedtime: bedtime
        )
    }

    private static func metric(
        title: String,
        dates: [Date],
        treatsMorningAsNextDay: Bool,
        tint: Color,
        calendar: Calendar
    ) -> Metric {
        let minuteValues = dates.map {
            adjustedMinute(
                for: $0,
                treatsMorningAsNextDay: treatsMorningAsNextDay,
                calendar: calendar
            )
        }
        let average = minuteValues.reduce(0, +) / Double(max(1, minuteValues.count))
        let drift = minuteValues
            .map { abs($0 - average) }
            .reduce(0, +) / Double(max(1, minuteValues.count))
        let driftMinutes = Int(drift.rounded())
        let score = Int(min(100, max(0, 100 - drift)).rounded())
        let barValues = minuteValues.map { minute in
            min(1, max(0.16, 1 - abs(minute - average) / 90))
        }

        return Metric(
            title: title,
            score: score,
            averageTime: timeLabel(for: average, calendar: calendar),
            driftMinutes: driftMinutes,
            barValues: barValues,
            tint: tint
        )
    }

    private static func adjustedMinute(
        for date: Date,
        treatsMorningAsNextDay: Bool,
        calendar: Calendar
    ) -> Double {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        var minute = Double((components.hour ?? 0) * 60 + (components.minute ?? 0))
        if treatsMorningAsNextDay, minute < 12 * 60 {
            minute += 24 * 60
        }
        return minute
    }

    private static func timeLabel(for minuteValue: Double, calendar: Calendar) -> String {
        let normalizedMinute = ((Int(minuteValue.rounded()) % (24 * 60)) + (24 * 60)) % (24 * 60)
        let day = calendar.startOfDay(for: .now)
        let date = calendar.date(
            byAdding: .minute,
            value: normalizedMinute,
            to: day
        ) ?? day
        return date.koalaTimeLabel()
    }

    private static func status(for score: Int) -> String {
        switch score {
        case 70...: "Consistent"
        case 50..<70: "Regular"
        case 30..<50: "Improving"
        default: "Variable"
        }
    }
}

private struct HomeConsistencyView: View {
    let snapshot: HomeConsistencySnapshot?
    let trackedNightCount: Int

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 14) {
                scoreHeader(snapshot)
                scoreBand(snapshot)

                HStack(alignment: .top, spacing: 10) {
                    metricCard(snapshot.wake)
                    metricCard(snapshot.bedtime)
                }
            }
            .accessibilityElement(children: .contain)
        } else {
            consistencyLockedState
        }
    }

    private func scoreHeader(_ snapshot: HomeConsistencySnapshot) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("CONSISTENCY SCORE")
                    .font(KoalaTypography.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(0.7)
                    .foregroundStyle(KoalaTheme.inkMuted)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(snapshot.score)")
                        .font(KoalaTypography.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .contentTransition(.numericText())

                    Text("/100")
                        .font(KoalaTypography.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(KoalaTheme.inkMuted)

                    Text(snapshot.status)
                        .font(KoalaTypography.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.goodGreen)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            KoalaTheme.goodGreen.opacity(0.12),
                            in: Capsule(style: .continuous)
                        )
                }
            }

            Spacer(minLength: 8)

            Text(scoreDeltaLabel(snapshot.scoreDelta))
                .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(scoreDeltaColor(snapshot.scoreDelta))
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Consistency score \(snapshot.score) out of 100, \(snapshot.status). "
                + scoreDeltaAccessibilityLabel(snapshot.scoreDelta)
        )
    }

    private func scoreBand(_ snapshot: HomeConsistencySnapshot) -> some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let spacing: CGFloat = 2
                let availableWidth = max(0, proxy.size.width - (spacing * 3))
                let markerSize: CGFloat = 14

                HStack(spacing: spacing) {
                    KoalaTheme.coral
                        .frame(width: availableWidth * 0.30)
                    KoalaTheme.amber
                        .frame(width: availableWidth * 0.20)
                    KoalaTheme.iris.opacity(0.78)
                        .frame(width: availableWidth * 0.20)
                    KoalaTheme.goodGreen.opacity(0.82)
                        .frame(width: availableWidth * 0.30)
                }
                .clipShape(Capsule(style: .continuous))
                .overlay(alignment: .leading) {
                    Circle()
                        .fill(KoalaTheme.goodGreen)
                        .frame(width: markerSize, height: markerSize)
                        .overlay {
                            Circle().stroke(.white, lineWidth: 3)
                        }
                        .shadow(color: KoalaTheme.goodGreen.opacity(0.28), radius: 4, y: 2)
                        .offset(
                            x: min(
                                max(0, proxy.size.width * CGFloat(snapshot.score) / 100 - markerSize / 2),
                                proxy.size.width - markerSize
                            )
                        )
                }
            }
            .frame(height: 14)

            HStack(spacing: 0) {
                bandLabel("Variable", alignment: .leading)
                bandLabel("Improving", alignment: .center)
                bandLabel("Regular", alignment: .center)
                bandLabel("Consistent", alignment: .trailing)
            }
        }
        .accessibilityHidden(true)
    }

    private func bandLabel(_ text: String, alignment: Alignment) -> some View {
        Text(text)
            .font(KoalaTypography.system(size: 8, weight: .bold, design: .rounded))
            .foregroundStyle(KoalaTheme.inkMuted)
            .frame(maxWidth: .infinity, alignment: alignment)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
    }

    private func metricCard(_ metric: HomeConsistencySnapshot.Metric) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Circle()
                    .fill(metric.tint)
                    .frame(width: 7, height: 7)

                Text(metric.title)
                    .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkSub)

                Spacer(minLength: 4)

                Text("\(metric.score)%")
                    .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()
            }

            HomeConsistencyBars(values: metric.barValues, tint: metric.tint)
                .frame(height: 31)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(metric.averageTime) avg")
                    .font(KoalaTypography.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Spacer(minLength: 2)

                Text("±\(metric.driftMinutes)m")
                    .font(KoalaTypography.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .monospacedDigit()
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            KoalaTheme.cardTrack.opacity(0.56),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(metric.title) consistency \(metric.score) percent. "
                + "Average \(metric.averageTime), within \(metric.driftMinutes) minutes."
        )
    }

    private var consistencyLockedState: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(KoalaTypography.system(size: 25, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)

            VStack(spacing: 4) {
                Text("Building your baseline")
                    .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Track 3 nights to compare your bedtime and wake-up consistency.")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(index < trackedNightCount ? KoalaTheme.goodGreen : KoalaTheme.cardTrack)
                        .frame(width: 10, height: 10)
                }

                Text("\(trackedNightCount) of 3 nights")
                    .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func scoreDeltaLabel(_ delta: Int?) -> String {
        guard let delta else { return "Last 7 nights" }
        if delta == 0 { return "Same as previous" }
        return "\(delta > 0 ? "+" : "")\(delta) vs previous"
    }

    private func scoreDeltaAccessibilityLabel(_ delta: Int?) -> String {
        guard let delta else { return "Based on the last 7 nights." }
        if delta == 0 { return "Unchanged from the previous period." }
        return "\(abs(delta)) points \(delta > 0 ? "higher" : "lower") than the previous period."
    }

    private func scoreDeltaColor(_ delta: Int?) -> Color {
        guard let delta else { return KoalaTheme.inkMuted }
        if delta > 0 { return KoalaTheme.goodGreen }
        if delta < 0 { return KoalaTheme.coral }
        return KoalaTheme.inkMuted
    }
}

private struct HomeConsistencyBars: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(tint.opacity(0.74))
                        .frame(
                            maxWidth: .infinity,
                            minHeight: 4,
                            maxHeight: proxy.size.height * CGFloat(value)
                        )
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct HomeSleepStageSummary: View {
    let night: SleepNight

    private let stageOrder: [SleepPhaseKind] = [.awake, .rem, .core, .deep]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sleep stages")
                    .font(KoalaTypography.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer(minLength: 8)

                Text("Estimated")
                    .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }

            HomeSleepStageTimeline(night: night, order: stageOrder)
                .frame(height: 92)

            HStack {
                Text(night.bedtime.koalaTimeLabel())
                Spacer()
                Text(midpoint.koalaTimeLabel())
                Spacer()
                Text(night.wakeTime.koalaTimeLabel())
            }
            .font(KoalaTypography.system(size: 9, weight: .bold, design: .rounded))
            .foregroundStyle(KoalaTheme.inkMuted)

            Grid(horizontalSpacing: 14, verticalSpacing: 9) {
                GridRow {
                    legendItem(.awake)
                    legendItem(.rem)
                }
                GridRow {
                    legendItem(.core)
                    legendItem(.deep)
                }
            }
        }
    }

    private var midpoint: Date {
        night.bedtime.addingTimeInterval(night.duration / 2)
    }

    private func legendItem(_ phase: SleepPhaseKind) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(color(phase))
                .frame(width: 10, height: 10)

            Text(label(phase))
                .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(KoalaTheme.inkSub)

            Spacer(minLength: 4)

            Text(night.phaseSummary.duration(for: phase).koalaDurationLabel)
                .font(KoalaTypography.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func label(_ phase: SleepPhaseKind) -> String {
        switch phase {
        case .awake: "Awake"
        case .rem: "REM"
        case .core: "Light"
        case .deep: "Deep"
        }
    }

    private func color(_ phase: SleepPhaseKind) -> Color {
        switch phase {
        case .awake: KoalaTheme.awakeBar
        case .rem: KoalaTheme.remBar
        case .core: KoalaTheme.lightBar
        case .deep: KoalaTheme.deepBar
        }
    }
}

private struct HomeSleepStageTimeline: View {
    let night: SleepNight
    let order: [SleepPhaseKind]

    private let laneSpacing: CGFloat = 23
    private let segmentHeight: CGFloat = 13

    var body: some View {
        Canvas { context, size in
            drawGrid(in: &context, size: size)
            drawSegments(in: &context, size: size)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        for index in order.indices {
            let y = laneSpacing * (CGFloat(index) + 0.5)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(
                path,
                with: .color(KoalaTheme.cardTrack.opacity(0.9)),
                style: StrokeStyle(lineWidth: 1, dash: [3, 5])
            )
        }
    }

    private func drawSegments(in context: inout GraphicsContext, size: CGSize) {
        let segments = visibleSegments
        guard !segments.isEmpty else { return }

        for (current, next) in zip(segments, segments.dropFirst()) {
            let transitionDate = min(current.endDate, next.startDate)
            let x = xPosition(for: transitionDate, width: size.width)
            let startY = laneCenter(current.phase)
            let endY = laneCenter(next.phase)
            let bridge = CGRect(
                x: x - 1.25,
                y: min(startY, endY),
                width: 2.5,
                height: max(2.5, abs(endY - startY))
            )
            context.fill(
                Path(roundedRect: bridge, cornerRadius: 1.25),
                with: .color(KoalaTheme.inkMuted.opacity(0.28))
            )
        }

        for segment in segments {
            let startX = xPosition(
                for: max(segment.startDate, night.bedtime),
                width: size.width
            )
            let endX = xPosition(
                for: min(segment.endDate, night.wakeTime),
                width: size.width
            )
            let width = max(4, endX - startX)
            let rect = CGRect(
                x: min(startX, max(0, size.width - width)),
                y: laneCenter(segment.phase) - segmentHeight / 2,
                width: min(width, size.width),
                height: segmentHeight
            )
            context.fill(
                Path(roundedRect: rect, cornerRadius: segmentHeight / 2),
                with: .color(color(segment.phase))
            )
        }
    }

    private var visibleSegments: [SleepPhaseSegment] {
        night.phaseSegments
            .filter { $0.endDate > night.bedtime && $0.startDate < night.wakeTime }
            .sorted { $0.startDate < $1.startDate }
    }

    private func xPosition(for date: Date, width: CGFloat) -> CGFloat {
        let progress = date.timeIntervalSince(night.bedtime) / max(night.duration, 1)
        return width * CGFloat(min(1, max(0, progress)))
    }

    private func laneCenter(_ phase: SleepPhaseKind) -> CGFloat {
        let index = order.firstIndex(of: phase) ?? 0
        return laneSpacing * (CGFloat(index) + 0.5)
    }

    private func color(_ phase: SleepPhaseKind) -> Color {
        switch phase {
        case .awake: KoalaTheme.awakeBar
        case .rem: KoalaTheme.remBar
        case .core: KoalaTheme.lightBar
        case .deep: KoalaTheme.deepBar
        }
    }

    private func label(_ phase: SleepPhaseKind) -> String {
        switch phase {
        case .awake: "Awake"
        case .rem: "REM"
        case .core: "Light"
        case .deep: "Deep"
        }
    }

    private var accessibilitySummary: String {
        let summary = night.phaseSummary
        return order
            .map { "\(label($0)) \(summary.duration(for: $0).koalaDurationLabel)" }
            .joined(separator: ", ")
    }
}

/// A lightweight contact shadow that visually seats the transparent Rive mascot
/// in the scene without coupling the effect to any one animation artboard.
private struct HomeMascotGroundingShadow: View {
    let phase: HomeBackgroundPhase

    var body: some View {
        ZStack {
            Ellipse()
                .fill(shadowColor.opacity(diffuseOpacity))
                .frame(width: 164, height: 24)
                .blur(radius: 9)

            Ellipse()
                .fill(shadowColor.opacity(contactOpacity))
                .frame(width: 98, height: 9)
                .blur(radius: 3.5)
        }
        .frame(width: 184, height: 34)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var shadowColor: Color {
        switch phase {
        case .day:
            Color(hex: 0x465329)
        case .night:
            Color(hex: 0x06151e)
        }
    }

    private var diffuseOpacity: Double {
        switch phase {
        case .day: 0.19
        case .night: 0.30
        }
    }

    private var contactOpacity: Double {
        switch phase {
        case .day: 0.28
        case .night: 0.42
        }
    }
}

private enum HomeBackgroundPhase: Equatable {
    case day
    case night

    init(date: Date, calendar: Calendar = .current) {
        let hour = calendar.component(.hour, from: date)
        self = (6..<18).contains(hour) ? .day : .night
    }

    var assetName: String {
        switch self {
        case .day: "HomeBackgroundDay"
        case .night: "HomeBackgroundNight"
        }
    }

    var groundExtension: Color {
        switch self {
        case .day: Color(hex: 0x84a466)
        case .night: Color(hex: 0x203f48)
        }
    }

    var primaryText: Color {
        switch self {
        case .day: Color(hex: 0x233429)
        case .night: .white
        }
    }

    var secondaryText: Color {
        switch self {
        case .day: Color(hex: 0x52685b)
        case .night: Color(hex: 0xcad2ff)
        }
    }

    var streakIcon: Color {
        switch self {
        case .day: KoalaTheme.amber
        case .night: KoalaTheme.starGlow
        }
    }

    var textShadow: Color {
        switch self {
        case .day: .white.opacity(0.72)
        case .night: .black.opacity(0.45)
        }
    }

    var bannerSurface: Color {
        switch self {
        case .day: .white.opacity(0.80)
        case .night: .white.opacity(0.10)
        }
    }

    var bannerStroke: Color {
        switch self {
        case .day: .white.opacity(0.64)
        case .night: .white.opacity(0.16)
        }
    }

    var bannerShadow: Color {
        switch self {
        case .day: .black.opacity(0.12)
        case .night: .black.opacity(0.18)
        }
    }
}

private struct HomeSceneBackground: View {
    let phase: HomeBackgroundPhase

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                phase.groundExtension

                // The artwork is a 9:16 composition. Keep its full horizontal
                // composition and horizon stable on taller modern iPhones, then
                // continue the deliberately texture-light ground below it.
                Image(phase.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width)

                readabilityOverlay
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var readabilityOverlay: some View {
        switch phase {
        case .day:
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0.18), location: 0),
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.06), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .night:
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.08), location: 0),
                    .init(color: .clear, location: 0.42),
                    .init(color: .black.opacity(0.18), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

private struct LifeRow: View {
    let remaining: Int
    let phase: HomeBackgroundPhase

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<KoalaStore.maximumLives, id: \.self) { index in
                Image(systemName: index < remaining ? "heart.fill" : "heart")
                    .font(KoalaTypography.system(size: 20, weight: .bold))
                    .foregroundStyle(
                        index < remaining
                            ? KoalaTheme.heart
                            : phase.primaryText.opacity(0.72)
                    )
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(min(remaining, KoalaStore.maximumLives)) of "
                + "\(KoalaStore.maximumLives) lives remaining"
        )
    }
}

private struct StageBar: View {
    let name: String
    let value: TimeInterval
    let maxValue: TimeInterval
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name)
                .font(KoalaTypography.system(size: 15, weight: .bold))
                .foregroundStyle(KoalaTheme.inkSub)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(KoalaTheme.cardTrack)
                    Capsule()
                        .fill(color)
                        .frame(width: max(6, geo.size.width * fraction))
                }
            }
            .frame(height: 8)
            Text(value.koalaDurationLabel)
                .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fraction: CGFloat {
        guard maxValue > 0 else { return 0 }
        return CGFloat(min(1, value / maxValue))
    }
}

private struct TimeAsleepRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().fill(KoalaTheme.ink)
            Circle().stroke(Color(hex: 0x2a2c3e), lineWidth: 6)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, fraction))))
                .stroke(KoalaTheme.iris, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "moon.fill")
                .font(KoalaTypography.system(size: 22, weight: .heavy))
                .foregroundStyle(KoalaTheme.starGlow)
        }
        .frame(width: 74, height: 74)
        .accessibilityHidden(true)
    }
}

private struct ScoreDial: View {
    let score: Int

    var body: some View {
        ZStack {
            Circle().stroke(KoalaTheme.cardTrack, lineWidth: 9)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, Double(score) / 100))))
                .stroke(KoalaTheme.goodGreen, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(KoalaTypography.system(
                    size: 30,
                    weight: .heavy,
                    design: .rounded,
                    role: .display
                ))
                .foregroundStyle(KoalaTheme.ink)
        }
        .frame(width: 96, height: 96)
        .accessibilityLabel("Sleep score \(score)")
    }
}

private struct MicrophonePermissionHelpView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            KoalaTheme.nightDeep.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer(minLength: 20)

                Image("KoalaCharacterSitting")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190, height: 190)
                    .shadow(color: KoalaTheme.lavender.opacity(0.30), radius: 24, y: 12)

                VStack(spacing: 10) {
                    Text("Microphone is off")
                        .font(KoalaTypography.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text("Koala needs microphone access to start sleep tracking. Turn it on in Settings, then come back to start tonight's session.")
                        .font(KoalaTypography.style(.body, weight: .semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 12) {
                    Button {
                        if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                            openURL(settingsURL)
                        }
                    } label: {
                        Label("Open Settings", systemImage: "gearshape.fill")
                            .font(KoalaTypography.style(.headline, weight: .heavy))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 17)
                            .background(KoalaTheme.iris, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        dismiss()
                    } label: {
                        Text("Not now")
                            .font(KoalaTypography.style(.headline, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .foregroundStyle(KoalaTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 20)
            }
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Alarm / goal editor

struct AlarmEditSheet: View {
    @EnvironmentObject private var store: KoalaStore
    @Environment(\.dismiss) private var dismiss

    @State private var bedtime = Date()
    @State private var wakeTime = Date()
    @State private var alarmOn = true
    @State private var smartWakeOn = true
    @State private var smartWindow = 25
    @State private var smartSensitivity: SmartWakeSensitivity = .balanced
    @State private var snoozeMinutes = 9
    @State private var autoSnoozeMinutes = 2
    @State private var hapticsOn = true
    @State private var timeSensitiveOn = true
    @State private var windDownOn = true
    @State private var windDownLeadMinutes = 30
    @State private var alarmSoundID = AlarmSound.defaultID
    @State private var didSeed = false
    @StateObject private var alarmPreviewPlayer = AlarmPlayer()

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                header

                SleepScheduleDial(
                    bedtime: $bedtime,
                    wakeTime: $wakeTime,
                    sleepGoalText: sleepGoalText
                )
                .frame(width: 300, height: 300)
                .frame(maxWidth: .infinity)

                summaryRow
                alarmCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .presentationDetents([.large])
        .presentationBackground(KoalaTheme.nightSheetGradient)
        .presentationDragIndicator(.visible)
        .onAppear(perform: seed)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button("Cancel") { dismiss() }
                    .font(KoalaTypography.system(size: 16, weight: .semibold))
                    .foregroundStyle(KoalaTheme.secondaryText)
                Spacer()
                KoalaSheetDoneButton { commit(); dismiss() }
            }
            Text("Bedtime & alarm")
                .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(.top, 8)
    }

    private var summaryRow: some View {
        HStack(spacing: 36) {
            summary(title: "Bedtime", value: timeText(bedtime), symbol: "moon.fill", tint: KoalaTheme.lavender)
            summary(title: "Wake Up", value: timeText(wakeTime), symbol: "sunrise.fill", tint: KoalaTheme.amber)
        }
        .padding(.vertical, 4)
    }

    private func summary(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 25, weight: .heavy))
                .foregroundStyle(tint)
                .frame(height: 28)
            Text(value)
                .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Text(title)
                .font(KoalaTypography.system(size: 15, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private var alarmCard: some View {
        HomeCard {
            VStack(spacing: 14) {
                alarmToggle(
                    title: "Wake alarm",
                    subtitle: alarmOn
                        ? "Koala will ring at \(timeText(wakeTime))."
                        : "Morning alarms and wind-down reminders are off.",
                    symbol: "alarm.fill",
                    tint: KoalaTheme.amber,
                    isOn: $alarmOn
                )

                if alarmOn {
                    alarmDivider

                    alarmToggle(
                        title: "Smart wake alarm",
                        subtitle: smartWakeOn
                            ? "Koala can ring earlier when the microphone estimate looks light or awake."
                            : "Koala will only ring at the exact wake time.",
                        symbol: "sparkles",
                        tint: KoalaTheme.teal,
                        isOn: $smartWakeOn
                    )

                    if smartWakeOn {
                        alarmDivider
                        sensitivityPicker
                        alarmDivider
                        KoalaStepperRow(
                            title: "Wake window",
                            subtitle: smartWindow == 0 ? "Wake exactly on time" : "Up to \(smartWindow)m early",
                            value: smartWindow == 0 ? "On time" : "\(smartWindow)m",
                            canDecrement: smartWindow > 0,
                            canIncrement: smartWindow < 45,
                            onDecrement: { smartWindow = max(0, smartWindow - 5) },
                            onIncrement: { smartWindow = min(45, smartWindow + 5) }
                        )
                    }

                    alarmDivider
                    alarmSoundPicker

                    alarmDivider
                    KoalaStepperRow(
                        title: "Snooze",
                        subtitle: "How long Koala waits before ringing again.",
                        value: "\(snoozeMinutes)m",
                        canDecrement: snoozeMinutes > 1,
                        canIncrement: snoozeMinutes < 30,
                        onDecrement: { snoozeMinutes = max(1, snoozeMinutes - 1) },
                        onIncrement: { snoozeMinutes = min(30, snoozeMinutes + 1) }
                    )

                    alarmDivider
                    KoalaStepperRow(
                        title: "Auto-snooze",
                        subtitle: autoSnoozeMinutes == 0
                            ? "Keep ringing until you choose Snooze or Stop."
                            : "If ignored, Koala snoozes after \(autoSnoozeMinutes)m.",
                        value: autoSnoozeMinutes == 0 ? "Off" : "\(autoSnoozeMinutes)m",
                        canDecrement: autoSnoozeMinutes > 0,
                        canIncrement: autoSnoozeMinutes < 10,
                        onDecrement: { autoSnoozeMinutes = max(0, autoSnoozeMinutes - 1) },
                        onIncrement: { autoSnoozeMinutes = min(10, autoSnoozeMinutes + 1) }
                    )

                    alarmDivider
                    alarmToggle(
                        title: "Haptics",
                        subtitle: "Pulse the phone while the in-app alarm rings.",
                        symbol: "iphone.radiowaves.left.and.right",
                        tint: KoalaTheme.lavender,
                        isOn: $hapticsOn
                    )

                    alarmDivider
                    alarmToggle(
                        title: "Time Sensitive",
                        subtitle: "Mark the firm wake notification so it can break through Focus when allowed.",
                        symbol: "bell.badge.fill",
                        tint: KoalaTheme.iris,
                        isOn: $timeSensitiveOn
                    )

                    alarmDivider
                    alarmToggle(
                        title: "Wind-down reminder",
                        subtitle: windDownOn ? windDownSubtitle : "No evening reminder before bed.",
                        symbol: "moon.zzz.fill",
                        tint: KoalaTheme.plum,
                        isOn: $windDownOn
                    )

                    if windDownOn {
                        alarmDivider
                        KoalaStepperRow(
                            title: "Reminder lead time",
                            subtitle: "How early the bedtime nudge arrives.",
                            value: windDownLeadMinutes == 0 ? "At bed" : "\(windDownLeadMinutes)m",
                            canDecrement: windDownLeadMinutes > 0,
                            canIncrement: windDownLeadMinutes < 120,
                            onDecrement: { windDownLeadMinutes = max(0, windDownLeadMinutes - 5) },
                            onIncrement: { windDownLeadMinutes = min(120, windDownLeadMinutes + 5) }
                        )
                    }
                }
            }
            .environment(\.colorScheme, .light)
        }
        .onDisappear {
            alarmPreviewPlayer.stop()
        }
    }

    private var sensitivityPicker: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Wake sensitivity")
                .font(KoalaTypography.system(size: 17, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
            Picker("Wake sensitivity", selection: $smartSensitivity) {
                ForEach(SmartWakeSensitivity.allCases) { sensitivity in
                    Text(sensitivity.label).tag(sensitivity)
                }
            }
            .pickerStyle(.segmented)
            Text(smartSensitivity.detail)
                .font(KoalaTypography.system(size: 13, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private var alarmSoundPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Alarm sound")
                    .font(KoalaTypography.system(size: 17, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Used by the wake screen and the firm wake notification. Tap to preview.")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 8) {
                ForEach(AlarmSound.options) { sound in
                    alarmSoundOption(sound)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func alarmSoundOption(_ sound: AlarmSound) -> some View {
        let selected = sound.id == alarmSoundID

        return Button {
            alarmSoundID = sound.id
            alarmPreviewPlayer.preview(sound: sound)
            Haptics.impact(.light)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: sound.symbol)
                    .font(KoalaTypography.system(size: 16, weight: .heavy))
                    .foregroundStyle(sound.tint)
                    .frame(width: 34, height: 34)
                    .background(sound.tint.opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(sound.title)
                        .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(sound.detail)
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(KoalaTypography.system(size: 21, weight: .semibold))
                    .foregroundStyle(selected ? KoalaTheme.goodGreen : KoalaTheme.inkMuted.opacity(0.45))
            }
            .padding(12)
            .background(
                selected ? sound.tint.opacity(0.10) : KoalaTheme.cardTrack.opacity(0.55),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? sound.tint.opacity(0.38) : Color.black.opacity(0.04), lineWidth: selected ? 1.5 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sound.title)
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityHint("Selects and previews this alarm sound.")
    }

    private func alarmToggle(
        title: String,
        subtitle: String,
        symbol: String,
        tint: Color,
        isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(0.18))
                    Image(systemName: symbol)
                        .font(KoalaTypography.system(size: 16, weight: .heavy))
                        .foregroundStyle(tint)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(KoalaTypography.system(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(subtitle)
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(KoalaTheme.goodGreen)
        .padding(.vertical, 3)
    }

    private var alarmDivider: some View {
        Divider().overlay(KoalaTheme.cardTrack)
    }

    // MARK: - Seed / commit

    private func seed() {
        guard !didSeed else { return }
        bedtime = timeToday(from: store.alarmSettings.nextBedtimeDate)
        wakeTime = timeToday(from: store.alarmSettings.wakeDate)
        alarmOn = store.alarmSettings.isEnabled
        smartWakeOn = store.alarmSettings.smartWakeEnabled
        smartWindow = store.alarmSettings.smartWindowMinutes
        smartSensitivity = store.alarmSettings.smartWakeSensitivity
        snoozeMinutes = store.alarmSettings.snoozeMinutes
        autoSnoozeMinutes = store.alarmSettings.autoSnoozeMinutes
        hapticsOn = store.alarmSettings.hapticsEnabled
        timeSensitiveOn = store.alarmSettings.timeSensitiveNotificationsEnabled
        windDownOn = store.alarmSettings.windDownReminderEnabled
        windDownLeadMinutes = store.alarmSettings.windDownMinutesBeforeBedtime
        alarmSoundID = store.alarmSettings.alarmSound.id
        didSeed = true
    }

    private func commit() {
        var settings = store.alarmSettings
        settings.setWakeTime(from: wakeTime)
        settings.sleepGoalHours = Double(sleepGoalMinutes) / 60
        settings.isEnabled = alarmOn
        settings.smartWakeEnabled = smartWakeOn
        settings.smartWindowMinutes = smartWindow
        settings.smartWakeSensitivity = smartSensitivity
        settings.snoozeMinutes = snoozeMinutes
        settings.autoSnoozeMinutes = autoSnoozeMinutes
        settings.hapticsEnabled = hapticsOn
        settings.timeSensitiveNotificationsEnabled = timeSensitiveOn
        settings.windDownReminderEnabled = windDownOn
        settings.windDownMinutesBeforeBedtime = windDownLeadMinutes
        settings.soundName = alarmSoundID
        store.alarmSettings = settings
    }

    // MARK: - Derived values

    private var sleepGoalMinutes: Int {
        let bed = minutesSinceMidnight(bedtime)
        let wake = minutesSinceMidnight(wakeTime)
        let overnight = wake > bed ? wake - bed : wake + 24 * 60 - bed
        return min(max(overnight, 5 * 60), 11 * 60)
    }

    private var sleepGoalText: String {
        "\(sleepGoalMinutes / 60)h \(String(format: "%02d", sleepGoalMinutes % 60))m"
    }

    private func timeText(_ date: Date) -> String {
        date.koalaTimeLabel()
    }

    private var windDownSubtitle: String {
        if windDownLeadMinutes == 0 {
            return "Nudge right at your \(timeText(bedtime)) bedtime."
        }
        return "\(windDownLeadMinutes)m before your \(timeText(bedtime)) bedtime."
    }

    private func minutesSinceMidnight(_ date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private func timeToday(from date: Date, calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return calendar.date(bySettingHour: components.hour ?? 0, minute: components.minute ?? 0, second: 0, of: Date()) ?? Date()
    }
}

// MARK: - Mood mapping (sleep score → friendly copy)

private struct KoalaSleepMood {
    let score: Int

    var label: String {
        switch score {
        case 85...100: "Great rest"
        case 72..<85: "Steady night"
        case 60..<72: "Light night"
        default: "Recovery"
        }
    }

    var message: String {
        switch score {
        case 85...100: "Deep sleep was strong — keep your wind-down routine."
        case 72..<85: "Good base. A calm wind-down can tighten the sleep window."
        case 60..<72: "Aim for one easy win today: light, movement, or an earlier screen cutoff."
        default: "No pressure. Shorten the checklist and focus on recovery tonight."
        }
    }

    var tint: Color {
        switch score {
        case 85...100: KoalaTheme.gold
        case 72..<85: KoalaTheme.teal
        case 60..<72: KoalaTheme.amber
        default: KoalaTheme.rose
        }
    }
}
