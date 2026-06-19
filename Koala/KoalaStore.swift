import Foundation

@MainActor
final class KoalaStore: ObservableObject {
    @Published private(set) var nights: [SleepNight]
    @Published private(set) var habits: [RoutineHabit]
    @Published private(set) var activeSession: ActiveSleepSession?
    @Published private(set) var selectedSoundID: String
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
            let migratedNights = state.nights.map(Self.withEstimatedPhasesIfNeeded)
            // One-time cleanup: drop leftover demo/seed nights from installs created
            // before demo data was removed, keeping every real tracked night so the
            // Stats screen reflects only the user's actual sleep.
            let realNights = migratedNights.filter { !KoalaSeedData.demoNoteSet.contains($0.note) }
            // Strip any fabricated streaks/check-ins from the seeded starter habits.
            let cleanedHabits = state.habits.map { habit -> RoutineHabit in
                var fresh = habit
                fresh.streak = 0
                fresh.checkIns = []
                return fresh
            }

            nights = realNights
            habits = cleanedHabits
            activeSession = state.activeSession
            alarmSettings = state.alarmSettings
            selectedSoundID = state.selectedSoundID
            if realNights != state.nights || cleanedHabits != state.habits {
                save()
            }
        } else {
            // New users start with a clean slate — no demo sleep history. Keep the
            // starter habit definitions but with no fabricated streaks/check-ins.
            nights = []
            habits = KoalaSeedData.habits.map { habit in
                var fresh = habit
                fresh.streak = 0
                fresh.checkIns = []
                return fresh
            }
            activeSession = nil
            alarmSettings = AlarmSettings()
            selectedSoundID = KoalaSeedData.soundscapes[0].id
            save()
        }

        // If the app was killed mid-session and relaunched after the wake time, save the
        // abandoned night now so its data isn't lost.
        finalizeAbandonedSessionIfNeeded()
    }

    var lastNight: SleepNight? {
        nights.sorted { $0.date > $1.date }.first
    }

    var recentNights: [SleepNight] {
        Array(nights.sorted { $0.date < $1.date }.suffix(7))
    }

    /// Nights ordered newest-first, used by the Home header to page back through history.
    var nightsNewestFirst: [SleepNight] {
        nights.sorted { $0.date > $1.date }
    }

    /// Consecutive calendar days (ending at the most recent logged night) that have a night.
    var nightStreak: Int {
        let calendar = Calendar.current
        let loggedDays = Set(nights.map { calendar.startOfDay(for: $0.date) })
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

    /// Recovery "hearts" (0...4): of the last four nights, how many cleared the quality bar.
    var recoveryHearts: Int {
        let lastFour = nightsNewestFirst.prefix(4)
        let earned = lastFour.filter { $0.quality >= 75 }.count
        return min(4, max(0, earned))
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
        activeSession = ActiveSleepSession(startDate: date)
        save()
    }

    func finishSleep(quality: Int, disturbances: Int, factors: Set<SleepFactor>, note: String, audioSamples: [SleepAudioSample] = []) {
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
        let night = SleepNight(
            date: now,
            bedtime: activeSession.startDate,
            wakeTime: now,
            quality: quality,
            disturbances: disturbances,
            factors: Array(factors).sorted { $0.label < $1.label },
            note: note,
            source: .phone,
            phaseSegments: analysis.phaseSegments,
            sleepEpochs: analysis.epochs,
            audioSamples: audioSamples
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
            date: wakeTime,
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

    /// Updates the most recently saved night's quality — used by the morning summary's
    /// rating slider after the session has already been saved on Stop.
    func updateLatestNightQuality(_ quality: Int) {
        guard let latestIndex = nights.indices.max(by: { nights[$0].date < nights[$1].date }) else { return }
        nights[latestIndex].quality = min(max(quality, 1), 100)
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
            date: adjustedWakeTime,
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

    private func save() {
        let state = PersistedState(
            nights: nights,
            habits: habits,
            activeSession: activeSession,
            alarmSettings: alarmSettings,
            selectedSoundID: selectedSoundID
        )
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: storageKey)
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
}

private struct PersistedState: Codable {
    var nights: [SleepNight]
    var habits: [RoutineHabit]
    var activeSession: ActiveSleepSession?
    var alarmSettings: AlarmSettings
    var selectedSoundID: String
}
