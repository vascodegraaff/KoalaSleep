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

struct SleepView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @StateObject private var reminders = ReminderService()
    @State private var quality = 78.0
    @State private var disturbances = 1
    @State private var selectedFactors: Set<SleepFactor> = []
    @State private var note = ""
    @State private var manualBedtime = Calendar.current.date(byAdding: .hour, value: -8, to: Date()) ?? Date()
    @State private var manualWake = Date()
    @State private var showingManualLog = false
    @State private var timerMinutes = 45.0
    @State private var showingSleepMode = false
    @State private var showingPlacementReminder = false

    private var isSelectedSoundPlaying: Bool {
        sleepSoundPlayer.isPlaying && sleepSoundPlayer.currentSoundID == store.selectedSoundID
    }

    private var wakeBinding: Binding<Date> {
        Binding(
            get: { store.alarmSettings.wakeDate },
            set: { store.setWakeTime($0) }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Sleep",
                        title: store.activeSession == nil ? "Tonight setup" : "Sleep session",
                        subtitle: store.activeSession == nil ? "Start tracking, set the smart alarm, choose a routine, and save local sleep audio plus microphone-informed estimates after wake-up." : "Koala is timing this sleep window, recording local audio, and sampling microphone metrics when available.",
                        symbol: "bed.double.fill"
                    )

                    sessionPanel
                    logPanel
                    manualLogToggle

                    if showingManualLog {
                        manualLogPanel
                    }

                    alarmPanel
                    routinePanel
                    guidedPlanPanel
                    soundscapePanel
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Sleep")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Remember", isPresented: $showingPlacementReminder) {
                Button("Cancel", role: .cancel) { }
                Button("OK") {
                    beginSleepMode()
                }
            } message: {
                Text("Place the device near your bed. Keep the charger connected.")
            }
            .fullScreenCover(isPresented: $showingSleepMode) {
                SleepModeView(isPresented: $showingSleepMode) { _ in
                    finishSleepSession()
                }
                .environmentObject(store)
                .environmentObject(audioRecorder)
                .environmentObject(sleepSoundPlayer)
            }
        }
    }

    private var sessionPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.activeSession == nil ? "Start tonight" : "In progress")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(store.activeSession == nil ? "Capture the sleep window; local audio playback and sound features help summarize snoring, talking, and phases." : audioRecorder.state.detail)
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
                startOrOpenSleepMode()
            } label: {
                Label(store.activeSession == nil ? "Start sleep" : "Open sleep mode", systemImage: store.activeSession == nil ? "moon.zzz.fill" : "bed.double.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(store.activeSession == nil ? KoalaTheme.teal : KoalaTheme.lavender)
        }
        .padding(18)
        .koalaPanel()
    }

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Sleep notes")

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

    private var manualLogToggle: some View {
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

    private var alarmPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wake alarm")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text("Ring at your wake time, with optional smart-window nudges.")
                        .font(.callout)
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
                Toggle("", isOn: $store.alarmSettings.isEnabled)
                    .labelsHidden()
                    .tint(KoalaTheme.teal)
            }

            DatePicker("Wake time", selection: wakeBinding, displayedComponents: .hourAndMinute)
                .datePickerStyle(.compact)
                .tint(KoalaTheme.teal)

            Toggle("Smart wake window", isOn: Binding(
                get: { store.alarmSettings.smartWakeEnabled },
                set: { isOn in
                    store.alarmSettings.smartWakeEnabled = isOn
                    if isOn && store.alarmSettings.smartWindowMinutes == 0 {
                        store.alarmSettings.smartWindowMinutes = 25
                    }
                }
            ))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(KoalaTheme.primaryText)
            .tint(KoalaTheme.teal)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Wake window")
                    Spacer()
                    Text(store.alarmSettings.smartWakeEnabled ? "\(store.alarmSettings.smartWindowMinutes)m" : "Off")
                        .foregroundStyle(KoalaTheme.teal)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
                Slider(value: Binding(
                    get: { Double(max(5, store.alarmSettings.smartWindowMinutes)) },
                    set: { store.alarmSettings.smartWindowMinutes = Int($0.rounded()) }
                ), in: 5...45, step: 5)
                .tint(KoalaTheme.teal)
                .disabled(!store.alarmSettings.smartWakeEnabled)
                .opacity(store.alarmSettings.smartWakeEnabled ? 1 : 0.45)
            }

            Button {
                Task {
                    // Schedule the evening wind-down nudge AND the morning gentle
                    // wake alarm for the current wake settings.
                    await reminders.scheduleBedtimeReminder(for: store.alarmSettings)
                    await reminders.scheduleWakeAlarm(store.alarmSettings)
                }
            } label: {
                Label(reminderButtonTitle, systemImage: "bell.badge.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(KoalaTheme.amber)

            Text("Gentle wake sends notifications across your wake window. iOS can't guarantee a loud alarm in the background, so keep a backup alarm for must-wake mornings.")
                .font(.caption)
                .foregroundStyle(KoalaTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .koalaPanel()
    }

    private var routinePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Wind-down")
            ForEach(store.habits) { habit in
                SleepHabitRow(habit: habit) {
                    store.toggleHabit(habit)
                }
            }
        }
    }

    private var guidedPlanPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Guided plan")
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.amber)
                    .frame(width: 42, height: 42)
                    .background(KoalaTheme.amber.opacity(0.14))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("7-night wind-down reset")
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text("A gentle plan that adjusts one evening habit at a time.")
                        .font(.subheadline)
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
        }
        .padding(18)
        .koalaPanel()
    }

    private var soundscapePanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionTitle("Sleep sounds")

            HStack(spacing: 16) {
                Image(systemName: store.selectedSound.symbol)
                    .font(.title)
                    .foregroundStyle(store.selectedSound.tint)
                    .frame(width: 64, height: 64)
                    .background(store.selectedSound.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text(store.selectedSound.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(store.selectedSound.detail)
                        .font(.callout)
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Sleep timer")
                    Spacer()
                    Text("\(Int(timerMinutes))m")
                        .foregroundStyle(KoalaTheme.teal)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
                Slider(value: $timerMinutes, in: 15...120, step: 5)
                    .tint(KoalaTheme.teal)
            }

            Button {
                if isSelectedSoundPlaying {
                    sleepSoundPlayer.stop()
                } else {
                    sleepSoundPlayer.play(store.selectedSound, durationMinutes: timerMinutes)
                }
            } label: {
                Label(isSelectedSoundPlaying ? "Pause timer" : "Start timer", systemImage: isSelectedSoundPlaying ? "pause.fill" : "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(isSelectedSoundPlaying ? KoalaTheme.amber : KoalaTheme.teal)
            .disabled(store.selectedSoundID == KoalaSeedData.noSoundscapeID)

            if let message = sleepSoundPlayer.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(KoalaTheme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                ForEach(KoalaSeedData.soundscapes) { soundscape in
                    SleepSoundscapeRow(
                        soundscape: soundscape,
                        isSelected: soundscape.id == store.selectedSoundID,
                        isLocked: false
                    ) {
                        store.selectSound(soundscape)
                        timerMinutes = max(15, Double(soundscape.minutes))
                        if sleepSoundPlayer.isPlaying {
                            sleepSoundPlayer.play(soundscape, durationMinutes: timerMinutes)
                        }
                    }
                }
            }
        }
        .padding(18)
        .koalaPanel()
    }

    private var reminderButtonTitle: String {
        switch reminders.state {
        case .scheduled: "Reminders & gentle wake set"
        case .denied: "Notifications blocked"
        case .failed: "Try reminders again"
        case .idle: "Schedule reminders & gentle wake"
        }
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
        await reminders.scheduleWakeAlarm(store.alarmSettings)
        sleepSoundPlayer.play(store.selectedSound, durationMinutes: Double(store.selectedSound.minutes))
    }

    private func startOrOpenSleepMode() {
        if store.activeSession == nil {
            showingPlacementReminder = true
        } else {
            showingSleepMode = true
            resumeMicrophoneSamplingIfNeeded()
        }
    }

    private func beginSleepMode() {
        store.startSleep()
        showingSleepMode = true
        sleepSoundPlayer.play(store.selectedSound, durationMinutes: Double(store.selectedSound.minutes))
        Task {
            await audioRecorder.start()
        }
        // Arm tonight's gentle wake alarm for the configured wake time.
        Task {
            await reminders.scheduleWakeAlarm(store.alarmSettings)
        }
    }

    private func resumeMicrophoneSamplingIfNeeded() {
        guard audioRecorder.state == .idle else { return }
        Task {
            await audioRecorder.start()
        }
    }

    private func finishSleepSession() {
        // Session ended — clear pending wake-alarm nudges.
        reminders.cancelWakeAlarm()
        sleepSoundPlayer.stop()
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

private struct SleepHabitRow: View {
    let habit: RoutineHabit
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: habit.symbol)
                    .font(.headline)
                    .foregroundStyle(habit.tint)
                    .frame(width: 42, height: 42)
                    .background(habit.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(habit.title)
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(habit.detail)
                        .font(.subheadline)
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(spacing: 5) {
                    Image(systemName: habit.isDone() ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(habit.isDone() ? KoalaTheme.moss : KoalaTheme.mutedText)
                    Text("\(habit.streak)d")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(KoalaTheme.mutedText)
                }
            }
            .padding(16)
            .koalaPanel(radius: 18)
        }
        .buttonStyle(.plain)
    }
}

private struct SleepSoundscapeRow: View {
    let soundscape: Soundscape
    let isSelected: Bool
    let isLocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: soundscape.symbol)
                    .font(.headline)
                    .foregroundStyle(soundscape.tint)
                    .frame(width: 42, height: 42)
                    .background(soundscape.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(soundscape.title)
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(soundscape.detail)
                        .font(.subheadline)
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: isLocked ? "lock.fill" : isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isLocked ? KoalaTheme.amber : isSelected ? KoalaTheme.moss : KoalaTheme.mutedText)
            }
            .padding(16)
            .koalaPanel(radius: 18)
        }
        .buttonStyle(.plain)
    }
}

