import AVFoundation
import MetalKit
import class RiveRuntime.RiveModel
import class RiveRuntime.RiveView
import class RiveRuntime.RiveViewModel
import SwiftUI
import UIKit
import UserNotifications

private enum OnboardingMotion {
    static let navigation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
    static let storyNavigation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.42)
    static let selection = Animation.spring(duration: 0.24, bounce: 0.18)
    static let pressDown = Animation.easeOut(duration: 0.08)
    static let pressRelease = Animation.easeOut(duration: 0.16)
    static let palette = Animation.easeInOut(duration: 0.32)
}

@MainActor
struct SafeTestAlarmPreviewConfiguration: Equatable {
    let alarmSound: AlarmSound
    let target: ObjectHuntTarget

    static let playbackVolume = AlarmPlayer.safeTestPreviewVolume
    static let maximumPlaybackDuration = AlarmPlayer.safeTestPreviewMaximumDuration
}

private enum OnboardingAlarmTestState: Equatable {
    case idle
    case scheduling
    case scheduled(fireDate: Date)
    case ringing
    case completed
    case failed(message: String)
}

private struct OnboardingAlarmRehearsalConfiguration: Identifiable, Equatable {
    let id: UUID
    let alarmSound: AlarmSound
    let questTitle: String
    let target: ObjectHuntTarget

    init(
        id: UUID = UUID(),
        alarmSound: AlarmSound,
        questTitle: String,
        target: ObjectHuntTarget
    ) {
        self.id = id
        self.alarmSound = alarmSound
        self.questTitle = questTitle
        self.target = target
    }
}

