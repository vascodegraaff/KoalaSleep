import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var reminders: ReminderService

    @State private var showingSleepMode = false
    @State private var showingPlacementReminder = false
    @State private var showingAlarmEditor = false
    @State private var selectedOffset = 0
    @State private var bob = false

    private var nights: [SleepNight] { store.nightsNewestFirst }

    private var clampedOffset: Int {
        guard !nights.isEmpty else { return 0 }
        return min(max(0, selectedOffset), nights.count - 1)
    }

    private var selectedNight: SleepNight? {
        guard !nights.isEmpty else { return nil }
        return nights[clampedOffset]
    }

    var body: some View {
        ZStack(alignment: .top) {
            KoalaTheme.night.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        nightHero
                        mascotRow
                    }
                    .background(heroBackground)
                    bodySection
                }
            }
            .ignoresSafeArea(.container, edges: .top)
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
        .fullScreenCover(isPresented: $showingSleepMode) {
            SleepModeView(isPresented: $showingSleepMode) { quality in
                finishSleepFromToday(quality: quality)
            }
            .environmentObject(store)
            .environmentObject(audioRecorder)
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

    // MARK: - Hero (night sky + koala)

    private var nightHero: some View {
        VStack(spacing: 0) {
            titleRow
                .padding(.horizontal, 26)
                .padding(.top, 64)

            ZStack {
                // Crescent moon
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(hex: 0xfff3c9), Color(hex: 0xffe08a), Color(hex: 0xf6c25a)],
                                center: UnitPoint(x: 0.38, y: 0.34),
                                startRadius: 2,
                                endRadius: 92
                            )
                        )
                        .frame(width: 150, height: 150)
                        .shadow(color: Color(hex: 0xffdd80).opacity(0.35), radius: 26)
                }
                .offset(x: -14, y: -46)

                // Twinkling stars
                ForEach(Self.stars.indices, id: \.self) { index in
                    let star = Self.stars[index]
                    TwinkleStar(size: star.size, color: star.color, delay: star.delay)
                        .position(x: star.x, y: star.y)
                }

                // Floating Z's
                FloatingZ()
                    .offset(x: 116, y: -70)

                // Koala mascot
                Image("KoalaCharacter")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 196, height: 196)
                    .shadow(color: KoalaTheme.lavender.opacity(0.32), radius: 24, y: 12)
                    .offset(y: bob ? -6 : 6)
            }
            .frame(height: 250)
            .frame(maxWidth: .infinity)
        }
    }

    /// Single continuous gradient behind the hero + mascot row so the two
    /// sections share one surface with no seam where they meet.
    private var heroBackground: some View {
        LinearGradient(
            stops: [
                .init(color: Color(hex: 0x0c1030), location: 0),
                .init(color: Color(hex: 0x1b2154), location: 0.30),
                .init(color: Color(hex: 0x3a3f86), location: 0.52),
                .init(color: KoalaTheme.nightMid, location: 0.66),
                .init(color: KoalaTheme.night, location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var titleRow: some View {
        HStack(alignment: .center) {
            HStack(spacing: 8) {
                Text(nightLabel)
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.top, 6)
            }

            Spacer(minLength: 8)

            HStack(spacing: 18) {
                Button {
                    step(by: 1) // older
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white.opacity(canGoOlder ? 1 : 0.3))
                }
                .disabled(!canGoOlder)

                Button {
                    step(by: -1) // newer
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white.opacity(canGoNewer ? 1 : 0.3))
                }
                .disabled(!canGoNewer)
            }
        }
    }

    // MARK: - Mascot row (name, hearts, streak)

    private var mascotRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.alarmSettings.mascotName)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                HeartRow(filled: store.recoveryHearts)
            }

            Spacer(minLength: 8)

            HStack(spacing: 7) {
                Text("🌙").font(.system(size: 22))
                Text("\(store.nightStreak)")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .koalaGlass(in: Capsule())
            .padding(.top, 2)
        }
        .padding(.horizontal, 26)
        .padding(.top, 2)
        .padding(.bottom, 22)
    }

    // MARK: - Body (banner + cards)

    private var bodySection: some View {
        VStack(spacing: 16) {
            bedtimeBanner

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
        .background(KoalaTheme.night)
    }

    private var bedtimeBanner: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    showingAlarmEditor = true
                } label: {
                    HStack(spacing: 7) {
                        Text("Next bedtime")
                        Image(systemName: "pencil")
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: 0xaab1da))
                }
                Text(store.alarmSettings.formattedNextBedtime)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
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
        .koalaGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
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
                    cardLabel("Bedtime", emoji: "🌜")
                    Text(timeText(night.bedtime))
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(KoalaTheme.cardTrack)
                    .frame(width: 1, height: 48)

                VStack(alignment: .leading, spacing: 8) {
                    cardLabel("Wake up", emoji: "☀️")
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
        NotEnoughDataView(
            message: "Tap Start sleep tonight and Koala will show your time asleep, stages, and score here in the morning."
        )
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

    private func cardLabel(_ text: String, emoji: String) -> some View {
        HStack(spacing: 7) {
            Text(emoji).font(.system(size: 16))
            Text(text)
        }
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(KoalaTheme.inkMuted)
    }

    // MARK: - Derived values

    private var nightLabel: String {
        guard let night = selectedNight else { return "No nights" }
        if clampedOffset == 0 { return "Last night" }
        return night.date.formatted(.dateTime.weekday(.wide))
    }

    private var canGoOlder: Bool { clampedOffset < nights.count - 1 }
    private var canGoNewer: Bool { clampedOffset > 0 }

    private func step(by delta: Int) {
        guard !nights.isEmpty else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedOffset = min(max(0, clampedOffset + delta), nights.count - 1)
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

    private static let stars: [(x: CGFloat, y: CGFloat, size: CGFloat, color: Color, delay: Double)] = [
        (36, 40, 3, .white, 0),
        (300, 90, 4, .white, 0.6),
        (60, 138, 2, KoalaTheme.starGlow, 0.3),
        (338, 180, 3, .white, 1.1),
        (200, 66, 2, KoalaTheme.starGlow, 0.9),
        (150, 210, 2, .white, 0.2),
        (110, 26, 2, .white, 0.5)
    ]

    // MARK: - Sleep flow (preserved)

    private func startOrOpenSleepFromToday() {
        Haptics.impact(.medium)
        if store.activeSession == nil {
            showingPlacementReminder = true
        } else {
            showingSleepMode = true
            resumeMicrophoneSamplingIfNeeded()
        }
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
        let audioSamples = audioRecorder.stop()
        store.finishSleep(
            quality: max(1, quality ?? currentSleepQuality),
            disturbances: 1,
            factors: [],
            note: "Tracked from Today. Koala estimated phases from the sleep window and microphone metrics when available.",
            audioSamples: audioSamples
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
            Text("🌙").font(.system(size: 24))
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

private struct TwinkleStar: View {
    let size: CGFloat
    let color: Color
    let delay: Double
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .opacity(on ? 1 : 0.25)
            .onAppear {
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true).delay(delay)) {
                    on = true
                }
            }
    }
}

private struct FloatingZ: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            zLabel("z", size: 20, offsetX: -16, base: -10)
            zLabel("Z", size: 28, offsetX: 0, base: -20)
            zLabel("Z", size: 38, offsetX: 18, base: -34)
        }
        .onAppear { animate = true }
    }

    private func zLabel(_ text: String, size: CGFloat, offsetX: CGFloat, base: CGFloat) -> some View {
        Text(text)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(KoalaTheme.starGlow)
            .offset(x: offsetX, y: animate ? base - 12 : base + 6)
            .opacity(animate ? 0.15 : 0.95)
            .animation(.easeInOut(duration: 2.8).repeatForever(autoreverses: false), value: animate)
    }
}

