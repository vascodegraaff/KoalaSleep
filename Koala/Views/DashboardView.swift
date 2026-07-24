import AVFoundation
import MetalKit
import class RiveRuntime.RiveModel
import class RiveRuntime.RiveView
import class RiveRuntime.RiveViewModel
import SwiftUI
import UIKit

private struct CompletedNightAchievementContext {
    let completionID: String
    let unlockedAchievementIDsBefore: [String]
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
    @State private var showingSleepMode = false
    @State private var showingMorningSummary = false
    @State private var showingPlacementReminder = false
    @State private var showingMicrophonePermissionHelp = false
    @State private var showingAlarmEditor = false
    @State private var showingStreakDetail = false
    @State private var mascotReaction: HomeMascotReaction?
    @State private var completedNightAchievementContext: CompletedNightAchievementContext?
    @AppStorage("koala.home-mascot.last-presented-night-id") private var lastPresentedMascotNightID = ""

    private let homeCardColumnMaxWidth: CGFloat = 408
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

                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            homeHeroSpacer(
                                phase: phase,
                                topSafeArea: 0,
                                // Let the first card sit closer to the mascot so the
                                // complete daily-action stack reads above the tab bar.
                                heightReduction: 18
                            )
                            self.foldingCardSections
                                // A short feed must still have enough travel for its
                                // leading card to cover the fixed hero, like BitePal.
                                .frame(
                                    minHeight: geometry.size.height
                                        + (HomeFoldSection.foldedHeaderHeight / 2),
                                    alignment: .top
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
        .fullScreenCover(isPresented: $showingMicrophonePermissionHelp) {
            MicrophonePermissionHelpView()
        }
        .fullScreenCover(isPresented: $showingStreakDetail) {
            HomeStreakDetailView(progress: rhythmProgress)
        }
        .fullScreenCover(isPresented: $showingSleepMode, onDismiss: {
            showingMorningSummary = false
            presentMorningMascotReactionIfNeeded()
            publishCompletedNightAchievementsIfNeeded()
            wakeFlowRouter.notifySleepFlowDismissed()
        }) {
            SleepModeView(
                isPresented: $showingSleepMode,
                startsInMorningSummary: showingMorningSummary
            ) { quality, endReason in
                finishSleepFromToday(quality: quality, endReason: endReason)
            }
            .environmentObject(store)
            .environmentObject(audioRecorder)
            .environmentObject(sleepSoundPlayer)
        }
        .onAppear(perform: presentMorningMascotReactionIfNeeded)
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
            if store.activeSession != nil {
                showingMorningSummary = true
                sleepSoundPlayer.stop()
                _ = audioRecorder.stop()
                showingSleepMode = true
            }
            wakeCompletions.markSleepSummaryDelivered(runID: request.runID)
            wakeFlowRouter.consumeSleepSummaryRequest()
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
            rhythmProgress: rhythmProgress
        )

        // This fixed layer is already laid out inside the top safe area.
        return HomeHeroLayout(topSafeArea: 0) {
            heroHUD(phase: phase, exposesAccessibility: false)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            HomeMascotView(
                presentation: presentation,
                reaction: mascotReaction,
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
            .background(alignment: .bottom) {
                HomeMascotGroundingShadow(phase: phase)
                    .offset(y: -15)
            }
            .offset(y: -42)
        }
    }

    private func homeHeroSpacer(
        phase: HomeBackgroundPhase,
        topSafeArea: CGFloat,
        heightReduction: CGFloat = 0
    ) -> some View {
        HomeHeroLayout(
            topSafeArea: topSafeArea,
            heightReduction: heightReduction
        ) {
            heroHUD(phase: phase, exposesAccessibility: true)
                // Keep the controls in the scrolling hit-test/accessibility layer
                // while their visible counterparts remain in the fixed scene.
                .opacity(0.001)

            // The animated Koala lives in the scene layer behind the ScrollView.
            // Reserving its viewport here lets status and cards begin below it,
            // then naturally pass over it as the user scrolls.
            Color.clear
                .accessibilityHidden(true)
        }
    }