struct SleepModeView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var audioRecorder: SleepAudioRecorder
    @EnvironmentObject private var sleepSoundPlayer: SleepSoundPlayer
    @Binding var isPresented: Bool
    /// Called when the user ends the session, passing the quality they rated in the
    /// morning summary so the saved night reflects real input.
    let onEndSleep: (Int) -> Void

    @State private var showMorning = false
    @State private var endSnapshot: Date?
    @State private var showingWakePicker = false
    @State private var showingSoundPicker = false
    @State private var didAutoWake = false
    @State private var morningQuality: Double = 70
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

    private enum AlarmPhase { case idle, ringing, snoozing }

    /// Ticks once a second so Sleep Mode can fire the in-app alarm at wake time even
    /// when the app is foregrounded (where a local notification alone is unreliable).
    private let wakeTicker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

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
        .sheet(isPresented: $showingSoundPicker) {
            soundSelectionSheet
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
        .onReceive(wakeTicker) { _ in
            checkForWakeAlarm()
            // While the alarm is ringing, pulse a haptic and auto-snooze if ignored too long.
            if alarmPhase == .ringing {
                ringPulse += 1
                if store.alarmSettings.hapticsEnabled, ringPulse.isMultiple(of: 2) {
                    Haptics.impact(.heavy)
                }
                if
                    let ringStartedAt,
                    let autoSnoozeDuration = store.alarmSettings.autoSnoozeDuration,
                    Date().timeIntervalSince(ringStartedAt) >= autoSnoozeDuration
                {
                    snoozeAlarm()
                }
            }
        }
        .onAppear {
            checkForWakeAlarm()
            if store.activeSession != nil && !sleepSoundPlayer.isPlaying {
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
        commitEnd(triggerHaptic: false)
        onEndSleep(Int(morningQuality))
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

                soundSelectorButton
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
        LinearGradient(
            stops: [
                .init(color: Color(hex: 0x0b0f2e), location: 0),
                .init(color: Color(hex: 0x161b48), location: 0.40),
                .init(color: Color(hex: 0x222a63), location: 0.72),
                .init(color: Color(hex: 0x2a3170), location: 1.0)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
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

    private var soundSelectorButton: some View {
        Button {
            showingSoundPicker = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: store.selectedSound.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(store.selectedSound.tint)

                Text("Sleep Aid")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)

                Spacer(minLength: 10)

                Text(store.selectedSound.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(hex: 0xaab1da))
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Color(hex: 0xaab1da))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .koalaGlass(in: Capsule(), interactive: true)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Sleep aid")
        .accessibilityValue(store.selectedSound.title)
        .accessibilityHint("Opens sound selection.")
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
            showingSoundPicker = false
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

    // MARK: - Alarm display (tap to edit)

    private var alarmSection: some View {
        VStack(spacing: 14) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    showingWakePicker.toggle()
                }
            } label: {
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

                        Capsule()
                            .fill(Color(hex: 0xcdd6ff).opacity(0.5))
                            .frame(width: 150, height: 2)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Wake alarm")
            .accessibilityValue(alarmWindowText)
            .accessibilityHint("Shows or hides the wake time picker.")

            if showingWakePicker {
                wakePickerPanel
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var wakePickerPanel: some View {
        DatePicker("Wake time", selection: wakeBinding, displayedComponents: .hourAndMinute)
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .frame(height: 138)
            .clipped()
            .tint(KoalaTheme.iris)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .koalaGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityLabel("Wake time")
            .accessibilityValue(store.alarmSettings.formattedWakeTime)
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
    }

    // MARK: - Alarm ringing / snoozing screen

    private var alarmScreen: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Color(hex: 0x0b1437), location: 0),
                    .init(color: Color(hex: 0x1f3a6b), location: 0.45),
                    .init(color: Color(hex: 0x3f6aa6), location: 0.80),
                    .init(color: Color(hex: 0x6c9bcf), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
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
        let end = endSnapshot ?? Date()
        let elapsed = max(0, end.timeIntervalSince(start))
        // Derive the deep-sleep preview from the rating the user is setting, so the
        // morning summary stays internally consistent and matches the saved night.
        let score = Int(morningQuality)
        let deepLabel = previewDeepLabel(start: start, end: end, quality: score)

        return ZStack {
            LinearGradient(
                colors: [Color(hex: 0xff9e6d), Color(hex: 0xffc488), Color(hex: 0xffe1b4), Color(hex: 0xfff4e2)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.95), Color(hex: 0xffd682).opacity(0.25), .clear],
                                center: .center, startRadius: 2, endRadius: 95
                            )
                        )
                        .frame(width: 200, height: 200)
                    Image("KoalaCharacterSitting")
                        .resizable().scaledToFit()
                        .frame(width: 168, height: 168)
                }
                .padding(.bottom, 6)

                Text("Good morning!")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4a3019))

                (Text("\(store.alarmSettings.mascotName) tracked ")
                    .foregroundStyle(Color(hex: 0x7a5836))
                 + Text(elapsed.koalaDurationLabel)
                    .foregroundStyle(Color(hex: 0x4a3019))
                 + Text(" of sleep ")
                    .foregroundStyle(Color(hex: 0x7a5836))
                 + Text(Image(systemName: "moon.fill"))
                    .foregroundStyle(Color(hex: 0x7a5836)))
                    .font(.system(size: 17, weight: .heavy))
                    .padding(.top, 8)

                HStack(spacing: 14) {
                    morningStat(value: "\(Int(morningQuality))", label: "Sleep score")
                    morningStat(value: deepLabel, label: "Deep sleep")
                }
                .padding(.top, 24)
                .padding(.horizontal, 30)

                qualityRater
                    .padding(.top, 18)
                    .padding(.horizontal, 30)
                    .onChange(of: morningQuality) { _, newValue in
                        // If the session was already saved on Stop, keep the saved night's
                        // rating in sync as the user adjusts the slider.
                        if store.activeSession == nil {
                            store.updateLatestNightQuality(Int(newValue))
                        }
                    }

                Button {
                    alarmPlayer.stop()
                    // Save now only if it wasn't already saved on Stop (manual swipe-to-end).
                    if store.activeSession != nil {
                        onEndSleep(Int(morningQuality))
                    }
                    isPresented = false
                } label: {
                    Text("See full stats")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(KoalaTheme.iris)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .shadow(color: KoalaTheme.iris.opacity(0.4), radius: 18, y: 10)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 30)
                .padding(.top, 20)

                // Resume is only meaningful while the session is still active (manual end);
                // after Stop has saved the night, you're awake and there's nothing to resume.
                if store.activeSession != nil {
                    Button {
                        alarmPlayer.stop()
                        endSnapshot = nil
                        withAnimation(commitAnimation) {
                            showMorning = false
                        }
                    } label: {
                        Text("Resume session")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(Color(hex: 0x8a6740))
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 40)
        }
    }

    /// Lets the user rate how they actually slept before saving, so the persisted
    /// night reflects real input rather than only Koala's estimate.
    private var qualityRater: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How did you sleep?")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Color(hex: 0x7a5836))
            HStack(spacing: 14) {
                Slider(value: $morningQuality, in: 1...100, step: 1)
                    .tint(KoalaTheme.iris)
                Text("\(Int(morningQuality))")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4a3019))
                    .monospacedDigit()
                    .frame(width: 42, alignment: .trailing)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 18)
        .background(Color.white.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func morningStat(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x4a3019))
            Text(label)
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(Color(hex: 0x8a6740))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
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

    private func commitEnd(triggerHaptic: Bool = true) {
        guard !showMorning else { return }
        endSnapshot = Date()
        morningQuality = Double(currentSleepQuality) // seed the rating with Koala's estimate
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
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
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
        store.setWakeTime(Date().addingTimeInterval(8 * 60 * 60))
        store.startSleep(at: Date().addingTimeInterval(-42 * 60))
        _store = StateObject(wrappedValue: store)
    }

    var body: some View {
        SleepModeView(isPresented: $isPresented) { quality in
            store.finishSleep(
                quality: quality,
                disturbances: 1,
                factors: [],
                note: "Preview session."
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
