import AVFoundation
import SwiftUI
import UIKit

struct DashboardView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @EnvironmentObject private var reminders: ReminderService

    @State private var showingSleepMode = false
    @State private var showingPlacementReminder = false
    @State private var showingMicrophonePermissionHelp = false
    @State private var showingAlarmEditor = false
    @State private var bob = false

    private var nights: [SleepNight] { store.nightsNewestFirst }

    private var selectedNight: SleepNight? {
        nights.first
    }

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 5 * 60)) { context in
            let phase = HomeBackgroundPhase(date: context.date)

            ZStack(alignment: .top) {
                HomeSceneBackground(phase: phase)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            homeHero(phase: phase)
                            mascotRow(phase: phase)
                        }
                        bodySection(phase: phase)
                    }
                }
                .ignoresSafeArea(.container, edges: .top)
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
            AlarmEditSheet()
                .environmentObject(store)
        }
        .fullScreenCover(isPresented: $showingMicrophonePermissionHelp) {
            MicrophonePermissionHelpView()
        }
        .fullScreenCover(isPresented: $showingSleepMode) {
            SleepModeView(isPresented: $showingSleepMode) { quality in
                finishSleepFromToday(quality: quality)
            }
            .environmentObject(store)
            .environmentObject(audioRecorder)
            .environmentObject(sleepSoundPlayer)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                bob = true
            }
        }
        // The wake alarm fired (tapped, or presented while the app was open): if a
        // session is still running, jump straight into Sleep Mode so the user lands
        // on the morning summary to end the alarm and see their stats.
        .onChange(of: reminders.wakeAlarmTriggered) { _, triggered in
            guard triggered else { return }
            // Bring up Sleep Mode so the in-app alarm screen (Stop / Snooze) is shown.
            if store.activeSession != nil {
                showingSleepMode = true
            }
            reminders.wakeAlarmTriggered = false
        }
    }

    // MARK: - Hero

    private func homeHero(phase: HomeBackgroundPhase) -> some View {
        VStack(spacing: 0) {
            titleRow(phase: phase)
                .padding(.horizontal, 26)
                .padding(.top, 64)

            ZStack {
                Image("KoalaCharacterSitting")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 196, height: 196)
                    .shadow(color: phase.mascotShadow, radius: 24, y: 12)
                    .offset(y: bob ? -6 : 6)
            }
            .frame(height: 250)
            .frame(maxWidth: .infinity)
        }
    }

    private func titleRow(phase: HomeBackgroundPhase) -> some View {
        HStack(alignment: .center) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(greetingTitle(for: context.date))
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(phase.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .shadow(color: phase.textShadow, radius: 8, y: 3)
            }

            Spacer(minLength: 8)
        }
    }

    // MARK: - Mascot row (name, hearts, streak)

    private func mascotRow(phase: HomeBackgroundPhase) -> some View {
        let streakShape = Capsule(style: .continuous)

        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.alarmSettings.mascotName)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(phase.primaryText)
                    .shadow(color: phase.textShadow, radius: 8, y: 3)
                HeartRow(filled: store.recoveryHearts)
            }

            Spacer(minLength: 8)

            HStack(spacing: 7) {
                Image(systemName: "moon.fill")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(phase.streakIcon)
                Text("\(store.nightStreak)")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(phase.primaryText)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(phase.bannerSurface, in: streakShape)
            .overlay {
                streakShape.stroke(phase.bannerStroke, lineWidth: 1)
            }
            .shadow(color: phase.bannerShadow, radius: 10, y: 4)
            .padding(.top, 2)
        }
        .padding(.horizontal, 26)
        .padding(.top, 2)
        .padding(.bottom, 22)
    }

    // MARK: - Body (banner + cards)

    private func bodySection(phase: HomeBackgroundPhase) -> some View {
        VStack(spacing: 16) {
            bedtimeBanner(phase: phase)

            if let night = selectedNight {
                timeAsleepCard(night)
                scoreCard(night)
                bedtimeWakeCard(night)
            } else {
                emptyStateCard
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity)
    }

    private func bedtimeBanner(phase: HomeBackgroundPhase) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    showingAlarmEditor = true
                } label: {
                    HStack(spacing: 7) {
                        Text("Next bedtime")
                        Image(systemName: "pencil")
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(phase.secondaryText)
                }
                Text(store.alarmSettings.formattedNextBedtime)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(phase.primaryText)
            }

            Spacer(minLength: 8)

            Button {
                startOrOpenSleepFromToday()
            } label: {
                Text(store.activeSession == nil ? "Start sleep" : "Open sleep")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 15)
                    .koalaGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: KoalaTheme.iris, interactive: true)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(phase.bannerSurface, in: shape)
        .overlay {
            shape.stroke(phase.bannerStroke, lineWidth: 1)
        }
        .shadow(color: phase.bannerShadow, radius: 16, y: 8)
    }

    private func timeAsleepCard(_ night: SleepNight) -> some View {
        let summary = night.phaseSummary
        let maxStage = max(summary.deep, summary.rem, summary.core, 1)

        return HomeCard {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        cardLabel("Time asleep", glyph: "arrow.up.arrow.down")
                        Text(night.duration.koalaDurationLabel)
                            .font(.system(size: 46, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Text(goalDeltaText(night))
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(goalDeltaColor(night))
                    }
                    Spacer(minLength: 8)
                    TimeAsleepRing(fraction: goalFraction(night))
                }

                HStack(alignment: .top, spacing: 16) {
                    StageBar(name: "Deep", value: summary.deep, maxValue: maxStage, color: KoalaTheme.deepBar)
                    StageBar(name: "REM", value: summary.rem, maxValue: maxStage, color: KoalaTheme.remBar)
                    StageBar(name: "Light", value: summary.core, maxValue: maxStage, color: KoalaTheme.lightBar)
                }
            }
        }
    }

    private func scoreCard(_ night: SleepNight) -> some View {
        let mood = KoalaSleepMood(score: night.quality)
        return HomeCard {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Sleep score")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Text(mood.label)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                    Text(mood.message)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                ScoreDial(score: night.quality)
            }
        }
    }

    private func bedtimeWakeCard(_ night: SleepNight) -> some View {
        HomeCard {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    cardLabel("Bedtime", symbol: "moon.fill")
                    Text(timeText(night.bedtime))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(KoalaTheme.cardTrack)
                    .frame(width: 1, height: 48)

                VStack(alignment: .leading, spacing: 8) {
                    cardLabel("Wake up", symbol: "sunrise.fill")
                    Text(timeText(night.wakeTime))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 24)
            }
        }
    }

    private var emptyStateCard: some View {
        HomeCard {
            VStack(spacing: 14) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)
                Text("Not enough sleep data")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Tap Start sleep tonight and Koala will show your time asleep, stages, and score here in the morning.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 280)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Not enough sleep data. Tap Start sleep tonight and Koala will show your time asleep, stages, and score here in the morning.")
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

    private func greetingTitle(for date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)

        switch hour {
        case 5..<12:
            return "Good morning"
        case 12..<18:
            return "Good afternoon"
        case 18..<22:
            return "Good evening"
        default:
            return "Good night"
        }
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
        store.startSleep()
        showingSleepMode = true
        Task { await audioRecorder.start() }
        // Set tonight's gentle wake alarm so the user is nudged awake at the target time.
        Task { await reminders.scheduleWakeAlarm(store.alarmSettings) }
    }

    private func resumeMicrophoneSamplingIfNeeded() {
        guard audioRecorder.state == .idle else { return }
        Task { await audioRecorder.start() }
    }

    private func finishSleepFromToday(quality: Int? = nil) {
        // The session ended (user woke up), so clear any pending wake-alarm nudges.
        reminders.cancelWakeAlarm()
        sleepSoundPlayer.stop()
        let capture = audioRecorder.stopCapture()
        store.finishSleep(
            quality: max(1, quality ?? currentSleepQuality),
            disturbances: 1,
            factors: [],
            note: "Tracked from Today. Koala saved local sleep audio and estimated phases from microphone metrics when available.",
            audioSamples: capture.samples,
            audioRecording: capture.recording
        )
    }

    private var currentSleepQuality: Int {
        if let lastNight = store.lastNight {
            return lastNight.quality
        }
        return Int(store.insights.averageQuality.rounded())
    }
}

// MARK: - Reusable home subviews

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

    var mascotShadow: Color {
        switch self {
        case .day: .black.opacity(0.18)
        case .night: KoalaTheme.lavender.opacity(0.32)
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
            Image(phase.assetName)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .overlay {
                    readabilityOverlay
                }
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

    var body: some View {
        HStack(spacing: 9) {
            ForEach(0..<4, id: \.self) { index in
                Image(systemName: index < filled ? "heart.fill" : "heart")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(index < filled ? KoalaTheme.heart : KoalaTheme.heart.opacity(0.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recovery, \(filled) of 4")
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

    private var windDownLeadDescription: String {
        windDownLeadMinutes == 0 ? "At bedtime" : "\(windDownLeadMinutes)m"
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
