import SwiftUI

struct TrackSleepView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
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
                            .font(KoalaTypography.style(.headline))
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
                        .font(KoalaTypography.style(.title2, weight: .bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(store.activeSession == nil ? "Capture the sleep window; local audio playback and microphone metrics are available when permission is granted." : audioRecorder.state.detail)
                        .font(KoalaTypography.style(.callout))
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
                Image(systemName: store.activeSession == nil ? "play.fill" : "pause.fill")
                    .font(KoalaTypography.style(.title2))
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
                            .font(KoalaTypography.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.primaryText)
                        Spacer()
                        Text("Started \(session.startDate.formatted(date: .omitted, time: .shortened))")
                            .font(KoalaTypography.style(.subheadline))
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
                    .font(KoalaTypography.style(.headline))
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
                        .font(KoalaTypography.style(.headline))
                        .foregroundStyle(KoalaTheme.teal)
                }
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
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
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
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
                .font(KoalaTypography.style(.subheadline, weight: .semibold))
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
                .font(KoalaTypography.style(.caption))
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
                    .font(KoalaTypography.style(.headline))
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
        sleepSoundPlayer.stop()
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
    let sleepingKoalaDriver: KoalaRiveDriver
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

    private let commitAnimation = Animation.easeInOut(duration: 0.34)

    init(
        isPresented: Binding<Bool>,
        startsInMorningSummary: Bool = false,
        sleepingKoalaDriver: KoalaRiveDriver? = nil,
        onEndSleep: @escaping (Int, SleepSessionEndReason) -> SleepSessionCompletion
    ) {
        _isPresented = isPresented
        self.startsInMorningSummary = startsInMorningSummary
        self.sleepingKoalaDriver =
            sleepingKoalaDriver ?? KoalaRiveDriver(mood: .sleeping)
        self.onEndSleep = onEndSleep
        _showMorning = State(initialValue: startsInMorningSummary)
        _endSnapshot = State(initialValue: startsInMorningSummary ? Date() : nil)
    }

    private enum AlarmPhase { case idle, ringing, snoozing }

    private enum SleepModeSoundPicker: String, Identifiable {
        case sleepAid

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
                            activeSheet(height: geo.size.height)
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
            }
        }
        .onChange(of: audioRecorder.state) { _, _ in
            // Starting the recorder configures the shared AVAudioSession. Re-check
            // playback afterward so that setup cannot silently pause the soundscape.
            ensureSleepSoundPlayback()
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

    private func activeSheet(height: CGFloat) -> some View {
        let characterHeight = min(max(height * 0.31, 214), 276)

        return ZStack(alignment: .top) {
            sleepSkyBackground

            VStack(spacing: 0) {
                soundSelectorButton
                    .padding(.horizontal, 18)
                    .padding(.top, 14)

                sleepingCharacterStage
                    .frame(height: characterHeight)
                    .padding(.top, 2)

                sessionCurrentTime
                    .padding(.top, 60)

                Spacer(minLength: 24)

                #if DEBUG && SHOW_SLEEP_DEBUG_PANEL
                if let session = store.activeSession {
                    SleepSessionDebugPanel(
                        isExpanded: $debugExpanded,
                        session: session,
                        recorderState: audioRecorder.state,
                        samples: audioRecorder.samples,
                        meter: audioRecorder.liveMeter
                    )
                    .padding(.horizontal, 18)
                }
                #endif

                SleepSessionSoundMonitor(
                    recorderState: audioRecorder.state,
                    meter: audioRecorder.liveMeter
                )
                    .padding(.horizontal, 22)
                    .padding(.bottom, 100)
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
    }

    private var soundSelectorButton: some View {
        Button {
            presentedSoundPicker = .sleepAid
        } label: {
            HStack(spacing: 12) {
                Image(systemName: store.selectedSound.symbol)
                    .font(KoalaTypography.system(size: 16, weight: .bold))
                    .foregroundStyle(store.selectedSound.tint)
                    .frame(width: 36, height: 36)
                    .background(store.selectedSound.tint.opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sleep sound")
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xaab1da))
                    Text(store.selectedSound.title)
                        .font(KoalaTypography.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(soundPlaybackStatus)
                        .font(KoalaTypography.system(size: 11, weight: .semibold))
                        .foregroundStyle(sleepSoundPlayer.errorMessage == nil ? Color(hex: 0xaab1da) : KoalaTheme.amber)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.down")
                    .font(KoalaTypography.system(size: 13, weight: .heavy))
                    .foregroundStyle(Color(hex: 0xcdd6ff))
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .contentShape(Rectangle())
            .koalaGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityLabel("Sleep sound")
        .accessibilityValue("\(store.selectedSound.title), \(soundPlaybackStatus)")
        .accessibilityHint("Opens sound selection.")
        .accessibilityIdentifier("sleep-mode.sleep-aid")
    }

    private var soundPlaybackStatus: String {
        if let errorMessage = sleepSoundPlayer.errorMessage {
            return errorMessage
        }
        if store.selectedSoundID == KoalaSeedData.noSoundscapeID {
            return "Off"
        }
        return sleepSoundPlayer.isPlaying && sleepSoundPlayer.currentSoundID == store.selectedSoundID
            ? "Playing"
            : "Tap to choose"
    }

    private var soundSelectionSheet: some View {
        ZStack {
            KoalaTheme.nightDeep.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                Text("Sleep sound")
                    .font(KoalaTypography.system(size: 24, weight: .heavy, design: .rounded))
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
                sleepSoundPlayer.ensurePlaying(sound, durationMinutes: Double(sound.minutes))
            }
            Haptics.impact(.light)
            presentedSoundPicker = nil
        } label: {
            HStack(spacing: 14) {
                Image(systemName: sound.symbol)
                    .font(KoalaTypography.style(.headline))
                    .foregroundStyle(sound.tint)
                    .frame(width: 38, height: 38)
                    .background(sound.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(sound.title)
                        .font(KoalaTypography.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(sound.detail)
                        .font(KoalaTypography.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xaab1da))
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(KoalaTypography.style(.title3, weight: .semibold))
                    .foregroundStyle(selected ? KoalaTheme.moss : Color(hex: 0x8b93c9))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .koalaGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sleep-mode.sound-option.\(sound.id)")
    }

    private var sleepingCharacterStage: some View {
        GeometryReader { geometry in
            ZStack {
                Ellipse()
                    .fill(Color.black.opacity(0.24))
                    .frame(width: 144, height: 18)
                    .blur(radius: 6)
                    .offset(y: geometry.size.height * 0.68)
                    .accessibilityHidden(true)

                KoalaRiveCharacter(
                    mood: .sleeping,
                    driver: sleepingKoalaDriver
                )
                    .frame(maxWidth: 380, maxHeight: .infinity)
                    .scaleEffect(1.38)
                    .offset(y: geometry.size.height * 0.44)
                    .shadow(color: KoalaTheme.lavender.opacity(0.20), radius: 18, y: 8)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Koala sleeping peacefully on the hillside")
        .accessibilityIdentifier("sleep-mode.sleeping-character")
    }

    private var sessionCurrentTime: some View {
        Group {
            if let session = store.activeSession {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(context.date.formatted(date: .omitted, time: .shortened))
                        .font(KoalaTypography.system(size: 56, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "Current time \(context.date.formatted(date: .omitted, time: .shortened)). Sleep tracking active since \(session.startDate.formatted(date: .omitted, time: .shortened))"
                        )
                        .accessibilityIdentifier("sleep-mode.current-time")
                }
            }
        }
    }

    private func ensureSleepSoundPlayback() {
        guard
            !showMorning,
            store.activeSession != nil,
            store.selectedSoundID != KoalaSeedData.noSoundscapeID
        else {
            return
        }

        sleepSoundPlayer.ensurePlaying(
            store.selectedSound,
            durationMinutes: Double(store.selectedSound.minutes)
        )
    }

    // MARK: - End-session control

    private var endHandle: some View {
        SleepSessionEndHoldControl {
            commitEnd(triggerHaptic: false)
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [.clear, Color(hex: 0x2a3170).opacity(0.96)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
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
                    .font(KoalaTypography.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))

                TimelineView(.periodic(from: Date(), by: 1)) { context in
                    Text(clockText(context.date))
                        .font(KoalaTypography.system(size: 68, weight: .bold, design: .rounded))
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
                                .font(KoalaTypography.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xcdd6ff))
                            Text(snoozeCountdown(now: context.date))
                                .font(KoalaTypography.system(size: 44, weight: .bold, design: .rounded))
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
                                .font(KoalaTypography.system(size: 26, weight: .bold))
                            Text("Snooze")
                                .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                            Text("\(Int(snoozeDuration / 60)) min")
                                .font(KoalaTypography.system(size: 13, weight: .semibold))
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
                        .font(KoalaTypography.system(size: 19, weight: .heavy, design: .rounded))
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
                    .font(KoalaTypography.style(.largeTitle))
                    .foregroundStyle(KoalaTheme.teal)
                Text("No active sleep session")
                    .font(KoalaTypography.style(.title2, weight: .bold))
                    .foregroundStyle(KoalaTheme.primaryText)
                Button {
                    isPresented = false
                } label: {
                    Label("Return to Koala", systemImage: "chevron.down")
                        .font(KoalaTypography.style(.headline))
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

private struct SleepSessionEndHoldControl: View {
    let onCommit: () -> Void

    @State private var holdBeganAt: Date?
    @State private var releasedProgress: CGFloat = 0
    @State private var didCommit = false
    @State private var feedbackTask: Task<Void, Never>?

    private let holdDuration: TimeInterval = 1.25
    private let movementTolerance: CGFloat = 52

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: 1.0 / 60.0,
                paused: holdBeganAt == nil
            )
        ) { timeline in
            holdSurface(progress: progress(at: timeline.date))
        }
        .scaleEffect(isHolding ? 0.985 : 1)
        .animation(.easeOut(duration: 0.14), value: isHolding)
        .contentShape(Rectangle())
        .onLongPressGesture(
            minimumDuration: holdDuration,
            maximumDistance: movementTolerance,
            perform: completeHold,
            onPressingChanged: handlePressingChanged
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("End sleep session")
        .accessibilityValue(isHolding ? "Holding" : "Press and hold")
        .accessibilityHint("Hold for just over one second to finish and see your morning summary.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard !didCommit else { return }
            didCommit = true
            Haptics.impact(.heavy)
            onCommit()
        }
        .accessibilityIdentifier("sleep-mode.end-session")
        .onAppear {
            Haptics.prepare(.medium)
            Haptics.prepare(.heavy)
        }
        .onDisappear {
            feedbackTask?.cancel()
        }
    }

    private var isHolding: Bool {
        holdBeganAt != nil
    }

    private func holdSurface(progress: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        return ZStack(alignment: .leading) {
            shape
                .fill(Color.white.opacity(0.08))

            GeometryReader { geometry in
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                KoalaTheme.teal.opacity(0.34),
                                KoalaTheme.sky.opacity(0.54)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geometry.size.width * progress)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            holdLabel
        }
        .clipShape(shape)
        .frame(height: 60)
        .overlay {
            shape.stroke(
                isHolding ? KoalaTheme.teal.opacity(0.65) : Color.white.opacity(0.14),
                lineWidth: 1
            )
        }
        .shadow(color: Color.black.opacity(0.18), radius: 14, y: 8)
    }

    private var holdLabel: some View {
        HStack(spacing: 12) {
            Image(systemName: didCommit ? "checkmark" : "stop.fill")
                .font(KoalaTypography.system(size: 14, weight: .heavy))
                .foregroundStyle(isHolding ? KoalaTheme.nightDeep : Color(hex: 0xd9e0ff))
                .frame(width: 36, height: 36)
                .background(
                    isHolding ? KoalaTheme.teal : Color.white.opacity(0.10),
                    in: Circle()
                )
                .contentTransition(.symbolEffect(.replace))

            Text(isHolding ? "Keep holding…" : "Hold to end sleep")
                .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .contentTransition(.opacity)

            Spacer(minLength: 0)

            if !isHolding {
                Image(systemName: "hand.tap.fill")
                    .font(KoalaTypography.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xaab1da))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 12)
    }

    private func progress(at date: Date) -> CGFloat {
        guard let holdBeganAt else { return releasedProgress }
        let elapsed = date.timeIntervalSince(holdBeganAt)
        return CGFloat(min(max(elapsed / holdDuration, 0), 1))
    }

    private func handlePressingChanged(_ pressing: Bool) {
        if pressing {
            beginHold()
        } else if !didCommit {
            cancelHold()
        }
    }

    private func beginHold() {
        guard holdBeganAt == nil, !didCommit else { return }
        releasedProgress = 0
        holdBeganAt = Date()

        Haptics.impact(.medium)
        startMidpointFeedback()
    }

    private func startMidpointFeedback() {
        feedbackTask?.cancel()
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(
                nanoseconds: UInt64(holdDuration * 0.55 * 1_000_000_000)
            )
            guard !Task.isCancelled, isHolding, !didCommit else { return }
            Haptics.impact(.light)
            Haptics.prepare(.heavy)
        }
    }

    private func cancelHold() {
        let progressAtRelease = progress(at: Date())
        holdBeganAt = nil
        feedbackTask?.cancel()
        feedbackTask = nil
        releasedProgress = progressAtRelease
        Haptics.impact(.light)

        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            releasedProgress = 0
        }
    }

    private func completeHold() {
        guard !didCommit else { return }
        feedbackTask?.cancel()
        feedbackTask = nil
        holdBeganAt = nil
        releasedProgress = 1
        didCommit = true
        Haptics.impact(.heavy)
        onCommit()
    }
}

private struct SleepSessionSoundMonitor: View {
    let recorderState: SleepAudioRecorderState
    @ObservedObject var meter: SleepAudioLiveMeter

    /// The graph intentionally trails the microphone slightly. That gives the
    /// renderer a future sample to interpolate toward instead of snapping to
    /// each new measurement as it arrives.
    private let renderDelay: TimeInterval = 0.32

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: 1.0 / 60.0,
                paused: recorderState != .recording
            )
        ) { timeline in
            let snapshot = meter.snapshot
            let displayedAt = timeline.date.addingTimeInterval(-renderDelay)
            let displayedSample = interpolatedMeterSample(
                in: snapshot.samples,
                at: displayedAt
            )
            let displayedLevel = displayedSample?.level ?? snapshot.level

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 9) {
                    if recorderState == .recording {
                        PulseDot()
                    } else {
                        Circle()
                            .fill(.white.opacity(0.24))
                            .frame(width: 8, height: 8)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Room sound")
                            .font(KoalaTypography.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                        Text(statusLabel(for: displayedLevel))
                            .font(KoalaTypography.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xaab1da))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }

                SleepSessionLineWave(
                    samples: snapshot.samples,
                    renderDate: timeline.date,
                    renderDelay: renderDelay,
                    isActive: recorderState == .recording
                )
                .frame(maxWidth: .infinity)
                .frame(height: 68)
                .allowsHitTesting(false)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Live room sound")
            .accessibilityValue(statusLabel(for: displayedLevel))
            .accessibilityIdentifier("sleep-mode.db-level")
        }
    }

    private func statusLabel(for level: Double) -> String {
        guard recorderState == .recording else { return recorderState.label }
        switch level {
        case ..<0.18: return "Quiet"
        case ..<0.48: return "Low"
        case ..<0.78: return "Active"
        default: return "Loud"
        }
    }
}

private struct SleepSessionLineWave: View {
    let samples: [SleepAudioMeterSample]
    let renderDate: Date
    let renderDelay: TimeInterval
    let isActive: Bool

    private let visibleDuration: TimeInterval = 6
    private let pointCount = 96
    private let quietLevel = 0.035

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let levels = renderedLevels
            guard levels.count > 1 else { return }

            let width = max(size.width, 1)
            let height = max(size.height, 1)
            let points = wavePoints(levels: levels, size: size)
            let line = smoothPath(points)
            let area = fillPath(from: line, points: points, height: height)

            let currentLevel = CGFloat(min(max(levels.last ?? quietLevel, 0), 1))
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

            if let tip = points.last {
                let diameter = 4 + currentLevel * 5
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: tip.x - diameter / 2,
                            y: tip.y - diameter / 2,
                            width: diameter,
                            height: diameter
                        )
                    ),
                    with: .color(KoalaTheme.teal.opacity(0.82))
                )
            }
        }
        .accessibilityHidden(true)
    }

    private var renderedLevels: [Double] {
        guard !samples.isEmpty else {
            return Array(repeating: quietLevel, count: pointCount)
        }

        let endDate = (isActive ? renderDate : samples.last?.timestamp ?? renderDate)
            .addingTimeInterval(isActive ? -renderDelay : 0)
        let startDate = endDate.addingTimeInterval(-visibleDuration)
        let interpolated = interpolatedLevels(from: startDate, through: endDate)
        let forward = lowPass(interpolated, factor: 0.24)
        let backward = Array(lowPass(forward.reversed(), factor: 0.18).reversed())
        return weightedAverage(backward)
    }

    private func interpolatedLevels(from startDate: Date, through endDate: Date) -> [Double] {
        let firstTimestamp = samples[0].timestamp
        var sampleIndex = 0

        return (0..<pointCount).map { pointIndex in
            let progress = Double(pointIndex) / Double(max(pointCount - 1, 1))
            let targetDate = startDate.addingTimeInterval(
                endDate.timeIntervalSince(startDate) * progress
            )

            guard targetDate >= firstTimestamp else { return quietLevel }

            while sampleIndex + 1 < samples.count,
                  samples[sampleIndex + 1].timestamp < targetDate {
                sampleIndex += 1
            }

            let lower = samples[sampleIndex]
            guard sampleIndex + 1 < samples.count else {
                return max(lower.level, quietLevel)
            }

            let upper = samples[sampleIndex + 1]
            let interval = upper.timestamp.timeIntervalSince(lower.timestamp)
            guard interval > 0 else { return max(upper.level, quietLevel) }
            let blend = min(
                max(targetDate.timeIntervalSince(lower.timestamp) / interval, 0),
                1
            )
            let level = lower.level + (upper.level - lower.level) * blend
            return min(max(level, quietLevel), 1)
        }
    }

    private func wavePoints(levels: [Double], size: CGSize) -> [CGPoint] {
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let baseline = height * 0.76
        let topInset = height * 0.13
        let range = baseline - topInset
        let divisor = max(levels.count - 1, 1)

        return levels.enumerated().map { index, level in
            let progress = Double(index) / Double(divisor)
            let eased = pow(min(max(level, 0), 1), 0.68)
            let value = min(max(eased * 0.92 + 0.018, 0), 1)
            let x = width * CGFloat(progress)
            let y = baseline - CGFloat(value) * range
            return CGPoint(x: x, y: y)
        }
    }

    private func lowPass<S: Sequence>(_ levels: S, factor: Double) -> [Double]
    where S.Element == Double {
        let values = Array(levels)
        guard !values.isEmpty else { return [] }

        var previous = values[0]
        return values.map { value in
            previous += (value - previous) * factor
            return previous
        }
    }

    private func weightedAverage(_ levels: [Double]) -> [Double] {
        guard levels.count > 4 else { return levels }
        let weights = [1.0, 2.0, 3.0, 2.0, 1.0]
        return levels.indices.map { index in
            var weightedSum = 0.0
            var weightSum = 0.0
            for offset in -2...2 {
                let sampleIndex = min(max(index + offset, 0), levels.count - 1)
                let weight = weights[offset + 2]
                weightedSum += levels[sampleIndex] * weight
                weightSum += weight
            }
            return weightedSum / weightSum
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

private func interpolatedMeterSample(
    in samples: [SleepAudioMeterSample],
    at date: Date
) -> SleepAudioMeterSample? {
    guard let first = samples.first, let last = samples.last else { return nil }
    guard date > first.timestamp else { return first }
    guard date < last.timestamp else { return last }

    var lowerIndex = 0
    for upperIndex in 1..<samples.count {
        if samples[upperIndex].timestamp >= date {
            let lower = samples[lowerIndex]
            let upper = samples[upperIndex]
            let interval = upper.timestamp.timeIntervalSince(lower.timestamp)
            guard interval > 0 else { return upper }
            let blend = min(
                max(date.timeIntervalSince(lower.timestamp) / interval, 0),
                1
            )
            return SleepAudioMeterSample(
                timestamp: date,
                level: lower.level + (upper.level - lower.level) * blend,
                decibels: lower.decibels + (upper.decibels - lower.decibels) * blend
            )
        }
        lowerIndex = upperIndex
    }

    return last
}

#if DEBUG && SHOW_SLEEP_DEBUG_PANEL
private struct SleepSessionDebugPanel: View {
    @Binding var isExpanded: Bool
    let session: ActiveSleepSession
    let recorderState: SleepAudioRecorderState
    let samples: [SleepAudioSample]
    @ObservedObject var meter: SleepAudioLiveMeter

    private let chartCapacity = 200

    private var liveLevel: Double {
        meter.snapshot.level
    }

    /// Rolling history of the live mic level from the recorder (newest last).
    private var levelHistory: [Double] {
        meter.snapshot.samples.map(\.level)
    }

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
                            .font(KoalaTypography.style(.caption, weight: .bold))
                        Text("DEBUG sleep state")
                            .font(KoalaTypography.style(.caption, weight: .semibold))
                        Spacer()
                        Text(recorderState.label)
                            .font(KoalaTypography.style(.caption2, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.54))
                            .lineLimit(1)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(KoalaTypography.style(.caption2, weight: .bold))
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
                                .font(KoalaTypography.style(.caption2).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(2)
                                .minimumScaleFactor(0.82)
                        }

                        if !samples.isEmpty {
                            Divider().overlay(.white.opacity(0.1)).padding(.vertical, 2)
                            Text("Recent samples")
                                .font(KoalaTypography.style(.caption2, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.5))
                            ForEach(Array(samples.suffix(6).reversed())) { sample in
                                Text(sampleLogLine(sample))
                                    .font(
                                        KoalaTypography.system(size: 10)
                                            .monospacedDigit()
                                    )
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
                .font(KoalaTypography.system(size: 11, weight: .bold))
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
        .font(KoalaTypography.style(.caption2))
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
            .font(KoalaTypography.system(size: size, weight: .heavy, design: .rounded))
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