    private func heroHUD(
        phase: HomeBackgroundPhase,
        exposesAccessibility: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(store.alarmSettings.mascotName)
                    .font(.custom("AvenirNext-Heavy", size: 34, relativeTo: .largeTitle))
                    .foregroundStyle(phase.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .shadow(color: phase.textShadow, radius: 8, y: 3)
                    .accessibilityHidden(!exposesAccessibility)

                Button {
                    Haptics.impact(.light)
                    showingStreakDetail = true
                } label: {
                    HeartRow(
                        filled: rhythmProgress.currentWeekCount,
                        phase: phase
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHidden(!exposesAccessibility)
                .accessibilityHint("Opens your weekly rhythm")
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                streakButton(phase: phase)
                xpButton(phase: phase)
            }
            .padding(.top, 3)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
            .accessibilityHidden(!exposesAccessibility)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func streakButton(phase: HomeBackgroundPhase) -> some View {
        Button {
            Haptics.impact(.light)
            showingStreakDetail = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(KoalaTheme.amber)
                    .accessibilityHidden(true)

                Text("\(rhythmProgress.weekStreak)")
                    .font(.custom("AvenirNext-DemiBold", size: 18, relativeTo: .headline))
                    .monospacedDigit()
                    .foregroundStyle(phase.primaryText)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 44)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .koalaGlass(
            in: Capsule(style: .continuous),
            tint: .white.opacity(0.18),
            interactive: true
        )
        .overlay {
            Capsule(style: .continuous)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: phase.bannerShadow.opacity(0.38), radius: 7, y: 3)
        .accessibilityLabel(
            "Rhythm streak, \(rhythmProgress.weekStreak) "
                + "\(rhythmProgress.weekStreak == 1 ? "week" : "weeks")"
        )
        .accessibilityHint("Opens your weekly rhythm")
    }

    private func xpButton(phase: HomeBackgroundPhase) -> some View {
        Button {
            Haptics.impact(.light)
            onXPSelected()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(KoalaTheme.iris)
                    .accessibilityHidden(true)

                Text("\(progression.levelProgress.totalXP) XP")
                    .font(.custom("AvenirNext-DemiBold", size: 16, relativeTo: .headline))
                    .monospacedDigit()
                    .foregroundStyle(phase.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 44)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .koalaGlass(
            in: Capsule(style: .continuous),
            tint: .white.opacity(0.18),
            interactive: true
        )
        .overlay {
            Capsule(style: .continuous)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: phase.bannerShadow.opacity(0.38), radius: 7, y: 3)
        .accessibilityLabel("\(progression.levelProgress.totalXP) experience points")
        .accessibilityHint("Opens the leaderboard")
        .accessibilityIdentifier("home.xp-leaderboard")
    }

    // MARK: - Above-fold progression

    private var foldingCardSections: some View {
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            Section {
                foldingSectionBody {
                    progressionFoldBody
                }
                .padding(.bottom, HomeFoldSection.interCardSpacing)
            } header: {
                foldingSectionHeader(title: "Level \(progression.levelProgress.level)")
            }

            Section {
                foldingSectionBody {
                    alarmFoldBody
                }
                .padding(.bottom, HomeFoldSection.interCardSpacing)
            } header: {
                foldingSectionHeader(title: "Wake-up alarm")
            }

            Section {
                foldingSectionBody {
                    trackingFoldBody
                }
                .padding(.bottom, HomeFoldSection.interCardSpacing)
            } header: {
                foldingSectionHeader(title: "Sleep tracking")
            }

            Section {
                foldingSectionBody {
                    sleepSummaryFoldBody
                }
                .padding(.bottom, HomeFoldSection.interCardSpacing)
            } header: {
                foldingSectionHeader(
                    title: selectedNight == nil ? "Sleep summary" : "Last night",
                    trailing: selectedNight.map { KoalaSleepMood(score: $0.quality).label }
                )
            }
        }
    }

    private func foldingSectionHeader(
        title: String,
        trailing: String? = nil
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)

            Spacer(minLength: 8)

            if let trailing {
                Text(trailing)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(KoalaTheme.iris)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, HomeFoldSection.horizontalContentPadding)
        .frame(maxWidth: .infinity, minHeight: HomeFoldSection.foldedHeaderHeight)
        .background(
            KoalaTheme.cardSurface,
            in: RoundedRectangle(
                cornerRadius: HomeFoldSection.cardCornerRadius,
                style: .continuous
            )
        )
        .padding(.horizontal, HomeFoldSection.horizontalScreenPadding)
        .frame(maxWidth: homeCardColumnMaxWidth)
        .frame(maxWidth: .infinity)
        .zIndex(2)
        .accessibilityAddTraits(.isHeader)
    }

    private func foldingSectionBody<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(KoalaTheme.cardTrack)
                .frame(height: HomeFoldSection.dividerHeight)
                .padding(.horizontal, HomeFoldSection.horizontalContentPadding)
                .padding(.top, HomeFoldSection.headerBodyOverlap)

            content()
                .padding(.horizontal, HomeFoldSection.horizontalContentPadding)
                .padding(.top, HomeFoldSection.contentTopSpacing)
                .padding(.bottom, HomeFoldSection.contentBottomSpacing)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
            .background(
                KoalaTheme.cardSurface,
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: HomeFoldSection.cardCornerRadius,
                    bottomTrailingRadius: HomeFoldSection.cardCornerRadius,
                    topTrailingRadius: 0,
                    style: .continuous
                )
            )
            .padding(.horizontal, HomeFoldSection.horizontalScreenPadding)
            .frame(maxWidth: homeCardColumnMaxWidth)
            .frame(maxWidth: .infinity)
            .padding(.top, -HomeFoldSection.headerBodyOverlap)
    }

