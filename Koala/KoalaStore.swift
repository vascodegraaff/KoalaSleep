import Foundation

@MainActor
final class KoalaStore: ObservableObject {
    nonisolated static let maximumLives = 5

    @Published private(set) var nights: [SleepNight]
    @Published private(set) var habits: [RoutineHabit]
    @Published private(set) var activeSession: ActiveSleepSession?
    @Published private(set) var selectedSoundID: String
    @Published private(set) var onboardingComplete: Bool
    @Published private(set) var microphonePermissionGranted: Bool
    @Published private(set) var notificationPermissionGranted: Bool
    @Published private(set) var sleepProfile: SleepProfile
    @Published private(set) var lives: Int
    @Published var alarmSettings: AlarmSettings {
        didSet { save() }
    }

    private let defaults: UserDefaults
    private let storageKey = "koala.persisted-state.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if
            let data = defaults.data(forKey: storageKey),
            let state = try? JSONDecoder().decode(PersistedState.self, from: data)
        {
            let migratedNights = state.nights.map(Self.normalizedNight)
            let realNights = migratedNights.filter { !Self.legacyDemoNightNotes.contains($0.note) }
            let removedLegacyDemoNights = realNights.count != migratedNights.count
            let loadedHabits = removedLegacyDemoNights
                ? state.habits.map(Self.resetHabitProgress)
                : state.habits.map(Self.normalizedHabitProgress)

            nights = realNights
            habits = loadedHabits
            activeSession = state.activeSession
            alarmSettings = state.alarmSettings
            selectedSoundID = state.selectedSoundID
            onboardingComplete = state.onboardingComplete
            microphonePermissionGranted = state.microphonePermissionGranted
            notificationPermissionGranted = state.notificationPermissionGranted
            sleepProfile = state.sleepProfile
            lives = Self.normalizedLives(state.lives ?? Self.maximumLives)
            if realNights != state.nights
                || loadedHabits != state.habits
                || state.lives != lives {
                save()
            }
        } else {
            // New users start with a clean slate: no demo sleep history and no
            // fabricated starter habit progress.
            nights = []
            habits = KoalaSeedData.habits
            activeSession = nil
            alarmSettings = AlarmSettings()
            selectedSoundID = KoalaSeedData.freeSoundscapeID
            onboardingComplete = false
            microphonePermissionGranted = false
            notificationPermissionGranted = false
            sleepProfile = SleepProfile()
            lives = Self.maximumLives
            save()
        }