struct OnboardingView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator
    @EnvironmentObject private var accountSession: AccountSessionController
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @EnvironmentObject private var wakeAlarmCoordinator: WakeAlarmCoordinator
    @EnvironmentObject private var progression: ProgressionStore
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onFinish: () -> Void

    @State private var step: OnboardingStep
    @State private var koalaName = "Kobi"
    @State private var selectedMorningPersonIdentity: MorningPersonIdentity?
    @State private var selectedAgeRange: OnboardingAgeRange?
    @State private var selectedMorningPain: MorningPainPoint?
    @State private var selectedAlarmFirstThought: AlarmFirstThought?
    @State private var selectedWakeFeeling: MorningWakeFeeling?
    @State private var selectedWakeLatency: MorningWakeLatency?
    @State private var selectedEmotionalCosts: Set<EmotionalCost> = []
    @State private var selectedGoal: SleepHelpGoal?
    @State private var selectedBlockers: Set<SleepBlocker> = []
    @State private var selectedRoutineStyle: SleepRoutineStyle?
    @State private var selectedAttributionSource: OnboardingAttributionSource?
    @State private var attributionOtherDetail = ""
    @State private var bedtime = Self.timeToday(hour: 23, minute: 30)
    @State private var wakeTime = Self.timeToday(hour: 7, minute: 30)
    @State private var selectedAlarmWeekdays: Set<AlarmWeekday> = [
        .monday, .tuesday, .wednesday, .thursday, .friday
    ]
    @State private var selectedAlarmSoundID = AlarmSound.defaultID
    @State private var alarmTestState: OnboardingAlarmTestState = .idle
    @State private var selectedQuestType: OnboardingQuestType?
    @State private var selectedQuestTarget: ObjectHuntTarget = .book
    @State private var activeAlarmRehearsal: OnboardingAlarmRehearsalConfiguration?
    @State private var alarmTestPresentationTask: Task<Void, Never>?
    @State private var isPreparingQuestPreview = false
    @State private var hasOpenedQuestPreview = false
    @State private var commitmentStyle: SleepCommitmentStyle?
    @State private var hasLockedCommitment = false
    @State private var planBuildProgress = 0.0
    @State private var microphonePermissionGranted = false
    @State private var notificationPermissionGranted = false
    @State private var cameraPermissionGranted = false
    @State private var isRequestingPermissions = false
    @State private var didSeedFromStore = false
    @State private var isWaitingForOnboardingPurchase = false
    @State private var didCompleteOnboarding = false
    @State private var isMovingForward = true
    @State private var didTrackOnboardingStart = false
    @State private var completedAnalyticsStepIndexes: Set<Int> = []
    @State private var didTrackAttribution = false
    @State private var isNavigating = false
    @State private var navigationUnlockTask: Task<Void, Never>?
    @State private var entrySheet: OnboardingEntrySheet?
    @State private var profileDisplayName = ""
    @AppStorage("koala.community.display-name.v1") private var savedCommunityDisplayName = ""
    @AppStorage("koala.league.opted-in.v1") private var hasJoinedWeeklyLeague = false

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        let initialStep: OnboardingStep
        switch AppConfiguration.typographyStudyScreen {
        case .onboardingExplainer:
            initialStep = .sleepPattern
        case .onboardingQuestion:
            initialStep = .ageRange
        case .home, .profile, .streaks, .none:
            initialStep = .promise
        }
        _step = State(initialValue: initialStep)
    }

    var body: some View {
        Group {
            if step == .promise {
                promiseStep
                    .id(step)
                    .transition(stepTransition)
            } else if step.usesStandalonePresentation {
                standaloneStepView
                    .id(step)
                    .transition(stepTransition)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        progressHeader
                            .background {
                                standaloneHeaderBackground
                                    .ignoresSafeArea(edges: .top)
                            }
                    }
            } else {
                ZStack {
                    OnboardingAmbientBackground(palette: step.palette, sceneID: step.rawValue)
                        .ignoresSafeArea()

                    VStack(spacing: 0) {
                        progressHeader

                        onboardingStepContent

                        if step != .buildingPlan {
                            primaryButton
                                .padding(.horizontal, 22)
                                .padding(.top, 8)
                                .padding(.bottom, 28)
                        }
                    }
                }
            }
        }
        .foregroundStyle(KoalaTheme.ink)
        .preferredColorScheme(.light)
        .transaction { transaction in
            if reduceMotion {
                transaction.disablesAnimations = true
            }
        }
        .fullScreenCover(item: $activeAlarmRehearsal) { configuration in
            OnboardingAlarmRehearsalView(
                configuration: configuration,
                onStartQuest: prepareOnboardingQuestFromRingingAlarm,
                onFinished: finishOnboardingAlarmRehearsal,
                onEndTest: endOnboardingAlarmRehearsal
            )
            .preferredColorScheme(.light)
        }
        .sheet(item: $entrySheet) { destination in
            switch destination {
            case .existingAccount:
                AccountSignInSheet(
                    authenticationMode: .existingAccount,
                    onAuthenticated: completeOnboardingForReturningAccount
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            case .createAccount:
                AccountSignInSheet(
                    authenticationMode: .createIfNeeded,
                    onAuthenticated: {
                        move(to: .profileIdentity)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .onAppear {
            seedFromStore()
            presentAlarmRehearsalSnapshotIfNeeded()
            trackOnboardingStartIfNeeded()
        }
        .onChange(of: step) { _, newStep in
            trackStepViewed(newStep)
            guard newStep != .questPreview else { return }
            alarmTestPresentationTask?.cancel()
            alarmTestPresentationTask = nil
        }
        .onChange(of: subscriptions.hasKoalaPlus) { _, hasKoalaPlus in
            if hasKoalaPlus && isWaitingForOnboardingPurchase {
                isWaitingForOnboardingPurchase = false
                move(to: .purchaseSuccess)
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            cameraPermissionGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            Task {
                await presentPendingOnboardingAlarmTestIfNeeded()
                presentElapsedOnboardingAlarmTestIfNeeded()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: PendingOnboardingAlarmTestSignalStore.didChangeNotification
            )
        ) { _ in
            Task {
                await presentPendingOnboardingAlarmTestIfNeeded()
            }
        }
        .onDisappear {
            navigationUnlockTask?.cancel()
            navigationUnlockTask = nil
            alarmTestPresentationTask?.cancel()
            alarmTestPresentationTask = nil
            isNavigating = false
        }
    }

    @ViewBuilder
    private var onboardingStepContent: some View {
        OnboardingVerticalFit {
            paddedCurrentStepView
        }
    }

    private var paddedCurrentStepView: some View {
        currentStepView
            .id(step)
            .transition(stepTransition)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var currentStepView: some View {
        switch step {
        case .promise:
            promiseStep
        case .painHook:
            painHookStep
        case .morningLoop:
            morningLoopStep
        case .desiredMorning:
            desiredMorningStep
        case .reframe:
            reframeStep
        case .loopTransformation:
            loopTransformationStep
        case .sleepPattern:
            sleepPatternStep
        case .roadmap:
            roadmapStep
        case .meet:
            meetStep
        case .nameKoala:
            nameKoalaStep
        case .morningPerson:
            morningPersonStep
        case .ageRange:
            ageRangeStep
        case .morningReality:
            morningRealityStep
        case .firstThought:
            firstThoughtStep
        case .wakeFeeling:
            wakeFeelingStep
        case .wakeLatency:
            wakeLatencyStep
        case .emotionalCost:
            emotionalCostStep
        case .goal:
            goalStep
        case .blockers:
            blockersStep
        case .routineStyle:
            routineStyleStep
        case .schedule:
            scheduleStep
        case .alarmSound:
            alarmSoundStep
        case .attribution:
            attributionStep
        case .sleepTracking:
            sleepTrackingStep
        case .trackingTrust:
            trackingTrustStep
        case .questIntro:
            questIntroStep
        case .cameraTrust:
            cameraTrustStep
        case .questChoice:
            questChoiceStep
        case .questPreview:
            questPreviewStep
        case .firstAchievement, .xpLevels, .recoveryHearts,
             .sleepStreak, .badges, .milestones, .personalizedSummary,
             .premiumBridge, .purchaseSuccess,
             .accountProvider, .profileIdentity, .privacy,
             .leagueIntro, .leaguePreview, .notificationEducation, .homeHandoff:
            EmptyView()
        case .socialProof:
            socialProofStep
        case .commitment:
            commitmentStep
        case .commitmentLock:
            commitmentLockStep
        case .commitmentConfirmed:
            commitmentConfirmedStep
        case .permissions:
            permissionsStep
        case .buildingPlan:
            buildingPlanStep
        case .planReveal:
            planRevealStep
        case .ready:
            readyStep
        }
    }

    @ViewBuilder
    private var standaloneStepView: some View {
        switch step {
        case .firstAchievement:
            OnboardingFirstObjectFoundRewardView(
                state: .earned,
                rewardXP: 10,
                primaryActionTitle: "See league progress"
            ) {
                move(to: .xpLevels)
            }
        case .xpLevels:
            OnboardingLeagueProgressExplainer(
                currentXP: 10,
                requiredXP: 10,
                continueTitle: "Continue to sleep tracking"
            ) {
                move(to: .sleepTracking)
            }
        case .recoveryHearts:
            OnboardingRecoveryHeartsExplainer(
                mascotName: displayName,
                exampleStartingHearts: 3,
                heartCapacity: 5,
                continueTitle: "Build my rhythm"
            ) {
                move(to: .sleepStreak)
            }
        case .sleepStreak:
            OnboardingHabitMomentumExplainer(
                continueTitle: "See my 21-day path"
            ) {
                move(to: .milestones)
            }
        case .badges:
            OnboardingBadgesChallengesExplainer(
                achievements: Achievement.all(for: store),
                suggestion: .first(from: builtSleepProfile),
                previewAchievementIDs: ["first-night", "streak-7", "habit-7", "goal-7"],
                continueTitle: "Map my 21 days"
            ) {
                move(to: .milestones)
            }
        case .milestones:
            OnboardingTwentyOneDayJourney(
                mascotName: displayName,
                plan: OnboardingTwentyOneDayPlan(
                    selectedGoal: goalLabel,
                    firstHabit: recommendedWindDownTitle ?? "Start bedtime on time"
                ),
                continueTitle: "Make my promise"
            ) {
                move(to: .commitmentLock)
            }
        case .personalizedSummary:
            PersonalizedPlanStoryView(
                mascotName: displayName,
                selectedGoal: goalLabel,
                eveningPatterns: selectedBlockers.map(\.label).sorted(),
                bedtime: timeText(bedtime),
                wakeTime: timeText(wakeTime),
                firstHabit: recommendedWindDownTitle ?? "Start bedtime on time",
                wakeQuest: selectedQuestSummary,
                continueTitle: "Make this my plan"
            ) {
                move(to: .commitment)
            }
        case .premiumBridge:
            OnboardingKoalaPlusValueBridgeView(
                title: "Your plan for \(goalLabel.lowercased()) is ready",
                subtitle: "Built around the routine and wake-up quest you just chose.",
                features: personalizedPremiumValueItems,
                primaryActionTitle: "Keep my plan"
            ) {
                handleCheckoutAction()
            }
        case .purchaseSuccess:
            OnboardingPurchaseSuccessUnlockView(
                mascotName: displayName,
                title: "Your complete reset is unlocked",
                subtitle: "Your first night, wake quest, insights, and guided challenges are ready.",
                unlockedItems: OnboardingPremiumUnlockItem.koalaPlusDefaults,
                primaryActionTitle: "Create my account"
            ) {
                move(to: .accountProvider)
            }
        case .accountProvider:
            OnboardingAccountProviderChoiceView(
                onAuthenticated: {
                    move(to: .profileIdentity)
                }
            )
        case .profileIdentity:
            OnboardingProfileIdentityView(
                displayName: $profileDisplayName
            ) {
                move(to: .notificationEducation)
            }
        case .privacy:
            OnboardingAccountPrivacyView(
                displayName: publicProfileDisplayName
            ) {
                move(to: .leagueIntro)
            }
        case .leagueIntro:
            OnboardingLeagueIntroductionView(
                onExploreLeague: {
                    hasJoinedWeeklyLeague = true
                    move(to: .leaguePreview)
                },
                onNotNow: {
                    move(to: .notificationEducation)
                }
            )
        case .leaguePreview:
            OnboardingFirstLeaguePreviewView(
                leagueName: KoalaLeagueRules.firstLeagueName,
                members: weeklyLeaderboardMembers,
                promotionRank: KoalaLeagueRules.promotionRank,
                onContinue: {
                    move(to: .notificationEducation)
                }
            )
        case .notificationEducation:
            OnboardingNotificationEducationView(
                bedtime: timeText(bedtime),
                wakeTime: timeText(wakeTime),
                onContinueToSystemPrompt: {
                    Task { await requestNotificationAndContinue() }
                },
                onNotNow: {
                    move(to: .homeHandoff)
                }
            )
        case .homeHandoff:
            OnboardingFirstHomeHandoffView(
                mascotName: displayName,
                firstHabit: recommendedWindDownTitle ?? "Start bedtime on time",
                bedtime: timeText(bedtime),
                wakeTime: timeText(wakeTime),
                restXP: hasJoinedWeeklyLeague ? max(10, progression.currentWeekXP) : 0,
                leagueName: hasJoinedWeeklyLeague ? KoalaLeagueRules.firstLeagueName : nil,
                onOpenTonightPlan: completeOnboarding,
                onGoHome: completeOnboarding
            )
        default:
            EmptyView()
        }
    }

    private var promiseStep: some View {
        OnboardingOutcomeHeroView(
            onGetStarted: {
                Haptics.impact(.medium)
                Task { await advance() }
            },
            onExistingAccount: {
                Haptics.impact(.light)
                accountSession.clearError()
                entrySheet = .existingAccount
            },
            existingAccountTitle: "Sign in to an existing account",
            onOpenTerms: {
                openURL(URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            },
            onOpenPrivacy: {
                openURL(URL(string: "https://vascodegraaff.github.io/KoalaSleep/privacy-policy.html")!)
            }
        )
    }

    private var morningPersonStep: some View {
        OnboardingStepLayout(
            title: "Do you feel like a morning person?",
            subtitle: "No right answer—this helps Koala meet you where you are.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(MorningPersonIdentity.allCases) { answer in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedMorningPersonIdentity = answer
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: answer.symbol,
                            title: answer.label,
                            detail: answer.detail,
                            tint: answer.tint,
                            isSelected: selectedMorningPersonIdentity == answer
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var ageRangeStep: some View {
        OnboardingStepLayout(
            title: "What’s your age range?",
            subtitle: "Sleep needs change over time. We use this only to tailor your plan.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 10) {
                ForEach(OnboardingAgeRange.allCases) { answer in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedAgeRange = answer
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: answer.symbol,
                            title: answer.label,
                            detail: nil,
                            tint: KoalaTheme.iris,
                            isSelected: selectedAgeRange == answer
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var painHookStep: some View {
        OnboardingStepLayout(
            title: "Mornings shouldn’t feel this hard",
            subtitle: "When one snooze turns into a rushed start, it can feel like a motivation problem. Usually, the loop started the night before."
        ) {
            OnboardingMorningPainAnimation()
        }
    }

    private var morningLoopStep: some View {
        OnboardingStepLayout(
            title: "The same loop keeps repeating",
            subtitle: nil
        ) {
            OnboardingCurrentMorningLoopChapter()
        }
    }

    private var desiredMorningStep: some View {
        OnboardingStepLayout(
            title: "Imagine having room to wake up",
            subtitle: nil
        ) {
            OnboardingDesiredMorningChapter()

            HStack(spacing: 10) {
                desiredMorningChip("Energy", symbol: "bolt.fill", tint: KoalaTheme.amber)
                desiredMorningChip("Calm", symbol: "leaf.fill", tint: KoalaTheme.teal)
                desiredMorningChip("Focus", symbol: "scope", tint: KoalaTheme.iris)
            }
        }
    }

    private var morningRealityStep: some View {
        OnboardingStepLayout(
            title: "What happens when your alarm rings?",
            subtitle: "Be honest—there’s no judgment here.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(MorningPainPoint.allCases) { painPoint in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedMorningPain = painPoint
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: painPoint.symbol,
                            title: painPoint.title,
                            detail: painPoint.detail,
                            tint: painPoint.tint,
                            isSelected: selectedMorningPain == painPoint
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var firstThoughtStep: some View {
        OnboardingStepLayout(
            title: "What’s your first thought when the alarm goes off?",
            subtitle: "Choose the thought that shows up most often.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(AlarmFirstThought.allCases) { answer in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedAlarmFirstThought = answer
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: answer.symbol,
                            title: answer.label,
                            detail: nil,
                            tint: answer.tint,
                            isSelected: selectedAlarmFirstThought == answer
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var wakeFeelingStep: some View {
        OnboardingStepLayout(
            title: "How do you feel right after waking up?",
            subtitle: "Think about a typical weekday morning.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(MorningWakeFeeling.allCases) { answer in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedWakeFeeling = answer
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: answer.symbol,
                            title: answer.label,
                            detail: nil,
                            tint: answer.tint,
                            isSelected: selectedWakeFeeling == answer
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var wakeLatencyStep: some View {
        OnboardingStepLayout(
            title: "How long until you feel fully awake?",
            subtitle: "Your answer helps us tune your wake-up mission.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(MorningWakeLatency.allCases) { answer in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedWakeLatency = answer
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: answer.symbol,
                            title: answer.label,
                            detail: answer.detail,
                            tint: answer.tint,
                            isSelected: selectedWakeLatency == answer
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var emotionalCostStep: some View {
        OnboardingStepLayout(
            title: "What do tired mornings take from you?",
            subtitle: "Pick everything you’re ready to get back.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(EmotionalCost.allCases) { cost in
                    Button {
                        toggleEmotionalCost(cost)
                    } label: {
                        OnboardingSelectionRow(
                            symbol: cost.symbol,
                            title: cost.title,
                            detail: cost.detail,
                            tint: cost.tint,
                            isSelected: selectedEmotionalCosts.contains(cost)
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var reframeStep: some View {
        OnboardingStepLayout(
            title: "It’s biology, not laziness",
            subtitle: nil
        ) {
            OnboardingLoopCard()

            Text("Sleep pressure, body-clock timing, and morning grogginess all affect how alert you feel. Koala changes the cues around the loop so getting up asks less from willpower.")
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
        }
    }

    private var loopTransformationStep: some View {
        OnboardingStepLayout(
            title: "Change the loop, not your personality",
            subtitle: nil
        ) {
            OnboardingLoopTransformationChapter()
        }
    }

    private var sleepPatternStep: some View {
        OnboardingStepLayout(
            title: "Look for patterns, not perfect scores",
            subtitle: nil
        ) {
            OnboardingSleepPatternExplainer()
        }
    }

    private var roadmapStep: some View {
        OnboardingStepLayout(
            title: "Three weeks to a sleep rhythm that sticks",
            subtitle: nil
        ) {
            OnboardingRoadmapCard()
        }
    }

    private var meetStep: some View {
        OnboardingStepLayout(
            title: "Meet your sleep partner",
            subtitle: nil
        ) {
            Spacer(minLength: 8)

            mascotImage(mood: .idle, size: 220)

            VStack(spacing: 9) {
                HStack(spacing: 7) {
                    ForEach(0..<5, id: \.self) { index in
                        Image(systemName: "heart.fill")
                            .foregroundStyle(index < 3 ? KoalaTheme.heart : KoalaTheme.cardTrack)
                    }
                }
                .font(KoalaTypography.style(.title3))

                Text("Fill five rhythm hearts each week through sleep tracking or your wake-up alarm.")
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 22)

            Spacer(minLength: 8)
        }
        .frame(maxHeight: .infinity)
    }

    private var nameKoalaStep: some View {
        OnboardingStepLayout(
            title: "Name your sleep partner",
            subtitle: nil
        ) {
            mascotImage(mood: .proud, size: 190)

            VStack(alignment: .leading, spacing: 0) {
                TextField("Koala’s name", text: $koalaName)
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .padding(16)
                    .background(
                        Color.white.opacity(0.92),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(KoalaTheme.teal.opacity(0.30), lineWidth: 1.5)
                    }
                    .accessibilityLabel("Your koala’s name")
                    .accessibilityHint("Enter up to 20 characters. You can change this later.")
                    .onChange(of: koalaName) { _, value in
                        if value.count > 20 {
                            koalaName = String(value.prefix(20))
                        }
                    }
            }
        }
    }

    private func desiredMorningChip(_ title: String, symbol: String, tint: Color) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(tint)
            Text(title)
                .font(KoalaTypography.style(.caption, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var goalStep: some View {
        OnboardingStepLayout(
            title: "What should your 21-day reset fix first?",
            subtitle: "The goal is lasting sleep. This chooses where \(displayName) starts.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 12) {
                ForEach(SleepHelpGoal.allCases) { goal in
                    Button {
                        Haptics.impact(.light)
                        selectedGoal = goal
                    } label: {
                        OnboardingSelectionRow(
                            symbol: goal.symbol,
                            title: goal.label,
                            detail: goal.detail,
                            tint: goal.tint,
                            isSelected: selectedGoal == goal
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var blockersStep: some View {
        OnboardingStepLayout(
            title: "What are your evenings really like?",
            subtitle: "Pick every pattern that sounds familiar. \(displayName) will use them to choose your first habit.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 12) {
                ForEach(SleepBlocker.onboardingCases) { blocker in
                    Button {
                        toggleBlocker(blocker)
                    } label: {
                        OnboardingSelectionRow(
                            symbol: blockerSelectionSymbol(blocker),
                            title: blocker.label,
                            detail: blocker.detail,
                            tint: KoalaTheme.lavender,
                            isSelected: selectedBlockers.contains(blocker)
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var routineStyleStep: some View {
        OnboardingStepLayout(
            title: "What kind of evening can you repeat?",
            subtitle: "\(displayName) will shape the first habit around what already feels realistic.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 12) {
                ForEach(SleepRoutineStyle.allCases) { style in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedRoutineStyle = style
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: style.symbol,
                            title: style.title,
                            detail: style.detail,
                            tint: style.tint,
                            isSelected: selectedRoutineStyle == style
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var attributionStep: some View {
        OnboardingStepLayout(
            title: "How did you hear about us?",
            subtitle: "This is optional and helps us find more people who could sleep better.",
            promptStyle: .conversation
        ) {
            VStack(spacing: 11) {
                ForEach(OnboardingAttributionSource.allCases) { source in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedAttributionSource = source
                            if source != .other {
                                attributionOtherDetail = ""
                            }
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: source.symbol,
                            title: source.title,
                            detail: nil,
                            tint: KoalaTheme.teal,
                            isSelected: selectedAttributionSource == source
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                    .accessibilityHint(selectedAttributionSource == source ? "Selected" : "Double tap to select")
                }

                if selectedAttributionSource == .other {
                    TextField("Tell us where (optional)", text: $attributionOtherDetail, axis: .vertical)
                        .font(OnboardingTypography.answer)
                        .foregroundStyle(KoalaTheme.ink)
                        .lineLimit(1...3)
                        .padding(16)
                        .background(Color.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(KoalaTheme.teal.opacity(0.32), lineWidth: 1)
                        }
                        .accessibilityLabel("Other source details")
                        .accessibilityHint("Optional. This detail stays on your device and is not sent to analytics.")
                        .onChange(of: attributionOtherDetail) { _, value in
                            if value.count > 120 {
                                attributionOtherDetail = String(value.prefix(120))
                            }
                        }
                }

                Text("You can skip this question. If you answer, we only send the source category—not any written details.")
                    .font(OnboardingTypography.supporting)
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Optional question. Only the selected source category is shared with analytics, never written details.")
            }
        }
    }

    private var scheduleStep: some View {
        OnboardingStepLayout(
            title: "Build your perfect routine",
            subtitle: nil
        ) {
            VStack(spacing: 18) {
                SleepScheduleDial(
                    bedtime: $bedtime,
                    wakeTime: $wakeTime,
                    sleepGoalText: sleepGoalText
                )
                .frame(width: 300, height: 300)
                .frame(maxWidth: .infinity)

                HStack(spacing: 36) {
                    scheduleTimeSummary(
                        title: "Bedtime",
                        value: timeText(bedtime),
                        symbol: "moon.fill",
                        tint: KoalaTheme.lavender
                    )

                    scheduleTimeSummary(
                        title: "Wake Up",
                        value: timeText(wakeTime),
                        symbol: "sunrise.fill",
                        tint: KoalaTheme.amber
                    )
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Which nights should the alarm go off?")
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .foregroundStyle(.white)

                    alarmWeekdayPicker
                }
            }
            .padding(18)
            .background(
                LinearGradient(
                    colors: [KoalaTheme.nightDeep, KoalaTheme.nightMid],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 32, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
            .shadow(color: KoalaTheme.nightDeep.opacity(0.22), radius: 24, y: 14)
        }
    }

    private var alarmSoundStep: some View {
        OnboardingStepLayout(
            title: "Choose your wake-up sound",
            subtitle: "Tap once to choose a chime and hear how it sounds. You’ll try it with your quest in a moment.",
            promptStyle: .conversation
        ) {
            AlarmChimePickerView(
                selection: alarmSoundSelection,
                showsIntroduction: false,
                showsPlaybackNotice: false
            )
        }
    }

    private var alarmSoundSelection: Binding<String> {
        Binding(
            get: { selectedAlarmSoundID },
            set: { newValue in
                let normalizedID = AlarmSound.option(for: newValue).id
                selectedAlarmSoundID = normalizedID

                var settings = store.alarmSettings
                settings.soundName = normalizedID
                store.alarmSettings = settings

                if alarmTestState != .idle {
                    resetOnboardingAlarmTestForConfigurationChange()
                }
            }
        )
    }

    @ViewBuilder
    private var appleAlarmTestCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: alarmTestStatusSymbol)
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .foregroundStyle(alarmTestStatusTint)
                    .frame(width: 44, height: 44)
                    .background(alarmTestStatusTint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(alarmTestStatusTitle)
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)

                    Text(alarmTestStatusDetail)
                        .font(KoalaTypography.style(.caption, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if case let .scheduled(fireDate) = alarmTestState {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, Int(ceil(fireDate.timeIntervalSince(context.date))))
                    Label(
                        remaining > 0 ? "Rings in \(remaining) seconds" : "Your test alarm should be ringing",
                        systemImage: remaining > 0 ? "timer" : "bell.and.waves.left.and.right.fill"
                    )
                    .font(KoalaTypography.style(.subheadline, weight: .heavy))
                    .foregroundStyle(remaining > 0 ? KoalaTheme.teal : KoalaTheme.coral)
                    .contentTransition(.numericText())
                }

                Button {
                    Haptics.impact(.light)
                    Task { await cancelOnboardingAlarmTest() }
                } label: {
                    Label("Cancel test", systemImage: "xmark.circle.fill")
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.coral)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.alarm-test.cancel")
            }

            #if targetEnvironment(simulator)
            Text("AlarmKit’s full Lock Screen presentation is best verified on a physical iPhone.")
                .font(KoalaTypography.style(.caption2, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .padding(16)
        .background(Color.white.opacity(0.86), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(alarmTestStatusTint.opacity(0.28), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.alarm-test.status")
    }

    private var alarmTestStatusTitle: String {
        switch alarmTestState {
        case .idle:
            "Try your real wake-up flow"
        case .scheduling:
            "Requesting alarm access"
        case .scheduled:
            "Test alarm scheduled"
        case .ringing:
            "Your test alarm is ringing"
        case .completed:
            "Alarm and quest tested"
        case .failed:
            "Couldn’t schedule the test"
        }
    }

    private var alarmTestStatusDetail: String {
        switch alarmTestState {
        case .idle:
            "Koala will request alarm access, then ring “\(selectedAlarmSound.title)” in 10 seconds. Open Koala from the alarm to start \(selectedQuestSummary)."
        case .scheduling:
            "Waiting for Apple’s alarm permission and registering one disposable test."
        case .scheduled:
            "Leave Koala open or lock your phone. When it rings, tap Open Koala. This onboarding test has no snooze."
        case .ringing:
            "Open the wake-up screen and start your selected quest."
        case .completed:
            "You heard the selected chime and completed the wake-up handoff."
        case .failed(let message):
            message
        }
    }

    private var alarmTestStatusSymbol: String {
        switch alarmTestState {
        case .idle:
            "alarm.waves.left.and.right.fill"
        case .scheduling:
            "clock.fill"
        case .scheduled:
            "checkmark.circle.fill"
        case .ringing:
            "bell.and.waves.left.and.right.fill"
        case .completed:
            "checkmark.seal.fill"
        case .failed:
            "exclamationmark.triangle.fill"
        }
    }

    private var alarmTestStatusTint: Color {
        switch alarmTestState {
        case .idle, .scheduling:
            KoalaTheme.teal
        case .scheduled:
            KoalaTheme.goodGreen
        case .ringing:
            KoalaTheme.coral
        case .completed:
            KoalaTheme.goodGreen
        case .failed:
            KoalaTheme.coral
        }
    }

    private var selectedAlarmSound: AlarmSound {
        AlarmSound.option(for: selectedAlarmSoundID)
    }

    private var sleepTrackingStep: some View {
        OnboardingStepLayout(
            title: "Wake up knowing what happened",
            subtitle: "Track your sleep, notice patterns, and replace guesswork with a kinder next step."
        ) {
            mascotImage(mood: .sleeping, size: 145)
            OnboardingSleepTrackingPreview()

            HStack(spacing: 9) {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(KoalaTheme.teal)
                Text("Sleep audio stays private and is processed for your own nightly insights.")
                    .font(KoalaTypography.style(.footnote, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var trackingTrustStep: some View {
        OnboardingStepLayout(
            title: "Your room stays private",
            subtitle: "Koala listens for useful sleep patterns without turning your night into a social feed."
        ) {
            VStack(spacing: 12) {
                privacyFlowRow(
                    symbol: "mic.fill",
                    title: "Microphone while Sleep Mode runs",
                    detail: "Used to detect local sound events for your nightly report.",
                    tint: KoalaTheme.sky
                )
                privacyFlowRow(
                    symbol: "iphone",
                    title: "Processed for your report",
                    detail: "Your sleep notes and recordings remain under your control.",
                    tint: KoalaTheme.iris
                )
                privacyFlowRow(
                    symbol: "person.crop.circle.badge.xmark",
                    title: "Never part of leagues",
                    detail: "Audio, sleep duration, scores, and notes are excluded from community rankings.",
                    tint: KoalaTheme.teal
                )
            }

            Label("You will choose permissions at the moment each feature needs them.", systemImage: "hand.raised.fill")
                .font(KoalaTypography.style(.footnote, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private var questIntroStep: some View {
        OnboardingStepLayout(
            title: "An alarm that makes sure you’re up",
            subtitle: "Make sure you'll never hit snooze and oversleep."
        ) {
            mascotImage(mood: .wakeUp, size: 175)
                .frame(maxWidth: .infinity, alignment: .center)

            VStack(spacing: 0) {
                OnboardingPromiseRow(
                    symbol: "alarm.fill",
                    title: "The alarm rings",
                    detail: "No stack of backup alarms",
                    tint: KoalaTheme.coral
                )
                OnboardingPromiseConnector()
                OnboardingPromiseRow(
                    symbol: "camera.viewfinder",
                    title: "Complete wake up quest",
                    detail: "Find one familiar object",
                    tint: KoalaTheme.sky
                )
                OnboardingPromiseConnector()
                OnboardingPromiseRow(
                    symbol: "sunrise.fill",
                    title: "You’re out of bed",
                    detail: "Start with a small win",
                    tint: KoalaTheme.amber
                )
            }
            .padding(18)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    private var cameraTrustStep: some View {
        OnboardingStepLayout(
            title: "Why quests will wake you up",
            subtitle: nil
        ) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [KoalaTheme.amber.opacity(0.30), KoalaTheme.coral.opacity(0.16)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 220, height: 220)

                Circle()
                    .stroke(KoalaTheme.amber.opacity(0.34), style: StrokeStyle(lineWidth: 2, dash: [5, 8]))
                    .frame(width: 186, height: 186)

                Image(systemName: "eye.fill")
                    .font(KoalaTypography.system(size: 72, weight: .bold))
                    .foregroundStyle(KoalaTheme.coral)

                Image(systemName: "viewfinder")
                    .font(KoalaTypography.system(size: 148, weight: .light))
                    .foregroundStyle(KoalaTheme.ink.opacity(0.72))
            }

            VStack(spacing: 10) {
                Text("Active visual engagement")
                    .font(OnboardingTypography.question)
                    .foregroundStyle(KoalaTheme.ink)

                Text("Scanning your surroundings activates visual attention, gets you moving, and helps your brain shift out of sleep mode.")
                    .font(OnboardingTypography.body)
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    private var questChoiceStep: some View {
        OnboardingStepLayout(
            title: "Choose your first wake-up quest",
            subtitle: "Pick the challenge you want to try when your alarm rings."
        ) {
            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: 14
            ) {
                ForEach(OnboardingQuestType.allCases) { questType in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedQuestType = questType
                            selectedQuestTarget = questType.defaultTarget
                            hasOpenedQuestPreview = false
                        }
                        resetOnboardingAlarmTestForConfigurationChange()
                    } label: {
                        VStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(questType.tint.opacity(0.14))
                                    .frame(width: 82, height: 82)

                                Image(systemName: questType.symbol)
                                    .font(KoalaTypography.system(size: 32, weight: .bold))
                                    .foregroundStyle(questType.tint)
                            }

                            Text(questType.title)
                                .font(OnboardingTypography.answer)
                                .foregroundStyle(KoalaTheme.ink)
                                .multilineTextAlignment(.center)

                            Text(questType.detail)
                                .font(OnboardingTypography.answerDetail)
                                .foregroundStyle(KoalaTheme.inkSub)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Label(
                                selectedQuestType == questType ? "Selected" : "Choose",
                                systemImage: selectedQuestType == questType ? "checkmark.circle.fill" : "circle"
                            )
                            .font(KoalaTypography.style(.caption, weight: .heavy))
                            .foregroundStyle(selectedQuestType == questType ? KoalaTheme.goodGreen : KoalaTheme.inkSub)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 260, alignment: .top)
                        .background(
                            selectedQuestType == questType ? questType.tint.opacity(0.12) : Color.white.opacity(0.88),
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .stroke(
                                    selectedQuestType == questType ? questType.tint : Color.black.opacity(0.06),
                                    lineWidth: selectedQuestType == questType ? 2 : 1
                                )
                        }
                    }
                    .buttonStyle(OnboardingPressButtonStyle())
                    .accessibilityLabel(questType.title)
                    .accessibilityHint(questType.detail)
                }
            }
        }
    }

    private var questPreviewStep: some View {
        OnboardingStepLayout(
            title: selectedQuestType == .makeBed
                ? "Try your alarm and Make the Bed"
                : "Choose what your alarm quest should find",
            subtitle: selectedQuestType == .makeBed
                ? "Test the exact wake-up handoff. There’s no snooze during onboarding."
                : "Pick an object, then test the exact wake-up handoff. There’s no snooze during onboarding.",
            promptStyle: .conversation
        ) {
            if selectedQuestType != .makeBed {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(ObjectHuntTarget.objectHuntCases) { target in
                            Button {
                                Haptics.impact(.light)
                                withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                                    selectedQuestTarget = target
                                    hasOpenedQuestPreview = false
                                }
                                resetOnboardingAlarmTestForConfigurationChange()
                            } label: {
                                OnboardingQuestTargetChip(
                                    target: target,
                                    isSelected: target == selectedQuestTarget
                                )
                            }
                            .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.98, pressedBrightness: -0.025))
                            .accessibilityLabel("Use \(target.displayName) for Object Hunt")
                            .accessibilityValue(target == selectedQuestTarget ? "Selected" : "Not selected")
                        }
                    }
                }
                .contentMargins(.horizontal, 1, for: .scrollContent)
            }

            appleAlarmTestCard

            if cameraAccessNeedsSettings {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "camera.fill")
                        .foregroundStyle(KoalaTheme.coral)
                    Text("Camera access is required for wake-up quests. Enable it in Settings to continue.")
                        .font(KoalaTypography.style(.footnote, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(15)
                .background(KoalaTheme.coral.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            OnboardingQuestPreview(target: selectedQuestPreviewTarget)

            if case .failed = alarmTestState {
                Button {
                    Haptics.impact(.light)
                    move(to: .firstAchievement)
                } label: {
                    Text("Continue without the alarm test")
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.alarm-test.skip-after-failure")
            }
        }
        .task {
            await wakeAlarmCoordinator.refreshAuthorizationStatus()
            await presentPendingOnboardingAlarmTestIfNeeded()
            presentElapsedOnboardingAlarmTestIfNeeded()
        }
    }

    private var permissionsStep: some View {
        OnboardingStepLayout(
            title: "Give \(displayName) the tools to help",
            subtitle: "Each permission powers a part of the plan you just chose."
        ) {
            VStack(spacing: 14) {
                OnboardingPermissionCard(
                    symbol: "mic.fill",
                    title: "Microphone",
                    detail: "Record local sleep audio",
                    caption: "Needed for sleep mode",
                    tint: KoalaTheme.sky
                )

                OnboardingPermissionCard(
                    symbol: "bell.badge.fill",
                    title: "Notifications",
                    detail: "Bedtime reminders and morning reports",
                    caption: nil,
                    tint: KoalaTheme.amber
                )

                OnboardingPermissionCard(
                    symbol: "camera.fill",
                    title: "Camera",
                    detail: "Verify Object Hunt quests",
                    caption: "Photos are checked, not saved",
                    tint: KoalaTheme.teal
                )

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(KoalaTheme.teal)
                    Text("Your sleep data stays private. You stay in control of every permission in Settings.")
                        .font(KoalaTypography.style(.footnote, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Color.black.opacity(0.06), radius: 16, y: 9)
            }
        }
    }

    private var socialProofStep: some View {
        EmptyView()
    }

    private func privacyFlowRow(
        symbol: String,
        title: String,
        detail: String,
        tint: Color
    ) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(KoalaTypography.style(.headline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.style(.subheadline, weight: .medium))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var commitmentStep: some View {
        OnboardingStepLayout(
            title: "Will you give yourself 21 days?",
            subtitle: "Real change comes from returning after a rough night. Choose the support you want from \(displayName).",
            promptStyle: .conversation
        ) {
            VStack(spacing: 12) {
                ForEach(SleepCommitmentStyle.allCases) { style in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            commitmentStyle = style
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: style.symbol,
                            title: style.title,
                            detail: style.detail,
                            tint: style.tint,
                            isSelected: commitmentStyle == style
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }

        }
    }

    private var commitmentLockStep: some View {
        OnboardingStepLayout(
            title: "Sign your 21-day promise",
            subtitle: nil
        ) {
            mascotImage(mood: hasLockedCommitment ? .proud : .idle, size: 118)

            VStack(spacing: 10) {
                Text("I commit to improving my sleep routines in the next 21 days")
                    .font(KoalaTypography.style(.title3, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("MY 21-DAY SLEEP PROMISE")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1.4)
                    .foregroundStyle(KoalaTheme.iris)
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)

            CommitmentSignaturePad(isSigned: $hasLockedCommitment)
        }
    }

    private var commitmentConfirmedStep: some View {
        OnboardingStepLayout(
            title: "Promise locked",
            subtitle: "This is your commitment—not to perfect sleep, but to a better system and a fresh start each night."
        ) {
            mascotImage(mood: .victory, size: 160)

            VStack(spacing: 16) {
                Image(systemName: "checkmark.seal.fill")
                    .font(KoalaTypography.system(size: 54, weight: .bold))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .symbolEffect(.bounce, value: reduceMotion ? false : hasLockedCommitment)

                Text("21 days with \(displayName)")
                    .font(KoalaTypography.style(.title2, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)

                Text(commitmentStyle?.confirmationMessage ?? "Gentle accountability, one night at a time.")
                    .font(KoalaTypography.style(.callout, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
        }
    }

    private var buildingPlanStep: some View {
        OnboardingStepLayout(
            title: "Calculating your 21-day sleep reset",
            subtitle: "\(displayName) is turning every answer into a plan for tonight, tomorrow morning, and the three weeks ahead."
        ) {
            OnboardingPlanBuildHero(progress: planBuildProgress, accent: step.palette.accent)

            VStack(spacing: 11) {
                BuildingPlanRow(title: "Mapping your sleep window", symbol: "moon.stars.fill", delay: 0)
                BuildingPlanRow(title: "Choosing your first wind-down habit", symbol: "sparkles", delay: 0.35)
                BuildingPlanRow(title: "Preparing private sleep insights", symbol: "waveform.path.ecg", delay: 0.70)
                BuildingPlanRow(title: "Locking in Object Hunt", symbol: "camera.viewfinder", delay: 1.05)
                BuildingPlanRow(title: "Building your 21-day milestones", symbol: "flag.checkered", delay: 1.40)
            }
        }
        .task(id: step) {
            planBuildProgress = 0.04
            let checkpoints = [0.18, 0.37, 0.58, 0.79, 1.0]
            for checkpoint in checkpoints {
                try? await Task.sleep(for: .milliseconds(420))
                guard !Task.isCancelled, step == .buildingPlan else { return }
                Haptics.impact(checkpoint == 1 ? .medium : .light)
                withAnimation(.easeInOut(duration: 0.34)) {
                    planBuildProgress = checkpoint
                }
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, step == .buildingPlan else { return }
            move(to: .planReveal)
        }
    }

    private var planRevealStep: some View {
        OnboardingStepLayout(
            title: "Your 21-day sleep reset is ready",
            subtitle: "The goal stays the same—fix your sleep forever. The focus changes as your new rhythm gets stronger."
        ) {
            mascotImage(mood: .proud, size: 90)

            OnboardingPlanRevealCard(
                bedtime: timeText(bedtime),
                wakeTime: timeText(wakeTime),
                firstHabit: recommendedWindDownTitle ?? "Start bedtime on time"
            )

        }
        .onAppear { Haptics.success() }
    }

    private var readyStep: some View {
        OnboardingStepLayout(
            title: "Tonight is day one",
            subtitle: readySubtitle
        ) {
            mascotImage(mood: .victory, size: 118)

            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text("Tonight’s plan")
                        .font(KoalaTypography.style(.title3, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Spacer()
                    Text("READY")
                        .font(KoalaTypography.style(.caption2, weight: .black))
                        .foregroundStyle(KoalaTheme.goodGreen)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(KoalaTheme.goodGreen.opacity(0.12), in: Capsule())
                }

                HStack(spacing: 10) {
                    readyMetric(
                        symbol: "moon.fill",
                        label: "Bedtime",
                        value: timeText(bedtime),
                        tint: KoalaTheme.lavender
                    )
                    readyMetric(
                        symbol: "sunrise.fill",
                        label: "Wake",
                        value: timeText(wakeTime),
                        tint: KoalaTheme.amber
                    )
                }

                Label(selectedQuestSummary, systemImage: "figure.run")
                    .font(KoalaTypography.style(.headline, weight: .bold))
                    .foregroundStyle(KoalaTheme.ink)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KoalaTheme.teal.opacity(0.11), in: RoundedRectangle(cornerRadius: 17, style: .continuous))

                if let windDown = recommendedWindDownTitle {
                    Label(windDown, systemImage: "sparkles")
                        .font(KoalaTypography.style(.subheadline, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 20, y: 12)

        }
    }

    private func readyMetric(
        symbol: String,
        label: String,
        value: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(label.uppercased())
                .font(KoalaTypography.style(.caption2, weight: .black))
                .tracking(0.7)
                .foregroundStyle(KoalaTheme.inkMuted)
            Text(value)
                .font(KoalaTypography.style(.headline, weight: .black))
                .foregroundStyle(KoalaTheme.ink)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KoalaTheme.cardTrack.opacity(0.58), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var progressHeader: some View {
        HStack(spacing: 14) {
            Button {
                Haptics.impact(.light)
                moveBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(KoalaTypography.system(size: 17, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.74), in: Circle())
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.92), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(0.06), radius: 10, y: 5)
            }
            .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.96, pressedBrightness: -0.025))
            .opacity(step == .promise ? 0 : 1)
            .disabled(step == .promise || isNavigating)
            .accessibilityLabel("Back")

            OnboardingChapterProgressBar(
                chapterTitle: step.chapter.title,
                currentChapter: step.chapter.rawValue + 1,
                chapterCount: OnboardingChapter.allCases.count,
                withinChapterProgress: step.withinChapterProgress
            )
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var standaloneHeaderBackground: some View {
        if step == .premiumBridge {
            Color(hex: 0x17376E)
        } else {
            Rectangle().fill(.ultraThinMaterial)
        }
    }

    private var primaryButton: some View {
        Button {
            Haptics.impact(step == .ready ? .heavy : .medium)
            Task { await advance() }
        } label: {
            HStack(spacing: 10) {
                if isPrimaryActionLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(primaryCTATitle)
                }
                Spacer()
                Image(systemName: primaryCTAIcon)
                    .font(KoalaTypography.style(.subheadline, weight: .black))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.13), in: Circle())
            }
            .font(OnboardingTypography.action)
            .foregroundStyle(.white)
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
            .background(Color(hex: 0x191A20), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.20), radius: 18, y: 10)
        }
        .buttonStyle(OnboardingPressButtonStyle())
        .disabled(isPrimaryActionLoading || isPrimaryButtonDisabled || isNavigating)
        .opacity(isPrimaryButtonDisabled ? 0.48 : 1)
        .accessibilityLabel(primaryCTATitle)
        .accessibilityIdentifier("onboarding.primary-action")
    }

    private var isPrimaryActionLoading: Bool {
        isRequestingPermissions || isPreparingQuestPreview || alarmTestState == .scheduling
    }

    private var primaryCTATitle: String {
        if step == .alarmSound {
            return "Use \(selectedAlarmSound.title)"
        }
        if step == .cameraTrust {
            if cameraAccessNeedsSettings {
                return "Open Camera Settings"
            }
            return cameraPermissionGranted ? "Choose my first quest" : "Allow camera & choose quest"
        }

        guard step == .questPreview else { return step.ctaTitle }

        if cameraAccessNeedsSettings {
            return "Open Camera Settings"
        }
        switch alarmTestState {
        case .idle, .failed:
            return wakeAlarmCoordinator.authorizationStatus == .authorized
                ? "Schedule my 10-second test"
                : "Allow alarm & schedule test"
        case .scheduling:
            return "Preparing alarm test"
        case .scheduled:
            return AppConfiguration.isUITest ? "Simulate alarm ringing" : "Waiting for the alarm"
        case .ringing:
            return "Alarm is ringing"
        case .completed:
            return "Continue after the test"
        }
    }

    private var primaryCTAIcon: String {
        if step == .alarmSound {
            return "arrow.right"
        }
        if step == .cameraTrust {
            return cameraAccessNeedsSettings ? "gearshape.fill" : "camera.fill"
        }

        guard step == .questPreview else {
            return step == .ready ? "sparkles" : "arrow.right"
        }

        if cameraAccessNeedsSettings {
            return "gearshape.fill"
        }
        switch alarmTestState {
        case .idle, .failed:
            return "alarm.fill"
        case .scheduling:
            return "clock.fill"
        case .scheduled:
            return AppConfiguration.isUITest ? "bell.fill" : "timer"
        case .ringing:
            return "bell.and.waves.left.and.right.fill"
        case .completed:
            return "arrow.right"
        }
    }

    private var cameraAccessNeedsSettings: Bool {
        if AppConfiguration.isUITest {
            return false
        }

        return switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            true
        case .authorized, .notDetermined:
            false
        @unknown default:
            true
        }
    }

    private var isPrimaryButtonDisabled: Bool {
        switch step {
        case .morningPerson:
            selectedMorningPersonIdentity == nil
        case .ageRange:
            selectedAgeRange == nil
        case .morningReality:
            selectedMorningPain == nil
        case .firstThought:
            selectedAlarmFirstThought == nil
        case .wakeFeeling:
            selectedWakeFeeling == nil
        case .wakeLatency:
            selectedWakeLatency == nil
        case .emotionalCost:
            selectedEmotionalCosts.isEmpty
        case .goal:
            selectedGoal == nil
        case .routineStyle:
            selectedRoutineStyle == nil
        case .schedule:
            selectedAlarmWeekdays.isEmpty
        case .questChoice:
            selectedQuestType == nil
        case .questPreview:
            switch alarmTestState {
            case .scheduling, .ringing:
                true
            case .scheduled:
                !AppConfiguration.isUITest
            case .idle, .completed, .failed:
                false
            }
        case .commitment:
            commitmentStyle == nil
        case .commitmentLock:
            !hasLockedCommitment
        default:
            false
        }
    }

    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        let direction: CGFloat = isMovingForward ? 1 : -1
        return .asymmetric(
            insertion: .offset(x: 28 * direction).combined(with: .opacity),
            removal: .offset(x: -16 * direction).combined(with: .opacity)
        )
    }

    private var displayName: String {
        let trimmed = koalaName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kobi" : String(trimmed.prefix(20))
    }

    private var sleepGoalMinutes: Int {
        let bedtimeMinutes = minutesSinceMidnight(bedtime)
        let wakeMinutes = minutesSinceMidnight(wakeTime)
        let overnightMinutes = wakeMinutes > bedtimeMinutes
            ? wakeMinutes - bedtimeMinutes
            : wakeMinutes + (24 * 60) - bedtimeMinutes
        return min(max(overnightMinutes, 5 * 60), 11 * 60)
    }

    private var sleepGoalText: String {
        let hours = sleepGoalMinutes / 60
        let minutes = sleepGoalMinutes % 60
        return "\(hours)h \(String(format: "%02d", minutes))m"
    }

    private var publicProfileDisplayName: String {
        let trimmed = profileDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return String(trimmed.prefix(20))
        }
        if let accountName = accountSession.user?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !accountName.isEmpty {
            return String(accountName.prefix(20))
        }
        return "Sleepy Koala"
    }

    private var weeklyLeaderboardMembers: [OnboardingLeaguePreviewMember] {
        let standings = KoalaLeagueRules.standings(
            weeklyXP: progression.currentWeekXP,
            userName: publicProfileDisplayName
        )
        let visibleRows = KoalaLeagueRules.focusedRows(in: standings)
        let avatars: [OnboardingProfileAvatar] = [.sunrise, .leaf, .spark, .moon]

        return visibleRows.enumerated().map { index, row in
            OnboardingLeaguePreviewMember(
                id: row.id,
                displayName: row.name,
                restXP: row.xp,
                avatar: row.isUser ? .moon : avatars[index % avatars.count],
                isCurrentUser: row.isUser
            )
        }
    }

    private var goalLabel: String {
        selectedGoal?.label ?? "Better sleep"
    }

    private var selectedQuestPreviewTarget: ObjectHuntTarget {
        selectedQuestType == .makeBed ? .madeBed : selectedQuestTarget
    }

    private var selectedQuestSummary: String {
        switch selectedQuestType {
        case .makeBed:
            "Make the Bed"
        case .objectHunt:
            "Object Hunt · \(selectedQuestTarget.displayName)"
        case nil:
            "Object Hunt · \(selectedQuestTarget.displayName)"
        }
    }

    private var onboardingAlarmTestMissionID: String {
        switch selectedQuestType {
        case .makeBed:
            "make-bed"
        case .objectHunt, nil:
            "object-hunt:\(selectedQuestTarget.rawValue)"
        }
    }

    private var selectedWakeMission: WakeMissionSelection? {
        switch selectedQuestType {
        case .makeBed:
            .makeBed
        case .objectHunt, nil:
            if let configuration = try? ObjectHuntConfiguration(targetPool: [selectedQuestTarget]) {
                .objectHunt(configuration)
            } else {
                nil
            }
        }
    }

    private var readySubtitle: String? {
        "One bedtime, one wake-up time, one clear first step."
    }

    private var recommendedWindDownTitle: String? {
        builtSleepProfile.recommendedHabitTitle
    }

    private var builtSleepProfile: SleepProfile {
        SleepProfile(
            morningPersonIdentity: selectedMorningPersonIdentity,
            ageRange: selectedAgeRange,
            alarmFirstThought: selectedAlarmFirstThought,
            wakeFeeling: selectedWakeFeeling,
            wakeLatency: selectedWakeLatency,
            primaryGoal: selectedGoal,
            blockers: Array(selectedBlockers),
            attributionSource: selectedAttributionSource,
            attributionOtherDetail: attributionOtherDetail
        )
    }

    private func toggleEmotionalCost(_ cost: EmotionalCost) {
        Haptics.impact(.light)
        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
            if selectedEmotionalCosts.contains(cost) {
                selectedEmotionalCosts.remove(cost)
            } else {
                selectedEmotionalCosts.insert(cost)
            }
        }
    }

    private func toggleBlocker(_ blocker: SleepBlocker) {
        Haptics.impact(.light)
        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
            if selectedBlockers.contains(blocker) {
                selectedBlockers.remove(blocker)
            } else {
                selectedBlockers.insert(blocker)
            }
        }
    }

    private func blockerSelectionSymbol(_ blocker: SleepBlocker) -> String {
        switch blocker {
        case .phoneInBed: "iphone"
        case .stress: "brain.head.profile"
        case .lateCaffeine: "cup.and.saucer.fill"
        case .inconsistentBedtime: "clock.badge.exclamationmark"
        case .noise: "speaker.wave.2.fill"
        case .noWindDownRoutine: "sparkles"
        case .wakingOften: "bed.double.fill"
        }
    }

    private func advance() async {
        switch step {
        case .promise:
            move(to: .painHook)
        case .painHook:
            move(to: .morningLoop)
        case .morningLoop:
            move(to: .desiredMorning)
        case .desiredMorning:
            move(to: .reframe)
        case .reframe:
            move(to: .loopTransformation)
        case .loopTransformation:
            move(to: .sleepPattern)
        case .sleepPattern:
            move(to: .roadmap)
        case .roadmap:
            move(to: .meet)
        case .meet:
            move(to: .nameKoala)
        case .nameKoala:
            koalaName = displayName
            move(to: .morningPerson)
        case .morningPerson:
            move(to: .ageRange)
        case .ageRange:
            move(to: .morningReality)
        case .morningReality:
            move(to: .firstThought)
        case .firstThought:
            move(to: .wakeFeeling)
        case .wakeFeeling:
            move(to: .wakeLatency)
        case .wakeLatency:
            move(to: .emotionalCost)
        case .emotionalCost:
            move(to: .goal)
        case .goal:
            move(to: .blockers)
        case .blockers:
            move(to: .schedule)
        case .routineStyle:
            move(to: .schedule)
        case .schedule:
            move(to: .alarmSound)
        case .alarmSound:
            move(to: .attribution)
        case .attribution:
            trackAttributionIfNeeded()
            move(to: .questIntro)
        case .questIntro:
            move(to: .cameraTrust)
        case .cameraTrust:
            await handleCameraTrustPrimaryAction()
        case .questChoice:
            move(to: .questPreview)
        case .questPreview:
            await handleQuestPrimaryAction()
        case .firstAchievement:
            move(to: .xpLevels)
        case .xpLevels:
            move(to: .sleepTracking)
        case .sleepTracking:
            move(to: .sleepStreak)
        case .trackingTrust:
            move(to: .recoveryHearts)
        case .recoveryHearts:
            move(to: .sleepStreak)
        case .sleepStreak:
            move(to: .milestones)
        case .badges:
            move(to: .milestones)
        case .milestones:
            move(to: .commitmentLock)
        case .socialProof:
            move(to: .commitmentLock)
        case .personalizedSummary:
            move(to: .commitment)
        case .commitment:
            move(to: .commitmentLock)
        case .commitmentLock:
            move(to: .permissions)
        case .commitmentConfirmed:
            move(to: .permissions)
        case .permissions:
            await requestPermissions()
            move(to: .buildingPlan)
        case .buildingPlan:
            break
        case .planReveal:
            move(to: .ready)
        case .ready:
            move(to: .premiumBridge)
        case .premiumBridge:
            handleCheckoutAction()
        case .purchaseSuccess:
            move(to: .accountProvider)
        case .accountProvider:
            entrySheet = .createAccount
        case .profileIdentity:
            move(to: .notificationEducation)
        case .privacy:
            move(to: .leagueIntro)
        case .leagueIntro:
            move(to: .leaguePreview)
        case .leaguePreview:
            move(to: .notificationEducation)
        case .notificationEducation:
            await requestNotificationAndContinue()
        case .homeHandoff:
            completeOnboarding()
        }
    }

    private func completeOnboarding() {
        guard !didCompleteOnboarding else { return }

        didCompleteOnboarding = true
        trackStepCompletedIfNeeded(.homeHandoff)
        saveAlarmSchedule()
        savedCommunityDisplayName = publicProfileDisplayName
        store.completeOnboarding(
            koalaName: displayName,
            bedtime: bedtime,
            wakeTime: wakeTime,
            selectedSoundID: store.selectedSoundID,
            sleepProfile: builtSleepProfile,
            microphonePermissionGranted: microphonePermissionGranted,
            notificationPermissionGranted: notificationPermissionGranted
        )
        AnalyticsService.shared.trackOnboardingCompleted(
            stepCount: OnboardingStep.activeFlow.count,
            isKoalaPlusActive: subscriptions.hasKoalaPlus
        )
        isWaitingForOnboardingPurchase = false
        onFinish()
    }

    private func completeOnboardingForReturningAccount() {
        guard !didCompleteOnboarding else { return }

        didCompleteOnboarding = true
        entrySheet = nil
        isWaitingForOnboardingPurchase = false
        store.completeOnboardingForReturningAccount()
        onFinish()
    }

    private func handleCheckoutAction() {
        if subscriptions.hasKoalaPlus || AppConfiguration.isUITest {
            move(to: .purchaseSuccess)
        } else {
            isWaitingForOnboardingPurchase = true
            paywalls.present(
                .onboarding,
                source: .onboarding,
                personalization: paywallPersonalization
            )
        }
    }

    private var paywallPersonalization: KoalaPaywallPersonalization {
        KoalaPaywallPersonalization(
            goal: goalLabel,
            bedtime: timeText(bedtime),
            wakeTime: timeText(wakeTime),
            firstHabit: recommendedWindDownTitle ?? "Start bedtime on time",
            wakeQuest: selectedQuestSummary
        )
    }

    private var personalizedPremiumValueItems: [OnboardingPremiumValueItem] {
        [
            OnboardingPremiumValueItem(
                id: "routine",
                title: "\(timeText(bedtime)) bedtime · \(timeText(wakeTime)) wake-up",
                detail: "A realistic sleep window built around the schedule you chose.",
                systemImage: "clock.fill",
                tint: KoalaTheme.lavender
            ),
            OnboardingPremiumValueItem(
                id: "wake-quest",
                title: selectedQuestSummary,
                detail: "Your first wake-up quest gets you moving before you can snooze again.",
                systemImage: "sunrise.fill",
                tint: KoalaTheme.amber
            ),
            OnboardingPremiumValueItem(
                id: "first-habit",
                title: recommendedWindDownTitle ?? "Start bedtime on time",
                detail: "Your first step toward \(goalLabel.lowercased()).",
                systemImage: "checkmark.seal.fill",
                tint: KoalaTheme.teal
            )
        ]
    }

    private func saveAlarmSchedule() {
        let wakeComponents = Calendar.current.dateComponents([.hour, .minute], from: wakeTime)
        guard
            let time = try? AlarmLocalTime(
                hour: wakeComponents.hour ?? 7,
                minute: wakeComponents.minute ?? 30
            ),
            let schedule = try? RepeatingAlarmSchedule(
                time: time,
                weekdays: selectedAlarmWeekdays
            ),
            let wakeMission = selectedWakeMission
        else {
            return
        }

        if var alarm = wakeAlarms.alarms.first {
            alarm.label = "Morning reset"
            alarm.schedule = .repeating(schedule)
            alarm.sound = AlarmSoundSelection(
                soundID: AlarmSoundID(store.alarmSettings.alarmSound.id)
            )
            alarm.wakeMission = wakeMission
            alarm.isSleepTrackingEnabled = true
            try? wakeAlarms.update(alarm)
        } else {
            let alarm = WakeAlarm(
                label: "Morning reset",
                isEnabled: false,
                schedule: .repeating(schedule),
                sound: AlarmSoundSelection(
                    soundID: AlarmSoundID(store.alarmSettings.alarmSound.id)
                ),
                wakeMission: wakeMission,
                isSleepTrackingEnabled: true
            )
            try? wakeAlarms.add(alarm)
        }
    }

    private func requestNotificationAndContinue() async {
        if AppConfiguration.isUITest {
            notificationPermissionGranted = true
            store.updateOnboardingPermissions(
                microphone: microphonePermissionGranted,
                notifications: true
            )
            move(to: .homeHandoff)
            return
        }

        notificationPermissionGranted = await requestNotificationPermission()
        store.updateOnboardingPermissions(
            microphone: microphonePermissionGranted,
            notifications: notificationPermissionGranted
        )
        move(to: .homeHandoff)
    }

    private func requestPermissions() async {
        if AppConfiguration.isUITest {
            microphonePermissionGranted = true
            notificationPermissionGranted = true
            cameraPermissionGranted = true
            store.updateOnboardingPermissions(microphone: true, notifications: true)
            return
        }

        isRequestingPermissions = true
        defer { isRequestingPermissions = false }

        let microphoneGranted = await requestMicrophonePermission()
        let notificationsGranted = await requestNotificationPermission()
        let cameraGranted = await requestCameraPermission()

        microphonePermissionGranted = microphoneGranted
        notificationPermissionGranted = notificationsGranted
        cameraPermissionGranted = cameraGranted
        store.updateOnboardingPermissions(microphone: microphoneGranted, notifications: notificationsGranted)
    }

    @MainActor
    private func handleQuestPrimaryAction() async {
        guard !isPreparingQuestPreview else { return }

        if cameraAccessNeedsSettings {
            guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
            openURL(settingsURL)
            return
        }

        if AppConfiguration.isUITest {
            switch alarmTestState {
            case .idle, .failed:
                cameraPermissionGranted = true
                alarmTestState = .scheduled(fireDate: Date().addingTimeInterval(10))
            case .scheduled:
                alarmTestState = .completed
                hasOpenedQuestPreview = true
                move(to: .firstAchievement)
            case .completed:
                move(to: .firstAchievement)
            case .scheduling, .ringing:
                break
            }
            return
        }

        if case .completed = alarmTestState {
            move(to: .firstAchievement)
            return
        }

        switch alarmTestState {
        case .scheduling, .scheduled, .ringing:
            return
        case .idle, .failed, .completed:
            break
        }

        isPreparingQuestPreview = true
        defer { isPreparingQuestPreview = false }

        alarmTestState = .scheduling
        if let fireDate = await wakeAlarmCoordinator.scheduleOnboardingTestAlarm(
            sound: selectedAlarmSound,
            missionID: onboardingAlarmTestMissionID
        ) {
            alarmTestState = .scheduled(fireDate: fireDate)
            scheduleOnboardingAlarmPresentation(at: fireDate)
            Haptics.success()
        } else {
            alarmTestState = .failed(
                message: wakeAlarmCoordinator.lastErrorMessage
                    ?? "The system alarm could not be scheduled. You can retry or continue without the test."
            )
            Haptics.impact(.rigid)
        }
    }

    @MainActor
    private func handleCameraTrustPrimaryAction() async {
        if AppConfiguration.isUITest {
            cameraPermissionGranted = true
            move(to: .questChoice)
            return
        }

        if cameraAccessNeedsSettings {
            guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
            openURL(settingsURL)
            return
        }

        isPreparingQuestPreview = true
        defer { isPreparingQuestPreview = false }

        cameraPermissionGranted = await requestCameraPermission()
        move(to: .questChoice)
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private func requestNotificationPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    private func requestCameraPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            true
        case .notDetermined:
            await AVCaptureDevice.requestAccess(for: .video)
        default:
            false
        }
    }

    @MainActor
    private func cancelOnboardingAlarmTest() async {
        alarmTestPresentationTask?.cancel()
        alarmTestPresentationTask = nil
        alarmTestState = .scheduling
        await wakeAlarmCoordinator.cancelOnboardingTestAlarm()
        if let message = wakeAlarmCoordinator.lastErrorMessage {
            alarmTestState = .failed(message: message)
        } else {
            alarmTestState = .idle
        }
    }

    @MainActor
    private func resetOnboardingAlarmTestForConfigurationChange() {
        alarmTestPresentationTask?.cancel()
        alarmTestPresentationTask = nil
        activeAlarmRehearsal = nil
        hasOpenedQuestPreview = false

        let shouldCancelRegistration: Bool
        switch alarmTestState {
        case .scheduled, .ringing:
            shouldCancelRegistration = true
        case .idle, .scheduling, .completed, .failed:
            shouldCancelRegistration = false
        }
        alarmTestState = .idle

        if shouldCancelRegistration {
            Task { @MainActor in
                await wakeAlarmCoordinator.cancelOnboardingTestAlarm()
            }
        }
    }

    @MainActor
    private func scheduleOnboardingAlarmPresentation(at fireDate: Date) {
        alarmTestPresentationTask?.cancel()
        alarmTestPresentationTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(max(0, fireDate.timeIntervalSinceNow)))
            } catch {
                return
            }
            guard !Task.isCancelled, step == .questPreview else { return }
            presentOnboardingAlarmRehearsal()
            alarmTestPresentationTask = nil
        }
    }

    @MainActor
    private func presentElapsedOnboardingAlarmTestIfNeeded() {
        guard case let .scheduled(fireDate) = alarmTestState,
              fireDate <= Date(),
              step == .questPreview
        else {
            return
        }
        presentOnboardingAlarmRehearsal()
    }

    @MainActor
    private func presentPendingOnboardingAlarmTestIfNeeded() async {
        guard step == .questPreview else { return }

        do {
            guard let signal = try await PendingOnboardingAlarmTestSignalStore.shared.consume()
            else {
                return
            }
            alarmTestPresentationTask?.cancel()
            alarmTestPresentationTask = nil
            presentOnboardingAlarmRehearsal(id: signal.alarmID)
        } catch {
            // A stale/corrupt onboarding route should not block retrying the disposable test.
            await PendingOnboardingAlarmTestSignalStore.shared.clear()
        }
    }

    @MainActor
    private func presentOnboardingAlarmRehearsal(id: UUID = UUID()) {
        guard activeAlarmRehearsal == nil, step == .questPreview else { return }
        alarmTestState = .ringing
        activeAlarmRehearsal = OnboardingAlarmRehearsalConfiguration(
            id: id,
            alarmSound: selectedAlarmSound,
            questTitle: selectedQuestSummary,
            target: selectedQuestPreviewTarget
        )
        Haptics.impact(.heavy)
    }

    @MainActor
    private func presentAlarmRehearsalSnapshotIfNeeded() {
        guard AppConfiguration.onboardingAlarmRehearsalSnapshot else { return }
        step = .questPreview
        cameraPermissionGranted = true
        selectedQuestType = .objectHunt
        selectedQuestTarget = .book
        presentOnboardingAlarmRehearsal()
    }

    @MainActor
    private func prepareOnboardingQuestFromRingingAlarm() async -> Bool {
        if AppConfiguration.onboardingAlarmRehearsalSnapshot {
            return true
        }

        let authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if authorizationStatus == .denied || authorizationStatus == .restricted {
            cameraPermissionGranted = false
            guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
                return false
            }
            openURL(settingsURL)
            return false
        }

        if authorizationStatus != .authorized {
            cameraPermissionGranted = await requestCameraPermission()
            guard cameraPermissionGranted else { return false }
        } else {
            cameraPermissionGranted = true
        }

        await wakeAlarmCoordinator.cancelOnboardingTestAlarm()
        return true
    }

    @MainActor
    private func finishOnboardingAlarmRehearsal() {
        hasOpenedQuestPreview = true
        alarmTestState = .completed
        activeAlarmRehearsal = nil
        Haptics.success()
    }

    @MainActor
    private func endOnboardingAlarmRehearsal() {
        activeAlarmRehearsal = nil
        Task { @MainActor in
            await wakeAlarmCoordinator.cancelOnboardingTestAlarm()
            alarmTestState = wakeAlarmCoordinator.lastErrorMessage == nil
                ? .idle
                : .failed(
                    message: wakeAlarmCoordinator.lastErrorMessage
                        ?? "The alarm test could not be ended. Try again."
                )
        }
    }

    private func move(to nextStep: OnboardingStep) {
        if nextStep == .purchaseSuccess,
           !subscriptions.hasKoalaPlus,
           !AppConfiguration.isUITest {
            isWaitingForOnboardingPurchase = true
            paywalls.present(.onboarding, source: .onboarding)
            return
        }
        guard !isNavigating, nextStep != step else { return }
        let isStoryTransition = step.chapter == .story && nextStep.chapter == .story
        isNavigating = true
        isMovingForward = nextStep.activeFlowIndex > step.activeFlowIndex
        if isMovingForward {
            trackStepCompletedIfNeeded(step)
        }
        withAnimation(
            reduceMotion
                ? nil
                : (isStoryTransition ? OnboardingMotion.storyNavigation : OnboardingMotion.navigation)
        ) {
            step = nextStep
        }

        navigationUnlockTask?.cancel()
        navigationUnlockTask = Task { @MainActor in
            if reduceMotion {
                await Task.yield()
            } else {
                try? await Task.sleep(for: .milliseconds(isStoryTransition ? 420 : 240))
            }
            guard !Task.isCancelled else { return }
            isNavigating = false
            navigationUnlockTask = nil
        }
    }

    private func trackOnboardingStartIfNeeded() {
        guard !didTrackOnboardingStart else { return }
        didTrackOnboardingStart = true
        AnalyticsService.shared.trackOnboardingStarted(stepCount: OnboardingStep.activeFlow.count)
        trackStepViewed(step)
    }

    private func trackStepViewed(_ step: OnboardingStep) {
        AnalyticsService.shared.trackOnboardingStepViewed(
            name: step.analyticsName,
            index: step.activeFlowIndex + 1,
            count: OnboardingStep.activeFlow.count
        )
    }

    private func trackStepCompletedIfNeeded(_ step: OnboardingStep) {
        guard completedAnalyticsStepIndexes.insert(step.rawValue).inserted else { return }
        AnalyticsService.shared.trackOnboardingStepCompleted(
            name: step.analyticsName,
            index: step.activeFlowIndex + 1,
            count: OnboardingStep.activeFlow.count
        )
    }

    private func moveBack() {
        guard let previousStep = step.previousActiveStep else { return }
        move(to: previousStep)
    }

    private func seedFromStore() {
        guard !didSeedFromStore else { return }
        koalaName = store.alarmSettings.mascotName
        profileDisplayName = AppConfiguration.isUITest
            ? "Morning Koala"
            : (accountSession.user?.displayName ?? "")
        selectedMorningPersonIdentity = store.sleepProfile.morningPersonIdentity
        selectedAgeRange = store.sleepProfile.ageRange
        selectedAlarmFirstThought = store.sleepProfile.alarmFirstThought
        selectedWakeFeeling = store.sleepProfile.wakeFeeling
        selectedWakeLatency = store.sleepProfile.wakeLatency
        // A goal is an explicit onboarding choice. Even when a previous local
        // profile exists (for example when replaying onboarding), never make the
        // most consequential questionnaire answer look preselected.
        selectedGoal = nil
        selectedBlockers = Set(store.sleepProfile.blockers)
        selectedAttributionSource = store.sleepProfile.attributionSource
        attributionOtherDetail = store.sleepProfile.attributionOtherDetail ?? ""
        bedtime = Self.timeToday(from: store.alarmSettings.nextBedtimeDate)
        wakeTime = Self.timeToday(from: store.alarmSettings.wakeDate)
        selectedAlarmSoundID = store.alarmSettings.alarmSound.id
        microphonePermissionGranted = store.microphonePermissionGranted
        notificationPermissionGranted = store.notificationPermissionGranted
        cameraPermissionGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        didSeedFromStore = true
    }

    private func trackAttributionIfNeeded() {
        guard !didTrackAttribution else { return }
        didTrackAttribution = true
        AnalyticsService.shared.trackOnboardingAttribution(source: selectedAttributionSource)
    }

    private func mascotImage(mood: KoalaCharacterMood, size: CGFloat) -> some View {
        OnboardingMascotStage(
            mood: mood,
            size: size,
            accent: step.palette.accent,
            secondaryAccent: step.palette.secondaryAccent
        )
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var alarmWeekdayPicker: some View {
        let weekdays = WakeAlarmPresentation.orderedWeekdays()
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(weekdays, id: \.self) { weekday in
                let isSelected = selectedAlarmWeekdays.contains(weekday)
                Button {
                    guard !(isSelected && selectedAlarmWeekdays.count == 1) else { return }
                    if isSelected {
                        selectedAlarmWeekdays.remove(weekday)
                    } else {
                        selectedAlarmWeekdays.insert(weekday)
                    }
                    Haptics.impact(.light)
                } label: {
                    Text(WakeAlarmPresentation.veryShortWeekdayName(for: weekday))
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(isSelected ? KoalaTheme.nightDeep : .white.opacity(0.72))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            isSelected ? Color.white : Color.white.opacity(0.10),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(WakeAlarmPresentation.fullWeekdayName(for: weekday))
                .accessibilityValue(isSelected ? "Selected" : "Not selected")
                .accessibilityIdentifier("onboarding.alarm-day.\(weekday.rawValue)")
            }
        }
    }

    private func scheduleTimeSummary(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 25, weight: .heavy))
                .foregroundStyle(tint)
                .frame(height: 28)

            Text(value)
                .font(KoalaTypography.style(.title3, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
            Spacer()
            Text(value)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.trailing)
        }
    }

    private func timeText(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    private func minutesSinceMidnight(_ date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func timeToday(from date: Date, calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return timeToday(hour: components.hour ?? 0, minute: components.minute ?? 0, calendar: calendar)
    }

    private static func timeToday(hour: Int, minute: Int, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

}

private enum OnboardingEntrySheet: String, Identifiable {
    case existingAccount
    case createAccount

    var id: String { rawValue }
}

private struct OnboardingOutcomeHeroView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onGetStarted: () -> Void
    let onExistingAccount: () -> Void
    let existingAccountTitle: String
    let onOpenTerms: () -> Void
    let onOpenPrivacy: () -> Void

    @State private var hasAppeared = false

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Color(hex: 0xF8EDC5)

                Image("OnboardingOutcomeHero")
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipped()
                    .scaleEffect(reduceMotion ? 1 : (hasAppeared ? 1 : 1.025))
                    .opacity(hasAppeared || reduceMotion ? 1 : 0)
                    .accessibilityLabel("Transform into a morning person in 21 days")

                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: Color.white.opacity(0.86), location: 0.38),
                        .init(color: Color.white.opacity(0.98), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: max(250, proxy.size.height * 0.31))
                .allowsHitTesting(false)

                VStack(spacing: 14) {
                    Button(action: onGetStarted) {
                        Text("Get Started")
                            .font(KoalaTypography.style(.headline, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 62)
                            .background(Color(hex: 0x242326), in: Capsule())
                            .shadow(color: Color.black.opacity(0.18), radius: 18, y: 10)
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.975))
                    .accessibilityIdentifier("onboarding.primary-action")

                    Button(action: onExistingAccount) {
                        Text(existingAccountTitle)
                            .font(KoalaTypography.style(.subheadline, weight: .bold))
                            .foregroundStyle(Color(hex: 0x242326))
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("onboarding.existing-account")

                    VStack(spacing: 3) {
                        Text("By continuing, you agree to our")
                            .foregroundStyle(Color.black.opacity(0.48))

                        HStack(spacing: 4) {
                            Button("Terms of Use", action: onOpenTerms)
                            Text("and")
                                .foregroundStyle(Color.black.opacity(0.48))
                            Button("Privacy Policy", action: onOpenPrivacy)
                        }
                        .foregroundStyle(Color.black.opacity(0.72))
                    }
                    .font(KoalaTypography.style(.caption, weight: .medium))
                }
                .frame(maxWidth: 330)
                .padding(.horizontal, 28)
                .padding(.bottom, max(18, proxy.safeAreaInsets.bottom + 8))
                .offset(y: hasAppeared || reduceMotion ? 0 : 18)
                .opacity(hasAppeared || reduceMotion ? 1 : 0)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else {
                hasAppeared = true
                return
            }
            withAnimation(.easeOut(duration: 0.55)) {
                hasAppeared = true
            }
        }
    }
}

private enum OnboardingStep: Int, CaseIterable {
    case promise
    case painHook
    case morningLoop
    case desiredMorning
    case reframe
    case loopTransformation
    case sleepPattern
    case roadmap
    case meet
    case nameKoala
    case morningPerson
    case ageRange
    case morningReality
    case firstThought
    case wakeFeeling
    case wakeLatency
    case emotionalCost
    case goal
    case blockers
    case routineStyle
    case schedule
    case alarmSound
    case attribution
    case questIntro
    case cameraTrust
    case questChoice
    case questPreview
    case firstAchievement
    case xpLevels
    case sleepTracking
    case trackingTrust
    case recoveryHearts
    case sleepStreak
    case badges
    case milestones
    case socialProof
    case personalizedSummary
    case commitment
    case commitmentLock
    case commitmentConfirmed
    case permissions
    case buildingPlan
    case planReveal
    case ready
    case premiumBridge
    case purchaseSuccess
    case accountProvider
    case profileIdentity
    case privacy
    case leagueIntro
    case leaguePreview
    case notificationEducation
    case homeHandoff

    static let activeFlow: [Self] = [
        .promise,
        .painHook,
        .morningLoop,
        .desiredMorning,
        .reframe,
        .loopTransformation,
        .sleepPattern,
        .roadmap,
        .meet,
        .nameKoala,
        .morningPerson,
        .ageRange,
        .morningReality,
        .firstThought,
        .wakeFeeling,
        .wakeLatency,
        .emotionalCost,
        .goal,
        .blockers,
        .schedule,
        .alarmSound,
        .attribution,
        .questIntro,
        .cameraTrust,
        .questChoice,
        .questPreview,
        .firstAchievement,
        .xpLevels,
        .sleepTracking,
        .sleepStreak,
        .milestones,
        .commitmentLock,
        .permissions,
        .buildingPlan,
        .planReveal,
        .ready,
        .premiumBridge,
        .purchaseSuccess,
        .accountProvider,
        .profileIdentity,
        .notificationEducation,
        .homeHandoff
    ]

    var activeFlowIndex: Int {
        Self.activeFlow.firstIndex(of: self) ?? rawValue
    }

    var previousActiveStep: Self? {
        let index = activeFlowIndex
        guard Self.activeFlow.indices.contains(index - 1) else { return nil }
        return Self.activeFlow[index - 1]
    }

    var analyticsName: String {
        switch self {
        case .promise: "promise"
        case .painHook: "pain_hook"
        case .morningLoop: "morning_loop"
        case .desiredMorning: "desired_morning"
        case .reframe: "reframe"
        case .loopTransformation: "loop_transformation"
        case .sleepPattern: "sleep_pattern"
        case .roadmap: "roadmap"
        case .meet: "meet"
        case .nameKoala: "name_koala"
        case .morningPerson: "morning_person"
        case .ageRange: "age_range"
        case .morningReality: "morning_reality"
        case .firstThought: "first_alarm_thought"
        case .wakeFeeling: "wake_feeling"
        case .wakeLatency: "wake_latency"
        case .emotionalCost: "emotional_cost"
        case .goal: "goal"
        case .blockers: "blockers"
        case .routineStyle: "routine_style"
        case .schedule: "schedule"
        case .alarmSound: "alarm_sound_test"
        case .attribution: "attribution"
        case .sleepTracking: "sleep_tracking"
        case .trackingTrust: "tracking_trust"
        case .questIntro: "quest_intro"
        case .cameraTrust: "camera_trust"
        case .questChoice: "quest_choice"
        case .questPreview: "quest_preview"
        case .firstAchievement: "first_achievement"
        case .xpLevels: "xp_levels"
        case .recoveryHearts: "recovery_hearts"
        case .sleepStreak: "sleep_streak"
        case .badges: "badges"
        case .milestones: "milestones"
        case .socialProof: "social_proof"
        case .personalizedSummary: "personalized_summary"
        case .commitment: "commitment"
        case .commitmentLock: "commitment_lock"
        case .commitmentConfirmed: "commitment_confirmed"
        case .permissions: "permissions"
        case .buildingPlan: "building_plan"
        case .planReveal: "plan_reveal"
        case .ready: "ready"
        case .premiumBridge: "premium_bridge"
        case .purchaseSuccess: "purchase_success"
        case .accountProvider: "account_provider"
        case .profileIdentity: "profile_identity"
        case .privacy: "privacy"
        case .leagueIntro: "league_intro"
        case .leaguePreview: "weekly_leaderboard"
        case .notificationEducation: "notification_education"
        case .homeHandoff: "home_handoff"
        }
    }

    var chapter: OnboardingChapter {
        switch self {
        case .promise, .painHook, .morningLoop, .desiredMorning, .reframe,
             .loopTransformation, .sleepPattern, .roadmap:
            .story
        case .meet, .nameKoala:
            .partner
        case .morningPerson, .ageRange, .morningReality, .firstThought,
             .wakeFeeling, .wakeLatency, .emotionalCost, .goal, .blockers,
             .routineStyle, .schedule, .alarmSound, .attribution:
            .questions
        case .questIntro, .cameraTrust, .questChoice, .questPreview, .firstAchievement,
             .sleepTracking, .trackingTrust:
            .product
        case .xpLevels, .recoveryHearts, .sleepStreak,
             .badges, .milestones, .socialProof, .personalizedSummary:
            .progress
        case .commitment, .commitmentLock, .commitmentConfirmed, .permissions,
             .buildingPlan, .planReveal, .ready:
            .plan
        case .premiumBridge, .purchaseSuccess:
            .premium
        case .accountProvider, .profileIdentity, .privacy:
            .account
        case .leagueIntro, .leaguePreview, .notificationEducation, .homeHandoff:
            .community
        }
    }

    var withinChapterProgress: Double {
        let chapterSteps = Self.activeFlow.filter { $0.chapter == chapter }
        guard let index = chapterSteps.firstIndex(of: self), !chapterSteps.isEmpty else {
            return 0
        }
        return Double(index + 1) / Double(chapterSteps.count)
    }

    var usesStandalonePresentation: Bool {
        switch self {
        case .firstAchievement, .xpLevels, .recoveryHearts,
             .sleepStreak, .badges, .milestones, .personalizedSummary,
             .premiumBridge, .purchaseSuccess,
             .accountProvider, .profileIdentity, .privacy,
             .leagueIntro, .leaguePreview, .notificationEducation, .homeHandoff:
            true
        default:
            false
        }
    }

    var ctaTitle: String {
        switch self {
        case .promise: "Get Started"
        case .painHook: "Show me the loop"
        case .morningLoop: "I want a different morning"
        case .desiredMorning: "Why is this so hard?"
        case .reframe: "Change the system"
        case .loopTransformation: "Show me the path"
        case .emotionalCost: "I want that back"
        case .sleepPattern: "Use patterns, not pressure"
        case .roadmap: "Build my reset"
        case .meet: "Meet my koala"
        case .nameKoala: "Start talking with \(ctaMascotName)"
        case .morningReality: "That’s me"
        case .goal: "Make this my focus"
        case .routineStyle: "Use this rhythm"
        case .sleepTracking: "Track my nights"
        case .trackingTrust: "I understand"
        case .questIntro: "See how quests work"
        case .cameraTrust: "Choose my first quest"
        case .questChoice: "Try this quest"
        case .questPreview: "Enable camera & try quest"
        case .socialProof: "Show me my plan"
        case .commitment: "I’ll give myself 21 days"
        case .commitmentLock: "Continue with my promise"
        case .commitmentConfirmed: "Build my plan"
        case .permissions: "Enable my plan"
        case .planReveal: "See my first night"
        case .ready: "Unlock my full reset"
        default: "Continue"
        }
    }

    private var ctaMascotName: String { "my koala" }

    var palette: OnboardingPalette {
        switch self {
        case .promise:
            OnboardingPalette(top: Color(hex: 0xEAF8FF), bottom: Color(hex: 0xECE8FF), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.teal)
        case .painHook, .morningLoop:
            OnboardingPalette(top: Color(hex: 0xFFF4E9), bottom: Color(hex: 0xF2E9FF), accent: KoalaTheme.coral, secondaryAccent: KoalaTheme.rose)
        case .desiredMorning:
            OnboardingPalette(top: Color(hex: 0xFFF9E6), bottom: Color(hex: 0xE8F8F4), accent: KoalaTheme.amber, secondaryAccent: KoalaTheme.teal)
        case .reframe, .loopTransformation, .sleepPattern:
            OnboardingPalette(top: Color(hex: 0xE9FFF5), bottom: Color(hex: 0xEAF1FF), accent: KoalaTheme.goodGreen, secondaryAccent: KoalaTheme.sky)
        case .roadmap:
            OnboardingPalette(top: Color(hex: 0xF5F1FF), bottom: Color(hex: 0xE6FAF6), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.teal)
        case .meet, .nameKoala:
            OnboardingPalette(top: Color(hex: 0xFFF7E8), bottom: Color(hex: 0xF2EBFF), accent: KoalaTheme.amber, secondaryAccent: KoalaTheme.iris)
        case .morningPerson, .ageRange:
            OnboardingPalette(top: Color(hex: 0xF8F2FF), bottom: Color(hex: 0xEAF8FF), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.sky)
        case .morningReality, .firstThought, .wakeFeeling, .wakeLatency:
            OnboardingPalette(top: Color(hex: 0xEEF2FF), bottom: Color(hex: 0xE9FAFF), accent: KoalaTheme.sky, secondaryAccent: KoalaTheme.teal)
        case .emotionalCost:
            OnboardingPalette(top: Color(hex: 0xFFF0F5), bottom: Color(hex: 0xF0EBFF), accent: KoalaTheme.rose, secondaryAccent: KoalaTheme.lavender)
        case .goal, .blockers, .routineStyle, .attribution:
            OnboardingPalette(top: Color(hex: 0xF4F5FF), bottom: Color(hex: 0xEAF6FF), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.sky)
        case .schedule:
            OnboardingPalette(top: Color(hex: 0xEAF4FF), bottom: Color(hex: 0xEEE9FF), accent: KoalaTheme.sky, secondaryAccent: KoalaTheme.lavender)
        case .alarmSound:
            OnboardingPalette(top: Color(hex: 0xEAFBF6), bottom: Color(hex: 0xEEF3FF), accent: KoalaTheme.teal, secondaryAccent: KoalaTheme.sky)
        case .sleepTracking, .trackingTrust:
            OnboardingPalette(top: Color(hex: 0xE9FBF7), bottom: Color(hex: 0xEAF0FF), accent: KoalaTheme.teal, secondaryAccent: KoalaTheme.iris)
        case .questIntro, .cameraTrust, .questChoice, .questPreview, .firstAchievement:
            OnboardingPalette(top: Color(hex: 0xFFF4E8), bottom: Color(hex: 0xFFECEF), accent: KoalaTheme.coral, secondaryAccent: KoalaTheme.amber)
        case .xpLevels, .recoveryHearts, .sleepStreak, .badges,
             .milestones, .socialProof, .personalizedSummary:
            OnboardingPalette(top: Color(hex: 0xF3F0FF), bottom: Color(hex: 0xE8FAF4), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.goodGreen)
        case .commitment, .commitmentLock, .commitmentConfirmed:
            OnboardingPalette(top: Color(hex: 0xF6EDFF), bottom: Color(hex: 0xFFEFF6), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.rose)
        case .permissions:
            OnboardingPalette(top: Color(hex: 0xEAFBF6), bottom: Color(hex: 0xEEF3FF), accent: KoalaTheme.teal, secondaryAccent: KoalaTheme.sky)
        case .buildingPlan, .planReveal, .ready:
            OnboardingPalette(top: Color(hex: 0xECF9F2), bottom: Color(hex: 0xEEF0FF), accent: KoalaTheme.goodGreen, secondaryAccent: KoalaTheme.iris)
        case .premiumBridge, .purchaseSuccess:
            OnboardingPalette(top: Color(hex: 0xF2ECFF), bottom: Color(hex: 0xEAF8FF), accent: KoalaTheme.iris, secondaryAccent: KoalaTheme.sky)
        case .accountProvider, .profileIdentity, .privacy:
            OnboardingPalette(top: Color(hex: 0xEEF3FF), bottom: Color(hex: 0xF8F2FF), accent: KoalaTheme.sky, secondaryAccent: KoalaTheme.iris)
        case .leagueIntro, .leaguePreview, .notificationEducation, .homeHandoff:
            OnboardingPalette(top: Color(hex: 0xECF9F2), bottom: Color(hex: 0xFFF7E8), accent: KoalaTheme.goodGreen, secondaryAccent: KoalaTheme.amber)
        }
    }
}

private enum OnboardingChapter: Int, CaseIterable {
    case story
    case partner
    case questions
    case product
    case progress
    case plan
    case premium
    case account
    case community

    var title: String {
        switch self {
        case .story: "Why mornings can change"
        case .partner: "Meet your sleep partner"
        case .questions: "Build your profile"
        case .product: "Try your sleep-to-wake plan"
        case .progress: "See how progress feels"
        case .plan: "Build tonight’s plan"
        case .premium: "Unlock the complete reset"
        case .account: "Protect your plan"
        case .community: "Meet your grove"
        }
    }
}

private struct OnboardingPalette {
    let top: Color
    let bottom: Color
    let accent: Color
    let secondaryAccent: Color
}

private enum OnboardingQuestType: String, CaseIterable, Identifiable {
    case objectHunt
    case makeBed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .objectHunt: "Object Hunt"
        case .makeBed: "Make the Bed"
        }
    }

    var detail: String {
        switch self {
        case .objectHunt: "Find and scan an object in your room"
        case .makeBed: "Get up and show your finished bed"
        }
    }

    var symbol: String {
        switch self {
        case .objectHunt: "viewfinder"
        case .makeBed: "bed.double.fill"
        }
    }

    var tint: Color {
        switch self {
        case .objectHunt: KoalaTheme.coral
        case .makeBed: KoalaTheme.iris
        }
    }

    var defaultTarget: ObjectHuntTarget {
        switch self {
        case .objectHunt: .book
        case .makeBed: .madeBed
        }
    }
}

private enum SleepRoutineStyle: String, CaseIterable, Identifiable {
    case minimal
    case guided
    case flexible

    var id: String { rawValue }

    var title: String {
        switch self {
        case .minimal: "One tiny cue"
        case .guided: "A short guided routine"
        case .flexible: "A flexible fallback"
        }
    }

    var detail: String {
        switch self {
        case .minimal: "Give me one action I can repeat even on busy nights."
        case .guided: "Walk me through two or three calming steps."
        case .flexible: "Give me a full plan and a lighter version for rough nights."
        }
    }

    var symbol: String {
        switch self {
        case .minimal: "1.circle.fill"
        case .guided: "list.bullet.clipboard.fill"
        case .flexible: "arrow.triangle.branch"
        }
    }

    var tint: Color {
        switch self {
        case .minimal: KoalaTheme.teal
        case .guided: KoalaTheme.iris
        case .flexible: KoalaTheme.amber
        }
    }
}

private enum SleepCommitmentStyle: String, CaseIterable, Identifiable {
    case steady
    case supportive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steady: "I’m ready to show up for 21 days"
        case .supportive: "Help me return when I slip"
        }
    }

    var detail: String {
        switch self {
        case .steady: "Keep me focused on the plan and the next milestone."
        case .supportive: "Use gentle reminders and never shame a rough night."
        }
    }

    var confirmationMessage: String {
        switch self {
        case .steady: "Steady milestones, clear next steps, and a reason to keep going."
        case .supportive: "Gentle accountability that helps you return without guilt."
        }
    }

    var symbol: String {
        switch self {
        case .steady: "flame.fill"
        case .supportive: "heart.fill"
        }
    }

    var tint: Color {
        switch self {
        case .steady: KoalaTheme.amber
        case .supportive: KoalaTheme.heart
        }
    }
}

private enum MorningPainPoint: String, CaseIterable, Identifiable {
    case snoozeLoop
    case sleepThrough
    case wakeExhausted
    case inconsistent

    var id: String { rawValue }

    var title: String {
        switch self {
        case .snoozeLoop: "I keep hitting snooze"
        case .sleepThrough: "I sleep through alarms"
        case .wakeExhausted: "I get up, but feel exhausted"
        case .inconsistent: "Every morning feels different"
        }
    }

    var detail: String {
        switch self {
        case .snoozeLoop: "Five more minutes becomes thirty."
        case .sleepThrough: "Even loud alarms stop registering."
        case .wakeExhausted: "I start the day already behind."
        case .inconsistent: "My schedule never settles into a rhythm."
        }
    }

    var symbol: String {
        switch self {
        case .snoozeLoop: "repeat"
        case .sleepThrough: "speaker.slash.fill"
        case .wakeExhausted: "battery.25percent"
        case .inconsistent: "calendar.badge.clock"
        }
    }

    var tint: Color {
        switch self {
        case .snoozeLoop: KoalaTheme.coral
        case .sleepThrough: KoalaTheme.rose
        case .wakeExhausted: KoalaTheme.amber
        case .inconsistent: KoalaTheme.sky
        }
    }
}

private enum EmotionalCost: String, CaseIterable, Identifiable {
    case energy
    case focus
    case time
    case confidence

    var id: String { rawValue }

    var title: String {
        switch self {
        case .energy: "My energy"
        case .focus: "My focus"
        case .time: "Time for what matters"
        case .confidence: "Trust in myself"
        }
    }

    var detail: String {
        switch self {
        case .energy: "I’m tired before the day begins."
        case .focus: "My brain feels foggy and scattered."
        case .time: "I rush, cancel, or arrive late."
        case .confidence: "I’m tired of breaking promises to myself."
        }
    }

    var recoveryPhrase: String {
        switch self {
        case .energy: "your energy"
        case .focus: "your focus"
        case .time: "time for what matters"
        case .confidence: "trust in yourself"
        }
    }

    var symbol: String {
        switch self {
        case .energy: "bolt.fill"
        case .focus: "brain.fill"
        case .time: "clock.fill"
        case .confidence: "heart.fill"
        }
    }

    var tint: Color {
        switch self {
        case .energy: KoalaTheme.amber
        case .focus: KoalaTheme.sky
        case .time: KoalaTheme.teal
        case .confidence: KoalaTheme.rose
        }
    }
}

@MainActor
private struct OnboardingAlarmRehearsalView: View {
    private enum Phase: Equatable {
        case ringing
        case preparingQuest
        case quest
    }

    let configuration: OnboardingAlarmRehearsalConfiguration
    let onStartQuest: () async -> Bool
    let onFinished: () -> Void
    let onEndTest: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var questAlarmPlayer = AlarmPlayer()
    @State private var phase: Phase = .ringing
    @State private var errorMessage: String?

    var body: some View {
        Group {
            switch phase {
            case .ringing, .preparingQuest:
                ringingGateway
            case .quest:
                activeQuest
            }
        }
        .interactiveDismissDisabled()
        .onDisappear {
            questAlarmPlayer.stop()
        }
    }

    private var ringingGateway: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0xF7FCFF), Color(hex: 0xFFF6EB)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Text("Koala")
                    .font(KoalaTypography.system(size: 34, weight: .black, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .padding(.top, 20)

                Spacer()

                ZStack {
                    Circle()
                        .fill(KoalaTheme.amber.opacity(0.18))
                        .frame(width: 184, height: 184)

                    Circle()
                        .stroke(
                            KoalaTheme.coral.opacity(0.26),
                            style: StrokeStyle(lineWidth: 2, dash: [6, 8])
                        )
                        .frame(width: 154, height: 154)

                    Image(systemName: "sun.max.fill")
                        .font(KoalaTypography.system(size: 78, weight: .black))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(KoalaTheme.amber, KoalaTheme.coral)
                        .symbolEffect(
                            .pulse.byLayer,
                            options: reduceMotion ? .nonRepeating : .repeating
                        )
                }

                VStack(spacing: 12) {
                    Text("Time to wake up!")
                        .font(KoalaTypography.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .multilineTextAlignment(.center)

                    Text("\(configuration.questTitle) will finish this alarm rehearsal.")
                        .font(KoalaTypography.style(.title3, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .multilineTextAlignment(.center)

                    Label(configuration.alarmSound.title, systemImage: configuration.alarmSound.symbol)
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .foregroundStyle(configuration.alarmSound.tint)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(configuration.alarmSound.tint.opacity(0.12), in: Capsule())
                }
                .padding(.top, 30)

                Spacer()

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(KoalaTypography.style(.footnote, weight: .semibold))
                        .foregroundStyle(KoalaTheme.coral)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 14)
                }

                Button {
                    startQuest()
                } label: {
                    HStack(spacing: 10) {
                        if phase == .preparingQuest {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "figure.run")
                        }
                        Text(phase == .preparingQuest ? "Preparing Quest" : "Start Quest")
                    }
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Color(hex: 0x191A20), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(OnboardingPressButtonStyle())
                .disabled(phase == .preparingQuest)
                .accessibilityIdentifier("onboarding.alarm-rehearsal.start-quest")

                Button {
                    endTest()
                } label: {
                    Text("End onboarding test")
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .disabled(phase == .preparingQuest)
                .accessibilityIdentifier("onboarding.alarm-rehearsal.end")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
        .accessibilityIdentifier("onboarding.alarm-rehearsal.gateway")
    }

    private var activeQuest: some View {
        ZStack(alignment: .top) {
            ObjectHuntMissionView(previewing: configuration.target) {
                questAlarmPlayer.stop()
                onFinished()
            }

            HStack(spacing: 10) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .foregroundStyle(configuration.alarmSound.tint)
                    .frame(width: 38, height: 38)
                    .background(configuration.alarmSound.tint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("ALARM ACTIVE · \(configuration.alarmSound.title.uppercased())")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .tracking(0.45)
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Complete \(configuration.questTitle) to finish the rehearsal.")
                        .font(KoalaTypography.style(.caption2, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }

                Spacer(minLength: 0)
            }
            .padding(12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.85), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
            .safeAreaPadding(.top, 8)
            .padding(.horizontal, 14)
            .zIndex(20)
            .accessibilityIdentifier("onboarding.alarm-rehearsal.active-alarm")
        }
    }

    private func startQuest() {
        guard phase == .ringing else { return }
        errorMessage = nil
        phase = .preparingQuest

        Task { @MainActor in
            if await onStartQuest() {
                questAlarmPlayer.start(sound: configuration.alarmSound)
                phase = .quest
                Haptics.impact(.medium)
            } else {
                phase = .ringing
                errorMessage = "Camera access is required to try this quest. Enable it in Settings, then return to the test."
            }
        }
    }

    private func endTest() {
        questAlarmPlayer.stop()
        onEndTest()
    }
}

@MainActor
struct SafeTestAlarmExperienceView: View {
    private enum PlaybackState: Equatable {
        case idle
        case playing
        case stopped
        case unavailable
        case mutedForAutomation
    }

    let configuration: SafeTestAlarmPreviewConfiguration
    let onFinished: () -> Void

    @StateObject private var previewPlayer = AlarmPlayer()
    @State private var playbackState: PlaybackState = .idle
    @State private var previewStopTask: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .top) {
            ObjectHuntMissionView(previewing: configuration.target) {
                finishPreview()
            }

            safeAudioControls
                .safeAreaPadding(.top, 8)
                .padding(.horizontal, 14)
                .zIndex(20)
        }
        .onAppear(perform: startTestSound)
        .onChange(of: previewPlayer.isRinging) { _, isRinging in
            guard !isRinging, playbackState == .playing else { return }
            previewStopTask?.cancel()
            previewStopTask = nil
            playbackState = .stopped
        }
        .onDisappear {
            stopTestSound(providesHaptic: false)
        }
    }

    private var safeAudioControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: playbackSymbol)
                    .font(KoalaTypography.style(.headline, weight: .black))
                    .foregroundStyle(playbackTint)
                    .frame(width: 38, height: 38)
                    .background(playbackTint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("SAFE TEST · \(configuration.alarmSound.title.uppercased())")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .tracking(0.5)
                        .foregroundStyle(KoalaTheme.ink)
                    Text(playbackDetail)
                        .font(KoalaTypography.style(.caption2, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)
            }

            HStack(spacing: 10) {
                Button {
                    if playbackState == .playing {
                        stopTestSound(providesHaptic: true)
                    } else {
                        startTestSound()
                    }
                } label: {
                    Label(playbackActionTitle, systemImage: playbackState == .playing ? "stop.fill" : "play.fill")
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .foregroundStyle(playbackState == .playing ? .white : KoalaTheme.ink)
                        .background(
                            playbackState == .playing ? KoalaTheme.coral : Color.white,
                            in: Capsule()
                        )
                }
                .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.98))
                .disabled(playbackState == .mutedForAutomation)
                .accessibilityIdentifier("onboarding.safe-test-alarm.audio-control")

                Button {
                    finishPreview()
                } label: {
                    Label("Exit test", systemImage: "xmark")
                        .font(KoalaTypography.style(.subheadline, weight: .heavy))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .foregroundStyle(KoalaTheme.ink)
                        .background(Color.white, in: Capsule())
                }
                .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.98))
                .accessibilityIdentifier("onboarding.safe-test-alarm.exit")
            }

            if let simulatorGuidance {
                Text(simulatorGuidance)
                    .font(KoalaTypography.style(.caption2, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.85), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.safe-test-alarm.controls")
    }

    private var playbackActionTitle: String {
        switch playbackState {
        case .playing:
            "Stop test sound"
        case .idle, .stopped:
            "Play test sound"
        case .unavailable:
            "Try sound again"
        case .mutedForAutomation:
            "Test sound muted"
        }
    }

    private var playbackDetail: String {
        switch playbackState {
        case .idle:
            "Starting at \(Self.volumePercentage)% volume."
        case .playing:
            "\(Self.volumePercentage)% volume · stops automatically after \(Self.maximumDurationSeconds) seconds · no alarm scheduled"
        case .stopped:
            "Test sound stopped. The quest preview remains safe to use."
        case .unavailable:
            "Audio was unavailable. Check the current output; no alarm was scheduled."
        case .mutedForAutomation:
            "Audio is muted for automated UI tests. No alarm was scheduled."
        }
    }

    private var playbackSymbol: String {
        switch playbackState {
        case .playing:
            "speaker.wave.2.fill"
        case .unavailable:
            "exclamationmark.triangle.fill"
        case .mutedForAutomation:
            "speaker.slash.fill"
        case .idle, .stopped:
            "speaker.fill"
        }
    }

    private var playbackTint: Color {
        switch playbackState {
        case .playing:
            KoalaTheme.coral
        case .unavailable:
            KoalaTheme.amber
        case .idle, .stopped, .mutedForAutomation:
            KoalaTheme.teal
        }
    }

    private var simulatorGuidance: String? {
        #if targetEnvironment(simulator)
        "Simulator note: audio uses the Mac’s current output. The camera can be unavailable, but this test never creates a system alarm."
        #else
        nil
        #endif
    }

    private static var volumePercentage: Int {
        Int((SafeTestAlarmPreviewConfiguration.playbackVolume * 100).rounded())
    }

    private static var maximumDurationSeconds: Int {
        Int(SafeTestAlarmPreviewConfiguration.maximumPlaybackDuration.rounded())
    }

    private func startTestSound() {
        previewStopTask?.cancel()
        previewStopTask = nil

        guard !AppConfiguration.isUITest else {
            previewPlayer.stop()
            playbackState = .mutedForAutomation
            return
        }

        previewPlayer.startSafeTestPreview(sound: configuration.alarmSound)
        guard previewPlayer.isRinging else {
            playbackState = .unavailable
            return
        }

        playbackState = .playing
        Haptics.impact(.medium)

        previewStopTask = Task { @MainActor in
            do {
                try await Task.sleep(
                    for: .seconds(SafeTestAlarmPreviewConfiguration.maximumPlaybackDuration)
                )
            } catch {
                return
            }
            guard !Task.isCancelled, playbackState == .playing else { return }
            previewPlayer.stop()
            playbackState = .stopped
            previewStopTask = nil
        }
    }

    private func stopTestSound(providesHaptic: Bool) {
        let wasPlaying = playbackState == .playing
        previewStopTask?.cancel()
        previewStopTask = nil
        previewPlayer.stop()
        if wasPlaying {
            playbackState = .stopped
            if providesHaptic {
                Haptics.impact(.light)
            }
        }
    }

    private func finishPreview() {
        stopTestSound(providesHaptic: false)
        onFinished()
    }
}

private struct OnboardingQuestTargetChip: View {
    let target: ObjectHuntTarget
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(target.emoji)
                    .font(KoalaTypography.style(.title2))
                Spacer(minLength: 10)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(KoalaTypography.style(.headline, weight: .heavy))
                    .foregroundStyle(
                        isSelected ? KoalaTheme.goodGreen : KoalaTheme.inkMuted.opacity(0.5)
                    )
            }

            Text(target.displayName)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .padding(13)
        .frame(width: 150, alignment: .leading)
        .frame(minHeight: 96, alignment: .leading)
        .background(
            isSelected ? KoalaTheme.teal.opacity(0.16) : Color.white,
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isSelected ? KoalaTheme.teal : Color.black.opacity(0.06),
                    lineWidth: 1.5
                )
        }
    }
}

// Each mood uses its transparent source artboard directly. Talking uses the dedicated
// head-only artboard so it fills the mascot stage without exposing the master canvas.
// Animation names match the Rive file exactly, including its spelling.
enum KoalaCharacterMood: String {
    case talking
    case idle
    case sleepy
    case tired
    case victory
    case crying
    case wakeUp
    case proud
    case sleeping

    var artboardName: String {
        switch self {
        case .talking: "Koala_Talking_Head"
        case .idle: "Koala_Idle"
        case .sleepy: "Koala_sleepy"
        case .tired: "Koala_Tired"
        case .victory: "Celebration_Victory"
        case .crying: "Koala_crying"
        case .wakeUp: "Wake_up_morning Scene"
        case .proud: "Proud_ scene"
        case .sleeping: "Sleeping_position"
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
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .talking: "Koala talking encouragingly"
        case .idle: "Koala calmly waiting"
        case .sleepy: "Sleepy koala"
        case .tired: "Tired koala"
        case .victory: "Koala celebrating"
        case .crying: "Koala showing empathy"
        case .wakeUp: "Koala waking up"
        case .proud: "Proud koala"
        case .sleeping: "Koala sleeping peacefully"
        }
    }

    /// The Rive artboards contain different amounts of transparent canvas around
    /// the visible character. Keep these proportional optical-center corrections
    /// with the artboard metadata so layouts align the koala, not its canvas.
    var visualCenterCorrection: CGSize {
        switch self {
        case .talking:
            // The head sits high in its native artboard. This places the visible
            // face on the artboard centerline used by conversation layouts.
            CGSize(width: 0.02, height: 0.08)
        case .idle, .proud, .wakeUp, .victory:
            CGSize(width: 0.037, height: 0)
        case .sleeping:
            CGSize(width: 0.008, height: 0)
        case .sleepy, .tired, .crying:
            CGSize(width: 0.037, height: 0)
        }
    }
}

@MainActor
final class KoalaRiveDriver: ObservableObject {
    let viewModel: RiveViewModel?

    init(mood: KoalaCharacterMood) {
        do {
            let model = try RiveModel(
                fileName: "project_koala",
                extension: ".riv",
                in: .main,
                loadCdn: false
            )
            viewModel = RiveViewModel(
                model,
                animationName: mood.animationName,
                fit: .contain,
                alignment: .center,
                autoPlay: false,
                artboardName: mood.artboardName
            )
        } catch {
            viewModel = nil
        }
    }
}

struct KoalaRiveCharacter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let mood: KoalaCharacterMood

    @StateObject private var driver: KoalaRiveDriver

    init(mood: KoalaCharacterMood, driver: KoalaRiveDriver? = nil) {
        self.mood = mood
        _driver = StateObject(
            wrappedValue: driver ?? KoalaRiveDriver(mood: mood)
        )
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if let viewModel = driver.viewModel {
                    TransparentRiveView(
                        viewModel: viewModel,
                        mood: mood,
                        reduceMotion: reduceMotion
                    )
                } else {
                    Color.clear
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .offset(
                x: geometry.size.width * mood.visualCenterCorrection.width,
                y: geometry.size.height * mood.visualCenterCorrection.height
            )
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mood.accessibilityLabel)
    }
}

private struct TransparentRiveView: UIViewRepresentable {
    let viewModel: RiveViewModel
    let mood: KoalaCharacterMood
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> RiveView {
        let view = viewModel.createRiveView()
        configureTransparency(of: view)
        view.offscreenBehavior = .playAndNoDraw
        view.drawOptimization = .drawOnChanged
        context.coordinator.play(mood, reduceMotion: reduceMotion)
        return view
    }

    func updateUIView(_ view: RiveView, context: Context) {
        configureTransparency(of: view)
        viewModel.update(view: view)
        context.coordinator.play(mood, reduceMotion: reduceMotion)
    }

    static func dismantleUIView(_ view: RiveView, coordinator: Coordinator) {
        view.backgroundColor = .clear
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        coordinator.stop()
    }

    private func configureTransparency(of view: RiveView) {
        view.backgroundColor = .clear
        view.isOpaque = false
        view.layer.backgroundColor = UIColor.clear.cgColor
        view.layer.isOpaque = false
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    }

    @MainActor
    final class Coordinator {
        private let viewModel: RiveViewModel
        private var activeMood: KoalaCharacterMood?
        private var activeReduceMotion: Bool?
        private var activationTask: Task<Void, Never>?

        init(viewModel: RiveViewModel) {
            self.viewModel = viewModel
        }

        func play(_ mood: KoalaCharacterMood, reduceMotion: Bool) {
            guard mood != activeMood || reduceMotion != activeReduceMotion else { return }
            let isInitialActivation = activeMood == nil
            activeMood = mood
            activeReduceMotion = reduceMotion
            activationTask?.cancel()

            // The driver constructs its view model with the initial artboard and
            // animation already selected. Start that first frame synchronously so
            // callers never need a static character while Rive catches up.
            if isInitialActivation {
                if reduceMotion {
                    viewModel.pause()
                } else {
                    viewModel.play(loop: .loop)
                }
                return
            }

            activationTask = Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                do {
                    try viewModel.configureModel(
                        artboardName: mood.artboardName,
                        animationName: mood.animationName
                    )
                } catch {
                    return
                }
                if reduceMotion {
                    viewModel.pause()
                } else {
                    viewModel.play(loop: .loop)
                }
            }
        }

        func stop() {
            activationTask?.cancel()
            activationTask = nil
            activeMood = nil
            activeReduceMotion = nil
            viewModel.stop()
            viewModel.deregisterView()
        }
    }
}

private struct OnboardingMascotStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let mood: KoalaCharacterMood
    let size: CGFloat
    let accent: Color
    let secondaryAccent: Color

    @State private var isGlimmering = false

    private var characterScale: CGFloat {
        size < 130 ? 2.15 : 1.72
    }

    var body: some View {
        ZStack {
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.05), secondaryAccent.opacity(0.24), accent.opacity(0.05)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: size * 1.12, height: size * 0.34)
                .blur(radius: size * 0.09)
                .offset(y: size * 0.27)

            Ellipse()
                .fill(Color.black.opacity(0.10))
                .frame(width: size * 0.54, height: max(8, size * 0.07))
                .blur(radius: max(4, size * 0.035))
                .offset(y: size * 0.40)

            ZStack {
                KoalaRiveCharacter(mood: mood)
                    .frame(width: size * 1.34, height: size * 0.96)
                    .scaleEffect(characterScale)
            }
            .frame(width: size * 1.34, height: size * 0.96)
            .clipped()
            .shadow(color: Color.black.opacity(0.13), radius: max(7, size * 0.055), y: max(5, size * 0.035))

            Image(systemName: "sparkles")
                .font(KoalaTypography.system(size: max(13, size * 0.08), weight: .bold))
                .foregroundStyle(accent)
                .offset(x: size * 0.55, y: -size * 0.27)
                .scaleEffect(reduceMotion ? 1 : (isGlimmering ? 1.08 : 0.82))
                .opacity(reduceMotion ? 0.78 : (isGlimmering ? 1 : 0.58))

            Image(systemName: "sparkle")
                .font(KoalaTypography.system(size: max(8, size * 0.045), weight: .bold))
                .foregroundStyle(secondaryAccent.opacity(0.82))
                .offset(x: -size * 0.53, y: size * 0.08)
                .scaleEffect(reduceMotion ? 1 : (isGlimmering ? 0.80 : 1.12))
        }
        .frame(maxWidth: .infinity, minHeight: size * 0.96, alignment: .center)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
                isGlimmering = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(mood.accessibilityLabel)
    }
}

private struct OnboardingPlanBuildHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let progress: Double
    let accent: Color

    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(accent.opacity(0.06))
                .shadow(color: accent.opacity(0.16), radius: 26, y: 14)

            Circle()
                .stroke(Color.white.opacity(0.82), lineWidth: 13)

            Circle()
                .trim(from: 0, to: CGFloat(max(0.025, progress)))
                .stroke(
                    AngularGradient(
                        colors: [accent, KoalaTheme.teal, KoalaTheme.lavender, accent],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 13, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(
                    reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.78),
                    value: progress
                )

            ZStack {
                KoalaRiveCharacter(mood: .talking)
                    .frame(width: 154, height: 132)
                    .scaleEffect(1.70)
                    .offset(x: 10, y: 12)
            }
            .frame(width: 160, height: 138)
            .clipped()
            .shadow(color: Color.black.opacity(0.12), radius: 8, y: 6)

            Text("\(Int(progress * 100))%")
                .font(KoalaTypography.style(.caption, weight: .black))
                .monospacedDigit()
                .contentTransition(.numericText(value: progress))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(hex: 0x191A20), in: Capsule())
                .offset(y: 88)
        }
        .frame(width: 190, height: 190)
        .scaleEffect(reduceMotion ? 1 : (isPulsing ? 1.02 : 0.98))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Personalizing plan, \(Int(progress * 100)) percent")
    }
}

private struct OnboardingTwentyOneDayHero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isGlowing = false

    var body: some View {
        HStack(spacing: 15) {
            ZStack {
                Circle()
                    .fill(
                    LinearGradient(
                        colors: [KoalaTheme.iris, KoalaTheme.lavender],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                    .shadow(
                        color: KoalaTheme.lavender.opacity(
                            reduceMotion ? 0.36 : (isGlowing ? 0.54 : 0.28)
                        ),
                        radius: reduceMotion ? 16 : (isGlowing ? 24 : 12)
                    )

                VStack(spacing: -5) {
                    Text("21")
                        .font(KoalaTypography.system(size: 40, weight: .black, design: .rounded))
                    Text("DAYS")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .tracking(1.2)
                }
                .foregroundStyle(.white)
            }
            .frame(width: 88, height: 88)
            .scaleEffect(reduceMotion ? 1 : (isGlowing ? 1.035 : 0.985))

            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR SLEEP RESET")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(1.1)
                    .foregroundStyle(KoalaTheme.iris)

                OnboardingPhaseChip(dayRange: "1–7", title: "Reset")
                OnboardingPhaseChip(dayRange: "8–14", title: "Stabilize")
                OnboardingPhaseChip(dayRange: "15–21", title: "Lock it in")
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 20, y: 12)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                isGlowing = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Your 21-day sleep reset: days 1 through 7 reset, days 8 through 14 stabilize, days 15 through 21 lock it in.")
    }
}

private struct OnboardingPhaseChip: View {
    let dayRange: String
    let title: String

    var body: some View {
        HStack(spacing: 8) {
            Text(dayRange)
                .font(KoalaTypography.style(.caption2, weight: .black))
                .foregroundStyle(KoalaTheme.teal)
                .frame(width: 38)
                .padding(.vertical, 5)
                .background(KoalaTheme.teal.opacity(0.13), in: Capsule())

            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
        }
    }
}

private struct OnboardingRoadmapCard: View {
    private let phases: [(String, String, String, String, Color)] = [
        ("Days 1–7", "Reset the loop", "Set the window, wind down, and get out of bed.", "arrow.counterclockwise", KoalaTheme.teal),
        ("Days 8–14", "Stabilize your rhythm", "Use your sleep patterns to make the plan easier.", "waveform.path.ecg", KoalaTheme.sky),
        ("Days 15–21", "Lock it in", "Repeat the wins until they become your normal.", "checkmark.seal.fill", KoalaTheme.goodGreen)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(phases.enumerated()), id: \.offset) { index, phase in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: phase.3)
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(phase.4)
                        .frame(width: 40, height: 40)
                        .background(phase.4.opacity(0.13), in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text(phase.0.uppercased())
                            .font(KoalaTypography.style(.caption2, weight: .black))
                            .tracking(0.9)
                            .foregroundStyle(phase.4)
                        Text(phase.1)
                            .font(KoalaTypography.style(.headline, weight: .heavy))
                            .foregroundStyle(KoalaTheme.ink)
                        Text(phase.2)
                            .font(KoalaTypography.style(.subheadline, weight: .semibold))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)

                if index < phases.count - 1 {
                    Divider()
                        .padding(.leading, 58)
                }
            }
        }
        .padding(.horizontal, 18)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.07), radius: 20, y: 11)
        .accessibilityElement(children: .combine)
    }
}

private struct CommitmentSignatureStroke: Identifiable {
    let id = UUID()
    var points: [CGPoint]
}

private struct CommitmentSignaturePad: View {
    @Binding var isSigned: Bool
    @State private var strokes: [CommitmentSignatureStroke] = []
    @State private var activePoints: [CGPoint] = []

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.90))

                Canvas { context, _ in
                    for stroke in strokes {
                        draw(stroke.points, in: &context)
                    }
                    draw(activePoints, in: &context)
                }

                if strokes.isEmpty && activePoints.isEmpty {
                    Text("Sign here")
                        .font(KoalaTypography.style(.title3, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 220)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        isSigned ? KoalaTheme.goodGreen : KoalaTheme.iris.opacity(0.34),
                        lineWidth: isSigned ? 2 : 1.5
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        activePoints.append(gesture.location)
                    }
                    .onEnded { _ in
                        guard activePoints.count > 2 else {
                            activePoints = []
                            return
                        }
                        strokes.append(CommitmentSignatureStroke(points: activePoints))
                        activePoints = []
                        if !isSigned {
                            isSigned = true
                            Haptics.success()
                        }
                    }
            )
            .accessibilityLabel("Sign your 21-day promise")
            .accessibilityHint("Draw your signature in this box")
            .accessibilityIdentifier("onboarding.commitment-signature")

            HStack {
                Label(
                    isSigned ? "Promise signed" : "Draw your signature",
                    systemImage: isSigned ? "checkmark.seal.fill" : "pencil.line"
                )
                .font(KoalaTypography.style(.subheadline, weight: .bold))
                .foregroundStyle(isSigned ? KoalaTheme.goodGreen : KoalaTheme.inkSub)

                Spacer()

                if isSigned {
                    Button("Clear") {
                        strokes = []
                        activePoints = []
                        isSigned = false
                        Haptics.impact(.light)
                    }
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func draw(_ points: [CGPoint], in context: inout GraphicsContext) {
        guard let first = points.first else { return }
        var path = Path()
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        context.stroke(
            path,
            with: .color(KoalaTheme.nightDeep),
            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        )
    }
}

private struct OnboardingPlanRevealCard: View {
    let bedtime: String
    let wakeTime: String
    let firstHabit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("YOUR 21-DAY PLAN")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .tracking(1.1)
                        .foregroundStyle(KoalaTheme.iris)
                    Text("\(bedtime) → \(wakeTime)")
                        .font(KoalaTypography.style(.title3, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                }
                Spacer()
                Text("READY")
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .foregroundStyle(KoalaTheme.goodGreen)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(KoalaTheme.goodGreen.opacity(0.12), in: Capsule())
            }

            OnboardingPlanPhaseRow(
                dayRange: "1–7",
                title: "Reset the loop",
                detail: firstHabit,
                symbol: "moon.stars.fill",
                tint: KoalaTheme.lavender
            )
            OnboardingPlanPhaseRow(
                dayRange: "8–14",
                title: "Stabilize your rhythm",
                detail: "Use nightly patterns to tune the plan",
                symbol: "waveform.path.ecg",
                tint: KoalaTheme.sky
            )
            OnboardingPlanPhaseRow(
                dayRange: "15–21",
                title: "Lock it in",
                detail: "Repeat the nights and mornings that work",
                symbol: "checkmark.seal.fill",
                tint: KoalaTheme.goodGreen
            )

        }
        .padding(18)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 20, y: 12)
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingPlanPhaseRow: View {
    let dayRange: String
    let title: String
    let detail: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text("DAYS \(dayRange)")
                    .font(KoalaTypography.style(.caption2, weight: .black))
                    .tracking(0.7)
                    .foregroundStyle(tint)
                Text(title)
                    .font(KoalaTypography.style(.subheadline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.style(.caption, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}

private struct OnboardingAmbientBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let palette: OnboardingPalette
    let sceneID: Int

    @State private var isDrifting = false

    var body: some View {
        ZStack {
            KoalaTheme.gamifiedCanvas

            Circle()
                .fill(palette.accent.opacity(0.16))
                .frame(width: 320, height: 320)
                .blur(radius: 28)
                .offset(
                    x: reduceMotion ? 110 : (isDrifting ? 170 : 110),
                    y: reduceMotion ? -270 : (isDrifting ? -320 : -270)
                )

            Circle()
                .fill(palette.secondaryAccent.opacity(0.13))
                .frame(width: 260, height: 260)
                .blur(radius: 34)
                .offset(
                    x: reduceMotion ? -110 : (isDrifting ? -165 : -110),
                    y: reduceMotion ? 310 : (isDrifting ? 370 : 310)
                )

            ForEach(0..<7, id: \.self) { index in
                Image(systemName: index.isMultiple(of: 2) ? "sparkle" : "circle.fill")
                    .font(KoalaTypography.system(size: index.isMultiple(of: 2) ? 10 : 4, weight: .bold))
                    .foregroundStyle(index.isMultiple(of: 3) ? palette.accent.opacity(0.28) : palette.secondaryAccent.opacity(0.24))
                    .offset(
                        x: CGFloat((index * 67 + sceneID * 19) % 330) - 165,
                        y: CGFloat((index * 113 + sceneID * 31) % 660) - 330
                    )
                    .scaleEffect(reduceMotion ? 1 : (isDrifting ? 1.15 : 0.82))
            }
        }
        .animation(reduceMotion ? nil : OnboardingMotion.palette, value: sceneID)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) {
                isDrifting = true
            }
        }
    }
}

private struct OnboardingQuoteCard: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.title3, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(KoalaTypography.style(.title3, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                if !detail.isEmpty {
                    Text(detail)
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer()
        }
        .padding(18)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.black.opacity(0.07), radius: 20, y: 11)
    }
}

private struct OnboardingLoopCard: View {
    private let stages = [
        ("moon.fill", "Late night", KoalaTheme.lavender),
        ("bed.double.fill", "Poor sleep", KoalaTheme.sky),
        ("repeat", "Snooze", KoalaTheme.coral),
        ("heart.slash.fill", "Guilt", KoalaTheme.rose)
    ]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("THE OLD LOOP")
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .foregroundStyle(KoalaTheme.inkMuted)
                Spacer()
                Text("Not a character flaw")
                    .font(KoalaTypography.style(.caption, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
            }

            HStack(spacing: 7) {
                ForEach(Array(stages.enumerated()), id: \.offset) { index, stage in
                    VStack(spacing: 7) {
                        Image(systemName: stage.0)
                            .font(KoalaTypography.style(.subheadline, weight: .heavy))
                            .foregroundStyle(stage.2)
                            .frame(width: 36, height: 36)
                            .background(stage.2.opacity(0.13), in: Circle())
                        Text(stage.1)
                            .font(KoalaTypography.style(.caption2, weight: .bold))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity)

                    if index < stages.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(KoalaTypography.style(.caption2, weight: .black))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                }
            }
        }
        .padding(18)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("The old loop: late night, poor sleep, snooze, and guilt. This is not a character flaw.")
    }
}

private struct OnboardingSleepTrackingPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let stageWidths: [CGFloat] = [0.12, 0.21, 0.10, 0.27, 0.14, 0.16]
    @State private var isVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(KoalaTheme.cardTrack, lineWidth: 11)

                    Circle()
                        .trim(from: 0, to: isVisible ? 0.84 : 0.03)
                        .stroke(
                            AngularGradient(
                                colors: [KoalaTheme.teal, KoalaTheme.goodGreen, KoalaTheme.teal],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 11, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))

                    VStack(spacing: 0) {
                        Text("84")
                            .font(KoalaTypography.system(size: 31, weight: .black, design: .rounded))
                            .foregroundStyle(KoalaTheme.goodGreen)
                            .contentTransition(.numericText())
                        Text("REST")
                            .font(KoalaTypography.style(.caption2, weight: .black))
                            .tracking(0.8)
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                }
                .frame(width: 112, height: 112)

                VStack(alignment: .leading, spacing: 4) {
                    Text("LAST NIGHT")
                        .font(KoalaTypography.style(.caption, weight: .black))
                        .tracking(0.8)
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Text("7h 42m")
                        .font(KoalaTypography.system(size: 31, weight: .black, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text("Estimated asleep")
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }

                Spacer()
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("SLEEP RHYTHM")
                        .font(KoalaTypography.style(.caption2, weight: .black))
                        .tracking(0.8)
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Spacer()
                    Text("11:18 PM – 7:12 AM")
                        .font(KoalaTypography.style(.caption, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }

                GeometryReader { proxy in
                    HStack(spacing: 3) {
                        ForEach(Array(stageWidths.enumerated()), id: \.offset) { index, fraction in
                            Capsule()
                                .fill(stageColor(index))
                                .frame(width: max(5, proxy.size.width * fraction - 3))
                                .scaleEffect(x: isVisible ? 1 : 0.05, anchor: .leading)
                                .animation(
                                    reduceMotion
                                        ? nil
                                        : .spring(response: 0.62, dampingFraction: 0.78)
                                            .delay(Double(index) * 0.07),
                                    value: isVisible
                                )
                        }
                    }
                }
                .frame(height: 22)

                HStack(spacing: 15) {
                    stageLegend("Deep", tint: KoalaTheme.iris)
                    stageLegend("Light", tint: KoalaTheme.teal)
                    stageLegend("Awake", tint: KoalaTheme.amber)
                }
            }
            .padding(15)
            .background(KoalaTheme.cardTrack.opacity(0.48), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            HStack(spacing: 8) {
                OnboardingMetricPill(symbol: "waveform", value: "2", label: "Sounds", tint: KoalaTheme.sky)
                OnboardingMetricPill(symbol: "moon.zzz.fill", value: "1h 36m", label: "Deep", tint: KoalaTheme.iris)
                OnboardingMetricPill(symbol: "arrow.up.right", value: "+9", label: "Trend", tint: KoalaTheme.goodGreen)
            }
        }
        .padding(20)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.96), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 20, y: 11)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) {
                isVisible = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Example sleep report: rest score 84, 7 hours 42 minutes estimated asleep, 1 hour 36 minutes deep sleep, 2 sounds, trend up 9 points.")
    }

    private func stageColor(_ index: Int) -> Color {
        switch index {
        case 0, 3:
            KoalaTheme.iris
        case 2:
            KoalaTheme.amber
        default:
            KoalaTheme.teal
        }
    }

    private func stageLegend(_ title: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(title)
                .font(KoalaTypography.style(.caption2, weight: .bold))
                .foregroundStyle(KoalaTheme.inkSub)
        }
    }
}

private struct OnboardingMetricPill: View {
    let symbol: String
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.caption, weight: .heavy))
                .foregroundStyle(tint)
            Text(value)
                .font(KoalaTypography.style(.caption, weight: .black))
                .foregroundStyle(KoalaTheme.ink)
            Text(label)
                .font(KoalaTypography.style(.caption2, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(KoalaTheme.cardTrack.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct OnboardingPromiseRow: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .heavy))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.style(.headline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
            }

            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingPromiseConnector: View {
    var body: some View {
        Rectangle()
            .fill(KoalaTheme.cardTrack)
            .frame(width: 2, height: 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 20)
    }
}

private struct OnboardingQuestPreview: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let target: ObjectHuntTarget
    @State private var isScanning = false
    @State private var isMatched = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x151a38), Color(hex: 0x343a75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                ForEach(0..<8, id: \.self) { index in
                    Circle()
                        .fill(Color.white.opacity(index.isMultiple(of: 2) ? 0.08 : 0.04))
                        .frame(width: CGFloat(4 + index))
                        .offset(
                            x: CGFloat((index % 4) * 70 - 105),
                            y: CGFloat((index / 4) * 95 - 48)
                        )
                }

                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        KoalaTheme.teal.opacity(
                            reduceMotion ? 0.55 : (isScanning ? 0.95 : 0.35)
                        ),
                        lineWidth: 3
                    )
                    .frame(width: 154, height: 154)
                    .scaleEffect(reduceMotion ? 1 : (isScanning ? 1.04 : 0.88))
                    .opacity(reduceMotion ? 0.75 : (isScanning ? 1 : 0.55))

                Text(target.emoji)
                    .font(KoalaTypography.system(size: 74))
                    .id(target)
                    .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.68),
                        value: target
                    )

                VStack {
                    HStack {
                        Label("OBJECT HUNT", systemImage: "camera.viewfinder")
                            .font(KoalaTypography.style(.caption, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(.black.opacity(0.28), in: Capsule())
                        Spacer()
                        Text("ALARM ON")
                            .font(KoalaTypography.style(.caption2, weight: .black))
                            .foregroundStyle(KoalaTheme.coral)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(.white, in: Capsule())
                    }
                    Spacer()
                }
                .padding(14)
            }
            .frame(height: 250)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isMatched ? KoalaTheme.goodGreen.opacity(0.16) : KoalaTheme.teal.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: isMatched ? "checkmark" : "viewfinder")
                        .font(KoalaTypography.style(.headline, weight: .black))
                        .foregroundStyle(isMatched ? KoalaTheme.goodGreen : KoalaTheme.teal)
                        .contentTransition(.symbolEffect(.replace))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(isMatched ? "\(target.displayName) found" : target.questPrompt)
                        .font(KoalaTypography.style(.headline, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(isMatched ? "Quest complete. Your alarm can stop." : "Point the camera at the object to prove you’re up.")
                        .font(KoalaTypography.style(.caption, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .background(KoalaTheme.cardSurface)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.22), radius: 20, y: 10)
        .task(id: target) {
            isMatched = false
            isScanning = false
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    isScanning = true
                }
            }
            try? await Task.sleep(for: .milliseconds(1_250))
            guard !Task.isCancelled else { return }
            withAnimation(
                reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.7)
            ) {
                isMatched = true
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Object Hunt preview. \(target.questPrompt).")
    }
}

private struct BuildingPlanRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let symbol: String
    let delay: Double
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 36, height: 36)
                .background(KoalaTheme.iris.opacity(0.12), in: Circle())

            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)

            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(KoalaTypography.style(.title3))
                .foregroundStyle(KoalaTheme.goodGreen)
                .scaleEffect(isVisible ? 1 : 0.35)
                .opacity(isVisible ? 1 : 0)
        }
        .padding(10)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .offset(y: isVisible ? 0 : 8)
        .opacity(isVisible ? 1 : 0)
        .task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            withAnimation(
                reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.7)
            ) {
                isVisible = true
            }
        }
    }
}

private struct OnboardingPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pressedScale: CGFloat
    let pressedBrightness: Double

    init(pressedScale: CGFloat = 0.975, pressedBrightness: Double = -0.04) {
        self.pressedScale = pressedScale
        self.pressedBrightness = pressedBrightness
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1)
            .brightness(configuration.isPressed ? pressedBrightness : 0)
            .animation(
                reduceMotion
                    ? nil
                    : (configuration.isPressed ? OnboardingMotion.pressDown : OnboardingMotion.pressRelease),
                value: configuration.isPressed
            )
    }
}

struct SleepScheduleDial: View {
    @Binding var bedtime: Date
    @Binding var wakeTime: Date
    let sleepGoalText: String

    private let ringWidth: CGFloat = 34
    private let centerYOffset: CGFloat = 18
    private let radiusMultiplier: CGFloat = 0.32
    private let snapMinutes = 15
    @State private var lastHapticMinute: Int?

    private var bedtimeMinutes: Int {
        Self.minutesSinceMidnight(bedtime)
    }

    private var wakeMinutes: Int {
        Self.minutesSinceMidnight(wakeTime)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2 + centerYOffset)
            let radius = size * radiusMultiplier

            ZStack {
                SleepScheduleTrack(centerYOffset: centerYOffset, radiusMultiplier: radiusMultiplier)
                    .stroke(Color.white.opacity(0.15), style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))

                SleepScheduleArc(
                    startMinutes: bedtimeMinutes,
                    endMinutes: wakeMinutes,
                    centerYOffset: centerYOffset,
                    radiusMultiplier: radiusMultiplier
                )
                    .stroke(
                        LinearGradient(
                            colors: [.white, Color(hex: 0xe9ebff), KoalaTheme.teal.opacity(0.90)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                    )
                    .shadow(color: KoalaTheme.teal.opacity(0.18), radius: 10)

                ForEach(Self.clockLabels) { label in
                    Text(label.title)
                        .font(KoalaTypography.system(size: label.isPrimary ? 15 : 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(label.isPrimary ? .white.opacity(0.86) : .white.opacity(0.68))
                        .position(point(for: label.minutes, center: center, radius: radius * 0.62))
                }

                VStack(spacing: 3) {
                    Text(sleepGoalText)
                        .font(KoalaTypography.style(.title3, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("Total Sleep")
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                .position(x: center.x, y: 28)

                dialHandle(
                    symbol: "moon.fill",
                    minutes: bedtimeMinutes,
                    center: center,
                    radius: radius,
                    tint: KoalaTheme.lavender
                )
                .gesture(handleDrag(center: center, date: $bedtime))
                .accessibilityLabel("Bedtime")
                .accessibilityValue(timeText(bedtime))

                dialHandle(
                    symbol: "sunrise.fill",
                    minutes: wakeMinutes,
                    center: center,
                    radius: radius,
                    tint: KoalaTheme.amber
                )
                .gesture(handleDrag(center: center, date: $wakeTime))
                .accessibilityLabel("Wake up")
                .accessibilityValue(timeText(wakeTime))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .coordinateSpace(name: "sleepDial")
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sleep schedule. Drag the moon for bedtime and the sunrise for wake up. \(sleepGoalText) total sleep.")
    }

    private func dialHandle(symbol: String, minutes: Int, center: CGPoint, radius: CGFloat, tint: Color) -> some View {
        ZStack {
            Circle()
                .fill(.white)
                .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
            Circle()
                .stroke(Color.black.opacity(0.10), lineWidth: 1)
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 22, weight: .heavy))
                .foregroundStyle(tint)
        }
        .frame(width: 50, height: 50)
        .contentShape(Circle())
        .position(point(for: minutes, center: center, radius: radius))
    }

    private func point(for minutes: Int, center: CGPoint, radius: CGFloat) -> CGPoint {
        let radians = (Double(minutes) / 1_440 * 360 - 90) * .pi / 180
        return CGPoint(
            x: center.x + cos(radians) * radius,
            y: center.y + sin(radians) * radius
        )
    }

    private func handleDrag(center: CGPoint, date: Binding<Date>) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("sleepDial"))
            .onChanged { value in
                let minutes = snappedMinutes(for: value.location, center: center)
                if lastHapticMinute != minutes {
                    Haptics.impact(.light)
                    lastHapticMinute = minutes
                }
                date.wrappedValue = Self.date(withMinutesSinceMidnight: minutes, basedOn: date.wrappedValue)
            }
            .onEnded { _ in
                lastHapticMinute = nil
            }
    }

    private func snappedMinutes(for location: CGPoint, center: CGPoint) -> Int {
        let dx = location.x - center.x
        let dy = location.y - center.y
        var degrees = atan2(dy, dx) * 180 / .pi + 90
        if degrees < 0 {
            degrees += 360
        }
        let rawMinutes = degrees / 360 * 1_440
        let snapped = Int((rawMinutes / Double(snapMinutes)).rounded()) * snapMinutes
        return snapped % 1_440
    }

    private func timeText(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    private static func minutesSinceMidnight(_ date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func date(withMinutesSinceMidnight minutes: Int, basedOn date: Date, calendar: Calendar = .current) -> Date {
        let normalizedMinutes = min(max(minutes, 0), 1_439)
        let hour = normalizedMinutes / 60
        let minute = normalizedMinutes % 60
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date
    }

    private static let clockLabels: [SleepDialClockLabel] = [
        SleepDialClockLabel(minutes: 0, title: "12 am", isPrimary: true),
        SleepDialClockLabel(minutes: 120, title: "2", isPrimary: false),
        SleepDialClockLabel(minutes: 240, title: "4", isPrimary: false),
        SleepDialClockLabel(minutes: 360, title: "6 am", isPrimary: true),
        SleepDialClockLabel(minutes: 480, title: "8", isPrimary: false),
        SleepDialClockLabel(minutes: 600, title: "10", isPrimary: false),
        SleepDialClockLabel(minutes: 720, title: "12 pm", isPrimary: true),
        SleepDialClockLabel(minutes: 840, title: "2", isPrimary: false),
        SleepDialClockLabel(minutes: 960, title: "4", isPrimary: false),
        SleepDialClockLabel(minutes: 1_080, title: "6 pm", isPrimary: true),
        SleepDialClockLabel(minutes: 1_200, title: "8", isPrimary: false),
        SleepDialClockLabel(minutes: 1_320, title: "10", isPrimary: false)
    ]
}

struct SleepDialClockLabel: Identifiable {
    let minutes: Int
    let title: String
    let isPrimary: Bool

    var id: Int { minutes }
}

struct SleepScheduleTrack: Shape {
    let centerYOffset: CGFloat
    let radiusMultiplier: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let size = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY + centerYOffset)
        path.addArc(
            center: center,
            radius: size * radiusMultiplier,
            startAngle: .degrees(-90),
            endAngle: .degrees(269.99),
            clockwise: false
        )
        return path
    }
}

struct SleepScheduleArc: Shape {
    let startMinutes: Int
    let endMinutes: Int
    let centerYOffset: CGFloat
    let radiusMultiplier: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let size = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY + centerYOffset)
        let radius = size * radiusMultiplier

        if startMinutes == endMinutes {
            addArc(to: &path, center: center, radius: radius, start: 0, end: 1_440)
        } else if startMinutes < endMinutes {
            addArc(to: &path, center: center, radius: radius, start: startMinutes, end: endMinutes)
        } else {
            addArc(to: &path, center: center, radius: radius, start: startMinutes, end: 1_440)
            addArc(to: &path, center: center, radius: radius, start: 0, end: endMinutes)
        }

        return path
    }

    private func addArc(to path: inout Path, center: CGPoint, radius: CGFloat, start: Int, end: Int) {
        path.addArc(
            center: center,
            radius: radius,
            startAngle: angle(for: start),
            endAngle: angle(for: end),
            clockwise: false
        )
    }

    private func angle(for minutes: Int) -> Angle {
        .degrees(Double(minutes) / 1_440 * 360 - 90)
    }
}

/// One switch point for the onboarding type direction. Avenir Next keeps the warmth of
/// the rounded UI without the inflated, extra-heavy look of SF Rounded Black.
private enum OnboardingTypography {
    static let display = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 34,
        relativeTo: .largeTitle,
        weight: .heavy,
        role: .display
    )
    static let question = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 20,
        relativeTo: .title3,
        weight: .bold,
        role: .display
    )
    static let body = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 16,
        relativeTo: .body,
        weight: .medium
    )
    static let supporting = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 14,
        relativeTo: .subheadline,
        weight: .medium
    )
    static let answer = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 16,
        relativeTo: .headline,
        weight: .semibold
    )
    static let answerDetail = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 14,
        relativeTo: .subheadline,
        weight: .medium
    )
    static let action = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 17,
        relativeTo: .headline,
        weight: .semibold
    )
}

