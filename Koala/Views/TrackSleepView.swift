import SwiftUI

struct TrackSleepView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @State private var quality = 78.0
    @State private var disturbances = 1
    @State private var selectedFactors: Set<SleepFactor> = []
    @State private var note = ""
    @State private var manualBedtime = Calendar.current.date(byAdding: .hour, value: -8, to: Date()) ?? Date()
    @State private var manualWake = Date()
    @State private var showingManualLog = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Track",
                        title: store.activeSession == nil ? "Ready for bed" : "Sleep session",
                        subtitle: store.activeSession == nil ? "Start tracking when you lie down. Koala records local sleep audio and samples sound features after saving." : "Koala is timing this sleep window, recording local audio, and sampling microphone metrics when available.",
                        symbol: "bed.double.fill"
                    )

                    sessionPanel

                    logPanel

                    Button {
                        showingManualLog.toggle()
                    } label: {
                        Label(showingManualLog ? "Hide manual log" : "Add manual night", systemImage: showingManualLog ? "chevron.up" : "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(KoalaTheme.lavender)

                    if showingManualLog {
                        manualLogPanel
                    }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Track")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var sessionPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.activeSession == nil ? "Start tonight" : "In progress")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(store.activeSession == nil ? "Capture the sleep window; local audio playback and microphone metrics are available when permission is granted." : audioRecorder.state.detail)
                        .font(.callout)
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
                Image(systemName: store.activeSession == nil ? "play.fill" : "pause.fill")
                    .font(.title2)
                    .foregroundStyle(KoalaTheme.background)
                    .frame(width: 54, height: 54)
                    .background(store.activeSession == nil ? KoalaTheme.teal : KoalaTheme.amber)
                    .clipShape(Circle())
            }

            if let session = store.activeSession {
                TimelineView(.periodic(from: session.startDate, by: 60)) { context in
                    let elapsed = context.date.timeIntervalSince(session.startDate)
                    HStack {
                        Text(elapsed.koalaDurationLabel)
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.primaryText)
                        Spacer()
                        Text("Started \(session.startDate.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline)
                            .foregroundStyle(KoalaTheme.secondaryText)
                    }
                }
            }

            Button {
                if store.activeSession == nil {
                    Task {
                        await startSleepSession()
                    }
                } else {
                    finishSleepSession()
                }
            } label: {
                Label(store.activeSession == nil ? "Start sleep" : "End and save", systemImage: store.activeSession == nil ? "moon.zzz.fill" : "checkmark.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(store.activeSession == nil ? KoalaTheme.teal : KoalaTheme.moss)
        }
        .padding(18)
        .koalaPanel()
    }

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Morning check-in")

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Rest quality")
                    Spacer()
                    Text("\(Int(quality.rounded()))")
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.teal)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
                Slider(value: $quality, in: 0...100, step: 1)
                    .tint(KoalaTheme.teal)
            }

            Stepper(value: $disturbances, in: 0...12) {
                HStack {
                    Text("Wake-ups")
                    Spacer()
                    Text("\(disturbances)")
                        .foregroundStyle(KoalaTheme.amber)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
            }

            factorPicker

            TextField("Short note", text: $note, axis: .vertical)
                .lineLimit(2...4)
                .padding(12)
                .background(KoalaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(KoalaTheme.primaryText)
        }
        .padding(18)
        .koalaPanel()
    }

    private var factorPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Signals")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
            FlowLayout(spacing: 8) {
                ForEach(SleepFactor.allCases) { factor in
                    Button {
                        if selectedFactors.contains(factor) {
                            selectedFactors.remove(factor)
                        } else {
                            selectedFactors.insert(factor)
                        }
                    } label: {
                        FactorChip(factor: factor, isSelected: selectedFactors.contains(factor))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var manualLogPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Manual night")
            DatePicker("Bedtime", selection: $manualBedtime, displayedComponents: [.date, .hourAndMinute])
                .tint(KoalaTheme.teal)
            DatePicker("Wake time", selection: $manualWake, displayedComponents: [.date, .hourAndMinute])
                .tint(KoalaTheme.teal)
            Text("Manual nights use non-audio estimates from the sleep window, rest score, and wake-ups.")
                .font(.caption)
                .foregroundStyle(KoalaTheme.secondaryText)
            Button {
                store.addManualNight(
                    bedtime: manualBedtime,
                    wakeTime: max(manualWake, manualBedtime.addingTimeInterval(60 * 30)),
                    quality: Int(quality.rounded()),
                    disturbances: disturbances,
                    factors: selectedFactors,
                    note: note.isEmpty ? "Manual sleep log." : note
                )
                resetLog()
                showingManualLog = false
            } label: {
                Label("Save manual night", systemImage: "square.and.arrow.down.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(KoalaTheme.lavender)
        }
        .padding(18)
        .koalaPanel()
    }

    private func resetLog() {
        quality = 78
        disturbances = 1
        selectedFactors = []
        note = ""
        manualBedtime = Calendar.current.date(byAdding: .hour, value: -8, to: Date()) ?? Date()
        manualWake = Date()
    }

    private func startSleepSession() async {
        store.startSleep()
        await audioRecorder.start()
    }

    private func finishSleepSession() {
        let capture = audioRecorder.stopCapture()
        store.finishSleep(
            quality: Int(quality.rounded()),
            disturbances: disturbances,
            factors: selectedFactors,
            note: note.isEmpty ? "Tracked with Koala." : note,
            audioSamples: capture.samples,
            audioRecording: capture.recording
        )
        resetLog()
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 0
        var rows: [CGSize] = [CGSize(width: 0, height: 0)]

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rows[rows.count - 1].width + size.width + spacing > maxWidth, rows[rows.count - 1].width > 0 {
                rows.append(CGSize(width: size.width, height: size.height))
            } else {
                rows[rows.count - 1].width += rows[rows.count - 1].width == 0 ? size.width : size.width + spacing
                rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            }
        }

        return CGSize(width: maxWidth, height: rows.map(\.height).reduce(0, +) + CGFloat(max(0, rows.count - 1)) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var origin = bounds.origin
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if origin.x + size.width > bounds.maxX, origin.x > bounds.minX {
                origin.x = bounds.minX
                origin.y += rowHeight + spacing
                rowHeight = 0
            }

            subview.place(at: origin, proposal: ProposedViewSize(size))
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct SleepModeView: View {
    @Environment(\.locale) private var locale
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @Binding var isPresented: Bool
    let startsInMorningSummary: Bool
    /// Called when the user ends the session, passing the quality they rated in the
    /// morning summary so the saved night reflects real input.
    let onEndSleep: (Int, SleepSessionEndReason) -> SleepSessionCompletion

    @State private var showMorning = false
    @State private var endSnapshot: Date?
    @State private var presentedSoundPicker: SleepModeSoundPicker?
    @State private var didAutoWake = false
    @State private var morningQuality: Double = 70
    @State private var morningEarnedXP = 0
    @State private var morningFeeling: MorningFeeling?
    @State private var morningOutcome: SleepSessionOutcome?
    /// Bedtime of the just-ended session, captured on Stop so the morning summary can
    /// keep rendering after the session has been saved and cleared from the store.
    @State private var endedSessionStart: Date?
    @State private var ringPulse = 0
    @State private var alarmPhase: AlarmPhase = .idle
    @State private var snoozeUntil: Date?
    @State private var ringStartedAt: Date?
    @State private var debugExpanded = false
    @StateObject private var alarmPlayer = AlarmPlayer()

    private let endThreshold: CGFloat = 96
    private let commitAnimation = Animation.easeInOut(duration: 0.34)

    init(
        isPresented: Binding<Bool>,
        startsInMorningSummary: Bool = false,
        onEndSleep: @escaping (Int, SleepSessionEndReason) -> SleepSessionCompletion
    ) {
        _isPresented = isPresented
        self.startsInMorningSummary = startsInMorningSummary
        self.onEndSleep = onEndSleep
        _showMorning = State(initialValue: startsInMorningSummary)
        _endSnapshot = State(initialValue: startsInMorningSummary ? Date() : nil)
    }

    private enum AlarmPhase { case idle, ringing, snoozing }

    private enum SleepModeSoundPicker: String, Identifiable {
        case sleepAid
        case alarmChime

        var id: String { rawValue }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Resolve the session start from the live session, or the captured start of
                // a session we just saved on Stop, so the morning summary stays up.
                if let start = store.activeSession?.startDate ?? endedSessionStart {
                    if showMorning {
                        morningLayer(start: start, height: geo.size.height)
                            .transition(.opacity)
                            .zIndex(0)
                    }

                    // The live session UI (sleeping sheet + alarm) only while a session is
                    // actually active — once Stop saves it, just the morning summary remains.
                    if store.activeSession != nil {
                        if !showMorning {
                            activeSheet
                                .transition(.move(edge: .top).combined(with: .opacity))
                                .zIndex(1)
                        }

                        if alarmPhase != .idle {
                            alarmScreen
                                .transition(.opacity)
                                .zIndex(3)
                        }
                    } else if !showMorning {
                        noActiveSessionContent
                    }
                } else {
                    noActiveSessionContent
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .sheet(item: $presentedSoundPicker) { picker in
            switch picker {
            case .sleepAid:
                soundSelectionSheet
            case .alarmChime:
                alarmChimeSelectionSheet
            }
        }
        .onChange(of: store.activeSession) { _, activeSession in
            // Dismiss when the session ends — unless we're showing the morning summary
            // (Stop saves the session but keeps the summary up until the user moves on).
            if activeSession == nil && !showMorning {
                alarmPlayer.stop()
                sleepSoundPlayer.stop()
                isPresented = false
            }
        }
        .onAppear {
            if startsInMorningSummary {
                endedSessionStart = endedSessionStart ?? store.activeSession?.startDate
                endSnapshot = endSnapshot ?? Date()
                morningQuality = Double(currentSleepQuality)
                sleepSoundPlayer.stop()
                if store.activeSession != nil {
                    let completion = onEndSleep(Int(morningQuality), .expected)
                    morningEarnedXP = completion.earnedXP
                    morningOutcome = completion.outcome
                }
            } else if store.activeSession != nil && !sleepSoundPlayer.isPlaying {
                sleepSoundPlayer.play(store.selectedSound, durationMinutes: Double(store.selectedSound.minutes))
            }
        }
        .onDisappear { alarmPlayer.stop() }
    }

    /// Drives the alarm: rings at the wake time, and re-rings when a snooze elapses.
    private func checkForWakeAlarm() {
        guard store.alarmSettings.isEnabled, let session = store.activeSession else { return }
        switch alarmPhase {
        case .ringing:
            break // already ringing; ticker handles haptics
        case .snoozing:
            if let snoozeUntil, Date() >= snoozeUntil { ringAlarm() }
        case .idle:
            guard !showMorning, !didAutoWake else { return }
            let now = Date()
            let firmWakeDate = wakeFireDate(for: session)
            if now >= firmWakeDate || shouldRingForSmartWake(now: now, session: session, firmWakeDate: firmWakeDate) {
                didAutoWake = true
                ringAlarm()
            }
        }
    }

    /// Start (or restart after snooze) the ringing alarm.
    private func ringAlarm() {
        snoozeUntil = nil
        ringPulse = 0
        ringStartedAt = Date()
        _ = audioRecorder.stop() // hand the audio session from recording to playback
        sleepSoundPlayer.stop()
        alarmPlayer.start(sound: store.alarmSettings.alarmSound)
        if store.alarmSettings.hapticsEnabled {
            Haptics.impact(.rigid)
        }
        withAnimation(.easeInOut(duration: 0.3)) { alarmPhase = .ringing }
    }

    /// Stop the alarm entirely and move on to the morning summary.
    private func stopAlarm() {
        guard canActOnAlarm else { return }
        alarmPlayer.stop()
        snoozeUntil = nil
        if store.alarmSettings.hapticsEnabled {
            Haptics.impact(.rigid)
        }
        withAnimation(commitAnimation) { alarmPhase = .idle }
        // Hitting Stop means the user is awake: save the night immediately so the session
        // never lingers. Capture the start first so the morning summary keeps rendering
        // after the session is cleared from the store.
        endedSessionStart = store.activeSession?.startDate
        sleepSoundPlayer.stop()
        commitEnd(triggerHaptic: false, endReason: .expected)
    }

    /// Silence the alarm for `snoozeDuration`; it rings again when that elapses.
    private func snoozeAlarm() {
        guard canActOnAlarm else { return }
        alarmPlayer.stop()
        snoozeUntil = Date().addingTimeInterval(snoozeDuration)
        if store.alarmSettings.hapticsEnabled {
            Haptics.impact(.soft)
        }
        withAnimation(commitAnimation) { alarmPhase = .snoozing }
    }

    /// Smart wake rings early only inside the user-selected window and only when the
    /// latest microphone estimate looks awake or light enough for the chosen sensitivity.
    /// Without a recent usable sample, Koala waits for the firm wake time.
    private func shouldRingForSmartWake(now: Date, session: ActiveSleepSession, firmWakeDate: Date) -> Bool {
        let settings = store.alarmSettings
        guard settings.smartWakeEnabled, settings.smartWindowMinutes > 0 else { return false }

        let windowStart = firmWakeDate.addingTimeInterval(-Double(settings.smartWindowMinutes) * 60)
        guard now >= windowStart, now < firmWakeDate else { return false }
        guard now.timeIntervalSince(session.startDate) >= 90 * 60 else { return false }
        guard
            let latestSample = audioRecorder.samples.last,
            now.timeIntervalSince(latestSample.timestamp) <= 4 * 60,
            let estimate = SleepPhaseAnalyzer.liveEpochEstimate(
                sessionStart: session.startDate,
                now: now,
                audioSamples: audioRecorder.samples
            )
        else {
            return false
        }

        return estimate.matchesSmartWake(settings.smartWakeSensitivity)
    }

    /// The concrete morning the alarm should fire — the first wake time at/after the
    /// session start. Anchored to the session start (not "now") so it stays stable as
    /// the clock crosses it, and follows any in-session wake-time edit.
    private func wakeFireDate(for session: ActiveSleepSession) -> Date {
        let calendar = Calendar.current
        let base = calendar.date(
            bySettingHour: store.alarmSettings.wakeHour,
            minute: store.alarmSettings.wakeMinute,
            second: 0,
            of: session.startDate
        ) ?? session.startDate
        return base > session.startDate ? base : (calendar.date(byAdding: .day, value: 1, to: base) ?? base)
    }

    // MARK: - Active session sheet (Layer B)

    private var activeSheet: some View {
        ZStack(alignment: .top) {
            sleepSkyBackground

            VStack(spacing: 0) {
                header

                sessionSoundControls
                    .padding(.top, 12)

                koalaMoonScene
                    .padding(.top, 14)

                alarmSection
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                Spacer(minLength: 0)

                #if DEBUG && SHOW_SLEEP_DEBUG_PANEL
                if let session = store.activeSession {
                    SleepSessionDebugPanel(
                        isExpanded: $debugExpanded,
                        session: session,
                        recorderState: audioRecorder.state,
                        samples: audioRecorder.samples,
                        liveLevel: audioRecorder.liveLevel,
                        levelHistory: audioRecorder.levelHistory
                    )
                    .padding(.horizontal, 18)
                    .padding(.bottom, 96) // clear the slide-to-stop handle
                }
                #endif
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KoalaTheme.nightDeep)
        .overlay(alignment: .bottom) {
            endHandle
        }
    }

    private var sleepSkyBackground: some View {
        SleepTrackingBackground(.active)
        .overlay {
            ZStack {
                ForEach(Self.skyStars.indices, id: \.self) { i in
                    let s = Self.skyStars[i]
                    SkyStar(size: s.size, delay: s.delay)
                        .position(x: s.x, y: s.y)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private var header: some View {
        HStack {
            Spacer()
            Text("Sleep session")
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 10)
    }

    private var sessionSoundControls: some View {
        HStack(spacing: 10) {
            soundSelectorButton
            alarmChimeSelectorButton
        }
        .padding(.horizontal, 18)
    }

    private var soundSelectorButton: some View {
        Button {
            presentedSoundPicker = .sleepAid
        } label: {
            HStack(spacing: 9) {
                Image(systemName: store.selectedSound.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(store.selectedSound.tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sleep aid")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xaab1da))
                    Text(store.selectedSound.title)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .koalaGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Sleep aid")
        .accessibilityValue(store.selectedSound.title)
        .accessibilityHint("Opens sound selection.")
        .accessibilityIdentifier("sleep-mode.sleep-aid")
    }

    private var alarmChimeSelectorButton: some View {
        Button {
            presentedSoundPicker = .alarmChime
        } label: {
            HStack(spacing: 9) {
                Image(systemName: store.alarmSettings.alarmSound.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(store.alarmSettings.alarmSound.tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Wake chime")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xaab1da))
                    Text(store.alarmSettings.alarmSound.title)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .koalaGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Wake chime")
        .accessibilityValue(store.alarmSettings.alarmSound.title)
        .accessibilityHint("Opens chime selection and preview.")
        .accessibilityIdentifier("sleep-mode.wake-chime")
    }

    private var soundSelectionSheet: some View {
        ZStack {
            KoalaTheme.nightDeep.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                Text("Sleep Aid")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(soundSelectionOptions) { sound in
                            soundOptionRow(sound)
                        }
                    }
                    .padding(.bottom, 18)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 22)
            .padding(.bottom, 10)
        }
        .presentationDetents([.height(500), .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private var alarmChimeSelectionSheet: some View {
        ZStack {
            KoalaTheme.nightDeep
                .ignoresSafeArea()
                .accessibilityIdentifier("sleep-mode.alarm-chime-sheet")

            VStack(spacing: 16) {
                HStack {
                    Text("Alarm chime")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)

                    Spacer()

                    Button("Done") {
                        presentedSoundPicker = nil
                    }
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(KoalaTheme.teal)
                    .accessibilityIdentifier("sleep-mode.alarm-chime-done")
                }
                .padding(.horizontal, 22)
                .padding(.top, 22)

                ScrollView(showsIndicators: false) {
                    AlarmChimePickerView(
                        selection: alarmChimeBinding,
                        showsIntroduction: false
                    )
                    .padding(.horizontal, 22)
                    .padding(.bottom, 28)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private var soundSelectionOptions: [Soundscape] {
        [KoalaSeedData.noSoundscape] + KoalaSeedData.soundscapes.filter { $0.id != KoalaSeedData.noSoundscapeID }
    }

    private func soundOptionRow(_ sound: Soundscape) -> some View {
        let selected = sound.id == store.selectedSoundID

        return Button {
            store.selectSound(sound)
            if sound.id == KoalaSeedData.noSoundscapeID {
                sleepSoundPlayer.stop()
            } else if store.activeSession != nil {
                sleepSoundPlayer.play(sound, durationMinutes: Double(sound.minutes))
            }
            Haptics.impact(.light)
            presentedSoundPicker = nil
        } label: {
            HStack(spacing: 14) {
                Image(systemName: sound.symbol)
                    .font(.headline)
                    .foregroundStyle(sound.tint)
                    .frame(width: 38, height: 38)
                    .background(sound.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(sound.title)
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(sound.detail)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xaab1da))
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(selected ? KoalaTheme.moss : Color(hex: 0x8b93c9))
            }
            .padding(14)
            .koalaGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var koalaMoonScene: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: 0xfff3c9), Color(hex: 0xffe08a), Color(hex: 0xf6c25a)],
                        center: UnitPoint(x: 0.38, y: 0.34),
                        startRadius: 1,
                        endRadius: 70
                    )
                )
                .frame(width: 116, height: 116)
                .shadow(color: Color(hex: 0xffdd80).opacity(0.3), radius: 22)
                .offset(x: -64, y: -30)

            FloatingZ()
                .offset(x: 96, y: -42)

            Image("KoalaCharacterSitting")
                .resizable()
                .scaledToFit()
                .frame(width: 150, height: 150)
                .shadow(color: KoalaTheme.lavender.opacity(0.28), radius: 22, y: 10)
        }
        .frame(height: 150)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Alarm display

    private var alarmSection: some View {
        VStack(spacing: 14) {
            TimelineView(.periodic(from: Date(), by: 1)) { context in
                VStack(spacing: 5) {
                    Text(clockText(context.date))
                        .font(.system(size: 64, weight: .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)

                    Text("Alarm \(alarmWindowText)")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xcdd6ff))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Current time \(clockText(context.date)). Alarm \(alarmWindowText).")
            }

            wakeTimeControl
        }
    }

    private var wakeTimeControl: some View {
        HStack(spacing: 12) {
            Image(systemName: "alarm.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(KoalaTheme.lavender)
                .frame(width: 34, height: 34)
                .background(KoalaTheme.lavender.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Wake time")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
                Text("Tap the time to edit")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xaab1da))
            }

            Spacer(minLength: 8)

            DatePicker("Wake time", selection: wakeBinding, displayedComponents: .hourAndMinute)
                .datePickerStyle(.compact)
                .labelsHidden()
                .tint(KoalaTheme.iris)
                .accessibilityLabel("Wake time")
                .accessibilityValue(clockText(store.alarmSettings.wakeDate))
                .accessibilityHint("Opens a compact time editor.")
                .accessibilityIdentifier("sleep-mode.wake-time")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .koalaGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Swipe-up end handle

    private var endHandle: some View {
        VStack(spacing: 10) {
            SleepSessionLineWave(
                liveLevel: audioRecorder.liveLevel,
                levelHistory: audioRecorder.levelHistory
            )
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .padding(.bottom, 2)
                .allowsHitTesting(false)

            VStack(spacing: 4) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 15, weight: .heavy))
                Text("Slide to stop")
                    .font(.system(size: 15, weight: .heavy))
            }
            .foregroundStyle(Color(hex: 0xcdd6ff))
            .opacity(0.9)
            Capsule()
                .fill(.white.opacity(0.44))
                .frame(width: 44, height: 5)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 24)
        .background(
            LinearGradient(colors: [.clear, Color(hex: 0x2a3170)], startPoint: .top, endPoint: .bottom)
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .onEnded { value in
                    guard !showMorning else { return }
                    let shouldEnd = shouldCommitEnd(from: value)
                    Haptics.impact(shouldEnd ? .rigid : .light)
                    if shouldEnd {
                        commitEnd(triggerHaptic: false)
                    }
                }
        )
        .accessibilityLabel("End sleep session")
        .accessibilityHint("Slide up to finish and see your morning summary.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { commitEnd() }
        .accessibilityIdentifier("sleep-mode.end-session")
    }

    // MARK: - Alarm ringing / snoozing screen

    private var alarmScreen: some View {
        ZStack {
            SleepTrackingBackground(.alarm)
            .overlay {
                ZStack {
                    ForEach(Self.skyStars.indices, id: \.self) { i in
                        let s = Self.skyStars[i]
                        SkyStar(size: s.size, delay: s.delay)
                            .position(x: s.x, y: s.y)
                    }
                }
                .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                Spacer(minLength: 28)

                Text(alarmPhase == .snoozing ? "Snoozing" : "Good morning!")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))

                TimelineView(.periodic(from: Date(), by: 1)) { context in
                    Text(clockText(context.date))
                        .font(.system(size: 68, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .padding(.top, 4)
                }

                // Koala mascot with a soft sunrise glow.
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color(hex: 0xffe8b0).opacity(0.45), .clear],
                            center: .center, startRadius: 4, endRadius: 130))
                        .frame(width: 240, height: 240)
                    Image("KoalaCharacterSitting")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 164, height: 164)
                        .shadow(color: KoalaTheme.lavender.opacity(0.3), radius: 20, y: 10)
                }
                .padding(.top, 6)

                // Snooze countdown — the timer that re-starts the alarm.
                if alarmPhase == .snoozing {
                    TimelineView(.periodic(from: Date(), by: 1)) { context in
                        VStack(spacing: 2) {
                            Text("Alarm again in")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xcdd6ff))
                            Text(snoozeCountdown(now: context.date))
                                .font(.system(size: 44, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                        }
                        .padding(.top, 12)
                    }
                }

                Spacer()

                // Snooze (only while ringing) + Stop buttons.
                if alarmPhase == .ringing {
                    Button {
                        snoozeAlarm()
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "zzz")
                                .font(.system(size: 26, weight: .bold))
                            Text("Snooze")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                            Text("\(Int(snoozeDuration / 60)) min")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 150, height: 150)
                        .background(.white.opacity(0.14), in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.28), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 22)
                    .accessibilityLabel("Snooze \(Int(snoozeDuration / 60)) minutes")
                }

                Button {
                    stopAlarm()
                } label: {
                    Text("Stop")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0x1f3a6b))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(.white, in: Capsule())
                        .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 44)
                .padding(.bottom, 36)
                .accessibilityLabel("Stop alarm")
            }
            .padding(.horizontal, 30)
        }
    }

    /// True once the alarm has been ringing long enough to accept a Stop/Snooze, so a
    /// stray event the instant the screen appears can't dismiss it.
    private var canActOnAlarm: Bool {
        guard let ringStartedAt else { return false }
        return Date().timeIntervalSince(ringStartedAt) >= 1.2
    }

    private var snoozeDuration: TimeInterval {
        store.alarmSettings.snoozeDuration
    }

    private func snoozeCountdown(now: Date) -> String {
        guard let snoozeUntil else { return "0:00" }
        let remaining = max(0, snoozeUntil.timeIntervalSince(now))
        return String(format: "%d:%02d", Int(remaining) / 60, Int(remaining) % 60)
    }

    // MARK: - Morning summary (Layer A, revealed behind)

    private func morningLayer(start: Date, height: CGFloat) -> some View {
        let end = endSnapshot ?? store.lastNight?.wakeTime ?? Date()
        let night = store.lastNight
        let score = night?.quality ?? Int(morningQuality)
        let summary = GoodMorningSummary(
            mascotName: store.alarmSettings.mascotName,
            reaction: morningReaction(for: score),
            sleepScore: score,
            sleepDuration: night?.duration ?? max(0, end.timeIntervalSince(start)),
            bedtime: night?.bedtime ?? start,
            wakeTime: night?.wakeTime ?? end,
            earnedXP: morningEarnedXP,
            sessionOutcome: morningOutcome
        )

        return GoodMorningSummaryView(
            summary: summary,
            morningFeeling: $morningFeeling,
            primaryActionTitle: "See sleep insights"
        ) {
            alarmPlayer.stop()
            isPresented = false
        }
    }

    private func morningReaction(for score: Int) -> GoodMorningSummary.Reaction {
        switch score {
        case 85...:
            GoodMorningSummary.Reaction(
                title: "A strong night to build on.",
                message: "\(store.alarmSettings.mascotName) is proud of the rhythm you’re creating."
            )
        case 70..<85:
            GoodMorningSummary.Reaction(
                title: "A steady night counts.",
                message: "Small, repeatable choices are helping your sleep settle."
            )
        case 55..<70:
            GoodMorningSummary.Reaction(
                title: "Let’s make today gentle.",
                message: "One uneven night does not undo your progress."
            )
        default:
            GoodMorningSummary.Reaction(
                title: "You still showed up.",
                message: "Keep today simple and give yourself another calm start tonight."
            )
        }
    }

    private var noActiveSessionContent: some View {
        ZStack {
            KoalaTheme.nightDeep.ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "moon.zzz.fill")
                    .font(.largeTitle)
                    .foregroundStyle(KoalaTheme.teal)
                Text("No active sleep session")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(KoalaTheme.primaryText)
                Button {
                    isPresented = false
                } label: {
                    Label("Return to Koala", systemImage: "chevron.down")
                        .font(.headline)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(KoalaTheme.teal)
            }
            .padding(24)
        }
    }

    // MARK: - Derived values & helpers

    private func commitEnd(
        triggerHaptic: Bool = true,
        endReason: SleepSessionEndReason = .userEnded
    ) {
        guard !showMorning else { return }
        endedSessionStart = endedSessionStart ?? store.activeSession?.startDate
        endSnapshot = Date()
        let score = currentSleepQuality
        morningQuality = Double(score)
        sleepSoundPlayer.stop()
        if store.activeSession != nil {
            let completion = onEndSleep(score, endReason)
            morningEarnedXP = completion.earnedXP
            morningOutcome = completion.outcome
        }
        if triggerHaptic {
            Haptics.impact(.rigid)
        }
        withAnimation(commitAnimation) {
            showMorning = true
        }
    }

    private func shouldCommitEnd(from value: DragGesture.Value) -> Bool {
        value.translation.height <= -endThreshold ||
        value.predictedEndTranslation.height <= -(endThreshold * 1.5)
    }

    private var wakeBinding: Binding<Date> {
        Binding(
            get: { store.alarmSettings.wakeDate },
            set: { store.setWakeTime($0) }
        )
    }

    private var alarmChimeBinding: Binding<String> {
        Binding(
            get: { store.alarmSettings.alarmSound.id },
            set: { soundID in
                var settings = store.alarmSettings
                settings.soundName = AlarmSound.option(for: soundID).id
                store.alarmSettings = settings
            }
        )
    }

    private var alarmWindowText: String {
        guard store.alarmSettings.isEnabled else { return "off" }
        let end = nextWakeDate
        guard store.alarmSettings.smartWakeEnabled, store.alarmSettings.smartWindowMinutes > 0 else {
            return "at \(clockText(end))"
        }
        let start = end.addingTimeInterval(-Double(store.alarmSettings.smartWindowMinutes) * 60)
        return "\(clockText(start)) - \(clockText(end))"
    }

    private var nextWakeDate: Date {
        let wakeDate = store.alarmSettings.wakeDate
        return wakeDate > Date() ? wakeDate : wakeDate.addingTimeInterval(86_400)
    }

    private func clockText(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened)
                .locale(locale)
        )
    }

    private var currentSleepQuality: Int {
        if let lastNight = store.lastNight { return lastNight.quality }
        return Int(store.insights.averageQuality.rounded())
    }

    private func previewDeepLabel(start: Date, end: Date, quality: Int) -> String {
        let segments = SleepPhaseAnalyzer.estimatedSegments(
            bedtime: start,
            wakeTime: end,
            quality: quality,
            disturbances: 1,
            audioSamples: audioRecorder.samples,
            source: audioRecorder.samples.isEmpty ? .sleepWindowEstimate : .koalaAudioEstimate
        )
        let deep = SleepPhaseSummary(segments: segments).deep
        return deep > 0 ? deep.koalaDurationLabel : "--"
    }

    private static let skyStars: [(x: CGFloat, y: CGFloat, size: CGFloat, delay: Double)] = [
        (40, 96, 3, 0), (330, 150, 4, 0.6), (70, 124, 2, 0.3),
        (350, 200, 3, 1.1), (210, 84, 2, 0.9), (130, 62, 2, 0.5)
    ]
}

private extension SleepEpochEstimate {
    func matchesSmartWake(_ sensitivity: SmartWakeSensitivity) -> Bool {
        guard confidence >= sensitivity.minimumConfidence else { return false }
        guard probabilities.deep <= sensitivity.deepSleepCeiling else { return false }

        if probabilities.wake >= sensitivity.wakeProbabilityThreshold {
            return true
        }
        if probabilities.core >= sensitivity.coreProbabilityThreshold {
            return true
        }

        return sensitivity == .responsive
            && probabilities.rem >= 0.42
            && probabilities.unknown < 0.46
    }
}

// MARK: - Sleep-session subviews

private struct PulseDot: View {
    @State private var on = false
    var body: some View {
        Circle()
            .fill(Color(hex: 0x5ec5e8))
            .frame(width: 8, height: 8)
            .opacity(on ? 0.35 : 1)
            .scaleEffect(on ? 0.7 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

private struct SkyStar: View {
    let size: CGFloat
    let delay: Double
    @State private var on = false
    var body: some View {
        Circle()
            .fill(Color.white)
            .frame(width: size, height: size)
            .opacity(on ? 1 : 0.25)
            .onAppear {
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true).delay(delay)) { on = true }
            }
    }
}

private struct SoundEqualizer: View {
    private let count = 28
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<count, id: \.self) { i in
                    let phase = Double(i) * 0.55
                    let h = 14 + (1 + sin(t * 3.1 + phase)) / 2 * 28
                    Capsule()
                        .fill(barColor(i))
                        .frame(width: 4, height: h)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func barColor(_ i: Int) -> Color {
        let frac = Double(i) / Double(count - 1)
        // blend iris (0x7c6cf0) → light blue (0x5ec5e8)
        let r = lerp(0x7c, 0x5e, frac), g = lerp(0x6c, 0xc5, frac), b = lerp(0xf0, 0xe8, frac)
        return Color(red: r / 255, green: g / 255, blue: b / 255)
    }

    private func lerp(_ a: Int, _ b: Int, _ t: Double) -> Double {
        Double(a) + (Double(b) - Double(a)) * t
    }
}

private struct SleepSessionLineWave: View {
    let liveLevel: Double
    let levelHistory: [Double]

    private let chartCapacity = 120
    private let pointCount = 88

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30.0)) { timeline in
            Canvas(rendersAsynchronously: true) { context, size in
                let levels = smoothedLevels
                guard levels.count > 1 else { return }

                let width = max(size.width, 1)
                let height = max(size.height, 1)
                let phase = timeline.date.timeIntervalSinceReferenceDate * 1.05
                let points = wavePoints(levels: levels, size: size, phase: phase)
                let line = smoothPath(points)
                let area = fillPath(from: line, points: points, height: height)

                let currentLevel = CGFloat(min(max(liveLevel, levels.last ?? 0), 1))
                let glowOpacity = 0.16 + currentLevel * 0.16
                let lineWidth = 2.2 + currentLevel * 1.2

                context.fill(
                    area,
                    with: .linearGradient(
                        Gradient(colors: [
                            KoalaTheme.sky.opacity(0.16 + currentLevel * 0.10),
                            KoalaTheme.teal.opacity(0.025)
                        ]),
                        startPoint: CGPoint(x: width * 0.5, y: height * 0.12),
                        endPoint: CGPoint(x: width * 0.5, y: height)
                    )
                )

                context.stroke(
                    line,
                    with: .color(KoalaTheme.sky.opacity(glowOpacity)),
                    style: StrokeStyle(lineWidth: lineWidth + 8, lineCap: .round, lineJoin: .round)
                )

                context.stroke(
                    line,
                    with: .linearGradient(
                        Gradient(colors: [
                            KoalaTheme.lavender.opacity(0.74),
                            KoalaTheme.sky,
                            KoalaTheme.teal.opacity(0.95)
                        ]),
                        startPoint: CGPoint(x: 0, y: height * 0.5),
                        endPoint: CGPoint(x: width, y: height * 0.5)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .accessibilityHidden(true)
    }

    private var smoothedLevels: [Double] {
        let quietLevel = 0.035
        let source = levelHistory.isEmpty
            ? [max(liveLevel, quietLevel)]
            : Array(levelHistory.suffix(chartCapacity - 1)) + [liveLevel]
        let clipped = Array(source.suffix(chartCapacity)).map { min(max($0, 0), 1) }

        guard !clipped.isEmpty else {
            return Array(repeating: quietLevel, count: pointCount)
        }

        let padded = Array(repeating: quietLevel, count: max(chartCapacity - clipped.count, 0)) + clipped
        let lowPassed = lowPass(padded)
        let averaged = movingAverage(lowPassed, radius: 4)
        return resample(averaged, count: pointCount)
    }

    private func wavePoints(levels: [Double], size: CGSize, phase: Double) -> [CGPoint] {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let baseline = height * 0.66
        let topInset = height * 0.13
        let range = baseline - topInset
        let divisor = max(levels.count - 1, 1)

        return levels.enumerated().map { index, level in
            let progress = Double(index) / Double(divisor)
            let eased = pow(min(max(level, 0), 1), 0.72)
            let longFlow = sin(progress * .pi * 4.2 + phase) * 0.030
            let smallFlow = sin(progress * .pi * 9.0 - phase * 0.72) * 0.014
            let value = min(max(eased * 0.78 + longFlow + smallFlow + 0.025, 0), 1)
            let x = width * CGFloat(progress)
            let y = baseline - CGFloat(value) * range
            return CGPoint(x: x, y: y)
        }
    }

    private func lowPass(_ levels: [Double]) -> [Double] {
        var previous = levels.first ?? 0
        return levels.map { value in
            let factor = value > previous ? 0.24 : 0.14
            previous += (value - previous) * factor
            return previous
        }
    }

    private func movingAverage(_ levels: [Double], radius: Int) -> [Double] {
        guard radius > 0, levels.count > 2 else { return levels }
        return levels.indices.map { index in
            let start = max(levels.startIndex, index - radius)
            let end = min(levels.index(before: levels.endIndex), index + radius)
            let window = levels[start...end]
            return window.reduce(0, +) / Double(window.count)
        }
    }

    private func resample(_ levels: [Double], count: Int) -> [Double] {
        guard count > 1, levels.count > 1 else {
            return Array(repeating: levels.first ?? 0, count: max(count, 1))
        }

        let maxIndex = Double(levels.count - 1)
        return (0..<count).map { outputIndex in
            let position = Double(outputIndex) / Double(count - 1) * maxIndex
            let lowerIndex = Int(position.rounded(.down))
            let upperIndex = min(lowerIndex + 1, levels.count - 1)
            let blend = position - Double(lowerIndex)
            return levels[lowerIndex] * (1 - blend) + levels[upperIndex] * blend
        }
    }

    private func smoothPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }

        path.move(to: points[0])
        for index in 0..<(points.count - 1) {
            let p0 = index == 0 ? points[0] : points[index - 1]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = (index + 2 < points.count) ? points[index + 2] : p2
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }

        return path
    }

    private func fillPath(from line: Path, points: [CGPoint], height: CGFloat) -> Path {
        var path = line
        guard let first = points.first, let last = points.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

#if DEBUG && SHOW_SLEEP_DEBUG_PANEL
private struct SleepSessionDebugPanel: View {
    @Binding var isExpanded: Bool
    let session: ActiveSleepSession
    let recorderState: SleepAudioRecorderState
    let samples: [SleepAudioSample]
    let liveLevel: Double
    /// Rolling history of the live mic level from the recorder (newest last).
    let levelHistory: [Double]

    private let chartCapacity = 200

    var body: some View {
        TimelineView(.periodic(from: session.startDate, by: 5)) { context in
            let latestEpoch = SleepPhaseAnalyzer.liveEpochEstimate(
                sessionStart: session.startDate,
                now: context.date,
                audioSamples: samples
            )
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.snappy(duration: 0.18)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "stethoscope")
                            .font(.caption.weight(.bold))
                        Text("DEBUG sleep state")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text(recorderState.label)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.54))
                            .lineLimit(1)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.46))
                    }
                    .foregroundStyle(.white.opacity(0.72))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Debug sleep state")
                .accessibilityHint(isExpanded ? "Collapse debug state." : "Expand debug state.")

                // Live mic level — always visible so you can confirm the mic is hearing
                // sound immediately (it reacts to noise well before the first 30s sample).
                micLevelMeter

                liveAudioChart

                if isExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        debugRow("Recorder", recorderState.label)
                        debugRow("Samples", "\(samples.count) · 1 / 30s")
                        debugRow("Latest event", latestEpoch?.sourceEventKind?.label ?? "Waiting")
                        debugRow("Epoch", latestEpoch?.probabilities.dominantLabel ?? "No epoch yet")
                        debugRow("Confidence", latestEpoch.map { percent($0.confidence) } ?? "--")
                        debugRow("Signal quality", signalQualityText(latestEpoch))

                        if let latestEpoch {
                            Text(probabilityText(latestEpoch.probabilities))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(2)
                                .minimumScaleFactor(0.82)
                        }

                        if !samples.isEmpty {
                            Divider().overlay(.white.opacity(0.1)).padding(.vertical, 2)
                            Text("Recent samples")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.5))
                            ForEach(Array(samples.suffix(6).reversed())) { sample in
                                Text(sampleLogLine(sample))
                                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.66))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                    }
                    .padding(.top, 2)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(12)
            .background(.white.opacity(0.055))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.white.opacity(0.09), lineWidth: 1)
            }
        }
    }

    /// Scrolling area chart of the live mic level (newest on the right).
    private var liveAudioChart: some View {
        Canvas { context, size in
            let history = levelHistory
            guard history.count > 1 else { return }
            let stepX = size.width / CGFloat(max(1, chartCapacity - 1))
            let n = history.count
            func point(_ i: Int) -> CGPoint {
                let x = size.width - stepX * CGFloat(n - 1 - i)
                let level = min(max(history[i], 0), 1)
                let y = size.height - CGFloat(level) * (size.height - 2) - 1
                return CGPoint(x: x, y: y)
            }

            var line = Path()
            line.move(to: point(0))
            for i in 1..<n { line.addLine(to: point(i)) }

            var area = line
            area.addLine(to: CGPoint(x: point(n - 1).x, y: size.height))
            area.addLine(to: CGPoint(x: point(0).x, y: size.height))
            area.closeSubpath()

            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [KoalaTheme.teal.opacity(0.40), KoalaTheme.teal.opacity(0.04)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(line, with: .color(KoalaTheme.teal), lineWidth: 1.5)
        }
        .frame(height: 46)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityHidden(true)
    }

    private var micLevelMeter: some View {
        HStack(spacing: 8) {
            Image(systemName: recorderState == .recording ? "mic.fill" : "mic.slash.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(recorderState == .recording ? KoalaTheme.teal : .white.opacity(0.4))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(colors: [KoalaTheme.teal, KoalaTheme.amber, KoalaTheme.coral],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(2, geo.size.width * CGFloat(min(max(liveLevel, 0), 1))))
                }
            }
            .frame(height: 6)
        }
        .accessibilityHidden(true)
    }

    private func sampleLogLine(_ sample: SleepAudioSample) -> String {
        let time = sample.timestamp.formatted(date: .omitted, time: .standard)
        let power = String(format: "%.0f", sample.averagePower)
        let snr = String(format: "%.0f", sample.signalToNoiseRatio)
        return "\(time)  \(power)dB SNR\(snr) rst\(percent(sample.restlessnessScore)) q\(percent(sample.sampleQuality)) \(sample.eventKind.label)"
    }

    private func debugRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .foregroundStyle(.white.opacity(0.48))
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(.white.opacity(0.76))
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .font(.caption2)
    }

    private func probabilityText(_ probabilities: SleepStageProbabilities) -> String {
        "W \(percent(probabilities.wake))  C \(percent(probabilities.core))  D \(percent(probabilities.deep))  R \(percent(probabilities.rem))  U \(percent(probabilities.unknown))"
    }

    private func signalQualityText(_ epoch: SleepEpochEstimate?) -> String {
        guard let epoch else { return "--" }
        let features = epoch.features
        return "\(percent(features.signalQuality)) signal, \(percent(features.quietScore)) quiet"
    }

    private func percent(_ value: Double) -> String {
        "\(Int((min(max(value, 0), 1) * 100).rounded()))%"
    }
}
#endif