    private var progressionFoldBody: some View {
        let progress = progression.levelProgress
        let goal = max(1, progress.nextLevelXP - progress.levelStartXP)

        return VStack(spacing: 10) {
            HomeProgressBar(
                value: Double(progress.xpIntoLevel),
                total: Double(goal),
                tint: KoalaTheme.iris
            )

            HStack {
                Text("\(progress.xpIntoLevel) / \(goal) XP")
                Spacer()
                Text("\(progress.xpNeededForNextLevel) XP to Level \(progress.level + 1)")
            }
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(KoalaTheme.inkSub)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Level \(progress.level), \(progress.xpIntoLevel) of \(goal) XP"
        )
    }

    @ViewBuilder
    private var alarmFoldBody: some View {
        if let nextAlarm = WakeAlarmPresentation.nextEnabledAlarm(
            in: wakeAlarms.alarms,
            after: .now
        ) {
            Button {
                showingAlarmEditor = true
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "alarm.fill")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(KoalaTheme.amber)
                        .frame(width: 42, height: 42)
                        .background(KoalaTheme.amber.opacity(0.14), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(nextAlarm.fireDate.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Text(WakeAlarmPresentation.scheduleSummary(for: nextAlarm.alarm))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(KoalaTheme.inkSub)
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }
            .buttonStyle(.plain)
        } else {
            Button {
                showingAlarmEditor = true
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "alarm")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(KoalaTheme.iris)
                        .frame(width: 42, height: 42)
                        .background(KoalaTheme.iris.opacity(0.13), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Set your wake-up")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Text("Choose a sound and wake-up quest")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(KoalaTheme.iris, in: Circle())
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var trackingFoldBody: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Bedtime")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .textCase(.uppercase)
                    .tracking(0.6)

                Text(store.alarmSettings.formattedNextBedtime)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 8)

            Button {
                startOrOpenSleepFromToday()
            } label: {
                Text(store.activeSession == nil ? "Start sleep" : "Open sleep")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 46)
                    .background(
                        KoalaTheme.iris,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sleep-journey.start-open")
        }
    }

    @ViewBuilder
    private var sleepSummaryFoldBody: some View {
        if let night = selectedNight {
            let mood = KoalaSleepMood(score: night.quality)

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Time asleep")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                        Text(night.duration.koalaDurationLabel)
                            .font(.largeTitle.weight(.heavy))
                            .fontDesign(.rounded)
                            .foregroundStyle(KoalaTheme.ink)
                        Text(goalDeltaText(night))
                            .font(.subheadline.weight(.heavy))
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
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "Last night. Sleep score \(night.quality), \(mood.label). "
                    + "Time asleep \(night.duration.koalaDurationLabel)."
            )
        } else {
            VStack(spacing: 10) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                Text("Start sleep tonight to see your summary here tomorrow.")
                    .font(.subheadline.weight(.semibold))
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
                        .font(.headline.weight(.heavy))
                        .fontDesign(.rounded)
                        .foregroundStyle(KoalaTheme.ink)
                    Spacer()
                    Text(mood.label)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(KoalaTheme.goodGreen)
                }

                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Time asleep")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                        Text(night.duration.koalaDurationLabel)
                            .font(.largeTitle.weight(.heavy))
                            .fontDesign(.rounded)
                            .foregroundStyle(KoalaTheme.ink)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text(goalDeltaText(night))
                            .font(.subheadline.weight(.heavy))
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
                .font(.title3.weight(.heavy))
                .fontDesign(.rounded)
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
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                Text("Not enough sleep data")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Tap Start sleep tonight and Koala will show your time asleep and score here in the morning.")
                    .font(.system(size: 15, weight: .semibold))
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
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(KoalaTheme.inkMuted)
    }

    private func cardLabel(_ text: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.system(size: 15, weight: .bold))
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
        date.formatted(date: .omitted, time: .shortened)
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
            showingMorningSummary = false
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
        store.startSleep(
            at: AppConfiguration.sleepJourneyTest
                ? AppConfiguration.sleepJourneySessionStart
                : Date()
        )
        showingMorningSummary = false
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
        let unlockedAchievementIDsBefore = Achievement.all(for: store)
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
            unlockedAchievementIDsAfter: Achievement.all(for: store)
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

private struct HomeStreakDetailView: View {
    @Environment(\.dismiss) private var dismiss

    let progress: RhythmProgress

    @State private var visibleMonth: Date

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 4),
        count: 7
    )