private enum OnboardingPromptStyle {
    case editorial
    case conversation
}

private struct OnboardingStepLayout<Content: View>: View {
    let title: String
    let subtitle: String?
    let promptStyle: OnboardingPromptStyle
    private let content: Content

    init(
        title: String,
        subtitle: String?,
        promptStyle: OnboardingPromptStyle = .editorial,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.promptStyle = promptStyle
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 24) {
            prompt
            content
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var prompt: some View {
        switch promptStyle {
        case .editorial:
            VStack(spacing: 10) {
                Text(title)
                    .font(OnboardingTypography.display)
                    .tracking(-0.65)
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
                    .lineSpacing(-1)

                if let subtitle {
                    Text(subtitle)
                        .font(OnboardingTypography.body)
                        .foregroundStyle(KoalaTheme.inkSub)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        case .conversation:
            OnboardingConversationPrompt(title: title)
        }
    }
}

/// Keeps the talking-head dependency behind one component so the repaired Rive can
/// replace the current artboard without changing any question-screen layouts.
private struct OnboardingConversationPrompt: View {
    let title: String

    private enum Metrics {
        static let mascotViewportSize: CGFloat = 82

        // Render Rive at the size needed to fill the cropped talking-head viewport.
        // Giving the UIKit surface its final pixel density avoids magnifying an
        // 82-point render with a SwiftUI transform.
        static let talkingHeadArtboardScale: CGFloat = 2.5
        static let mascotRenderSize = mascotViewportSize * talkingHeadArtboardScale
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            KoalaRiveCharacter(mood: .talking)
                .frame(
                    width: Metrics.mascotRenderSize,
                    height: Metrics.mascotRenderSize
                )
                .frame(
                    width: Metrics.mascotViewportSize,
                    height: Metrics.mascotViewportSize
                )
                .accessibilityHidden(true)
                .clipped()

            Text(title)
                .font(OnboardingTypography.question)
                .foregroundStyle(KoalaTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 22)
                .padding(.trailing, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    OnboardingSpeechBubbleShape()
                        .fill(Color.white.opacity(0.88))
                )
                .overlay {
                    OnboardingSpeechBubbleShape()
                        .stroke(KoalaTheme.teal.opacity(0.86), lineWidth: 2)
                }
                .shadow(color: Color.black.opacity(0.055), radius: 12, y: 7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingSpeechBubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tailWidth: CGFloat = min(11, rect.width * 0.08)
        let tailHalfHeight: CGFloat = min(10, rect.height * 0.20)
        let radius: CGFloat = min(18, rect.height * 0.30)
        let left = rect.minX + tailWidth
        let right = rect.maxX
        let top = rect.minY
        let bottom = rect.maxY
        let middle = rect.midY

        var path = Path()
        path.move(to: CGPoint(x: left + radius, y: top))
        path.addLine(to: CGPoint(x: right - radius, y: top))
        path.addQuadCurve(
            to: CGPoint(x: right, y: top + radius),
            control: CGPoint(x: right, y: top)
        )
        path.addLine(to: CGPoint(x: right, y: bottom - radius))
        path.addQuadCurve(
            to: CGPoint(x: right - radius, y: bottom),
            control: CGPoint(x: right, y: bottom)
        )
        path.addLine(to: CGPoint(x: left + radius, y: bottom))
        path.addQuadCurve(
            to: CGPoint(x: left, y: bottom - radius),
            control: CGPoint(x: left, y: bottom)
        )
        path.addLine(to: CGPoint(x: left, y: middle + tailHalfHeight))
        path.addLine(to: CGPoint(x: rect.minX, y: middle))
        path.addLine(to: CGPoint(x: left, y: middle - tailHalfHeight))
        path.addLine(to: CGPoint(x: left, y: top + radius))
        path.addQuadCurve(
            to: CGPoint(x: left + radius, y: top),
            control: CGPoint(x: left, y: top)
        )
        path.closeSubpath()
        return path
    }
}

private struct OnboardingSelectionRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let symbol: String
    let title: String
    let detail: String?
    let tint: Color
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(OnboardingTypography.answer)
                    .foregroundStyle(KoalaTheme.ink)
                if let detail {
                    Text(detail)
                        .font(OnboardingTypography.answerDetail)
                        .foregroundStyle(KoalaTheme.inkSub)
                }
            }

            Spacer()

            selectionIndicator
        }
        .padding(14)
        .background(
            isSelected ? tint.opacity(0.13) : Color.white.opacity(0.82),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isSelected ? tint.opacity(0.55) : Color.white.opacity(0.92), lineWidth: isSelected ? 1.5 : 1)
        }
        .shadow(color: Color.black.opacity(isSelected ? 0.09 : 0.055), radius: 14, y: 8)
        .animation(reduceMotion ? nil : OnboardingMotion.selection, value: isSelected)
    }

    @ViewBuilder
    private var selectionIndicator: some View {
        if reduceMotion {
            indicatorImage
        } else {
            indicatorImage
                .symbolEffect(.bounce, value: isSelected)
        }
    }

    private var indicatorImage: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(KoalaTypography.style(.title3, weight: .semibold))
            .foregroundStyle(isSelected ? tint : KoalaTheme.inkMuted.opacity(0.70))
    }
}

private struct OnboardingPermissionCard: View {
    let symbol: String
    let title: String
    let detail: String
    let caption: String?
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline))
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(KoalaTypography.style(.headline))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.style(.subheadline, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                if let caption {
                    Text(caption)
                        .font(KoalaTypography.style(.caption, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.94), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.055), radius: 14, y: 8)
    }
}