        // Abandoned-session reconciliation is deliberately deferred to ContentView.
        // AlarmKit may be opening the app into a wake mission, in which case the active
        // session must survive long enough for the wake flow to finish and save it.
    }

    /// Entry point used by `KoalaApp`. In production this is just `KoalaStore()`. When the
    /// `figma-app-flow` screenshot harness drives the app (`-KOALA_UITEST`), it builds the
    /// store against an isolated, freshly-cleared UserDefaults suite so each run starts from
    /// a deterministic slate that never touches the real user's data — then optionally seeds
    /// demo nights and marks onboarding complete based on the launch flags.
    static func makeForLaunch() -> KoalaStore {
        guard AppConfiguration.isUITest else { return KoalaStore() }

        let suiteName = "koala.uitest"
        let suite = UserDefaults(suiteName: suiteName) ?? .standard
        suite.removePersistentDomain(forName: suiteName)

        let store = KoalaStore(defaults: suite)
        if AppConfiguration.seedDemo { store.seedDemoData() }
        if AppConfiguration.skipOnboarding { store.onboardingComplete = true }
        if let lives = AppConfiguration.homeLivesSnapshot {
            store.lives = Self.normalizedLives(lives)
        }
        if AppConfiguration.activeSleepSnapshot {
            store.startSleep()
        }
        return store
    }

    /// Deterministic sample history for screenshots: ten recent nights with a spread of
    /// quality scores so every data-driven surface (score bands, trends, stages, streaks,
    /// challenges) renders fully populated. Dates are anchored to the morning wake day so
    /// labels like "Today" and the week strip read naturally.
    private func seedDemoData() {
        let calendar = Calendar.current
        // A coherent ten-night history, newest first. Duration, timing, quality,
        // disturbances, and factors move together loosely without looking synthetic.
        let plan: [(
            quality: Int,
            disturbances: Int,
            bedtimeHour: Int,
            bedtimeMinute: Int,
            wakeHour: Int,
            wakeMinute: Int,
            factors: [SleepFactor],
            note: String
        )] = [
            (86, 1, 23, 4, 7, 8, [.exercise, .sunlight], "Read before bed and woke up feeling clear."),
            (72, 2, 23, 31, 6, 49, [.screenTime], "Stayed on my phone later than planned."),
            (90, 1, 23, 6, 7, 12, [.exercise], "Cool room and an early wind-down helped."),
            (79, 1, 23, 27, 7, 3, [.sunlight], "A steady night with one brief wake-up."),
            (88, 0, 23, 8, 7, 16, [.exercise, .sunlight], "Fell asleep quickly after an active day."),
            (62, 3, 0, 2, 6, 55, [.lateMeal, .stress], "Late dinner and a busy mind shortened the night."),
            (81, 1, 23, 20, 7, 5, [.sunlight], "Routine felt normal and sleep stayed mostly calm."),
            (75, 2, 23, 42, 7, 19, [.screenTime], "A late show pushed bedtime back."),
            (91, 0, 22, 58, 7, 11, [.exercise, .sunlight], "Long, quiet night after an outdoor day."),
            (58, 3, 0, 14, 6, 48, [.caffeine, .lateMeal], "Coffee and a late meal made it hard to settle.")
        ]

        for (offset, entry) in plan.enumerated() {
            let wakeDay = calendar.date(
                byAdding: .day,
                value: -offset,
                to: calendar.startOfDay(for: Date())
            ) ?? Date()
            let wakeTime = calendar.date(
                bySettingHour: entry.wakeHour,
                minute: entry.wakeMinute,
                second: 0,
                of: wakeDay
            ) ?? wakeDay
            var bedtime = calendar.date(
                bySettingHour: entry.bedtimeHour,
                minute: entry.bedtimeMinute,
                second: 0,
                of: wakeDay
            ) ?? wakeDay
            if bedtime >= wakeTime {
                bedtime = calendar.date(byAdding: .day, value: -1, to: bedtime) ?? bedtime
            }
            addManualNight(
                bedtime: bedtime,
                wakeTime: wakeTime,
                quality: entry.quality,
                disturbances: entry.disturbances,
                factors: Set(entry.factors),
                note: entry.note
            )
        }

        // Light up a couple of routine streaks so the Profile / challenges surfaces look alive.
        for habit in habits.prefix(2) { toggleHabit(habit) }
    }

    var lastNight: SleepNight? {
        nights.max(by: Self.isOlder)
    }

    var recentNights: [SleepNight] {
        Array(nights.sorted(by: Self.isOlder).suffix(7))
    }

    /// Nights ordered newest-first for surfaces that summarize recent sleep history.
    var nightsNewestFirst: [SleepNight] {
        nights.sorted(by: Self.isNewer)
    }

    /// Consecutive calendar days (ending at the most recent logged night) that have a night.
    var nightStreak: Int {
        let calendar = Calendar.current
        let loggedDays = Set(nights.map { $0.sleepDay(calendar: calendar) })
        guard let latest = loggedDays.max() else { return 0 }

        var streak = 0
        var cursor = latest
        while loggedDays.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    var selectedSound: Soundscape {
        KoalaSeedData.soundscapes.first { $0.id == selectedSoundID } ?? KoalaSeedData.soundscapes[0]
    }

    var insights: SleepInsights {
        let sample = recentNights
        let averageHours = sample.isEmpty ? 0 : sample.map(\.hours).reduce(0, +) / Double(sample.count)
        let averageQuality = sample.isEmpty ? 0 : Double(sample.map(\.quality).reduce(0, +)) / Double(sample.count)
        let completedToday = habits.filter { $0.isDone() }.count

        let bedtimeMinutes = sample.map { night in
            let components = Calendar.current.dateComponents([.hour, .minute], from: night.bedtime)
            let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            return minutes < 12 * 60 ? minutes + 24 * 60 : minutes
        }
        let consistency = Self.averageDriftMinutes(bedtimeMinutes)
        let bestFactor = Self.bestFactor(in: sample)

        return SleepInsights(
            averageHours: averageHours,
            averageQuality: averageQuality,
            consistencyMinutes: consistency,
            bestFactor: bestFactor,
            completedHabitsToday: completedToday,
            totalHabits: habits.count
        )
    }

    func startSleep(at date: Date = Date()) {
        // Every new night starts silently. Sleep sounds are opt-in for the current
        // session so a previously saved selection never surprises the user at bedtime.
        selectedSoundID = KoalaSeedData.noSoundscapeID
        activeSession = ActiveSleepSession(startDate: date)
        save()
    }

    func finishSleep(
        quality: Int,
        disturbances: Int,
        factors: Set<SleepFactor>,
        note: String,
        audioSamples: [SleepAudioSample] = [],
        audioRecording: SleepAudioRecording? = nil
    ) {
        guard let activeSession else { return }
        let now = Date()
        let phaseSource: SleepPhaseSource = audioSamples.isEmpty ? .sleepWindowEstimate : .koalaAudioEstimate
        let analysis = SleepPhaseAnalyzer.phaseAnalysis(
            bedtime: activeSession.startDate,
            wakeTime: now,
            quality: quality,
            disturbances: disturbances,
            audioSamples: audioSamples,
            source: phaseSource
        )
        let soundEvents = SleepSoundEventAnalyzer.events(
            bedtime: activeSession.startDate,
            wakeTime: now,
            audioSamples: audioSamples
        )
        let night = SleepNight(
            date: Self.sleepDay(for: now),
            bedtime: activeSession.startDate,
            wakeTime: now,
            quality: quality,
            disturbances: disturbances,
            factors: Array(factors).sorted { $0.label < $1.label },
            note: note,
            source: .phone,
            phaseSegments: analysis.phaseSegments,
            sleepEpochs: analysis.epochs,
            audioSamples: audioSamples,
            soundEvents: soundEvents,
            audioRecording: audioRecording
        )
        nights.append(night)
        self.activeSession = nil
        save()
    }

    /// Saves an active session that was never ended through the UI — the app was
    /// force-quit, killed by iOS overnight, or backgrounded and reopened after the
    /// wake time — so the night's data is never lost. A session that is still
    /// plausibly in progress (before its wake time) is left active so the user can
    /// reopen Sleep Mode and end it normally. Safe to call repeatedly.
    func finalizeAbandonedSessionIfNeeded(now: Date = Date()) {
        guard let session = activeSession else { return }

        let calendar = Calendar.current
        let wakeBase = calendar.date(
            bySettingHour: alarmSettings.wakeHour,
            minute: alarmSettings.wakeMinute,
            second: 0,
            of: session.startDate
        ) ?? session.startDate
        // First wake time at/after the session start (mirrors SleepModeView.wakeFireDate).
        let expectedWake = wakeBase > session.startDate
            ? wakeBase
            : (calendar.date(byAdding: .day, value: 1, to: wakeBase) ?? wakeBase)
        let elapsed = now.timeIntervalSince(session.startDate)

        // Give the in-app wake-up screen a short window to be used right after the alarm
        // fires (tap the notification within this window and you get the Snooze/Stop
        // screen). Past it, an un-ended session is treated as done and auto-saved, so it
        // never lingers as a confusing "Open sleep" the next time the app is opened.
        let graceAfterWake: TimeInterval = 20 * 60
        guard now >= expectedWake.addingTimeInterval(graceAfterWake) || elapsed > 16 * 3_600 else { return }

        let wakeTime = max(min(now, expectedWake), session.startDate.addingTimeInterval(30 * 60))
        let quality = lastNight?.quality ?? max(1, Int(insights.averageQuality.rounded()))
        let analysis = SleepPhaseAnalyzer.phaseAnalysis(
            bedtime: session.startDate,
            wakeTime: wakeTime,
            quality: quality,
            disturbances: 1,
            audioSamples: [],
            source: .sleepWindowEstimate
        )
        let night = SleepNight(
            date: Self.sleepDay(for: wakeTime),
            bedtime: session.startDate,
            wakeTime: wakeTime,
            quality: quality,
            disturbances: 1,
            factors: [],
            note: "Auto-saved — the session ended without being confirmed.",
            source: .phone,
            phaseSegments: analysis.phaseSegments,
            sleepEpochs: analysis.epochs
        )
        nights.append(night)
        activeSession = nil
        save()
    }

    func deleteNight(id: SleepNight.ID) {
        guard let index = nights.firstIndex(where: { $0.id == id }) else { return }
        if let recording = nights[index].audioRecording {
            SleepAudioRecordingStore.delete(recording)
        }
        nights.remove(at: index)
        save()
    }

    func deleteSoundEvent(nightID: SleepNight.ID, eventID: SleepSoundEventSegment.ID) {
        guard
            let nightIndex = nights.firstIndex(where: { $0.id == nightID }),
            let eventIndex = nights[nightIndex].soundEvents.firstIndex(where: { $0.id == eventID })
        else {
            return
        }

        nights[nightIndex].soundEvents.remove(at: eventIndex)
        save()
    }

    func addManualNight(bedtime: Date, wakeTime: Date, quality: Int, disturbances: Int, factors: Set<SleepFactor>, note: String) {
        let adjustedWakeTime = max(wakeTime, bedtime.addingTimeInterval(60 * 30))
        let phaseSegments = SleepPhaseAnalyzer.estimatedSegments(
            bedtime: bedtime,
            wakeTime: adjustedWakeTime,
            quality: quality,
            disturbances: disturbances,
            source: .manualEstimate
        )
        let night = SleepNight(
            date: Self.sleepDay(for: adjustedWakeTime),
            bedtime: bedtime,
            wakeTime: adjustedWakeTime,
            quality: quality,
            disturbances: disturbances,
            factors: Array(factors).sorted { $0.label < $1.label },
            note: note,
            source: .manual,
            phaseSegments: phaseSegments
        )
        nights.append(night)
        save()
    }

    func toggleHabit(_ habit: RoutineHabit) {
        guard let index = habits.firstIndex(where: { $0.id == habit.id }) else { return }
        habits[index].toggleToday()
        save()
    }

    func selectSound(_ soundscape: Soundscape) {
        selectedSoundID = soundscape.id
        save()
    }

    func setWakeTime(_ date: Date) {
        alarmSettings.setWakeTime(from: date)
    }

    func updateOnboardingPermissions(microphone: Bool, notifications: Bool) {
        microphonePermissionGranted = microphone
        notificationPermissionGranted = notifications
        save()
    }

    func completeOnboarding(
        koalaName: String,
        bedtime: Date,
        wakeTime: Date,
        selectedSoundID: String,
        sleepProfile: SleepProfile,
        microphonePermissionGranted: Bool,
        notificationPermissionGranted: Bool
    ) {
        var updatedAlarmSettings = alarmSettings
        updatedAlarmSettings.isEnabled = true
        updatedAlarmSettings.mascotName = Self.normalizedKoalaName(koalaName)
        updatedAlarmSettings.setWakeTime(from: wakeTime)
        updatedAlarmSettings.sleepGoalHours = Double(Self.sleepGoalMinutes(bedtime: bedtime, wakeTime: wakeTime)) / 60

        alarmSettings = updatedAlarmSettings
        self.selectedSoundID = KoalaSeedData.soundscapes.contains { $0.id == selectedSoundID }
            ? selectedSoundID
            : KoalaSeedData.freeSoundscapeID
        self.sleepProfile = sleepProfile
        self.microphonePermissionGranted = microphonePermissionGranted
        self.notificationPermissionGranted = notificationPermissionGranted
        habits = Self.habitsPrioritizingRecommended(sleepProfile.recommendedHabitTitle, in: habits)
        onboardingComplete = true
        save()
    }

    /// Returning accounts have already completed onboarding elsewhere. Preserve
    /// every local alarm/profile value on this installation and only persist the
    /// fact that onboarding no longer needs to gate the app.
    func completeOnboardingForReturningAccount() {
        onboardingComplete = true
        save()
    }

    private static func habitsPrioritizingRecommended(_ title: String?, in habits: [RoutineHabit]) -> [RoutineHabit] {
        guard let title, let index = habits.firstIndex(where: { $0.title == title }), index > 0 else {
            return habits
        }
        var reordered = habits
        let recommended = reordered.remove(at: index)
        reordered.insert(recommended, at: 0)
        return reordered
    }

    private func save() {
        let state = PersistedState(
            nights: nights,
            habits: habits,
            activeSession: activeSession,
            alarmSettings: alarmSettings,
            selectedSoundID: selectedSoundID,
            onboardingComplete: onboardingComplete,
            microphonePermissionGranted: microphonePermissionGranted,
            notificationPermissionGranted: notificationPermissionGranted,
            sleepProfile: sleepProfile,
            lives: lives
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private static func sleepDay(for wakeTime: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: wakeTime)
    }

    private static func isOlder(_ lhs: SleepNight, _ rhs: SleepNight) -> Bool {
        let lhsDay = lhs.sleepDay()
        let rhsDay = rhs.sleepDay()
        if lhsDay != rhsDay {
            return lhsDay < rhsDay
        }
        return lhs.wakeTime < rhs.wakeTime
    }

    private static func isNewer(_ lhs: SleepNight, _ rhs: SleepNight) -> Bool {
        isOlder(rhs, lhs)
    }

    private static func averageDriftMinutes(_ values: [Int]) -> Int {
        guard values.count > 1 else { return 0 }
        let average = values.reduce(0, +) / values.count
        let drift = values.map { abs($0 - average) }.reduce(0, +) / values.count
        return drift
    }

    private static func bestFactor(in nights: [SleepNight]) -> SleepFactor? {
        let grouped = Dictionary(grouping: nights.flatMap { night in
            night.factors.map { factor in (factor, night.quality) }
        }, by: { $0.0 })

        return grouped
            .map { factor, entries in
                (factor, Double(entries.map(\.1).reduce(0, +)) / Double(entries.count))
            }
            .sorted { $0.1 > $1.1 }
            .first?
            .0
    }

    private static func resetHabitProgress(_ habit: RoutineHabit) -> RoutineHabit {
        var reset = habit
        reset.streak = 0
        reset.checkIns = []
        return reset
    }

    private static func normalizedHabitProgress(_ habit: RoutineHabit) -> RoutineHabit {
        var normalized = habit
        normalized.streak = normalized.consecutiveCheckInStreak()
        return normalized
    }

    private static func normalizedNight(_ night: SleepNight) -> SleepNight {
        withSoundEventsIfNeeded(withEstimatedPhasesIfNeeded(night)).withDateNormalizedToSleepDay()
    }

    private static func normalizedKoalaName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kobi" : String(trimmed.prefix(20))
    }

    private static func normalizedLives(_ lives: Int) -> Int {
        min(max(lives, 0), maximumLives)
    }

    private static func sleepGoalMinutes(bedtime: Date, wakeTime: Date, calendar: Calendar = .current) -> Int {
        let bedtimeComponents = calendar.dateComponents([.hour, .minute], from: bedtime)
        let wakeComponents = calendar.dateComponents([.hour, .minute], from: wakeTime)
        let bedtimeMinutes = (bedtimeComponents.hour ?? 23) * 60 + (bedtimeComponents.minute ?? 30)
        let wakeMinutes = (wakeComponents.hour ?? 7) * 60 + (wakeComponents.minute ?? 30)
        let overnightMinutes = wakeMinutes > bedtimeMinutes
            ? wakeMinutes - bedtimeMinutes
            : wakeMinutes + (24 * 60) - bedtimeMinutes
        return min(max(overnightMinutes, 5 * 60), 11 * 60)
    }

    private static func withEstimatedPhasesIfNeeded(_ night: SleepNight) -> SleepNight {
        var migrated = night
        guard night.phaseSegments.isEmpty || (!night.audioSamples.isEmpty && night.sleepEpochs.isEmpty) else {
            return night
        }

        let phaseSource: SleepPhaseSource = night.source == .manual ? .manualEstimate : .sleepWindowEstimate
        let analysis = SleepPhaseAnalyzer.phaseAnalysis(
            bedtime: night.bedtime,
            wakeTime: night.wakeTime,
            quality: night.quality,
            disturbances: night.disturbances,
            audioSamples: night.audioSamples,
            source: night.audioSamples.isEmpty ? phaseSource : .koalaAudioEstimate
        )
        if migrated.phaseSegments.isEmpty {
            migrated.phaseSegments = analysis.phaseSegments
        }
        if migrated.sleepEpochs.isEmpty {
            migrated.sleepEpochs = analysis.epochs
        }
        return migrated
    }

    private static func withSoundEventsIfNeeded(_ night: SleepNight) -> SleepNight {
        guard night.soundEvents.isEmpty, !night.audioSamples.isEmpty else {
            return night
        }

        var migrated = night
        migrated.soundEvents = SleepSoundEventAnalyzer.events(
            bedtime: night.bedtime,
            wakeTime: night.wakeTime,
            audioSamples: night.audioSamples
        )
        return migrated
    }

    private static let legacyDemoNightNotes: Set<String> = [
        "Calm wind-down and an easy wake.",
        "A little restless after late messages.",
        "Busy day, took longer to settle.",
        "Late dinner pushed bedtime back.",
        "Best night this week.",
        "Travel day, still kept the wake target.",
        "Woke up once around 4 AM.",
        "Good morning light helped.",
        "Felt heavy after dinner."
    ]
}

