import AVFoundation
import MetalKit
import class RiveRuntime.RiveModel
import class RiveRuntime.RiveView
import class RiveRuntime.RiveViewModel
import protocol RiveRuntime.RivePlayerDelegate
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
    let availableTargets: Set<ObjectHuntTarget>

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

enum OnboardingAlarmPermissionGate {
    static func allowsQuestPreview(
        status: WakeAlarmAuthorizationStatus,
        isUITestAuthorizationGranted: Bool = false
    ) -> Bool {
        status == .authorized || isUITestAuthorizationGranted
    }
}

private struct OnboardingAlarmRehearsalConfiguration: Identifiable, Equatable {
    let id: UUID
    let alarmSound: AlarmSound
    let missionKind: WakeAlarmMissionKind
    let questTitle: String
    let target: ObjectHuntTarget
    let availableTargets: Set<ObjectHuntTarget>

    init(
        id: UUID = UUID(),
        alarmSound: AlarmSound,
        missionKind: WakeAlarmMissionKind,
        questTitle: String,
        target: ObjectHuntTarget,
        availableTargets: Set<ObjectHuntTarget>
    ) {
        self.id = id
        self.alarmSound = alarmSound
        self.missionKind = missionKind
        self.questTitle = questTitle
        self.target = target
        self.availableTargets = availableTargets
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
    @State private var hasRevealedSleepPartner = false
    @State private var showsKoalaNameField = false
    @State private var selectedMorningPersonIdentity: MorningPersonIdentity?
    @State private var selectedAgeRange: OnboardingAgeRange?
    @State private var selectedGender: OnboardingGender?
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
    @State private var usualWakeTime = Self.timeToday(hour: 8, minute: 0)
    @State private var wakeTime = Self.timeToday(hour: 7, minute: 30)
    @State private var hasCustomizedWakeTarget = false
    @State private var selectedAlarmWeekdays: Set<AlarmWeekday> = [
        .monday, .tuesday, .wednesday, .thursday, .friday
    ]
    @State private var selectedAlarmSoundID = AlarmSound.defaultID
    @State private var isRequestingAlarmPermission = false
    @State private var alarmPermissionErrorMessage: String?
    @State private var hasGrantedAlarmPermissionForUITest = false
    @State private var alarmTestState: OnboardingAlarmTestState = .idle
    @State private var selectedQuestType: WakeAlarmMissionKind?
    @State private var selectedQuestTypes: Set<WakeAlarmMissionKind> = []
    @State private var selectedQuestTarget: ObjectHuntTarget = .book
    @State private var selectedQuestTargets: Set<ObjectHuntTarget> = []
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

    private static let suggestedKoalaNames = [
        "Kobi", "Mochi", "Miso", "Nori", "Pebble", "Pippin", "Sunny", "Wattle"
    ]

    init(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        let initialStep: OnboardingStep
        if AppConfiguration.onboardingMorningPlanSnapshot {
            initialStep = .planReveal
        } else if AppConfiguration.onboardingAlarmPermissionSnapshot {
            initialStep = .alarmPermission
        } else {
            switch AppConfiguration.typographyStudyScreen {
            case .onboardingExplainer:
                initialStep = .sleepPattern
            case .onboardingMorningComparison:
                initialStep = .timeGained
            case .onboardingQuestion:
                initialStep = .ageRange
            case .onboardingSchedule:
                initialStep = .schedule
            case .home, .profile, .streaks, .none:
                initialStep = .promise
            }
        }
        _step = State(initialValue: initialStep)
    }

    var body: some View {
        Group {
            if step == .promise {
                promiseStep
                    .id(step)
                    .transition(stepTransition)
            } else if step == .beforeAfter {
                beforeAfterStep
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
                    if step == .alarmPermission {
                        Color(uiColor: .systemBackground)
                            .ignoresSafeArea()
                    } else {
                        OnboardingAmbientBackground(
                            palette: step == .planReveal ? OnboardingTheme.standardPalette : step.palette,
                            sceneID: step.rawValue
                        )
                            .ignoresSafeArea()
                    }

                    VStack(spacing: 0) {
                        if step != .planReveal {
                            progressHeader
                        }

                        onboardingStepContent
                            .frame(maxHeight: step == .planReveal ? .infinity : nil)

                        if step != .buildingPlan && step != .planReveal {
                            primaryButton
                                .padding(.horizontal, 22)
                                .padding(.top, 8)
                                .padding(.bottom, 28)
                        }
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if step == .planReveal {
                        primaryButton
                            .padding(.horizontal, 22)
                            .padding(.top, 8)
                            .padding(.bottom, 16)
                            .background {
                                OnboardingTheme.canvas.opacity(0.96)
                                    .ignoresSafeArea(edges: .bottom)
                            }
                    }
                }
            }
        }
        .foregroundStyle(
            step == .alarmPermission
                ? Color.primary
                : KoalaTheme.ink
        )
        .preferredColorScheme(
            step == .alarmPermission
                ? nil
                : .light
        )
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
            if !AppConfiguration.isUITest,
               (step == .alarmPermission || step == .questPreview) {
                    await wakeAlarmCoordinator.refreshAuthorizationStatus()
                }
                if step == .questPreview, !alarmPermissionIsGranted {
                    move(to: .alarmPermission)
                    return
                }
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
        if step.usesVerticalScroll {
            ScrollView(.vertical, showsIndicators: false) {
                paddedCurrentStepView
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            OnboardingVerticalFit {
                paddedCurrentStepView
            }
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
        case .beforeAfter:
            beforeAfterStep
        case .researchProof:
            researchProofStep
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
        case .partnerPrelude:
            partnerPreludeStep
        case .meet:
            meetStep
        case .morningPerson:
            morningPersonStep
        case .ageRange:
            ageRangeStep
        case .gender:
            genderStep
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
        case .usualWakeTime:
            usualWakeTimeStep
        case .schedule:
            scheduleStep
        case .timeGained:
            timeGainedStep
        case .alarmSound:
            alarmSoundStep
        case .attribution:
            attributionStep
        case .trackingTrust:
            trackingTrustStep
        case .questIntro:
            questIntroStep
        case .cameraTrust:
            cameraTrustStep
        case .questChoice:
            questChoiceStep
        case .questTarget:
            questTargetStep
        case .alarmPermission:
            alarmPermissionStep
        case .questPreview:
            questPreviewStep
        case .firstAchievement, .xpLevels, .recoveryHearts,
             .sleepStreak, .badges, .milestones, .personalizedSummary,
             .purchaseSuccess,
             .accountProvider, .profileIdentity, .privacy,
             .leagueIntro, .leaguePreview, .notificationEducation:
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
                achievement: .firstWakeQuest(completedCount: 1),
                state: .earned,
                rewardXP: 10,
                primaryActionTitle: "Continue"
            ) {
                move(to: .sleepStreak)
            }
        case .xpLevels:
            OnboardingLeagueProgressExplainer(
                currentXP: 10,
                requiredXP: 10,
                continueTitle: "Continue"
            ) {
                move(to: .sleepStreak)
            }
        case .recoveryHearts:
            OnboardingRecoveryHeartsExplainer(
                mascotName: displayName,
                exampleStartingHearts: 3,
                heartCapacity: 5,
                continueTitle: "Continue"
            ) {
                move(to: .sleepStreak)
            }
        case .sleepStreak:
            OnboardingHabitMomentumExplainer(
                continueTitle: "Continue"
            ) {
                move(to: .milestones)
            }
        case .badges:
            OnboardingBadgesChallengesExplainer(
                achievements: Achievement.all(
                    for: store,
                    wakeRuns: wakeAlarms.state.wakeRuns
                ),
                suggestion: .first(from: builtSleepProfile),
                previewAchievementIDs: ["first-night", "streak-7", "habit-7", "goal-7"],
                continueTitle: "Continue"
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
                continueTitle: "Continue"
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
                continueTitle: "Continue"
            ) {
                move(to: .commitment)
            }
        case .purchaseSuccess:
            OnboardingPurchaseSuccessUnlockView(
                mascotName: displayName,
                title: "Your complete reset is unlocked",
                subtitle: "",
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
                    completeOnboarding()
                }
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

    private var beforeAfterStep: some View {
        OnboardingBeforeAfterView {
            Haptics.impact(.medium)
            Task { await advance() }
        }
    }

    private var researchProofStep: some View {
        OnboardingResearchProofView()
    }

    private var morningPersonStep: some View {
        OnboardingStepLayout(
            title: "Do you feel like a morning person?",
            subtitle: nil,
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
                            detail: nil,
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
            subtitle: nil,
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
                            isSelected: selectedAgeRange == answer
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.99, pressedBrightness: -0.025))
                }
            }
        }
    }

    private var genderStep: some View {
        OnboardingStepLayout(
            title: "How do you describe your gender?",
            subtitle: nil,
            promptStyle: .conversation
        ) {
            VStack(spacing: 12) {
                ForEach(OnboardingGender.allCases) { answer in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            selectedGender = answer
                        }
                    } label: {
                        OnboardingSelectionRow(
                            symbol: answer.symbol,
                            title: answer.label,
                            detail: nil,
                            isSelected: selectedGender == answer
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
            subtitle: nil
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
                desiredMorningChip("Energy", symbol: "bolt.fill")
                desiredMorningChip("Calm", symbol: "leaf.fill")
                desiredMorningChip("Focus", symbol: "scope")
            }
        }
    }

    private var morningRealityStep: some View {
        OnboardingStepLayout(
            title: "What happens when your alarm rings?",
            subtitle: nil,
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
                            detail: nil,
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
            subtitle: nil,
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
            subtitle: nil,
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
            subtitle: nil,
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
                            detail: nil,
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
            subtitle: nil,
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
                            detail: nil,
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

            Text("Sleep pressure and grogginess make waking harder. Koala changes the cues around them.")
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
            title: "Consistently wake up on time",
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

    private var partnerPreludeStep: some View {
        OnboardingPartnerPreludeView()
    }

    private var meetStep: some View {
        OnboardingStepLayout(
            title: "Now lets name your virtual pet",
            subtitle: nil
        ) {
            Spacer(minLength: 4)

            ZStack {
                Circle()
                    .fill(KoalaTheme.amber.opacity(0.14))
                    .frame(width: 238, height: 238)
                    .scaleEffect(hasRevealedSleepPartner || reduceMotion ? 1 : 0.72)

                ForEach(0..<4, id: \.self) { index in
                    Image(systemName: "sparkle")
                        .font(
                            KoalaTypography.system(
                                size: index.isMultiple(of: 2) ? 20 : 14,
                                weight: .bold
                            )
                        )
                        .foregroundStyle(
                            index.isMultiple(of: 2) ? KoalaTheme.amber : KoalaTheme.iris
                        )
                        .offset(
                            x: index < 2 ? -100 : 100,
                            y: index.isMultiple(of: 2) ? -72 : 68
                        )
                        .opacity(hasRevealedSleepPartner || reduceMotion ? 1 : 0)
                        .scaleEffect(hasRevealedSleepPartner || reduceMotion ? 1 : 0.35)
                        .animation(
                            reduceMotion
                                ? nil
                                : .spring(response: 0.5, dampingFraction: 0.64)
                                    .delay(Double(index) * 0.07),
                            value: hasRevealedSleepPartner
                        )
                        .accessibilityHidden(true)
                }

                mascotImage(mood: .proud, size: 220)
                    .scaleEffect(hasRevealedSleepPartner || reduceMotion ? 1 : 0.68)
                    .offset(y: hasRevealedSleepPartner || reduceMotion ? 0 : 18)
                    .opacity(hasRevealedSleepPartner || reduceMotion ? 1 : 0)
            }
            .frame(height: 250)
            .animation(
                reduceMotion ? nil : .spring(response: 0.66, dampingFraction: 0.68),
                value: hasRevealedSleepPartner
            )

            HStack(spacing: 10) {
                TextField("Name your koala", text: $koalaName)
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
                    .accessibilityIdentifier("onboarding.koala-name")
                    .onChange(of: koalaName) { _, value in
                        if value.count > 20 {
                            koalaName = String(value.prefix(20))
                        }
                    }

                Button(action: shuffleKoalaName) {
                    Image(systemName: "shuffle")
                        .font(KoalaTypography.system(size: 18, weight: .bold))
                        .foregroundStyle(OnboardingTheme.brand)
                        .frame(width: 52, height: 52)
                        .background(Color.white.opacity(0.82), in: Circle())
                        .overlay {
                            Circle().stroke(OnboardingTheme.brand.opacity(0.20), lineWidth: 1)
                        }
                }
                .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.97, pressedBrightness: -0.025))
                .accessibilityLabel("Shuffle name")
                .accessibilityHint("Chooses a different suggested name for your koala.")
                .accessibilityIdentifier("onboarding.koala-name.shuffle")
            }
            .scaleEffect(showsKoalaNameField || reduceMotion ? 1 : 0.9)
            .offset(y: showsKoalaNameField || reduceMotion ? 0 : 24)
            .opacity(showsKoalaNameField || reduceMotion ? 1 : 0)
            .allowsHitTesting(showsKoalaNameField || reduceMotion)
            .accessibilityHidden(!(showsKoalaNameField || reduceMotion))
            .animation(
                reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.72),
                value: showsKoalaNameField
            )

            Spacer(minLength: 4)
        }
        .frame(maxHeight: .infinity)
        .task(id: step) {
            guard step == .meet else { return }
            if reduceMotion {
                hasRevealedSleepPartner = true
                showsKoalaNameField = true
                return
            }

            hasRevealedSleepPartner = false
            showsKoalaNameField = false
            await Task.yield()
            withAnimation(.spring(response: 0.66, dampingFraction: 0.68)) {
                hasRevealedSleepPartner = true
            }
            try? await Task.sleep(for: .milliseconds(720))
            guard !Task.isCancelled, step == .meet else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) {
                showsKoalaNameField = true
            }
            Haptics.impact(.light)
        }
    }

    private func desiredMorningChip(_ title: String, symbol: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(OnboardingTheme.brand)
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
            subtitle: nil,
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
                            detail: nil,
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
            subtitle: nil,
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
                            detail: nil,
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
            subtitle: nil,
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
            }
        }
    }

    private var scheduleStep: some View {
        OnboardingStepLayout(
            title: "Plan your ideal night",
            subtitle: nil
        ) {
            VStack(spacing: 18) {
                SleepScheduleDial(
                    bedtime: $bedtime,
                    wakeTime: targetWakeTimeBinding,
                    sleepGoalText: sleepGoalText,
                    wakeTimeIsEditable: true,
                    appearance: .light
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
                        .foregroundStyle(KoalaTheme.ink)

                    alarmWeekdayPicker
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var usualWakeTimeStep: some View {
        OnboardingStepLayout(
            title: "When do you usually get out of bed?",
            subtitle: nil,
            promptStyle: .conversation
        ) {
            OnboardingTimeScroller(
                selection: $usualWakeTime,
                accessibilityLabel: "Usual get out of bed time"
            )
        }
    }

    private var timeGainedStep: some View {
        OnboardingStepLayout(
            title: "One alarm. One Morning Quest.",
            subtitle: nil
        ) {
            OnboardingMorningComparisonView(
                targetWakeTime: wakeTime,
                usualWakeTime: usualWakeTime,
                dailyMinutesGained: wakeTimeGain.dailyMinutes,
                weeklyMinutesGained: weeklyTimeBackMinutes,
                activeDayCount: selectedAlarmWeekdays.count,
                usualMorningBeat: selectedAlarmFirstThought?.label ?? "Just a few more minutes",
                showsSnoozeLoop: selectedAlarmFirstThought != .ready
            )
        }
    }

    private func wakeTimeMilestone(
        label: String,
        value: String,
        symbol: String,
        tint: Color
    ) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
            Text(label.uppercased())
                .font(KoalaTypography.style(.caption2, weight: .black))
                .tracking(0.7)
                .foregroundStyle(KoalaTheme.inkMuted)
            Text(value)
                .font(KoalaTypography.style(.headline, weight: .black))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var alarmSoundStep: some View {
        OnboardingStepLayout(
            title: "Choose your wake-up sound",
            subtitle: nil,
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
            "Preparing your test alarm"
        case .scheduled:
            "Test alarm scheduled"
        case .ringing:
            "Your test alarm is ringing"
        case .completed:
            "Alarm and Morning Quest tested"
        case .failed:
            "Couldn’t schedule the test"
        }
    }

    private var alarmTestStatusDetail: String {
        switch alarmTestState {
        case .idle:
            "“\(selectedAlarmSound.title)” rings in 10 seconds, then opens \(selectedQuestSummary)."
        case .scheduling:
            "Setting up one disposable test alarm."
        case .scheduled:
            "When it rings, open Koala. This test has no snooze."
        case .ringing:
            "Open the wake-up screen and finish your Morning Quest."
        case .completed:
            "Your alarm and Morning Quest are ready."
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
            OnboardingTheme.brand
        case .scheduled:
            OnboardingTheme.success
        case .ringing:
            OnboardingTheme.danger
        case .completed:
            OnboardingTheme.success
        case .failed:
            OnboardingTheme.danger
        }
    }

    private var selectedAlarmSound: AlarmSound {
        AlarmSound.option(for: selectedAlarmSoundID)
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
            subtitle: nil
        ) {
            mascotImage(mood: .wakeUp, size: 175)
                .frame(maxWidth: .infinity, alignment: .center)

            VStack(spacing: 0) {
                OnboardingPromiseRow(
                    symbol: "alarm.fill",
                    title: "The alarm rings",
                    detail: nil,
                    tint: KoalaTheme.coral
                )
                OnboardingPromiseConnector()
                OnboardingPromiseRow(
                    symbol: "camera.viewfinder",
                    title: "Complete your Morning Quest",
                    detail: nil,
                    tint: KoalaTheme.sky
                )
                OnboardingPromiseConnector()
                OnboardingPromiseRow(
                    symbol: "sunrise.fill",
                    title: "You’re out of bed",
                    detail: nil,
                    tint: KoalaTheme.amber
                )
            }
            .padding(18)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    private var cameraTrustStep: some View {
        OnboardingStepLayout(
            title: "Why Morning Quests work",
            subtitle: nil
        ) {
            mascotImage(mood: .wakeUp, size: 210)
                .frame(maxWidth: .infinity, alignment: .center)

            VStack(spacing: 10) {
                Text("Active wake-up")
                    .font(OnboardingTypography.question)
                    .foregroundStyle(KoalaTheme.ink)

                Text("A short, camera-verified challenge gets you moving and engages your brain before the alarm can stop.")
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
            title: "Choose your Morning Quests",
            subtitle: nil
        ) {
            WakeMissionSelectionGrid(
                selectedKinds: Binding(
                    get: { selectedQuestTypes },
                    set: { newSelection in
                        updateSelectedQuestTypes(newSelection)
                    }
                ),
                detail: \.onboardingDetail
            )

            Text("Koala picks one of your selected Morning Quests when each alarm rings.")
                .font(OnboardingTypography.supporting)
                .foregroundStyle(KoalaTheme.inkSub)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var questTargetStep: some View {
        OnboardingStepLayout(
            title: "Choose a few objects",
            subtitle: nil,
            promptStyle: .conversation
        ) {
            HStack {
                Label(
                    "\(selectedQuestTargets.count) selected",
                    systemImage: "checklist"
                )
                .font(OnboardingTypography.answer)
                .foregroundStyle(
                    selectedQuestTargets.isEmpty ? KoalaTheme.inkMuted : OnboardingTheme.brand
                )

                Spacer()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(
                "\(selectedQuestTargets.count) Object Hunt objects selected"
            )

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                ForEach(ObjectHuntTarget.objectHuntCases) { target in
                    Button {
                        Haptics.impact(.light)
                        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
                            toggleSelectedQuestTarget(target)
                        }
                        resetOnboardingAlarmTestForConfigurationChange()
                    } label: {
                        OnboardingQuestTargetChip(
                            target: target,
                            isSelected: selectedQuestTargets.contains(target)
                        )
                    }
                    .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.98, pressedBrightness: -0.025))
                    .accessibilityLabel("Include \(target.displayName) in Object Hunt")
                    .accessibilityValue(
                        selectedQuestTargets.contains(target)
                            ? "Selected"
                            : "Not selected"
                    )
                }
            }

            if selectedQuestTargets.isEmpty {
                Text("Choose at least one object you can reach in the morning.")
                    .font(OnboardingTypography.supporting)
                    .foregroundStyle(KoalaTheme.coral)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var alarmPermissionStep: some View {
        VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Connect Koala Sleep to alarms")
                    .font(OnboardingTypography.display)
                    .tracking(-0.65)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.center)

                Text("Allow access so your wake-up rings on time.")
                    .font(OnboardingTypography.body)
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
            }

            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Alarm permission screen")
                .accessibilityIdentifier("onboarding.alarm-permission")

            OnboardingAlarmPermissionPreview(
                status: displayedAlarmAuthorizationStatus,
                errorMessage: alarmPermissionErrorMessage
            )
        }
        .frame(maxWidth: .infinity)
        .task {
            guard !AppConfiguration.isUITest else { return }
            await wakeAlarmCoordinator.refreshAuthorizationStatus()
        }
    }

    private var questPreviewStep: some View {
        OnboardingStepLayout(
            title: "Preview \(selectedQuestType?.title ?? "your wake-up flow")",
            subtitle: nil
        ) {
            questPreviewSummaryCard
            appleAlarmTestCard

            if cameraAccessNeedsSettings {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "camera.fill")
                        .foregroundStyle(KoalaTheme.coral)
                    Text("Camera access is required for Morning Quests that use photos. Enable it in Settings to continue.")
                        .font(KoalaTypography.style(.footnote, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(15)
                .background(KoalaTheme.coral.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            if case .failed = alarmTestState, alarmPermissionIsGranted {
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

    private var questPreviewSummaryCard: some View {
        VStack(spacing: 18) {
            HStack {
                Text((selectedQuestType?.title ?? "Morning Quest").uppercased())
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .tracking(0.9)
                    .foregroundStyle(OnboardingTheme.brand)

                Spacer()

                if selectedQuestTypes.contains(.objectHunt) {
                    Button("Change objects") {
                        Haptics.impact(.light)
                        move(to: .questTarget)
                    }
                    .font(KoalaTypography.style(.caption, weight: .heavy))
                    .foregroundStyle(KoalaTheme.iris)
                }
            }

            ZStack {
                Circle()
                    .fill(OnboardingTheme.brand.opacity(0.12))
                    .frame(width: 116, height: 116)

                if selectedQuestType == .handstand {
                    Image(systemName: WakeAlarmMissionKind.handstand.symbol)
                        .font(KoalaTypography.system(size: 48, weight: .bold))
                        .foregroundStyle(OnboardingTheme.brand)
                } else {
                    Text(selectedQuestPreviewTarget.emoji)
                        .font(KoalaTypography.system(size: 52))
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: 5) {
                Text(questPreviewHeadline)
                    .font(KoalaTypography.style(.title2, weight: .black))
                    .foregroundStyle(KoalaTheme.ink)

                Text(questPreviewDetail)
                    .font(OnboardingTypography.supporting)
                    .foregroundStyle(KoalaTheme.inkSub)
            }
            .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                questPreviewPhase(
                    symbol: "alarm.fill",
                    title: "Alarm"
                )
                Image(systemName: "chevron.right")
                    .foregroundStyle(KoalaTheme.inkMuted)
                questPreviewPhase(
                    symbol: selectedQuestType == .handstand ? "video.fill" : "camera.viewfinder",
                    title: "Verify"
                )
                Image(systemName: "chevron.right")
                    .foregroundStyle(KoalaTheme.inkMuted)
                questPreviewPhase(
                    symbol: "sunrise.fill",
                    title: "Up"
                )
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(
            Color.white.opacity(0.88),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.96), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
    }

    private func questPreviewPhase(
        symbol: String,
        title: String
    ) -> some View {
        Label(title, systemImage: symbol)
            .font(KoalaTypography.style(.caption, weight: .heavy))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(OnboardingTheme.brand)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(OnboardingTheme.brand.opacity(0.10), in: Capsule())
    }

    private var permissionsStep: some View {
        OnboardingStepLayout(
            title: "Give \(displayName) the tools to help",
            subtitle: nil
        ) {
            VStack(spacing: 14) {
                OnboardingPermissionCard(
                    symbol: "mic.fill",
                    title: "Microphone",
                    detail: "Record local sleep audio",
                    caption: nil,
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
                    detail: "Verify Object Hunt",
                    caption: "Photos are checked, not saved",
                    tint: KoalaTheme.teal
                )

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(KoalaTheme.teal)
                    Text("Change permissions anytime in Settings.")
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

            Text("I’ll show up for my sleep for 21 days.")
                .font(KoalaTypography.style(.title3, weight: .bold))
                .foregroundStyle(KoalaTheme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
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
        VStack(spacing: 22) {
            OnboardingPlanBuildHero(
                progress: planBuildProgress,
                accent: step.palette.accent,
                secondaryAccent: step.palette.secondaryAccent
            )

            VStack(spacing: 8) {
                Text("Analyzing your answers…")
                    .font(OnboardingTypography.display)
                    .tracking(-0.65)
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)

                Text(planBuildStatus)
                    .font(OnboardingTypography.body)
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
            }

            OnboardingAnswerAnalysisChecklist(
                progress: planBuildProgress,
                accent: step.palette.accent,
                secondaryAccent: step.palette.secondaryAccent
            )
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .accessibilityIdentifier("onboarding.answer-analysis")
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
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, step == .buildingPlan else { return }
            move(to: .planReveal)
        }
    }

    private var planBuildStatus: String {
        switch planBuildProgress {
        case ..<0.34:
            "Reading your sleep profile"
        case ..<0.68:
            "Matching your goals to a repeatable rhythm"
        case ..<1:
            "Personalizing your first morning"
        default:
            "Your plan is ready"
        }
    }

    private var planRevealStep: some View {
        VStack(spacing: 12) {
            OnboardingSleepingPlanHero()

            VStack(spacing: 5) {
                Text("Your Morning Plan")
                    .font(KoalaTypography.system(size: 30, weight: .heavy))
                    .tracking(-0.45)
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)

                Text("Here’s what tomorrow looks like at \(timeText(wakeTime)).")
                    .font(OnboardingTypography.body)
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
            }

            OnboardingMorningPlanFacts(
                sleepWindow: sleepGoalText,
                wakeTime: timeText(wakeTime),
                wakeQuest: selectedQuestSummary,
                alarmSound: selectedAlarmSound.title
            )

            OnboardingWeeklyRhythmCard(
                selectedDayCount: selectedAlarmWeekdays.count,
                days: morningPlanWeekdays
            )

            OnboardingMorningTimelineCard(
                wakeTime: timeText(wakeTime),
                wakeQuest: selectedQuestSummary
            )
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 0)
        .accessibilityIdentifier("onboarding.morning-plan")
        .onAppear { Haptics.success() }
    }

    private var readyStep: some View {
        OnboardingStepLayout(
            title: "Tonight is day one",
            subtitle: nil
        ) {
            mascotImage(mood: .victory, size: 118)

            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text("Tonight’s plan")
                        .font(KoalaTypography.style(.title3, weight: .heavy))
                        .foregroundStyle(KoalaTheme.ink)
                    Spacer()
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
        let usesNightPresentation = step == .planReveal

        return HStack(spacing: 14) {
            Button {
                Haptics.impact(.light)
                moveBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(KoalaTypography.system(size: 17, weight: .heavy))
                    .foregroundStyle(usesNightPresentation ? KoalaTheme.primaryText : KoalaTheme.ink)
                    .frame(width: 44, height: 44)
                    .background(
                        usesNightPresentation ? KoalaTheme.elevated.opacity(0.92) : Color.white.opacity(0.74),
                        in: Circle()
                    )
                    .overlay {
                        Circle().stroke(
                            usesNightPresentation ? KoalaTheme.border : Color.white.opacity(0.92),
                            lineWidth: 1
                        )
                    }
                    .shadow(
                        color: Color.black.opacity(usesNightPresentation ? 0.22 : 0.06),
                        radius: 10,
                        y: 5
                    )
            }
            .buttonStyle(OnboardingPressButtonStyle(pressedScale: 0.96, pressedBrightness: -0.025))
            .opacity(step == .promise ? 0 : 1)
            .disabled(step == .promise || isNavigating)
            .accessibilityLabel("Back")

            OnboardingSectionProgressBar(
                sectionTitle: step.progressSection.title,
                currentSection: step.progressSection.rawValue + 1,
                sectionCount: OnboardingProgressSection.allCases.count,
                withinSectionProgress: step.withinProgressSection
            )
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var standaloneHeaderBackground: some View {
        Rectangle().fill(.ultraThinMaterial)
    }

    private var primaryButton: some View {
        Button {
            Haptics.impact(step == .planReveal || step == .ready ? .heavy : .medium)
            Task { await advance() }
        } label: {
            Group {
                if step == .planReveal {
                    HStack {
                        Spacer()
                        Text(primaryCTATitle)
                        Spacer()
                    }
                    .padding(.vertical, 10)
                } else {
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
                }
            }
            .font(OnboardingTypography.action)
            .foregroundStyle(.white)
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .padding(.vertical, 10)
            .background(
                step == .alarmPermission
                    ? Color(uiColor: .systemBlue)
                    : (step == .planReveal ? KoalaTheme.iris : Color(hex: 0x191A20)),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .shadow(
                color: step == .planReveal ? KoalaTheme.iris.opacity(0.28) : Color.black.opacity(0.20),
                radius: 18,
                y: 10
            )
        }
        .buttonStyle(OnboardingPressButtonStyle())
        .disabled(isPrimaryActionLoading || isPrimaryButtonDisabled || isNavigating)
        .opacity(isPrimaryButtonDisabled ? 0.48 : 1)
        .accessibilityLabel(primaryCTATitle)
        .accessibilityIdentifier("onboarding.primary-action")
    }

    private var isPrimaryActionLoading: Bool {
        isRequestingPermissions
            || isRequestingAlarmPermission
            || isPreparingQuestPreview
            || alarmTestState == .scheduling
    }

    private var primaryCTATitle: String {
        if step == .cameraTrust {
            if cameraAccessNeedsSettings {
                return "Open Camera Settings"
            }
            return cameraPermissionGranted ? "Continue" : "Allow Camera"
        }

        if step == .alarmPermission {
            return switch displayedAlarmAuthorizationStatus {
            case .notDetermined:
                "Enable Alarm Access"
            case .denied:
                "Open Alarm Settings"
            case .authorized:
                "Continue"
            }
        }

        guard step == .questPreview else { return step.ctaTitle }

        if cameraAccessNeedsSettings {
            return "Open Camera Settings"
        }
        switch alarmTestState {
        case .idle, .failed:
            return "Start Alarm Test"
        case .scheduling:
            return "Preparing Alarm Test"
        case .scheduled:
            return AppConfiguration.isUITest ? "Simulate Alarm" : "Waiting for Alarm"
        case .ringing:
            return "Alarm Ringing"
        case .completed:
            return "Continue"
        }
    }

    private var primaryCTAIcon: String {
        if step == .alarmSound {
            return "arrow.right"
        }
        if step == .cameraTrust {
            return cameraAccessNeedsSettings ? "gearshape.fill" : "camera.fill"
        }
        if step == .alarmPermission {
            return switch displayedAlarmAuthorizationStatus {
            case .notDetermined:
                "alarm.fill"
            case .denied:
                "gearshape.fill"
            case .authorized:
                "checkmark"
            }
        }

        guard step == .questPreview else {
            return step == .ready ? "sparkles" : "arrow.right"
        }

        if selectedQuestTypes.contains(.objectHunt), selectedQuestTargets.isEmpty {
            return "checklist"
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

    private var alarmPermissionIsGranted: Bool {
        if AppConfiguration.isUITest {
            return hasGrantedAlarmPermissionForUITest
        }

        return OnboardingAlarmPermissionGate.allowsQuestPreview(
            status: wakeAlarmCoordinator.authorizationStatus
        )
    }

    private var displayedAlarmAuthorizationStatus: WakeAlarmAuthorizationStatus {
        if AppConfiguration.isUITest {
            return hasGrantedAlarmPermissionForUITest ? .authorized : .notDetermined
        }

        return wakeAlarmCoordinator.authorizationStatus
    }

    private var isPrimaryButtonDisabled: Bool {
        return switch step {
        case .meet:
            !showsKoalaNameField
                || koalaName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
            selectedQuestTypes.isEmpty
        case .questTarget:
            selectedQuestTargets.isEmpty
        case .questPreview:
            if selectedQuestTypes.contains(.objectHunt), selectedQuestTargets.isEmpty {
                true
            } else {
                switch alarmTestState {
                case .scheduling, .ringing:
                    true
                case .scheduled:
                    !AppConfiguration.isUITest
                case .idle, .completed, .failed:
                    false
                }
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

    private func shuffleKoalaName() {
        let candidates = Self.suggestedKoalaNames.filter {
            $0.caseInsensitiveCompare(displayName) != .orderedSame
        }
        koalaName = candidates.randomElement() ?? "Kobi"
        Haptics.impact(.light)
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

    private var targetWakeTimeBinding: Binding<Date> {
        Binding(
            get: { wakeTime },
            set: { newValue in
                wakeTime = newValue
                hasCustomizedWakeTarget = true
            }
        )
    }

    private var wakeTimeGain: WakeTimeGain {
        WakeTimeGain(
            usualWakeTimeMinutes: minutesSinceMidnight(usualWakeTime),
            targetWakeTimeMinutes: minutesSinceMidnight(wakeTime)
        )
    }

    private var weeklyTimeBackMinutes: Int {
        wakeTimeGain.weeklyMinutes(activeDays: selectedAlarmWeekdays.count)
    }

    private var weeklyTimeBackDetail: String {
        guard wakeTimeGain.dailyMinutes > 0 else {
            return "No earlier start—just a sleep window you can repeat."
        }

        let dayCount = selectedAlarmWeekdays.count
        let morningLabel = dayCount == 1 ? "morning" : "mornings"
        return "\(formattedDuration(minutes: wakeTimeGain.dailyMinutes)) earlier × \(dayCount) \(morningLabel)"
    }

    private func formattedDuration(minutes: Int) -> String {
        let clampedMinutes = max(minutes, 0)
        let hours = clampedMinutes / 60
        let remainingMinutes = clampedMinutes % 60

        if hours == 0 {
            return "\(remainingMinutes) \(remainingMinutes == 1 ? "minute" : "minutes")"
        }
        if remainingMinutes == 0 {
            return "\(hours) \(hours == 1 ? "hour" : "hours")"
        }
        return "\(hours)h \(remainingMinutes)m"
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
        guard selectedQuestType != .makeBed else { return .madeBed }
        if selectedQuestTargets.contains(selectedQuestTarget) {
            return selectedQuestTarget
        }
        return orderedSelectedQuestTargets.first ?? .book
    }

    private var orderedSelectedQuestTargets: [ObjectHuntTarget] {
        ObjectHuntTarget.objectHuntCases.filter(selectedQuestTargets.contains)
    }

    private var selectedQuestAvailableTargets: Set<ObjectHuntTarget> {
        selectedQuestType == .makeBed ? [.madeBed] : selectedQuestTargets
    }

    private var questPreviewHeadline: String {
        switch selectedQuestType {
        case .objectHunt, nil:
            "\(selectedQuestTargets.count) objects ready"
        case .makeBed:
            "Show your finished bed"
        case .handstand:
            "Hold a \(HandstandMissionConfiguration.provisionalDefault.holdDurationSeconds)-second handstand"
        }
    }

    private var questPreviewDetail: String {
        switch selectedQuestType {
        case .objectHunt, nil:
            "Koala chooses one when the alarm rings."
        case .makeBed:
            "Your alarm ends after Koala confirms it."
        case .handstand:
            "Koala checks the full timed video."
        }
    }

    private var selectedQuestSummary: String {
        if selectedQuestTypes.count > 1 {
            return "\(selectedQuestTypes.count) Morning Quests"
        }
        return switch selectedQuestType {
        case .makeBed:
            "Make the Bed"
        case .handstand:
            "Handstand"
        case .objectHunt:
            objectHuntSelectionSummary
        case nil:
            objectHuntSelectionSummary
        }
    }

    private var objectHuntSelectionSummary: String {
        switch orderedSelectedQuestTargets.count {
        case 0:
            "Object Hunt"
        case 1:
            "Object Hunt · \(orderedSelectedQuestTargets[0].displayName)"
        default:
            "Object Hunt · \(orderedSelectedQuestTargets.count) objects"
        }
    }

    private var onboardingAlarmTestMissionID: String {
        switch selectedQuestType {
        case .makeBed:
            "make-bed"
        case .handstand:
            "handstand"
        case .objectHunt, nil:
            "object-hunt:\(selectedQuestPreviewTarget.rawValue)"
        }
    }

    private var selectedWakeMission: WakeMissionSelection? {
        let selections = WakeAlarmMissionKind.allCases.compactMap { kind -> WakeMissionSelection? in
            guard selectedQuestTypes.contains(kind) else { return nil }
            switch kind {
            case .objectHunt:
                guard let configuration = try? ObjectHuntConfiguration(
                    targetPool: selectedQuestTargets
                ) else {
                    return nil
                }
                return .objectHunt(configuration)
            case .makeBed:
                return .makeBed
            case .handstand:
                return .handstand(.provisionalDefault)
            }
        }
        guard selections.count == selectedQuestTypes.count else { return nil }
        return try? WakeMissionSelection.combining(selections)
    }

    private func updateSelectedQuestTypes(_ newSelection: Set<WakeAlarmMissionKind>) {
        let addedKind = WakeAlarmMissionKind.allCases.first {
            newSelection.contains($0) && !selectedQuestTypes.contains($0)
        }

        withAnimation(reduceMotion ? nil : OnboardingMotion.selection) {
            selectedQuestTypes = newSelection
            if let addedKind {
                selectedQuestType = addedKind
            } else if let selectedQuestType, newSelection.contains(selectedQuestType) {
                self.selectedQuestType = selectedQuestType
            } else {
                selectedQuestType = WakeAlarmMissionKind.allCases.first(
                    where: newSelection.contains
                )
            }

            switch selectedQuestType {
            case .objectHunt:
                selectedQuestTarget = orderedSelectedQuestTargets.first ?? .book
            case .makeBed:
                selectedQuestTarget = .madeBed
            case .handstand, nil:
                break
            }
            hasOpenedQuestPreview = false
        }
        resetOnboardingAlarmTestForConfigurationChange()
    }

    private func toggleSelectedQuestTarget(_ target: ObjectHuntTarget) {
        if selectedQuestTargets.contains(target) {
            selectedQuestTargets.remove(target)
            if selectedQuestTarget == target {
                selectedQuestTarget = orderedSelectedQuestTargets.first ?? .book
            }
        } else {
            selectedQuestTargets.insert(target)
            selectedQuestTarget = target
        }
        hasOpenedQuestPreview = false
    }

    private var recommendedWindDownTitle: String? {
        builtSleepProfile.recommendedHabitTitle
    }

    private var builtSleepProfile: SleepProfile {
        SleepProfile(
            morningPersonIdentity: selectedMorningPersonIdentity,
            ageRange: selectedAgeRange,
            gender: selectedGender,
            alarmFirstThought: selectedAlarmFirstThought,
            wakeFeeling: selectedWakeFeeling,
            wakeLatency: selectedWakeLatency,
            usualWakeTimeMinutesSinceMidnight: minutesSinceMidnight(usualWakeTime),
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
            move(to: .beforeAfter)
        case .beforeAfter:
            move(to: .researchProof)
        case .researchProof:
            move(to: .sleepPattern)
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
            move(to: .partnerPrelude)
        case .partnerPrelude:
            move(to: .meet)
        case .meet:
            koalaName = displayName
            move(to: .morningPerson)
        case .morningPerson:
            move(to: .ageRange)
        case .ageRange:
            move(to: .gender)
        case .gender:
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
            move(to: .usualWakeTime)
        case .routineStyle:
            move(to: .usualWakeTime)
        case .usualWakeTime:
            if !hasCustomizedWakeTarget {
                wakeTime = Calendar.current.date(
                    byAdding: .minute,
                    value: -30,
                    to: usualWakeTime
                ) ?? wakeTime
            }
            move(to: .schedule)
        case .schedule:
            move(to: .timeGained)
        case .timeGained:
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
            move(
                to: selectedQuestTypes.contains(.objectHunt)
                    ? .questTarget
                    : .alarmPermission
            )
        case .questTarget:
            move(to: .alarmPermission)
        case .alarmPermission:
            await handleAlarmPermissionPrimaryAction()
        case .questPreview:
            await handleQuestPrimaryAction()
        case .firstAchievement:
            move(to: .sleepStreak)
        case .xpLevels:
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
            handleCheckoutAction()
        case .ready:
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
        }
    }

    private func completeOnboarding() {
        guard !didCompleteOnboarding else { return }

        didCompleteOnboarding = true
        trackStepCompletedIfNeeded(.notificationEducation)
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
            completeOnboarding()
            return
        }

        notificationPermissionGranted = await requestNotificationPermission()
        store.updateOnboardingPermissions(
            microphone: microphonePermissionGranted,
            notifications: notificationPermissionGranted
        )
        completeOnboarding()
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
    private func handleAlarmPermissionPrimaryAction() async {
        guard !isRequestingAlarmPermission else { return }

        if AppConfiguration.isUITest {
            hasGrantedAlarmPermissionForUITest = true
            alarmPermissionErrorMessage = nil
            move(to: .questPreview)
            return
        }

        await wakeAlarmCoordinator.refreshAuthorizationStatus()
        switch wakeAlarmCoordinator.authorizationStatus {
        case .authorized:
            alarmPermissionErrorMessage = nil
            move(to: .questPreview)
        case .denied:
            guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else {
                alarmPermissionErrorMessage = "Alarm access is off. Open Koala in Settings to enable it."
                return
            }
            openURL(settingsURL)
        case .notDetermined:
            isRequestingAlarmPermission = true
            alarmPermissionErrorMessage = nil
            let granted = await wakeAlarmCoordinator.requestAuthorization()
            isRequestingAlarmPermission = false

            guard granted else {
                await wakeAlarmCoordinator.refreshAuthorizationStatus()
                if wakeAlarmCoordinator.authorizationStatus == .notDetermined {
                    alarmPermissionErrorMessage = wakeAlarmCoordinator.lastErrorMessage
                        ?? "Alarm access could not be requested. Please try again."
                }
                return
            }

            Haptics.success()
            move(to: .questPreview)
        }
    }

    @MainActor
    private func handleQuestPrimaryAction() async {
        guard !isPreparingQuestPreview else { return }
        guard !selectedQuestTypes.contains(.objectHunt) || !selectedQuestTargets.isEmpty else {
            return
        }
        guard alarmPermissionIsGranted else {
            move(to: .alarmPermission)
            return
        }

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
            missionKind: selectedQuestType ?? .objectHunt,
            questTitle: selectedQuestSummary,
            target: selectedQuestPreviewTarget,
            availableTargets: selectedQuestAvailableTargets
        )
        Haptics.impact(.heavy)
    }

    @MainActor
    private func presentAlarmRehearsalSnapshotIfNeeded() {
        guard AppConfiguration.onboardingAlarmRehearsalSnapshot else { return }
        step = .questPreview
        cameraPermissionGranted = true
        selectedQuestType = .objectHunt
        selectedQuestTypes = [.objectHunt]
        selectedQuestTarget = .book
        selectedQuestTargets = [.book, .mug]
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
        guard nextStep != .questPreview || alarmPermissionIsGranted else { return }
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
        if step == .alarmPermission, !selectedQuestTypes.contains(.objectHunt) {
            move(to: .questChoice)
            return
        }
        if step == .questPreview, !selectedQuestTypes.contains(.objectHunt) {
            move(to: .questChoice)
            return
        }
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
        selectedGender = store.sleepProfile.gender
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
        if let usualWakeMinutes = store.sleepProfile.usualWakeTimeMinutesSinceMidnight {
            usualWakeTime = Self.timeToday(minutesSinceMidnight: usualWakeMinutes)
            hasCustomizedWakeTarget = true
        } else {
            usualWakeTime = Calendar.current.date(
                byAdding: .minute,
                value: 30,
                to: wakeTime
            ) ?? Self.timeToday(hour: 8, minute: 0)
            hasCustomizedWakeTarget = false
        }
        selectedAlarmSoundID = store.alarmSettings.alarmSound.id
        microphonePermissionGranted = store.microphonePermissionGranted
        notificationPermissionGranted = store.notificationPermissionGranted
        cameraPermissionGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        didSeedFromStore = true
    }

    private func trackAttributionIfNeeded() {
        guard !didTrackAttribution else { return }
        didTrackAttribution = true
        AnalyticsService.shared.trackOnboardingAttribution(
            source: selectedAttributionSource,
            gender: selectedGender
        )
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

    private var morningPlanWeekdays: [OnboardingMorningPlanDay] {
        let weekdays: [AlarmWeekday] = [
            .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
        ]

        return weekdays.map { weekday in
            OnboardingMorningPlanDay(
                id: weekday.rawValue,
                symbol: WakeAlarmPresentation.veryShortWeekdayName(for: weekday),
                spokenName: WakeAlarmPresentation.fullWeekdayName(for: weekday),
                isSelected: selectedAlarmWeekdays.contains(weekday)
            )
        }
    }

    private var alarmWeekdayPicker: some View {
        let weekdays: [AlarmWeekday] = [
            .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday
        ]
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
                        .foregroundStyle(isSelected ? .white : KoalaTheme.inkSub)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            isSelected ? KoalaTheme.iris : Color.white.opacity(0.62),
                            in: Circle()
                        )
                        .overlay {
                            Circle()
                                .stroke(
                                    isSelected ? KoalaTheme.iris : Color.white.opacity(0.90),
                                    lineWidth: 1
                                )
                        }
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
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Text(title)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(
            Color.white.opacity(0.62),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.90), lineWidth: 1)
        }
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
        date.koalaTimeLabel()
    }

    private func minutesSinceMidnight(_ date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func timeToday(from date: Date, calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return timeToday(hour: components.hour ?? 0, minute: components.minute ?? 0, calendar: calendar)
    }

    private static func timeToday(minutesSinceMidnight minutes: Int, calendar: Calendar = .current) -> Date {
        let normalizedMinutes = min(max(minutes, 0), (24 * 60) - 1)
        return timeToday(
            hour: normalizedMinutes / 60,
            minute: normalizedMinutes % 60,
            calendar: calendar
        )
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
    case beforeAfter
    case researchProof
    case painHook
    case morningLoop
    case desiredMorning
    case reframe
    case loopTransformation
    case sleepPattern
    case roadmap
    case partnerPrelude
    case meet
    case morningPerson
    case ageRange
    case gender
    case morningReality
    case firstThought
    case wakeFeeling
    case wakeLatency
    case emotionalCost
    case goal
    case blockers
    case routineStyle
    case usualWakeTime
    case schedule
    case timeGained
    case alarmSound
    case attribution
    case questIntro
    case cameraTrust
    case questChoice
    case questTarget
    case alarmPermission
    case questPreview
    case firstAchievement
    case xpLevels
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
    case purchaseSuccess
    case accountProvider
    case profileIdentity
    case privacy
    case leagueIntro
    case leaguePreview
    case notificationEducation

    static let activeFlow: [Self] = [
        .promise,
        .beforeAfter,
        .researchProof,
        .sleepPattern,
        .roadmap,
        .partnerPrelude,
        .meet,
        .morningPerson,
        .ageRange,
        .gender,
        .morningReality,
        .firstThought,
        .wakeFeeling,
        .wakeLatency,
        .emotionalCost,
        .goal,
        .blockers,
        .usualWakeTime,
        .schedule,
        .timeGained,
        .alarmSound,
        .attribution,
        .questIntro,
        .cameraTrust,
        .questChoice,
        .questTarget,
        .alarmPermission,
        .questPreview,
        .firstAchievement,
        .sleepStreak,
        .milestones,
        .commitmentLock,
        .permissions,
        .buildingPlan,
        .planReveal,
        .purchaseSuccess,
        .accountProvider,
        .profileIdentity,
        .notificationEducation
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
        case .beforeAfter: "before_after"
        case .researchProof: "research_proof"
        case .painHook: "pain_hook"
        case .morningLoop: "morning_loop"
        case .desiredMorning: "desired_morning"
        case .reframe: "reframe"
        case .loopTransformation: "loop_transformation"
        case .sleepPattern: "sleep_pattern"
        case .roadmap: "roadmap"
        case .partnerPrelude: "partner_prelude"
        case .meet: "meet"
        case .morningPerson: "morning_person"
        case .ageRange: "age_range"
        case .gender: "gender"
        case .morningReality: "morning_reality"
        case .firstThought: "first_alarm_thought"
        case .wakeFeeling: "wake_feeling"
        case .wakeLatency: "wake_latency"
        case .emotionalCost: "emotional_cost"
        case .goal: "goal"
        case .blockers: "blockers"
        case .routineStyle: "routine_style"
        case .usualWakeTime: "usual_wake_time"
        case .schedule: "schedule"
        case .timeGained: "time_gained"
        case .alarmSound: "alarm_sound_test"
        case .attribution: "attribution"
        case .trackingTrust: "tracking_trust"
        case .questIntro: "quest_intro"
        case .cameraTrust: "camera_trust"
        case .questChoice: "quest_choice"
        case .questTarget: "quest_target"
        case .alarmPermission: "alarm_permission"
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
        case .purchaseSuccess: "purchase_success"
        case .accountProvider: "account_provider"
        case .profileIdentity: "profile_identity"
        case .privacy: "privacy"
        case .leagueIntro: "league_intro"
        case .leaguePreview: "weekly_leaderboard"
        case .notificationEducation: "notification_education"
        }
    }

    var chapter: OnboardingChapter {
        switch self {
        case .promise, .beforeAfter, .researchProof, .painHook, .morningLoop, .desiredMorning, .reframe,
             .loopTransformation, .sleepPattern, .roadmap:
            .story
        case .partnerPrelude, .meet:
            .partner
        case .morningPerson, .ageRange, .gender, .morningReality, .firstThought,
             .wakeFeeling, .wakeLatency, .emotionalCost, .goal, .blockers,
             .routineStyle, .usualWakeTime, .schedule, .timeGained,
             .alarmSound, .attribution:
            .questions
        case .questIntro, .cameraTrust, .questChoice, .questTarget, .alarmPermission,
             .questPreview, .firstAchievement,
             .trackingTrust:
            .product
        case .xpLevels, .recoveryHearts, .sleepStreak,
             .badges, .milestones, .socialProof, .personalizedSummary:
            .progress
        case .commitment, .commitmentLock, .commitmentConfirmed, .permissions,
             .buildingPlan, .planReveal, .ready:
            .plan
        case .purchaseSuccess:
            .premium
        case .accountProvider, .profileIdentity, .privacy:
            .account
        case .leagueIntro, .leaguePreview, .notificationEducation:
            .community
        }
    }

    var progressSection: OnboardingProgressSection {
        switch self {
        case .promise, .beforeAfter, .researchProof, .painHook, .morningLoop, .desiredMorning, .reframe,
             .loopTransformation, .sleepPattern, .roadmap, .partnerPrelude, .meet,
             .morningPerson, .ageRange, .gender, .morningReality, .firstThought,
             .wakeFeeling, .wakeLatency, .emotionalCost, .goal, .blockers,
             .routineStyle, .usualWakeTime, .schedule, .timeGained,
             .alarmSound, .attribution:
            .understand
        case .questIntro, .cameraTrust, .questChoice, .questTarget, .alarmPermission,
             .questPreview,
             .firstAchievement, .xpLevels, .trackingTrust,
             .recoveryHearts, .sleepStreak, .badges, .milestones, .socialProof,
             .personalizedSummary:
            .experience
        case .commitment, .commitmentLock, .commitmentConfirmed, .permissions,
             .buildingPlan, .planReveal, .ready, .purchaseSuccess,
             .accountProvider, .profileIdentity, .privacy, .leagueIntro,
             .leaguePreview, .notificationEducation:
            .plan
        }
    }

    var withinProgressSection: Double {
        let sectionSteps = Self.activeFlow.filter { $0.progressSection == progressSection }
        guard let index = sectionSteps.firstIndex(of: self), !sectionSteps.isEmpty else {
            return 0
        }
        return Double(index + 1) / Double(sectionSteps.count)
    }

    var usesStandalonePresentation: Bool {
        switch self {
        case .firstAchievement, .xpLevels, .recoveryHearts,
             .sleepStreak, .badges, .milestones, .personalizedSummary,
             .purchaseSuccess,
             .accountProvider, .profileIdentity, .privacy,
             .leagueIntro, .leaguePreview, .notificationEducation:
            true
        default:
            false
        }
    }

    var usesVerticalScroll: Bool {
        self == .attribution
            || self == .meet
            || self == .questTarget
            || self == .alarmPermission
            || self == .planReveal
    }

    var ctaTitle: String {
        switch self {
        case .promise: "Get Started"
        case .researchProof: "Let’s Go"
        case .permissions: "Enable Permissions"
        default: "Continue"
        }
    }

    var palette: OnboardingPalette {
        switch self {
        case .buildingPlan:
            OnboardingTheme.lavenderPalette
        case .firstAchievement, .xpLevels, .planReveal, .ready,
             .purchaseSuccess:
            OnboardingTheme.successPalette
        default:
            OnboardingTheme.standardPalette
        }
    }
}

private enum OnboardingChapter {
    case story
    case partner
    case questions
    case product
    case progress
    case plan
    case premium
    case account
    case community

}

private enum OnboardingProgressSection: Int, CaseIterable {
    case understand
    case experience
    case plan

    var title: String {
        switch self {
        case .understand: "Understand your mornings"
        case .experience: "Try the system"
        case .plan: "Build your plan"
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
        KoalaWakeMomentScaffold(
            isPreparingMission: phase == .preparingQuest,
            actionsDisabled: phase == .preparingQuest,
            startAccessibilityIdentifier: "onboarding.alarm-rehearsal.start-quest",
            onStartMission: startQuest,
            secondaryAction: nil,
            footerAction: KoalaWakeFooterAction(
                title: "End onboarding test",
                accessibilityIdentifier: "onboarding.alarm-rehearsal.end",
                action: endTest
            ),
            statusMessage: errorMessage,
            accessibilityIdentifier: "onboarding.alarm-rehearsal.gateway",
            mascotAccessibilityIdentifier: "onboarding.alarm-rehearsal.waking-koala"
        )
    }

    private var activeQuest: some View {
        ZStack(alignment: .top) {
            switch configuration.missionKind {
            case .objectHunt, .makeBed:
                ObjectHuntMissionView(
                    previewing: configuration.target,
                    availableTargets: configuration.availableTargets
                ) {
                    finishQuest()
                }
            case .handstand:
                HandstandMissionView(previewing: .provisionalDefault) {
                    finishQuest()
                }
                .preferredColorScheme(.dark)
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

    private func finishQuest() {
        questAlarmPlayer.stop()
        onFinished()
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
                errorMessage = "Camera access is required to try this Morning Quest. Enable it in Settings, then return to the test."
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
            ObjectHuntMissionView(
                previewing: configuration.target,
                availableTargets: configuration.availableTargets
            ) {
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
            "Test sound stopped. The Morning Quest preview remains safe to use."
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
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(
                        isSelected ? OnboardingTheme.brand : KoalaTheme.inkMuted.opacity(0.5)
                    )
            }

            Text(target.displayName)
                .font(KoalaTypography.style(.subheadline, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .background(
            isSelected ? OnboardingTheme.brand.opacity(0.13) : Color.white,
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isSelected ? OnboardingTheme.brand : Color.black.opacity(0.06),
                    lineWidth: 1.5
                )
        }
    }
}

// Each mood uses its transparent source artboard directly. Talking uses the dedicated
// head-only artboard so it fills the mascot stage without exposing the master canvas.
// Animation names match the Rive file exactly, including its spelling.
enum KoalaCharacterMood: String, CaseIterable, Sendable {
    case talking
    case idle
    case sleepy
    case tired
    case victory
    case plusReveal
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
        case .victory, .plusReveal: "Celebration_Victory"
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
        case .victory, .plusReveal: "Celebration/Victory"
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
        case .plusReveal: "Koala celebrating with lightning in its eyes"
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
        case .idle, .proud, .victory, .plusReveal:
            CGSize(width: 0.037, height: 0)
        case .wakeUp:
            CGSize(width: 0.045, height: 0.028)
        case .sleeping:
            CGSize(width: 0.008, height: 0)
        case .sleepy, .tired, .crying:
            CGSize(width: 0.037, height: 0)
        }
    }
}

enum KoalaRivePlayback: Equatable, Sendable {
    case loop
    case oneShot
}

@MainActor
final class KoalaRiveDriver: ObservableObject {
    static let assetName = "project_koala"

    let viewModel: RiveViewModel?

    init(mood: KoalaCharacterMood) {
        do {
            let model = try RiveModel(
                fileName: Self.assetName,
                extension: ".riv",
                in: .main,
                loadCdn: false
            )
            viewModel = RiveViewModel(
                model,
                animationName: mood.animationName,
                fit: .contain,
                alignment: .center,
                // The model is constructed before presentation and begins rendering
                // as soon as its UIKit surface is attached. This avoids a blank first
                // frame on covers such as active sleep tracking.
                autoPlay: true,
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
    let playback: KoalaRivePlayback
    let onPlaybackCompleted: (@MainActor () -> Void)?

    @StateObject private var driver: KoalaRiveDriver

    init(
        mood: KoalaCharacterMood,
        playback: KoalaRivePlayback = .loop,
        driver: KoalaRiveDriver? = nil,
        onPlaybackCompleted: (@MainActor () -> Void)? = nil
    ) {
        self.mood = mood
        self.playback = playback
        self.onPlaybackCompleted = onPlaybackCompleted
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
                        playback: playback,
                        onPlaybackCompleted: onPlaybackCompleted,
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

/// A crop-safe viewport for the vector mascot. Scaling and clipping live in one
/// component so screens cannot independently shear off the character's head.
struct KoalaRiveViewport: View {
    let mood: KoalaCharacterMood
    var contentScale: CGFloat = 1
    var verticalOffset: CGFloat = 0
    var playback: KoalaRivePlayback = .loop
    var driver: KoalaRiveDriver?
    var onPlaybackCompleted: (@MainActor () -> Void)?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                KoalaRiveCharacter(
                    mood: mood,
                    playback: playback,
                    driver: driver,
                    onPlaybackCompleted: onPlaybackCompleted
                )
                .frame(width: geometry.size.width, height: geometry.size.height)

                if mood == .plusReveal {
                    KoalaPlusRevealEffects()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .scaleEffect(contentScale)
                .offset(y: geometry.size.height * verticalOffset)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Keeps the paywall-only eye treatment independent from the shared Rive file.
/// The coordinates are authored against Celebration_Victory's 842x595 artboard,
/// then pass through the same contain, optical-center, scale, and crop geometry as Kobi.
private struct KoalaPlusRevealEffects: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isRevealed = false
    @State private var isPulsing = false

    private let artboardSize = CGSize(width: 842, height: 595)
    private let leftEye = CGPoint(x: 340, y: 285)
    private let rightEye = CGPoint(x: 441, y: 285)
    private let sparkLocations = [
        CGPoint(x: 262, y: 226),
        CGPoint(x: 542, y: 218),
        CGPoint(x: 276, y: 382),
        CGPoint(x: 558, y: 365),
    ]

    var body: some View {
        GeometryReader { geometry in
            let sourceScale = min(
                geometry.size.width / artboardSize.width,
                geometry.size.height / artboardSize.height
            )
            let renderedSize = CGSize(
                width: artboardSize.width * sourceScale,
                height: artboardSize.height * sourceScale
            )
            let origin = CGPoint(
                x: (geometry.size.width - renderedSize.width) / 2
                    + geometry.size.width * KoalaCharacterMood.plusReveal.visualCenterCorrection.width,
                y: (geometry.size.height - renderedSize.height) / 2
                    + geometry.size.height * KoalaCharacterMood.plusReveal.visualCenterCorrection.height
            )
            let eyeLocations = [leftEye, rightEye]

            ZStack {
                ForEach(eyeLocations.indices, id: \.self) { index in
                    let sourcePoint = eyeLocations[index]
                    let point = CGPoint(
                        x: origin.x + sourcePoint.x * sourceScale,
                        y: origin.y + sourcePoint.y * sourceScale
                    )

                    ZStack {
                        Ellipse()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color(hex: 0xFFD45C).opacity(0.70),
                                        Color(hex: 0xFFB82E).opacity(0.24),
                                        .clear,
                                    ],
                                    center: .center,
                                    startRadius: 0,
                                    endRadius: max(1, 28 * sourceScale)
                                )
                            )
                            .frame(width: 58 * sourceScale, height: 54 * sourceScale)
                            .blur(radius: max(1, 5 * sourceScale))

                        KoalaLightningBoltShape()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0xFFF08A), Color(hex: 0xFFB612)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 27 * sourceScale, height: 47 * sourceScale)
                            .shadow(
                                color: Color(hex: 0xFFB612).opacity(0.92),
                                radius: max(1, 7 * sourceScale)
                            )
                            .rotationEffect(.degrees(index == 0 ? -7 : 7))
                    }
                    .position(point)
                    .scaleEffect(isRevealed ? (isPulsing ? 1.06 : 0.98) : 0.15)
                    .opacity(isRevealed ? 1 : 0)
                }

                ForEach(sparkLocations.indices, id: \.self) { index in
                    let sourcePoint = sparkLocations[index]
                    KoalaRevealSparkShape()
                        .fill(index.isMultiple(of: 2) ? Color(hex: 0xFFF08A) : .white)
                        .frame(width: 10 * sourceScale, height: 10 * sourceScale)
                        .position(
                            x: origin.x + sourcePoint.x * sourceScale,
                            y: origin.y + sourcePoint.y * sourceScale
                        )
                        .scaleEffect(isRevealed ? (isPulsing ? 1.12 : 0.82) : 0.1)
                        .opacity(isRevealed ? 0.92 : 0)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear(perform: beginReveal)
        .onChange(of: reduceMotion) { _, _ in
            beginReveal()
        }
    }

    private func beginReveal() {
        if reduceMotion {
            isRevealed = true
            isPulsing = false
            return
        }

        isRevealed = false
        isPulsing = false
        withAnimation(.spring(response: 0.34, dampingFraction: 0.58).delay(0.12)) {
            isRevealed = true
        }
        withAnimation(.easeInOut(duration: 0.46).repeatForever(autoreverses: true).delay(0.42)) {
            isPulsing = true
        }
    }
}

private struct KoalaLightningBoltShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.width * 0.57, y: 0))
        path.addLine(to: CGPoint(x: rect.width * 0.10, y: rect.height * 0.49))
        path.addLine(to: CGPoint(x: rect.width * 0.43, y: rect.height * 0.49))
        path.addLine(to: CGPoint(x: rect.width * 0.24, y: rect.height))
        path.addLine(to: CGPoint(x: rect.width * 0.92, y: rect.height * 0.40))
        path.addLine(to: CGPoint(x: rect.width * 0.57, y: rect.height * 0.40))
        path.closeSubpath()
        return path
    }
}

private struct KoalaRevealSparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

/// Plays an authored reaction exactly once, then swaps the same render surface
/// back to Kobi's continuously animated idle artboard.
struct KoalaRiveTransientViewport: View {
    let mood: KoalaCharacterMood
    var contentScale: CGFloat = 1
    var verticalOffset: CGFloat = 0

    @State private var activeMood: KoalaCharacterMood

    init(
        mood: KoalaCharacterMood,
        contentScale: CGFloat = 1,
        verticalOffset: CGFloat = 0
    ) {
        self.mood = mood
        self.contentScale = contentScale
        self.verticalOffset = verticalOffset
        _activeMood = State(initialValue: mood)
    }

    var body: some View {
        KoalaRiveViewport(
            mood: activeMood,
            contentScale: contentScale,
            verticalOffset: verticalOffset,
            playback: activeMood == .idle ? .loop : .oneShot,
            onPlaybackCompleted: {
                activeMood = .idle
            }
        )
        .onChange(of: mood) { _, newMood in
            activeMood = newMood
        }
    }
}

/// Keeps an already-loaded driver connected to a tiny render surface while its
/// destination cover is closed. The destination can then attach the same vector
/// model without showing an empty first frame.
struct KoalaRivePreloader: View {
    let mood: KoalaCharacterMood
    let driver: KoalaRiveDriver

    var body: some View {
        KoalaRiveCharacter(mood: mood, driver: driver)
            .frame(width: 64, height: 64)
            .opacity(0.001)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct TransparentRiveView: UIViewRepresentable {
    let viewModel: RiveViewModel
    let mood: KoalaCharacterMood
    let playback: KoalaRivePlayback
    let onPlaybackCompleted: (@MainActor () -> Void)?
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(
            viewModel: viewModel,
            onPlaybackCompleted: onPlaybackCompleted
        )
    }

    func makeUIView(context: Context) -> RiveView {
        let view = viewModel.createRiveView()
        view.playerDelegate = context.coordinator
        configureTransparency(of: view)
        view.offscreenBehavior = .playAndNoDraw
        view.drawOptimization = .drawOnChanged
        context.coordinator.play(
            mood,
            playback: playback,
            reduceMotion: reduceMotion
        )
        view.setNeedsDisplay()
        return view
    }

    func updateUIView(_ view: RiveView, context: Context) {
        configureTransparency(of: view)
        viewModel.update(view: view)
        view.playerDelegate = context.coordinator
        context.coordinator.onPlaybackCompleted = onPlaybackCompleted
        context.coordinator.play(
            mood,
            playback: playback,
            reduceMotion: reduceMotion
        )
    }

    static func dismantleUIView(_ view: RiveView, coordinator: Coordinator) {
        view.backgroundColor = .clear
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        coordinator.stop(view: view)
    }

    private func configureTransparency(of view: RiveView) {
        view.backgroundColor = .clear
        view.isOpaque = false
        view.layer.backgroundColor = UIColor.clear.cgColor
        view.layer.isOpaque = false
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    }

    @MainActor
    final class Coordinator: NSObject, RivePlayerDelegate {
        private let viewModel: RiveViewModel
        private var activeMood: KoalaCharacterMood?
        private var activePlayback: KoalaRivePlayback?
        private var activeReduceMotion: Bool?
        private var requestedMood: KoalaCharacterMood?
        private var requestedPlayback: KoalaRivePlayback?
        private var requestedReduceMotion: Bool?
        private var activationTask: Task<Void, Never>?
        private var deliveredOneShotCompletion = false
        var onPlaybackCompleted: (@MainActor () -> Void)?

        init(
            viewModel: RiveViewModel,
            onPlaybackCompleted: (@MainActor () -> Void)?
        ) {
            self.viewModel = viewModel
            self.onPlaybackCompleted = onPlaybackCompleted
        }

        func play(
            _ mood: KoalaCharacterMood,
            playback: KoalaRivePlayback,
            reduceMotion: Bool
        ) {
            let needsPlaybackRecovery =
                !reduceMotion
                && mood == activeMood
                && !viewModel.isPlaying
            guard mood != activeMood
                || playback != activePlayback
                || reduceMotion != activeReduceMotion
                || needsPlaybackRecovery
            else {
                return
            }
            guard mood != requestedMood
                || playback != requestedPlayback
                || reduceMotion != requestedReduceMotion
            else {
                return
            }

            let isInitialActivation = activeMood == nil
            requestedMood = mood
            requestedPlayback = playback
            requestedReduceMotion = reduceMotion
            activationTask?.cancel()

            // The driver constructs its view model with the initial artboard and
            // animation already selected. Start that first frame synchronously so
            // callers never need a static character while Rive catches up.
            if isInitialActivation {
                activeMood = mood
                activePlayback = playback
                activeReduceMotion = reduceMotion
                requestedMood = nil
                requestedPlayback = nil
                requestedReduceMotion = nil
                startPlayback(playback, reduceMotion: reduceMotion)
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
                    requestedMood = nil
                    requestedPlayback = nil
                    requestedReduceMotion = nil
                    recoverToIdle(reduceMotion: reduceMotion)
                    return
                }
                activeMood = mood
                activePlayback = playback
                activeReduceMotion = reduceMotion
                requestedMood = nil
                requestedPlayback = nil
                requestedReduceMotion = nil
                startPlayback(playback, reduceMotion: reduceMotion)
            }
        }

        private func startPlayback(
            _ playback: KoalaRivePlayback,
            reduceMotion: Bool
        ) {
            deliveredOneShotCompletion = false
            if reduceMotion {
                viewModel.pause()
                return
            }

            switch playback {
            case .loop:
                viewModel.play(loop: .loop)
            case .oneShot:
                viewModel.reset()
                viewModel.play(loop: .oneShot)
            }
        }

        private func recoverToIdle(reduceMotion: Bool) {
            do {
                try viewModel.configureModel(
                    artboardName: KoalaCharacterMood.idle.artboardName,
                    animationName: KoalaCharacterMood.idle.animationName
                )
                activeMood = .idle
                activePlayback = .loop
                activeReduceMotion = reduceMotion
                startPlayback(.loop, reduceMotion: reduceMotion)
            } catch {
                activeMood = nil
                activePlayback = nil
                activeReduceMotion = nil
            }
        }

        nonisolated func player(playedWithModel riveModel: RiveModel?) { }

        nonisolated func player(pausedWithModel riveModel: RiveModel?) {
            Task { @MainActor [weak self] in
                self?.handlePlaybackPause()
            }
        }

        private func handlePlaybackPause() {
            guard activePlayback == .oneShot,
                  activeReduceMotion == false,
                  !deliveredOneShotCompletion else {
                return
            }
            deliveredOneShotCompletion = true

            Task { @MainActor [weak self] in
                await Task.yield()
                guard let self else { return }
                if let onPlaybackCompleted {
                    onPlaybackCompleted()
                } else {
                    recoverToIdle(reduceMotion: false)
                }
            }
        }

        nonisolated func player(loopedWithModel riveModel: RiveModel?, type: Int) { }
        nonisolated func player(stoppedWithModel riveModel: RiveModel?) { }
        nonisolated func player(didAdvanceby seconds: Double, riveModel: RiveModel?) { }

        func stop(view: RiveView) {
            activationTask?.cancel()
            activationTask = nil
            requestedMood = nil
            requestedPlayback = nil
            requestedReduceMotion = nil
            activeMood = nil
            activePlayback = nil
            activeReduceMotion = nil

            // A preloaded driver can be reattached to its destination before SwiftUI
            // dismantles the old surface. Never deregister the newer live surface.
            guard viewModel.riveView === view else { return }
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
        size < 130 ? 1.92 : 1.55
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

            KoalaRiveViewport(
                mood: mood,
                contentScale: characterScale,
                verticalOffset: 0.045
            )
            .frame(width: size * 1.34, height: size * 0.96)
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
    let secondaryAccent: Color

    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [KoalaTheme.cardSurface, secondaryAccent.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: accent.opacity(0.18), radius: 24, y: 13)

            Circle()
                .stroke(KoalaTheme.cardTrack, lineWidth: 11)

            Circle()
                .trim(from: 0, to: CGFloat(max(0.025, progress)))
                .stroke(
                    AngularGradient(
                        colors: [
                            secondaryAccent.opacity(0.48),
                            accent,
                            secondaryAccent,
                            accent,
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(
                    reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.78),
                    value: progress
                )

            KoalaRiveViewport(
                mood: hasCompleted ? .victory : .idle,
                contentScale: 1.62,
                verticalOffset: 0.035
            )
            .id(hasCompleted)
            .frame(width: 150, height: 132)
            .shadow(color: secondaryAccent.opacity(0.26), radius: 14, y: 8)
            .accessibilityHidden(true)
        }
        .frame(width: 168, height: 168)
        .overlay(alignment: .bottom) {
            Text("\(Int((progress * 100).rounded()))%")
                .font(KoalaTypography.style(.caption, weight: .black))
                .monospacedDigit()
                .contentTransition(.numericText(value: progress))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Color(hex: 0x191A20), in: Capsule())
                .offset(y: 12)
        }
        .padding(.bottom, 12)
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

    private var hasCompleted: Bool {
        progress >= 0.999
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
        ("Days 1–7", "Reset the loop", "Set your sleep window.", "arrow.counterclockwise", KoalaTheme.teal),
        ("Days 8–14", "Stabilize your rhythm", "Adjust from your patterns.", "waveform.path.ecg", KoalaTheme.sky),
        ("Days 15–21", "Lock it in", "Repeat what works.", "checkmark.seal.fill", KoalaTheme.goodGreen)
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

            if isSigned {
                HStack {
                    Label("Promise signed", systemImage: "checkmark.seal.fill")
                        .font(KoalaTypography.style(.subheadline, weight: .bold))
                        .foregroundStyle(KoalaTheme.goodGreen)

                    Spacer()

                    Button("Clear") {
                        strokes = []
                        activePoints = []
                        isSigned = false
                        Haptics.impact(.light)
                    }
                    .font(KoalaTypography.style(.subheadline, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                }
                .padding(.horizontal, 4)
            }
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
            }

            OnboardingPlanPhaseRow(
                dayRange: "1–7",
                title: "Reset the loop",
                detail: firstHabit,
                symbol: "moon.stars.fill",
                tint: OnboardingTheme.brand
            )
            OnboardingPlanPhaseRow(
                dayRange: "8–14",
                title: "Stabilize your rhythm",
                detail: nil,
                symbol: "waveform.path.ecg",
                tint: OnboardingTheme.brand
            )
            OnboardingPlanPhaseRow(
                dayRange: "15–21",
                title: "Lock it in",
                detail: nil,
                symbol: "checkmark.seal.fill",
                tint: OnboardingTheme.success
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
    let detail: String?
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
                if let detail {
                    Text(detail)
                        .font(KoalaTypography.style(.caption, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
    }
}

private struct OnboardingMorningPlanDay: Identifiable {
    let id: Int
    let symbol: String
    let spokenName: String
    let isSelected: Bool
}

private struct OnboardingSleepingPlanHero: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(KoalaTheme.iris.opacity(0.09))
                .frame(width: 188, height: 188)
                .blur(radius: 24)

            Image(systemName: "moon.fill")
                .font(KoalaTypography.system(size: 17, weight: .bold))
                .foregroundStyle(KoalaTheme.lavender)
                .offset(x: -91, y: -37)

            Image(systemName: "sparkle")
                .font(KoalaTypography.system(size: 8, weight: .bold))
                .foregroundStyle(KoalaTheme.iris.opacity(0.68))
                .offset(x: 92, y: -20)

            Circle()
                .fill(KoalaTheme.iris.opacity(0.74))
                .frame(width: 4, height: 4)
                .offset(x: -105, y: 17)

            Ellipse()
                .fill(Color.black.opacity(0.12))
                .frame(width: 118, height: 13)
                .blur(radius: 5)
                .offset(y: 49)

            KoalaRiveViewport(
                mood: .sleeping,
                contentScale: 1.48,
                verticalOffset: 0.045
            )
            .frame(width: 220, height: 132)
            .shadow(color: Color.black.opacity(0.10), radius: 16, y: 8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 110)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kobi sleeping peacefully")
        .accessibilityIdentifier("onboarding.morning-plan.sleeping-kobi")
    }
}

private struct OnboardingMorningPlanFacts: View {
    let sleepWindow: String
    let wakeTime: String
    let wakeQuest: String
    let alarmSound: String

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            OnboardingMorningPlanFactChip(
                symbol: "timer",
                value: "\(sleepWindow) sleep"
            )
            OnboardingMorningPlanFactChip(
                symbol: "sunrise.fill",
                value: wakeTime
            )
            OnboardingMorningPlanFactChip(
                symbol: "bell.badge.fill",
                value: wakeQuest
            )
            OnboardingMorningPlanFactChip(
                symbol: "waveform",
                value: alarmSound
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Sleep window \(sleepWindow). Wake-up \(wakeTime). Morning Quest \(wakeQuest). Alarm sound \(alarmSound)."
        )
    }
}

private struct OnboardingMorningPlanFactChip: View {
    let symbol: String
    let value: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(OnboardingTheme.brand)

            Text(value)
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 42)
        .background(Color.white.opacity(0.72), in: Capsule())
        .overlay {
            Capsule()
                .stroke(Color.white.opacity(0.94), lineWidth: 1)
            }
    }
}

private struct OnboardingWeeklyRhythmCard: View {
    let selectedDayCount: Int
    let days: [OnboardingMorningPlanDay]

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Text("Rise and repeat.")
                    .font(KoalaTypography.style(.title2, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)

                Text(repeatDetail)
                    .font(KoalaTypography.system(size: 14, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.86)
            }

            HStack(spacing: 6) {
                ForEach(days) { day in
                    Text(day.symbol)
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(day.isSelected ? KoalaTheme.ink : KoalaTheme.inkMuted)
                        .frame(width: 18, height: 18)
                        .background(
                            day.isSelected ? OnboardingTheme.brand.opacity(0.10) : KoalaTheme.cardTrack,
                            in: Circle()
                        )
                        .overlay {
                            Circle()
                                .stroke(
                                    day.isSelected
                                        ? KoalaTheme.iris
                                        : KoalaTheme.inkMuted.opacity(0.20),
                                    lineWidth: day.isSelected ? 2 : 1
                                )
                        }
                        .accessibilityLabel(day.spokenName)
                        .accessibilityValue(day.isSelected ? "Alarm on" : "Alarm off")
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(16)
        .background(OnboardingTheme.surface, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .stroke(Color.white.opacity(0.90), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 16, y: 9)
        .accessibilityIdentifier("onboarding.morning-plan.rhythm")
    }

    private var repeatDetail: String {
        if selectedDayCount == 1 {
            return "One wake-up each week. Build the streak."
        }
        return "\(selectedDayCount) wake-ups each week. Build the streak."
    }
}

private struct OnboardingMorningTimelineCard: View {
    let wakeTime: String
    let wakeQuest: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HERE’S TOMORROW")
                .font(KoalaTypography.style(.caption, weight: .black))
                .tracking(1.05)
                .foregroundStyle(OnboardingTheme.brand)

            VStack(spacing: 0) {
                OnboardingMorningTimelineRow(
                    symbol: "bell.fill",
                    tint: OnboardingTheme.brand,
                    title: "\(wakeTime) — Alarm rings",
                    isLast: false
                )
                OnboardingMorningTimelineRow(
                    symbol: "figure.run",
                    tint: KoalaTheme.ink,
                    title: "Complete \(wakeQuest)",
                    isLast: false
                )
                OnboardingMorningTimelineRow(
                    symbol: "checkmark",
                    tint: OnboardingTheme.success,
                    title: "You’re up. Day started.",
                    isLast: true
                )
            }
        }
        .padding(16)
        .background(OnboardingTheme.surface, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .stroke(Color.white.opacity(0.90), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.08), radius: 16, y: 9)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onboarding.morning-plan.timeline")
    }
}

private struct OnboardingMorningTimelineRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack(alignment: .top) {
                if !isLast {
                    Rectangle()
                        .fill(KoalaTheme.cardTrack)
                        .frame(width: 2, height: 35)
                        .offset(y: 31)
                }

                Image(systemName: symbol)
                    .font(KoalaTypography.style(.subheadline, weight: .black))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.12), in: Circle())
            }
            .frame(width: 36)

            Text(title)
                .font(KoalaTypography.style(.headline, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 7)

            Spacer(minLength: 0)
        }
        .padding(.bottom, isLast ? 0 : 9)
    }
}

private struct OnboardingAmbientBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let palette: OnboardingPalette
    let sceneID: Int

    @State private var isDrifting = false

    var body: some View {
        ZStack {
            OnboardingTheme.canvas

            Circle()
                .fill(palette.accent.opacity(0.10))
                .frame(width: 320, height: 320)
                .blur(radius: 28)
                .offset(
                    x: reduceMotion ? 110 : (isDrifting ? 170 : 110),
                    y: reduceMotion ? -270 : (isDrifting ? -320 : -270)
                )

            Circle()
                .fill(palette.secondaryAccent.opacity(0.08))
                .frame(width: 260, height: 260)
                .blur(radius: 34)
                .offset(
                    x: reduceMotion ? -110 : (isDrifting ? -165 : -110),
                    y: reduceMotion ? 310 : (isDrifting ? 370 : 310)
                )

            ForEach(0..<7, id: \.self) { index in
                Image(systemName: index.isMultiple(of: 2) ? "sparkle" : "circle.fill")
                    .font(KoalaTypography.system(size: index.isMultiple(of: 2) ? 10 : 4, weight: .bold))
                    .foregroundStyle(
                        index.isMultiple(of: 3)
                            ? palette.accent.opacity(0.18)
                            : palette.secondaryAccent.opacity(0.13)
                    )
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

private struct OnboardingPromiseRow: View {
    let symbol: String
    let title: String
    let detail: String?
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
                if let detail {
                    Text(detail)
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }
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
                    Text(
                        isMatched
                            ? "Morning Quest complete. Your alarm can stop."
                            : "Point the camera at the object to prove you’re up."
                    )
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

private struct OnboardingAnswerAnalysisChecklist: View {
    let progress: Double
    let accent: Color
    let secondaryAccent: Color

    var body: some View {
        VStack(spacing: 12) {
            OnboardingAnswerAnalysisRow(
                title: "Profile",
                symbol: "person.crop.circle.fill",
                progress: segmentProgress(from: 0.04, to: 0.34),
                identifier: "onboarding.answer-analysis.profile",
                accent: accent,
                secondaryAccent: secondaryAccent
            )
            OnboardingAnswerAnalysisRow(
                title: "Goals",
                symbol: "scope",
                progress: segmentProgress(from: 0.20, to: 0.68),
                identifier: "onboarding.answer-analysis.goals",
                accent: accent,
                secondaryAccent: secondaryAccent
            )
            OnboardingAnswerAnalysisRow(
                title: "Morning plan",
                symbol: "sunrise.fill",
                progress: segmentProgress(from: 0.52, to: 1),
                identifier: "onboarding.answer-analysis.plan",
                accent: accent,
                secondaryAccent: secondaryAccent
            )
        }
    }

    private func segmentProgress(from start: Double, to end: Double) -> Double {
        guard end > start else { return progress >= end ? 1 : 0 }
        return min(max((progress - start) / (end - start), 0), 1)
    }
}

private struct OnboardingAnswerAnalysisRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let symbol: String
    let progress: Double
    let identifier: String
    let accent: Color
    let secondaryAccent: Color

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(KoalaTypography.style(.subheadline, weight: .black))
                    .foregroundStyle(accent)
                    .frame(width: 32, height: 32)
                    .background(secondaryAccent.opacity(0.15), in: Circle())

                Text(title)
                    .font(KoalaTypography.style(.subheadline, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)

                Spacer()

                Text("\(percentage)%")
                    .font(KoalaTypography.style(.subheadline, weight: .black))
                    .monospacedDigit()
                    .foregroundStyle(progress >= 1 ? accent : KoalaTheme.inkSub)
                    .contentTransition(.numericText(value: progress))
            }

            GeometryReader { proxy in
                Capsule()
                    .fill(KoalaTheme.cardTrack)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [accent, secondaryAccent],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: proxy.size.width * CGFloat(progress))
                    }
                    .clipShape(Capsule())
            }
            .frame(height: 9)
            .animation(
                reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.84),
                value: progress
            )
        }
        .padding(14)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .shadow(color: Color.black.opacity(0.055), radius: 13, y: 7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(percentage) percent")
        .accessibilityIdentifier(identifier)
    }

    private var percentage: Int {
        Int((progress * 100).rounded())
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

enum SleepScheduleDialAppearance {
    case night
    case light
}

struct OnboardingTimeScroller: View {
    @Environment(\.calendar) private var calendar

    @Binding var selection: Date
    let accessibilityLabel: String

    private var hour: Int {
        calendar.component(.hour, from: selection)
    }

    private var minute: Int {
        calendar.component(.minute, from: selection)
    }

    var body: some View {
        HStack(spacing: 2) {
            Picker("Hour", selection: hourBinding) {
                ForEach(0..<24, id: \.self) { value in
                    Text(String(format: "%02d", value))
                        .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded))
                        .tag(value)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(width: 108)
            .clipped()
            .accessibilityLabel("Hour")

            Text(":")
                .font(KoalaTypography.system(size: 34, weight: .black, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .accessibilityHidden(true)

            Picker("Minute", selection: minuteBinding) {
                ForEach(0..<60, id: \.self) { value in
                    Text(String(format: "%02d", value))
                        .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded))
                        .tag(value)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(width: 108)
            .clipped()
            .accessibilityLabel("Minute")
        }
        .frame(maxWidth: .infinity)
        .frame(height: 230)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(selection.koalaTimeLabel())
        .accessibilityIdentifier("onboarding.usual-wake-time-scroller")
    }

    private var hourBinding: Binding<Int> {
        Binding(
            get: { hour },
            set: { setTime(hour: $0, minute: minute) }
        )
    }

    private var minuteBinding: Binding<Int> {
        Binding(
            get: { minute },
            set: { setTime(hour: hour, minute: $0) }
        )
    }

    private func setTime(hour: Int, minute: Int) {
        selection = calendar.date(
            bySettingHour: hour,
            minute: minute,
            second: 0,
            of: selection
        ) ?? selection
    }
}

struct SleepScheduleDial: View {
    @Binding var bedtime: Date
    @Binding var wakeTime: Date
    let sleepGoalText: String
    var wakeTimeIsEditable = true
    var appearance: SleepScheduleDialAppearance = .night

    private let ringWidth: CGFloat = 34
    private let centerYOffset: CGFloat = 18
    private let radiusMultiplier: CGFloat = 0.32
    private let snapMinutes = 15
    @State private var lastHapticMinute: Int?
    @State private var windowDragOrigin: SleepScheduleWindowDragOrigin?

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
            let scheduleArc = SleepScheduleArc(
                startMinutes: bedtimeMinutes,
                endMinutes: wakeMinutes,
                centerYOffset: centerYOffset,
                radiusMultiplier: radiusMultiplier
            )

            ZStack {
                SleepScheduleTrack(centerYOffset: centerYOffset, radiusMultiplier: radiusMultiplier)
                    .stroke(
                        appearance == .night
                            ? Color.white.opacity(0.15)
                            : KoalaTheme.ink.opacity(0.08),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                    )

                scheduleArc
                    .stroke(
                        LinearGradient(
                            colors: arcColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                    )
                    .shadow(
                        color: appearance == .night
                            ? KoalaTheme.teal.opacity(0.18)
                            : KoalaTheme.iris.opacity(0.14),
                        radius: 10
                    )
                    .contentShape(
                        scheduleArc.stroke(
                            style: StrokeStyle(lineWidth: ringWidth + 22, lineCap: .round)
                        )
                    )
                    .highPriorityGesture(windowDrag(center: center))
                    .accessibilityLabel("Sleep window")
                    .accessibilityValue("\(timeText(bedtime)) to \(timeText(wakeTime))")
                    .accessibilityHint("Drag to move bedtime and wake-up time together")
                    .accessibilityIdentifier("sleep-schedule.window")

                ForEach(Self.clockLabels) { label in
                    Text(label.title)
                        .font(KoalaTypography.system(size: label.isPrimary ? 15 : 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            label.isPrimary
                                ? primaryClockLabelColor
                                : secondaryClockLabelColor
                        )
                        .position(point(for: label.minutes, center: center, radius: radius * 0.62))
                }

                VStack(spacing: 3) {
                    Text(sleepGoalText)
                        .font(KoalaTypography.style(.title3, weight: .heavy))
                        .foregroundStyle(primaryClockLabelColor)
                    Text("Total Sleep")
                        .font(KoalaTypography.style(.subheadline, weight: .semibold))
                        .foregroundStyle(secondaryClockLabelColor)
                }
                .position(x: center.x, y: 28)

                dialHandle(
                    symbol: "moon.fill",
                    minutes: bedtimeMinutes,
                    center: center,
                    radius: radius,
                    tint: appearance == .night ? KoalaTheme.lavender : OnboardingTheme.brand
                )
                .highPriorityGesture(handleDrag(center: center, handle: .bedtime))
                .accessibilityLabel("Bedtime")
                .accessibilityValue(timeText(bedtime))
                .accessibilityHint("Drag to change bedtime")
                .accessibilityIdentifier("sleep-schedule.bedtime-handle")
                .accessibilityAdjustableAction { direction in
                    adjust(handle: .bedtime, direction: direction)
                }

                if wakeTimeIsEditable {
                    dialHandle(
                    symbol: "sunrise.fill",
                    minutes: wakeMinutes,
                    center: center,
                    radius: radius,
                    tint: appearance == .night ? KoalaTheme.amber : OnboardingTheme.attention
                    )
                    .highPriorityGesture(handleDrag(center: center, handle: .wakeTime))
                    .accessibilityLabel("Wake up")
                    .accessibilityValue(timeText(wakeTime))
                    .accessibilityHint("Drag to change wake-up time")
                    .accessibilityIdentifier("sleep-schedule.wake-handle")
                    .accessibilityAdjustableAction { direction in
                        adjust(handle: .wakeTime, direction: direction)
                    }
                } else {
                    dialHandle(
                    symbol: "sunrise.fill",
                    minutes: wakeMinutes,
                    center: center,
                    radius: radius,
                    tint: appearance == .night ? KoalaTheme.amber : OnboardingTheme.attention
                    )
                    .accessibilityLabel("Wake-up target")
                    .accessibilityValue(timeText(wakeTime))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .coordinateSpace(name: "sleepDial")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            wakeTimeIsEditable
                ? "Sleep schedule. Drag either handle to change one time, or drag the sleep window to move both. \(sleepGoalText) total sleep."
                : "Sleep schedule. Drag the moon for bedtime. Wake-up target is fixed at \(timeText(wakeTime)). \(sleepGoalText) total sleep."
        )
    }

    private var arcColors: [Color] {
        switch appearance {
        case .night:
            [.white, Color(hex: 0xe9ebff), KoalaTheme.teal.opacity(0.90)]
        case .light:
            [
                OnboardingTheme.brand,
                OnboardingTheme.brand.opacity(0.78),
                OnboardingTheme.brand.opacity(0.56)
            ]
        }
    }

    private var primaryClockLabelColor: Color {
        appearance == .night ? .white.opacity(0.86) : KoalaTheme.ink
    }

    private var secondaryClockLabelColor: Color {
        appearance == .night ? .white.opacity(0.68) : KoalaTheme.inkSub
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
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(tint)
        }
        .frame(width: 50, height: 50)
        .padding(8)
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

    private func handleDrag(center: CGPoint, handle: SleepScheduleDialHandle) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("sleepDial"))
            .onChanged { value in
                let minutes = snappedMinutes(for: value.location, center: center)
                if lastHapticMinute != minutes {
                    Haptics.impact(.light)
                    lastHapticMinute = minutes
                }
                set(handle: handle, to: minutes)
            }
            .onEnded { _ in
                lastHapticMinute = nil
            }
    }

    private func windowDrag(center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("sleepDial"))
            .onChanged { value in
                let touchMinutes = snappedMinutes(for: value.location, center: center)
                let origin: SleepScheduleWindowDragOrigin

                if let existingOrigin = windowDragOrigin {
                    origin = existingOrigin
                } else {
                    let newOrigin = SleepScheduleWindowDragOrigin(
                        touchMinutes: touchMinutes,
                        bedtimeMinutes: bedtimeMinutes,
                        wakeMinutes: wakeMinutes,
                        bedtimeDate: bedtime,
                        wakeDate: wakeTime
                    )
                    windowDragOrigin = newOrigin
                    origin = newOrigin
                }

                let delta = SleepScheduleDialMath.shortestDelta(
                    from: origin.touchMinutes,
                    to: touchMinutes
                )
                guard delta != 0 else { return }

                let shifted = SleepScheduleDialMath.shiftedWindow(
                    bedtime: origin.bedtimeMinutes,
                    wakeTime: origin.wakeMinutes,
                    by: delta
                )
                guard lastHapticMinute != shifted.bedtime else { return }

                Haptics.impact(.light)
                lastHapticMinute = shifted.bedtime
                bedtime = Self.date(
                    withMinutesSinceMidnight: shifted.bedtime,
                    basedOn: origin.bedtimeDate
                )
                wakeTime = Self.date(
                    withMinutesSinceMidnight: shifted.wakeTime,
                    basedOn: origin.wakeDate
                )
            }
            .onEnded { _ in
                windowDragOrigin = nil
                lastHapticMinute = nil
            }
    }

    private func set(handle: SleepScheduleDialHandle, to minutes: Int) {
        switch handle {
        case .bedtime:
            bedtime = Self.date(withMinutesSinceMidnight: minutes, basedOn: bedtime)
        case .wakeTime:
            guard wakeTimeIsEditable else { return }
            wakeTime = Self.date(withMinutesSinceMidnight: minutes, basedOn: wakeTime)
        }
    }

    private func adjust(handle: SleepScheduleDialHandle, direction: AccessibilityAdjustmentDirection) {
        let delta: Int
        switch direction {
        case .increment:
            delta = snapMinutes
        case .decrement:
            delta = -snapMinutes
        @unknown default:
            return
        }

        let currentMinutes = handle == .bedtime ? bedtimeMinutes : wakeMinutes
        set(
            handle: handle,
            to: SleepScheduleDialMath.normalizedMinutes(currentMinutes + delta)
        )
        Haptics.impact(.light)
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
        date.koalaTimeLabel()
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
        SleepDialClockLabel(minutes: 0, title: "00", isPrimary: true),
        SleepDialClockLabel(minutes: 120, title: "02", isPrimary: false),
        SleepDialClockLabel(minutes: 240, title: "04", isPrimary: false),
        SleepDialClockLabel(minutes: 360, title: "06", isPrimary: true),
        SleepDialClockLabel(minutes: 480, title: "08", isPrimary: false),
        SleepDialClockLabel(minutes: 600, title: "10", isPrimary: false),
        SleepDialClockLabel(minutes: 720, title: "12", isPrimary: true),
        SleepDialClockLabel(minutes: 840, title: "14", isPrimary: false),
        SleepDialClockLabel(minutes: 960, title: "16", isPrimary: false),
        SleepDialClockLabel(minutes: 1_080, title: "18", isPrimary: true),
        SleepDialClockLabel(minutes: 1_200, title: "20", isPrimary: false),
        SleepDialClockLabel(minutes: 1_320, title: "22", isPrimary: false)
    ]
}

private enum SleepScheduleDialHandle {
    case bedtime
    case wakeTime
}

private struct SleepScheduleWindowDragOrigin {
    let touchMinutes: Int
    let bedtimeMinutes: Int
    let wakeMinutes: Int
    let bedtimeDate: Date
    let wakeDate: Date
}

enum SleepScheduleDialMath {
    static let minutesPerDay = 24 * 60

    static func normalizedMinutes(_ minutes: Int) -> Int {
        ((minutes % minutesPerDay) + minutesPerDay) % minutesPerDay
    }

    static func shortestDelta(from startMinutes: Int, to endMinutes: Int) -> Int {
        let clockwiseDelta = normalizedMinutes(endMinutes - startMinutes)
        return clockwiseDelta > minutesPerDay / 2
            ? clockwiseDelta - minutesPerDay
            : clockwiseDelta
    }

    static func shiftedWindow(
        bedtime: Int,
        wakeTime: Int,
        by delta: Int
    ) -> (bedtime: Int, wakeTime: Int) {
        (
            normalizedMinutes(bedtime + delta),
            normalizedMinutes(wakeTime + delta)
        )
    }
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
    static let partnerPreludeDisplay = KoalaTypography.replacingCustom(
        KoalaTypography.bodyFamilyName,
        size: 38,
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

private struct OnboardingPartnerPreludeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 44)

            ZStack {
                PartnerPreludeKoalaPawPrint(tint: OnboardingTheme.guide)
                    .rotationEffect(.degrees(-24))
                    .offset(x: -104, y: -92)
                    .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.72)
                    .opacity(hasAppeared || reduceMotion ? 1 : 0)

                Text("Lets meet your\nvirtual pet")
                    .font(OnboardingTypography.partnerPreludeDisplay)
                    .tracking(-0.65)
                    .foregroundStyle(KoalaTheme.ink)
                    .multilineTextAlignment(.center)
                    .lineSpacing(-2)
                    .minimumScaleFactor(0.78)
                    .accessibilityAddTraits(.isHeader)

                PartnerPreludeKoalaPawPrint(tint: OnboardingTheme.brand)
                    .rotationEffect(.degrees(28))
                    .offset(x: 106, y: 96)
                    .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.72)
                    .opacity(hasAppeared || reduceMotion ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 318)

            Spacer(minLength: 34)

            HStack(spacing: 12) {
                Text("5x")
                    .font(KoalaTypography.style(.title3, weight: .heavy))
                    .foregroundStyle(KoalaTheme.ink)

                Text("Gamification makes habits\nstick for up 5x longer")
                    .font(OnboardingTypography.supporting)
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(
                Color.white.opacity(0.68),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.84), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.05), radius: 14, y: 8)
            .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.94)
            .opacity(hasAppeared || reduceMotion ? 1 : 0)
        }
        .frame(maxWidth: .infinity, minHeight: 530)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Lets meet your virtual pet. 5x. Gamification makes habits stick for up 5x longer."
        )
        .accessibilityIdentifier("onboarding.partner-prelude")
        .onAppear {
            guard !reduceMotion else {
                hasAppeared = true
                return
            }
            withAnimation(.spring(response: 0.62, dampingFraction: 0.78)) {
                hasAppeared = true
            }
        }
    }
}

private struct PartnerPreludeKoalaPawPrint: View {
    let tint: Color

    var body: some View {
        Image(systemName: "pawprint.fill")
           .font(KoalaTypography.system(size: 68, weight: .bold))
           .symbolRenderingMode(.monochrome)
           .foregroundStyle(tint.opacity(0.16))
            .frame(width: 92, height: 88)
            .accessibilityHidden(true)
    }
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

        static let talkingHeadArtboardScale: CGFloat = 2.25
    }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            KoalaRiveViewport(
                mood: .talking,
                contentScale: Metrics.talkingHeadArtboardScale,
                verticalOffset: 0.055
            )
                .frame(
                    width: Metrics.mascotViewportSize,
                    height: Metrics.mascotViewportSize
                )
                .accessibilityHidden(true)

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
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(KoalaTypography.style(.headline, weight: .bold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(isSelected ? Color.white : OnboardingTheme.brand)
                .frame(width: 44, height: 44)
                .background(
                    isSelected ? OnboardingTheme.brand : OnboardingTheme.brand.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )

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
            isSelected ? OnboardingTheme.brand.opacity(0.12) : Color.white.opacity(0.82),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    isSelected ? OnboardingTheme.brand.opacity(0.58) : Color.white.opacity(0.92),
                    lineWidth: isSelected ? 1.5 : 1
                )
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
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(isSelected ? OnboardingTheme.brand : KoalaTheme.inkMuted.opacity(0.70))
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

private struct OnboardingAlarmPermissionPreview: View {
    @Environment(\.colorScheme) private var colorScheme

    let status: WakeAlarmAuthorizationStatus
    let errorMessage: String?

    var body: some View {
        VStack(spacing: 14) {
            permissionPromptStage

            HStack(spacing: 8) {
                Color.clear
                    .frame(maxWidth: .infinity)

                Image(systemName: "arrow.up")
                    .font(KoalaTypography.system(size: 30, weight: .black))
                    .foregroundStyle(Color(uiColor: .systemBlue))
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 36)

            if let message = permissionStatusMessage {
                Text(message)
                    .font(OnboardingTypography.supporting)
                    .foregroundStyle(status == .denied ? Color.red : Color.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Alarm permission status")
                .accessibilityIdentifier("onboarding.alarm-permission.status")
                .accessibilityValue(status.rawValue)
        }
    }

    private var permissionPromptStage: some View {
        VStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("Allow “Koala Sleep” to schedule alarms and timers?")
                    .font(.system(.headline, design: .default, weight: .semibold))
                    .foregroundStyle(Color(uiColor: .label))

                Text("This will allow the app to schedule alarms and timers that can play sounds and appear on screen even if a Focus is active.")
                    .font(.system(.subheadline, design: .default))
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
                    .fixedSize(horizontal: false, vertical: true)

                Text("Koala Sleep uses alarms to wake you on time.")
                    .font(.system(.subheadline, design: .default))
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    permissionChoice("Don’t Allow", isPrimary: false)
                    permissionChoice("Allow", isPrimary: true)
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                Color(uiColor: .secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color(uiColor: .separator).opacity(0.45), lineWidth: 1)
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.34 : 0.13),
                radius: 18,
                y: 10
            )
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("onboarding.alarm-permission.prompt-preview")
            .accessibilityLabel("Allow “Koala Sleep” to schedule alarms and timers?")
            .accessibilityValue(
                "This will allow the app to schedule alarms and timers that can play sounds and appear on screen even if a Focus is active. Koala Sleep uses alarms to wake you on time."
            )
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(
            Color(uiColor: .systemBlue).opacity(colorScheme == .dark ? 0.10 : 0.06),
            in: RoundedRectangle(cornerRadius: 32, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .stroke(Color(uiColor: .systemBlue), lineWidth: 2)
        }
        .allowsHitTesting(false)
    }

    private func permissionChoice(_ title: String, isPrimary: Bool) -> some View {
        Text(title)
            .font(.system(.subheadline, design: .default, weight: .semibold))
            .foregroundStyle(isPrimary ? Color.white : Color(uiColor: .label))
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                isPrimary ? Color(uiColor: .systemBlue) : Color(uiColor: .tertiarySystemFill),
                in: Capsule()
            )
    }

    private var permissionStatusMessage: String? {
        if let errorMessage {
            return errorMessage
        }

        switch status {
        case .denied:
            return "Alarm access is off. Enable it in Settings."
        case .notDetermined, .authorized:
            return nil
        }
    }
}
