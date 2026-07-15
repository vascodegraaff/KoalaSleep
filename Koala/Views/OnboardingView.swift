import AVFoundation
import SwiftUI
import UserNotifications

struct OnboardingView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var paywalls: PaywallCoordinator

    let onFinish: () -> Void

    @State private var step: OnboardingStep = .meet
    @State private var koalaName = "Kobi"
    @State private var selectedGoal: SleepHelpGoal?
    @State private var selectedBlockers: Set<SleepBlocker> = []
    @State private var bedtime = Self.timeToday(hour: 23, minute: 30)
    @State private var wakeTime = Self.timeToday(hour: 7, minute: 30)
    @State private var selectedSoundID = KoalaSeedData.freeSoundscapeID
    @State private var microphonePermissionGranted = false
    @State private var notificationPermissionGranted = false
    @State private var isRequestingPermissions = false
    @State private var didSeedFromStore = false
    @State private var isWaitingForOnboardingPurchase = false
    @State private var didCompleteOnboarding = false

    var body: some View {
        ZStack {
            onboardingBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                progressHeader

                currentStepView
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                primaryButton
                    .padding(.horizontal, 22)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    .opacity(step == .buildingPlan ? 0 : 1)
                    .allowsHitTesting(step != .buildingPlan)
            }
        }
        .foregroundStyle(KoalaTheme.primaryText)
        .onAppear(perform: seedFromStore)
        .onChange(of: step) { oldStep, newStep in
            if oldStep == .sleepAid && newStep != .sleepAid {
                sleepSoundPlayer.stop()
            }
        }
        .onChange(of: subscriptions.hasKoalaPlus) { _, hasKoalaPlus in
            if hasKoalaPlus && isWaitingForOnboardingPurchase {
                completeOnboarding()
            }
        }
        .onDisappear {
            sleepSoundPlayer.stop()
        }
    }

    @ViewBuilder
    private var currentStepView: some View {
        switch step {
        case .meet:
            meetStep
        case .goal:
            goalStep
        case .schedule:
            scheduleStep
        case .blockers:
            blockersStep
        case .permissions:
            permissionsStep
        case .sleepAid:
            sleepAidStep
        case .buildingPlan:
            buildingPlanStep
        case .ready:
            readyStep
        }
    }

    private var meetStep: some View {
        OnboardingStepLayout(
            title: "Meet your koala",
            subtitle: "Your cozy sleep buddy will help you track sleep and build a better routine."
        ) {
            mascotImage(size: 220)

            VStack(alignment: .leading, spacing: 9) {
                Text("Koala's name")
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.primaryText)

                TextField("Koala's name", text: $koalaName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(KoalaTheme.ink)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .padding(16)
                    .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.black.opacity(0.06), lineWidth: 1)
                    }
                    .onChange(of: koalaName) { _, value in
                        if value.count > 20 {
                            koalaName = String(value.prefix(20))
                        }
                    }

                Text("You can rename them later.")
                    .font(.subheadline)
                    .foregroundStyle(KoalaTheme.secondaryText)
            }
        }
    }

    private var goalStep: some View {
        OnboardingStepLayout(
            title: "What do you want help with?",
            subtitle: "Koala will focus your first week around one goal."
        ) {
            VStack(spacing: 12) {
                ForEach(SleepHelpGoal.allCases) { goal in
                    Button {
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
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var blockersStep: some View {
        OnboardingStepLayout(
            title: "What gets in the way?",
            subtitle: "Pick anything that sounds familiar. Koala will suggest one wind-down step."
        ) {
            VStack(spacing: 12) {
                ForEach(SleepBlocker.allCases) { blocker in
                    Button {
                        toggleBlocker(blocker)
                    } label: {
                        OnboardingSelectionRow(
                            symbol: blockerSelectionSymbol(blocker),
                            title: blocker.label,
                            detail: nil,
                            tint: KoalaTheme.lavender,
                            isSelected: selectedBlockers.contains(blocker)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var buildingPlanStep: some View {
        OnboardingStepLayout(
            title: "Building tonight's plan",
            subtitle: "\(displayName) is lining up bedtime, sound, and your first wind-down step."
        ) {
            VStack(spacing: 28) {
                mascotImage(size: 190, sitting: true)

                VStack(spacing: 14) {
                    ProgressView()
                        .tint(KoalaTheme.teal)
                        .scaleEffect(1.15)

                    Text("Personalizing for \(goalLabel)")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .multilineTextAlignment(.center)
                }
            }
            .onAppear {
                Task {
                    try? await Task.sleep(for: .milliseconds(1_400))
                    move(to: .ready)
                }
            }
        }
    }

    private var scheduleStep: some View {
        OnboardingStepLayout(
            title: "When do you sleep?",
            subtitle: "Help \(displayName) build your first sleep plan. You can change this later."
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
            }
        }
    }

    private var permissionsStep: some View {
        OnboardingStepLayout(
            title: "Let \(displayName) help you",
            subtitle: "Koala Sleep needs a few things to track your night."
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

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(KoalaTheme.teal)
                    Text("Audio stays private and is used only for sleep tracking.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Color.black.opacity(0.12), radius: 14, y: 8)
            }
        }
    }

    private var sleepAidStep: some View {
        OnboardingStepLayout(
            title: "Pick a sleep sound",
            subtitle: "\(displayName) can play calming sounds while you fall asleep."
        ) {
            VStack(spacing: 12) {
                ForEach(Self.sleepAidOptions) { option in
                    Button {
                        selectedSoundID = option.id
                        previewSleepAid(option.id)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: option.symbol)
                                .font(.headline)
                                .foregroundStyle(option.tint)
                                .frame(width: 42, height: 42)
                                .background(option.tint.opacity(0.14), in: Circle())

                            Text(option.title)
                                .font(.headline)
                                .foregroundStyle(KoalaTheme.ink)

                            Spacer()

                            Image(systemName: selectedSoundID == option.id ? "checkmark.circle.fill" : "circle")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(selectedSoundID == option.id ? KoalaTheme.moss : KoalaTheme.inkMuted)
                        }
                        .padding(16)
                        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.black.opacity(0.06), lineWidth: 1)
                        }
                        .shadow(color: Color.black.opacity(0.12), radius: 12, y: 7)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var readyStep: some View {
        OnboardingStepLayout(
            title: "Tonight's plan is ready",
            subtitle: readySubtitle
        ) {
            mascotImage(size: 170, sitting: true)

            VStack(alignment: .leading, spacing: 16) {
                Text("Tonight's plan")
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(KoalaTheme.ink)

                VStack(spacing: 10) {
                    summaryRow("Focus", goalLabel)
                    summaryRow("Bedtime", timeText(bedtime))
                    summaryRow("Wake up", timeText(wakeTime))
                    summaryRow("Goal", sleepGoalText)
                    summaryRow("Sound", selectedSleepAidTitle)
                    if let windDown = recommendedWindDownTitle {
                        summaryRow("Wind-down", windDown)
                    }
                }

                Text(readyPlanMessage)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: Color.black.opacity(0.18), radius: 18, y: 10)
        }
    }

    private var progressHeader: some View {
        HStack {
            Button {
                moveBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .opacity(step == .meet ? 0 : 1)
            .disabled(step == .meet)
            .accessibilityLabel("Back")

            Spacer()

            HStack(spacing: 8) {
                ForEach(OnboardingStep.allCases, id: \.self) { onboardingStep in
                    Capsule()
                        .fill(onboardingStep.rawValue <= step.rawValue ? KoalaTheme.teal : Color.white.opacity(0.16))
                        .frame(width: onboardingStep == step ? 26 : 8, height: 8)
                }
            }

            Spacer()

            Color.clear
                .frame(width: 44, height: 44)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var primaryButton: some View {
        Button {
            Task { await advance() }
        } label: {
            HStack {
                Spacer()
                if isRequestingPermissions {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(step.ctaTitle)
                }
                Spacer()
            }
            .font(.headline.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.vertical, 17)
            .background(KoalaTheme.iris, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isRequestingPermissions || isPrimaryButtonDisabled)
        .accessibilityLabel(step.ctaTitle)
    }

    private var isPrimaryButtonDisabled: Bool {
        switch step {
        case .goal:
            selectedGoal == nil
        default:
            false
        }
    }

    private var onboardingBackground: LinearGradient {
        LinearGradient(
            colors: [
                KoalaTheme.nightDeep,
                KoalaTheme.nightMid,
                KoalaTheme.background
            ],
            startPoint: .top,
            endPoint: .bottom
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

    private var selectedSleepAidTitle: String {
        Self.sleepAidOptions.first { $0.id == selectedSoundID }?.title ?? "Rain on Leaves"
    }

    private var goalLabel: String {
        selectedGoal?.label ?? "Better sleep"
    }

    private var readySubtitle: String? {
        "\(displayName) built a plan to help you \(goalReadyPhrase)."
    }

    private var goalReadyPhrase: String {
        switch selectedGoal {
        case .fallAsleepFaster: "fall asleep faster"
        case .wakeEasier: "wake up easier"
        case .fixSchedule: "fix your schedule"
        case .understandQuality: "understand your sleep"
        case nil: "sleep better"
        }
    }

    private var recommendedWindDownTitle: String? {
        guard let blocker = selectedBlockers.first else { return nil }
        return blocker.recommendedHabitTitle
    }

    private var readyPlanMessage: String {
        let reminder = "\(displayName) will remind you at \(timeText(bedtime))."
        if let windDown = recommendedWindDownTitle {
            return "\(reminder) Start with \(windDown) before bed."
        }
        return "\(reminder) Open Home when you're ready to wind down."
    }

    private var builtSleepProfile: SleepProfile {
        SleepProfile(primaryGoal: selectedGoal, blockers: Array(selectedBlockers))
    }

    private func toggleBlocker(_ blocker: SleepBlocker) {
        if selectedBlockers.contains(blocker) {
            selectedBlockers.remove(blocker)
        } else {
            selectedBlockers.insert(blocker)
        }
    }

    private func blockerSelectionSymbol(_ blocker: SleepBlocker) -> String {
        switch blocker {
        case .phoneInBed: "iphone"
        case .stress: "brain.head.profile"
        case .lateCaffeine: "cup.and.saucer.fill"
        case .inconsistentBedtime: "clock.badge.exclamationmark"
        case .noise: "speaker.wave.2.fill"
        case .wakingOften: "bed.double.fill"
        }
    }

    private func advance() async {
        switch step {
        case .meet:
            koalaName = displayName
            move(to: .goal)
        case .goal:
            move(to: .schedule)
        case .schedule:
            move(to: .blockers)
        case .blockers:
            move(to: .permissions)
        case .permissions:
            await requestPermissions()
            move(to: .sleepAid)
        case .sleepAid:
            move(to: .buildingPlan)
        case .buildingPlan:
            move(to: .ready)
        case .ready:
            if subscriptions.hasKoalaPlus {
                completeOnboarding()
            } else {
                isWaitingForOnboardingPurchase = true
                paywalls.present(.onboarding, source: .onboarding)
            }
        }
    }

    private func completeOnboarding() {
        guard !didCompleteOnboarding else { return }

        didCompleteOnboarding = true
        store.completeOnboarding(
            koalaName: displayName,
            bedtime: bedtime,
            wakeTime: wakeTime,
            selectedSoundID: selectedSoundID,
            sleepProfile: builtSleepProfile,
            microphonePermissionGranted: microphonePermissionGranted,
            notificationPermissionGranted: notificationPermissionGranted
        )
        isWaitingForOnboardingPurchase = false
        onFinish()
    }

    private func requestPermissions() async {
        if AppConfiguration.isUITest {
            microphonePermissionGranted = true
            notificationPermissionGranted = true
            store.updateOnboardingPermissions(microphone: true, notifications: true)
            return
        }

        isRequestingPermissions = true
        defer { isRequestingPermissions = false }

        let microphoneGranted = await requestMicrophonePermission()
        let notificationsGranted = await requestNotificationPermission()

        microphonePermissionGranted = microphoneGranted
        notificationPermissionGranted = notificationsGranted
        store.updateOnboardingPermissions(microphone: microphoneGranted, notifications: notificationsGranted)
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

    private func move(to nextStep: OnboardingStep) {
        withAnimation(.easeInOut(duration: 0.22)) {
            step = nextStep
        }
    }

    private func moveBack() {
        guard let previousStep = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        move(to: previousStep)
    }

    private func seedFromStore() {
        guard !didSeedFromStore else { return }
        koalaName = store.alarmSettings.mascotName
        selectedGoal = store.sleepProfile.primaryGoal
        selectedBlockers = Set(store.sleepProfile.blockers)
        bedtime = Self.timeToday(from: store.alarmSettings.nextBedtimeDate)
        wakeTime = Self.timeToday(from: store.alarmSettings.wakeDate)
        selectedSoundID = store.selectedSoundID
        microphonePermissionGranted = store.microphonePermissionGranted
        notificationPermissionGranted = store.notificationPermissionGranted
        didSeedFromStore = true
    }

    private func previewSleepAid(_ soundID: String) {
        guard
            soundID != KoalaSeedData.noSoundscapeID,
            let soundscape = KoalaSeedData.soundscapes.first(where: { $0.id == soundID })
        else {
            sleepSoundPlayer.stop()
            return
        }

        sleepSoundPlayer.play(soundscape, durationMinutes: nil)
    }

    private func mascotImage(size: CGFloat, sitting: Bool = false) -> some View {
        Image(sitting ? "KoalaCharacterSitting" : "KoalaCharacter")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: KoalaTheme.lavender.opacity(0.30), radius: 26, y: 14)
            .accessibilityLabel("Koala character")
    }

    private func scheduleTimeSummary(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 25, weight: .heavy))
                .foregroundStyle(tint)
                .frame(height: 28)

            Text(value)
                .font(.title3.weight(.heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.heavy))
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

    private static let sleepAidOptions: [OnboardingSleepAidOption] = [
        OnboardingSleepAidOption(id: "rain", title: "Rain on Leaves", symbol: "cloud.rain.fill", tint: KoalaTheme.sky),
        OnboardingSleepAidOption(id: "brown-noise", title: "Brown Noise", symbol: "waveform", tint: KoalaTheme.amber),
        OnboardingSleepAidOption(id: "forest", title: "Night Forest", symbol: "leaf.fill", tint: KoalaTheme.moss),
        OnboardingSleepAidOption(id: "ocean", title: "Ocean Waves", symbol: "water.waves", tint: KoalaTheme.teal),
        OnboardingSleepAidOption(id: KoalaSeedData.noSoundscapeID, title: "No Sound", symbol: "speaker.slash.fill", tint: KoalaTheme.mutedText)
    ]
}

private enum OnboardingStep: Int, CaseIterable {
    case meet
    case goal
    case schedule
    case blockers
    case permissions
    case sleepAid
    case buildingPlan
    case ready

    var ctaTitle: String {
        switch self {
        case .permissions: "Enable & continue"
        case .ready: "Go to Home"
        default: "Continue"
        }
    }
}

private struct OnboardingSleepAidOption: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let tint: Color
}

struct SleepScheduleDial: View {
    @Binding var bedtime: Date
    @Binding var wakeTime: Date
    let sleepGoalText: String

    private let ringWidth: CGFloat = 34
    private let centerYOffset: CGFloat = 18
    private let radiusMultiplier: CGFloat = 0.32
    private let snapMinutes = 15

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
                        .font(.system(size: label.isPrimary ? 15 : 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(label.isPrimary ? .white.opacity(0.86) : .white.opacity(0.68))
                        .position(point(for: label.minutes, center: center, radius: radius * 0.62))
                }

                VStack(spacing: 3) {
                    Text(sleepGoalText)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                    Text("Total Sleep")
                        .font(.subheadline.weight(.semibold))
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
                .font(.system(size: 22, weight: .heavy))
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
                date.wrappedValue = Self.date(withMinutesSinceMidnight: minutes, basedOn: date.wrappedValue)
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

private struct OnboardingStepLayout<Content: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 9) {
                Text(title)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)

                if let subtitle {
                    Text(subtitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            content
        }
        .frame(maxWidth: .infinity)
    }
}

private struct OnboardingSelectionRow: View {
    let symbol: String
    let title: String
    let detail: String?
    let tint: Color
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.ink)
                if let detail {
                    Text(detail)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                }
            }

            Spacer()

            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3.weight(.semibold))
                .foregroundStyle(isSelected ? KoalaTheme.moss : KoalaTheme.inkMuted)
        }
        .padding(16)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isSelected ? KoalaTheme.teal.opacity(0.35) : Color.black.opacity(0.06), lineWidth: isSelected ? 2 : 1)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 12, y: 7)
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
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 42, height: 42)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                if let caption {
                    Text(caption)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(KoalaTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.black.opacity(0.06), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.12), radius: 12, y: 7)
    }
}