struct RhythmProgress: Equatable {
    static let weeklyGoal = 5

    let qualifyingDays: Set<Date>
    let currentWeekStart: Date
    let currentWeekDays: Set<Date>
    let weekStreak: Int
    let isBehindPace: Bool

    var currentWeekCount: Int {
        currentWeekDays.count
    }

    var isWeeklyGoalComplete: Bool {
        currentWeekCount >= Self.weeklyGoal
    }
}

enum RhythmProgressEvaluator {
    static let trackedScheduleTolerance: TimeInterval = 60 * 60
    static let alarmCompletionTolerance: TimeInterval = 30 * 60

    static func progress(
        nights: [SleepNight],
        wakeRuns: [WakeRun],
        settings: AlarmSettings,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> RhythmProgress {
        var calendar = calendar
        calendar.firstWeekday = 2

        let today = calendar.startOfDay(for: now)
        var qualifyingDays = Set(
            nights.compactMap { night -> Date? in
                guard qualifiesTrackedNight(
                    night,
                    settings: settings,
                    calendar: calendar
                ) else {
                    return nil
                }
                return night.sleepDay(calendar: calendar)
            }
        )

        qualifyingDays.formUnion(
            wakeRuns.compactMap { run -> Date? in
                guard qualifiesWakeRun(run) else { return nil }
                return calendar.startOfDay(for: run.scheduledFor)
            }
        )
        qualifyingDays = qualifyingDays.filter { $0 <= today }

        let currentWeekStart = weekStart(containing: today, calendar: calendar)
        let currentWeekDays = qualifyingDays.filter {
            weekStart(containing: $0, calendar: calendar) == currentWeekStart
        }
        let countsByWeek = Dictionary(grouping: qualifyingDays) {
            weekStart(containing: $0, calendar: calendar)
        }
        .mapValues(\.count)

        var streakWeek = currentWeekDays.count >= RhythmProgress.weeklyGoal
            ? currentWeekStart
            : calendar.date(byAdding: .weekOfYear, value: -1, to: currentWeekStart)
                ?? currentWeekStart
        var weekStreak = 0
        while countsByWeek[streakWeek, default: 0] >= RhythmProgress.weeklyGoal {
            weekStreak += 1
            guard let previousWeek = calendar.date(
                byAdding: .weekOfYear,
                value: -1,
                to: streakWeek
            ) else {
                break
            }
            streakWeek = previousWeek
        }

        let elapsedDays = max(
            0,
            calendar.dateComponents(
                [.day],
                from: currentWeekStart,
                to: today
            ).day ?? 0
        )
        let remainingDaysIncludingToday = max(1, 7 - elapsedDays)
        let nightsStillNeeded = max(
            0,
            RhythmProgress.weeklyGoal - currentWeekDays.count
        )
        let hasStartedRhythm = weekStreak > 0 || !currentWeekDays.isEmpty
        let isBehindPace = hasStartedRhythm
            && elapsedDays >= 4
            && nightsStillNeeded >= remainingDaysIncludingToday

        return RhythmProgress(
            qualifyingDays: qualifyingDays,
            currentWeekStart: currentWeekStart,
            currentWeekDays: currentWeekDays,
            weekStreak: weekStreak,
            isBehindPace: isBehindPace
        )
    }

    static func qualifiesTrackedNight(
        _ night: SleepNight,
        settings: AlarmSettings,
        calendar: Calendar = .current
    ) -> Bool {
        let wakeTargetMinutes = settings.wakeHour * 60 + settings.wakeMinute
        let bedtimeTargetMinutes = wrappedMinutes(
            wakeTargetMinutes - Int((settings.sleepGoalHours * 60).rounded())
        )
        let bedtimeMinutes = minutesSinceMidnight(night.bedtime, calendar: calendar)
        let wakeMinutes = minutesSinceMidnight(night.wakeTime, calendar: calendar)
        let toleranceMinutes = Int(trackedScheduleTolerance / 60)

        return circularMinuteDistance(bedtimeMinutes, bedtimeTargetMinutes) <= toleranceMinutes
            && circularMinuteDistance(wakeMinutes, wakeTargetMinutes) <= toleranceMinutes
    }

    static func qualifiesWakeRun(_ run: WakeRun) -> Bool {
        guard run.state == .complete, let finishedAt = run.finishedAt else {
            return false
        }

        let completionDelay = finishedAt.timeIntervalSince(run.scheduledFor)
        return completionDelay >= 0 && completionDelay <= alarmCompletionTolerance
    }

    private static func weekStart(containing date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start
            ?? calendar.startOfDay(for: date)
    }

    private static func minutesSinceMidnight(
        _ date: Date,
        calendar: Calendar
    ) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func wrappedMinutes(_ minutes: Int) -> Int {
        let dayMinutes = 24 * 60
        return (minutes % dayMinutes + dayMinutes) % dayMinutes
    }

    private static func circularMinuteDistance(_ lhs: Int, _ rhs: Int) -> Int {
        let directDistance = abs(lhs - rhs)
        return min(directDistance, 24 * 60 - directDistance)
    }
}

private struct PersistedState: Codable {
    var nights: [SleepNight]
    var habits: [RoutineHabit]
    var activeSession: ActiveSleepSession?
    var alarmSettings: AlarmSettings
    var selectedSoundID: String
    var onboardingComplete: Bool
    var microphonePermissionGranted: Bool
    var notificationPermissionGranted: Bool
    var sleepProfile: SleepProfile
    var lives: Int?