    init(progress: RhythmProgress) {
        self.progress = progress
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year, .month], from: .now)
        _visibleMonth = State(initialValue: calendar.date(from: components) ?? .now)
    }

    var body: some View {
        ZStack {
            Color(hex: 0xf2f2f7)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    streakHero
                    calendarCard
                    keepGoingCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
        }
        .preferredColorScheme(.light)
    }

    private var streakHero: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                        .frame(width: 46, height: 46)
                        .koalaGlass(in: Circle(), tint: .white.opacity(0.42), interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close streak calendar")

                Spacer()
            }

            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(progress.weekStreak)")
                        .font(.custom("AvenirNext-Heavy", size: 68, relativeTo: .largeTitle))
                        .foregroundStyle(KoalaTheme.ink)
                        .monospacedDigit()

                    Text("week streak!")
                        .font(.custom("AvenirNext-Heavy", size: 30, relativeTo: .title))
                        .foregroundStyle(KoalaTheme.ink)

                    Text("Five rhythm nights complete each week.")
                        .font(.custom("AvenirNext-Medium", size: 15, relativeTo: .body))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "flame.fill")
                    .font(.system(size: 92, weight: .black))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: 0xff9f24), Color(hex: 0xff5a3d)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color(hex: 0xff8b2c).opacity(0.22), radius: 14, y: 8)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
        }
    }

    private var calendarCard: some View {
        VStack(spacing: 20) {
            HStack {
                Text(visibleMonth.formatted(.dateTime.month(.wide).year()))
                    .font(.custom("AvenirNext-Heavy", size: 24, relativeTo: .title2))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer()

                monthButton(symbol: "chevron.left", delta: -1)
                monthButton(symbol: "chevron.right", delta: 1)
            }

            LazyVGrid(columns: columns, spacing: 9) {
                ForEach(weekdayHeaders, id: \.self) { symbol in
                    Text(symbol)
                        .font(.custom("AvenirNext-DemiBold", size: 12, relativeTo: .caption))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear
                            .frame(height: 38)
                    }
                }
            }
        }
        .padding(22)
        .background(.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .shadow(color: .black.opacity(0.07), radius: 18, y: 8)
    }

    private var keepGoingCard: some View {
        HStack(spacing: 14) {
            Image(
                systemName: progress.isWeeklyGoalComplete
                    ? "checkmark.seal.fill"
                    : "heart.fill"
            )
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(
                    progress.isWeeklyGoalComplete
                        ? KoalaTheme.goodGreen
                        : KoalaTheme.heart
                )
                .frame(width: 48, height: 48)
                .background(
                    (
                        progress.isWeeklyGoalComplete
                            ? KoalaTheme.goodGreen
                            : KoalaTheme.heart
                    ).opacity(0.12),
                    in: Circle()
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(
                    progress.isWeeklyGoalComplete
                        ? "Week complete"
                        : "\(progress.currentWeekCount) of 5 this week"
                )
                    .font(.custom("AvenirNext-DemiBold", size: 18, relativeTo: .headline))
                    .foregroundStyle(KoalaTheme.ink)
                Text(
                    progress.isWeeklyGoalComplete
                        ? "Your rhythm streak is set. A fresh set of hearts starts next week."
                        : "Track sleep close to your plan or complete your wake-up alarm."
                )
                    .font(.custom("AvenirNext-Medium", size: 14, relativeTo: .subheadline))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 14, y: 7)
        .accessibilityElement(children: .combine)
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
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .frame(width: 42, height: 42)
                .background(Color(hex: 0xf5f5f7), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta < 0 ? "Previous month" : "Next month")
    }

    private func dayCell(_ day: Date) -> some View {
        let isRhythmNight = rhythmDays.contains(calendar.startOfDay(for: day))
        let isToday = calendar.isDateInToday(day)

        return Text(day.formatted(.dateTime.day()))
            .font(.custom("AvenirNext-DemiBold", size: 14, relativeTo: .body))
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

// MARK: - Home mascot state machine

private enum HomeMascotState: String, Equatable, Sendable {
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
                state: .sleepy,
                message: "Your wind-down window is here. Ready when you are."
            )
        }

        if rhythmProgress.isBehindPace {
            return HomeMascotPresentation(
                state: .tired,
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

        return HomeMascotPresentation(state: .idle, message: message)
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
        guard currentState != state else { return }
        currentState = state
        transitionTask?.cancel()
        transitionTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled, currentState == state else { return }
            do {
                try riveViewModel.configureModel(
                    artboardName: state.artboardName,
                    animationName: state.animationName
                )
            } catch {
                return
            }
            guard !Task.isCancelled, currentState == state else { return }
            riveViewModel.play(loop: .loop)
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
        return view
    }

    func updateUIView(_ view: RiveView, context: Context) {
        view.backgroundColor = .clear
        view.isOpaque = false
        view.layer.backgroundColor = UIColor.clear.cgColor
        view.layer.isOpaque = false
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        viewModel.update(view: view)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    static func dismantleUIView(_ view: RiveView, coordinator: Coordinator) {
        coordinator.viewModel.deregisterView()
    }

    final class Coordinator {
        let viewModel: RiveViewModel

        init(viewModel: RiveViewModel) {
            self.viewModel = viewModel
        }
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
                TransparentRiveView(viewModel: controller.riveViewModel)
                    // Render large inside Rive, then crop transparent artboard padding.
                    // This preserves vector sharpness instead of magnifying a small texture.
                    .frame(width: 600 * scale, height: 570 * scale)
                    // The source artboards carry more transparent space on the
                    // character's right. Compensate so the visible Koala—not merely
                    // the artboard bounds—lands on the physical screen center.
                    .offset(x: 28 * scale)
                    .allowsHitTesting(false)
            }
            .buttonStyle(.plain)
            .frame(width: viewportSize.width, height: viewportSize.height)
            .clipped()
            .contentShape(Rectangle())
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
            apply(presentation)
            onReactionCompleted(reaction.id)
        }
    }

    private func apply(_ newPresentation: HomeMascotPresentation) {
        controller.show(newPresentation.state)
        withAnimation(.easeInOut(duration: 0.2)) {
            displayedPresentation = newPresentation
        }
    }
}