// MARK: - Alarm / goal editor

private struct AlarmEditSheet: View {
    @EnvironmentObject private var store: KoalaStore
    @Environment(\.dismiss) private var dismiss

    private var wakeBinding: Binding<Date> {
        Binding(
            get: { store.alarmSettings.wakeDate },
            set: { store.setWakeTime($0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Wake up") {
                    DatePicker("Wake time", selection: wakeBinding, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                }
                Section {
                    Toggle("Smart wake alarm", isOn: $store.alarmSettings.isEnabled)
                    if store.alarmSettings.isEnabled {
                        Stepper(
                            value: $store.alarmSettings.smartWindowMinutes,
                            in: 0...45,
                            step: 5
                        ) {
                            Text(store.alarmSettings.smartWindowMinutes == 0
                                 ? "Wake exactly on time"
                                 : "Wake up to \(store.alarmSettings.smartWindowMinutes)m early")
                        }
                    }
                } header: {
                    Text("Alarm")
                } footer: {
                    Text(store.alarmSettings.isEnabled
                         ? "Koala nudges you across the window before your wake time. Keep a backup alarm for must-wake mornings."
                         : "The wake alarm is off — Koala won't nudge you in the morning.")
                }
                Section("Sleep goal") {
                    Stepper(
                        value: $store.alarmSettings.sleepGoalHours,
                        in: 5...11,
                        step: 0.5
                    ) {
                        Text("\(TimeInterval(store.alarmSettings.sleepGoalHours * 3_600).koalaDurationLabel) goal")
                    }
                    LabeledContent("Next bedtime", value: store.alarmSettings.formattedNextBedtime)
                }
            }
            .navigationTitle("Bedtime & alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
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