private struct FloatingZ: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            zLabel("z", size: 18, offsetX: -14, base: -8)
            zLabel("Z", size: 24, offsetX: 0, base: -16)
            zLabel("Z", size: 32, offsetX: 16, base: -28)
        }
        .onAppear { animate = true }
    }

    private func zLabel(_ text: String, size: CGFloat, offsetX: CGFloat, base: CGFloat) -> some View {
        Text(text)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(KoalaTheme.starGlow)
            .offset(x: offsetX, y: animate ? base - 10 : base + 6)
            .opacity(animate ? 0.15 : 0.95)
            .animation(.easeInOut(duration: 2.8).repeatForever(autoreverses: false), value: animate)
    }
}

private extension TimeInterval {
    var sleepModeClockLabel: String {
        let totalSeconds = max(0, Int(rounded()))
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}

@MainActor
private struct SleepModeViewPreview: View {
    @StateObject private var store: KoalaStore
    @StateObject private var audioRecorder = SleepAudioRecorder()
    @StateObject private var sleepSoundPlayer = SleepSoundPlayer()
    @State private var isPresented = true

    init() {
        let suiteName = "koala.sleep-session.preview"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)

        let store = KoalaStore(defaults: defaults)
        store.selectSound(KoalaSeedData.noSoundscape)
        let previewWakeTime = Calendar.current.date(
            bySettingHour: 7,
            minute: 15,
            second: 0,
            of: Date()
        ) ?? Date()
        store.setWakeTime(previewWakeTime)
        store.startSleep(at: Date().addingTimeInterval(-42 * 60))
        _store = StateObject(wrappedValue: store)
    }

    var body: some View {
        SleepModeView(isPresented: $isPresented) { quality, _ in
            store.finishSleep(
                quality: quality,
                disturbances: 1,
                factors: [],
                note: "Preview session."
            )
            return SleepSessionCompletion(
                earnedXP: 10,
                outcome: .windowEstimateOnly
            )
        }
        .environmentObject(store)
        .environmentObject(audioRecorder)
        .environmentObject(sleepSoundPlayer)
    }
}

#Preview("Sleep session") {
    SleepModeViewPreview()
}