// MARK: - Reusable home subviews

private enum HomeFoldSection {
    static let cardCornerRadius: CGFloat = 24
    static let horizontalScreenPadding: CGFloat = 12
    static let horizontalContentPadding: CGFloat = 18
    static let foldedHeaderHeight: CGFloat = 58
    static let headerBodyOverlap: CGFloat = 24
    static let dividerHeight: CGFloat = 1
    static let contentTopSpacing: CGFloat = 12
    static let contentBottomSpacing: CGFloat = 18
    static let interCardSpacing: CGFloat = 12
}

private struct HomeProgressBar: View {
    let value: Double
    let total: Double
    let tint: Color

    private var fraction: CGFloat {
        CGFloat(min(1, max(0, value / max(1, total))))
    }

    var body: some View {
        GeometryReader { proxy in
            Capsule(style: .continuous)
                .fill(KoalaTheme.cardTrack)
                .overlay(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(tint)
                        .frame(width: proxy.size.width * fraction)
                }
        }
        .frame(height: 7)
        .accessibilityHidden(true)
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

private struct HeartRow: View {
    let filled: Int
    let phase: HomeBackgroundPhase

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<RhythmProgress.weeklyGoal, id: \.self) { index in
                Image(systemName: index < filled ? "heart.fill" : "heart")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(
                        index < filled
                            ? KoalaTheme.heart
                            : phase.primaryText.opacity(0.72)
                    )
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Weekly rhythm, \(min(filled, RhythmProgress.weeklyGoal)) of "
                + "\(RhythmProgress.weeklyGoal) nights complete"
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
                .font(.system(size: 15, weight: .bold))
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
                .font(.system(size: 17, weight: .heavy, design: .rounded))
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
                .font(.system(size: 22, weight: .heavy))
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
                .font(.system(size: 30, weight: .heavy, design: .rounded))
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
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text("Koala needs microphone access to start sleep tracking. Turn it on in Settings, then come back to start tonight's session.")
                        .font(.body.weight(.semibold))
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
                            .font(.headline.weight(.heavy))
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
                            .font(.headline.weight(.semibold))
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
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KoalaTheme.secondaryText)
                Spacer()
                KoalaSheetDoneButton { commit(); dismiss() }
            }
            Text("Bedtime & alarm")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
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
                .font(.system(size: 25, weight: .heavy))
                .foregroundStyle(tint)
                .frame(height: 28)
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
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
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
            Picker("Wake sensitivity", selection: $smartSensitivity) {
                ForEach(SmartWakeSensitivity.allCases) { sensitivity in
                    Text(sensitivity.label).tag(sensitivity)
                }
            }
            .pickerStyle(.segmented)
            Text(smartSensitivity.detail)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private var alarmSoundPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Alarm sound")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Used by the wake screen and the firm wake notification. Tap to preview.")
                    .font(.system(size: 13, weight: .semibold))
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
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(sound.tint)
                    .frame(width: 34, height: 34)
                    .background(sound.tint.opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(sound.title)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(sound.detail)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21, weight: .semibold))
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
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(tint)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(subtitle)
                        .font(.system(size: 13, weight: .semibold))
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
        date.formatted(date: .omitted, time: .shortened)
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