    enum CodingKeys: String, CodingKey {
        case nights
        case habits
        case activeSession
        case alarmSettings
        case selectedSoundID
        case onboardingComplete
        case microphonePermissionGranted
        case notificationPermissionGranted
        case sleepProfile
        case lives
    }

    init(
        nights: [SleepNight],
        habits: [RoutineHabit],
        activeSession: ActiveSleepSession?,
        alarmSettings: AlarmSettings,
        selectedSoundID: String,
        onboardingComplete: Bool,
        microphonePermissionGranted: Bool,
        notificationPermissionGranted: Bool,
        sleepProfile: SleepProfile,
        lives: Int
    ) {
        self.nights = nights
        self.habits = habits
        self.activeSession = activeSession
        self.alarmSettings = alarmSettings
        self.selectedSoundID = selectedSoundID
        self.onboardingComplete = onboardingComplete
        self.microphonePermissionGranted = microphonePermissionGranted
        self.notificationPermissionGranted = notificationPermissionGranted
        self.sleepProfile = sleepProfile
        self.lives = lives
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        nights = try container.decode([SleepNight].self, forKey: .nights)
        habits = try container.decode([RoutineHabit].self, forKey: .habits)
        activeSession = try container.decodeIfPresent(ActiveSleepSession.self, forKey: .activeSession)
        alarmSettings = try container.decode(AlarmSettings.self, forKey: .alarmSettings)
        selectedSoundID = try container.decode(String.self, forKey: .selectedSoundID)
        onboardingComplete = try container.decodeIfPresent(Bool.self, forKey: .onboardingComplete) ?? false
        microphonePermissionGranted = try container.decodeIfPresent(Bool.self, forKey: .microphonePermissionGranted) ?? false
        notificationPermissionGranted = try container.decodeIfPresent(Bool.self, forKey: .notificationPermissionGranted) ?? false
        sleepProfile = try container.decodeIfPresent(SleepProfile.self, forKey: .sleepProfile) ?? SleepProfile()
        lives = try container.decodeIfPresent(Int.self, forKey: .lives)
    }
}
