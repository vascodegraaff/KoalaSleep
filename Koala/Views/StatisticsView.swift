import AVFoundation
import SwiftUI

/// Selected-day statistics screen. Sleep metrics come from `KoalaStore`, while alarm,
/// quest, Wake Check, and morning check-in history come from the persisted wake stores.
/// A morning therefore remains visible even when sleep tracking was optional or off.
struct StatisticsView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var progression: ProgressionStore
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @EnvironmentObject private var wakeCompletions: WakeCompletionStore

    @State private var selectedDay = Calendar.koalaWeek.startOfDay(for: Date())
    @State private var visibleMonth = Calendar.koalaWeek.startOfDay(for: Date())
    @State private var isCalendarExpanded = false
    @State private var didInitSelection = false
    @State private var nightPendingDeletion: SleepNight?
    @State private var selectedSoundEventID: SleepSoundEventSegment.ID?
    @StateObject private var recordingPlayer = SleepRecordingPlayer()

    private var cal: Calendar { .koalaWeek }
    private var today: Date { cal.startOfDay(for: Date()) }

    private var selectedNight: SleepNight? { night(on: selectedDay) }
    private var hasRecordedHistory: Bool {
        !store.nights.isEmpty || !wakeAlarms.state.wakeRuns.isEmpty
    }

    var body: some View {
        ZStack(alignment: .top) {
            KoalaTheme.appCanvas.ignoresSafeArea()

            VStack(spacing: 18) {
                // Pinned: the header and date selector stay fixed at the top — only the
                // cards below scroll, so the whole screen can't be dragged/bounced.
                VStack(spacing: 18) {
                    header
                    if hasRecordedHistory {
                        dateSelector
                    }
                }
                .padding(.horizontal, 16)
                // Keep calendar expansion interruptible, but don't implicitly animate
                // the whole pinned header every time the native pager commits a day.
                .animation(.smooth(duration: 0.28), value: isCalendarExpanded)

                if !hasRecordedHistory {
                    ScrollView(showsIndicators: false) {
                        NotEnoughDataView(
                            message: "Track sleep or complete a Koala alarm and your morning history will appear here."
                        )
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                } else {
                    // Native paging: swipe left/right between days. Each page scrolls
                    // vertically and bounces naturally at the top and bottom, but won't
                    // over-drag when a day's content is short (`.basedOnSize`).
                    TabView(selection: $selectedDay) {
                        ForEach(dayWindow, id: \.self) { day in
                            GeometryReader { pageGeometry in
                                ScrollView(showsIndicators: false) {
                                    dayContent(
                                        for: day,
                                        clipTopY: pageGeometry.frame(in: .global).minY
                                    )
                                    // Clear the floating tab bar (the page doesn't inherit
                                    // the tab bar's bottom safe-area inset).
                                    .padding(.bottom, 96)
                                }
                                .scrollBounceBehavior(.basedOnSize)
                            }
                            .tag(day)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(maxHeight: .infinity)
                    // Let each page extend behind the floating tab bar instead of being
                    // clipped above it; the bottom content padding keeps cards reachable.
                    .ignoresSafeArea(.container, edges: .bottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 12)
            .safeAreaPadding(.top, 8)
        }
        .onAppear {
            guard !didInitSelection else { return }
            if let latestRecordedDay {
                selectedDay = latestRecordedDay
                visibleMonth = selectedDay
            }
            didInitSelection = true
        }
        .onChange(of: selectedDay) { _, _ in
            // One light tick per day change — covers both swipes and date-strip taps.
            Haptics.impact(.light)
            if selectedSoundEventID != nil {
                selectedSoundEventID = nil
            }
            recordingPlayer.stop()
        }
        .alert(item: $nightPendingDeletion) { night in
            Alert(
                title: Text("Delete this night's data?"),
                message: Text("This will remove the sleep score, stages, and notes for \(dayControlLabel(night.sleepDay(calendar: cal)))."),
                primaryButton: .destructive(Text("Delete")) {
                    deleteNight(night)
                },
                secondaryButton: .cancel()
            )
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            Button {
                if !isCalendarExpanded { visibleMonth = selectedDay }
                isCalendarExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(isCalendarExpanded ? monthYearLabel(visibleMonth) : dayControlLabel(selectedDay))
                        .font(KoalaTypography.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: "chevron.down")
                        .font(KoalaTypography.system(size: 16, weight: .heavy))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .rotationEffect(.degrees(isCalendarExpanded ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("stats.date-selector")

            Spacer()

            if isCalendarExpanded {
                HStack(spacing: 10) {
                    navCircle("chevron.left") { shiftMonth(-1) }
                    navCircle("chevron.right") { shiftMonth(1) }
                }
            }
        }
    }

    private func navCircle(_ system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(KoalaTypography.system(size: 15, weight: .heavy))
                .foregroundStyle(KoalaTheme.ink)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.72), in: Circle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Date selector (week strip ⇄ month calendar)

    @ViewBuilder
    private var dateSelector: some View {
        if isCalendarExpanded {
            monthCalendar
                // A pure fade reverses cleanly when the control is tapped again
                // mid-animation. Moving the conditional calendar also moved its
                // sibling content and produced the visible double-image jitter.
                .transition(.opacity)
        } else {
            weekStrip
                .transition(.opacity)
        }
    }

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(weekDays(of: selectedDay), id: \.self) { day in
                weekDayCell(day)
            }
        }
        // Native page swipes already provide their own interactive animation.
        // Updating the week and selection highlight should commit once, without
        // starting a second animation across the entire row.
        .animation(nil, value: selectedDay)
    }

    private func weekDayCell(_ day: Date) -> some View {
        let isSelected = cal.isDate(day, inSameDayAs: selectedDay)
        let isToday = cal.isDateInToday(day)
        let isFuture = day > today
        let dot = nightDotColor(day)

        return Button {
            select(day)
        } label: {
            VStack(spacing: 8) {
                Text(weekdayLetter(day))
                    .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkSub)

                VStack(spacing: 5) {
                    Text("\(cal.component(.day, from: day))")
                        .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(
                            isSelected
                                ? KoalaTheme.ink
                                : (isFuture ? KoalaTheme.ink.opacity(0.28) : KoalaTheme.ink)
                        )
                    Circle()
                        .fill(dot ?? .clear)
                        .frame(width: 5, height: 5)
                }
                .frame(width: 42, height: 56)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.white)
                            .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    } else if isToday {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(KoalaTheme.ink.opacity(0.18), lineWidth: 1)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }

    private var monthCalendar: some View {
        HomeCard(padding: 20) {
            VStack(spacing: 14) {
                HStack(spacing: 0) {
                    ForEach(weekdayHeaders, id: \.self) { letter in
                        Text(letter)
                            .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkMuted)
                            .frame(maxWidth: .infinity)
                    }
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 6) {
                    ForEach(Array(monthDays(visibleMonth).enumerated()), id: \.offset) { _, day in
                        if let day {
                            monthDayCell(day)
                        } else {
                            Color.clear.frame(height: 44)
                        }
                    }
                }
            }
        }
    }

    private func monthDayCell(_ day: Date) -> some View {
        let isSelected = cal.isDate(day, inSameDayAs: selectedDay)
        let isToday = cal.isDateInToday(day)
        let isFuture = day > today
        let dot = nightDotColor(day)

        return Button {
            select(day)
        } label: {
            VStack(spacing: 3) {
                Text("\(cal.component(.day, from: day))")
                    .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(isSelected ? .white : (isFuture ? KoalaTheme.inkMuted.opacity(0.45) : KoalaTheme.ink))
                Circle()
                    .fill(isSelected ? Color.white.opacity(0.9) : (dot ?? .clear))
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KoalaTheme.ink)
                } else if isToday {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(KoalaTheme.teal, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }

    private func select(_ day: Date) {
        let target = cal.startOfDay(for: day)
        guard target <= today else { return }
        // Haptic handled centrally by .onChange(of: selectedDay).
        withAnimation(.snappy(duration: 0.3)) {
            selectedDay = target
            isCalendarExpanded = false
        }
    }

    /// Days the pager can swipe through: from the earliest tracked night (or ~6 weeks
    /// back, whichever is earlier) or recorded alarm up to today, always including the
    /// selected day.
    private var dayWindow: [Date] {
        let sleepDays = store.nights.map { $0.sleepDay(calendar: cal) }
        let alarmDays = wakeAlarms.state.wakeRuns.map {
            cal.startOfDay(for: $0.scheduledFor)
        }
        let earliest = (sleepDays + alarmDays).min()
        let defaultBack = cal.date(byAdding: .day, value: -42, to: today) ?? today
        var start = min(earliest ?? defaultBack, defaultBack)
        start = min(start, selectedDay)
        // Guard against runaway page counts if a very old day is ever selected.
        if let floor = cal.date(byAdding: .day, value: -400, to: today) {
            start = max(start, min(floor, selectedDay))
        }

        var days: [Date] = []
        var cursor = start
        while cursor <= today {
            days.append(cursor)
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return days
    }

    private var latestRecordedDay: Date? {
        let sleepDays = store.nights.map { $0.sleepDay(calendar: cal) }
        let alarmDays = wakeAlarms.state.wakeRuns.map {
            cal.startOfDay(for: $0.scheduledFor)
        }
        return (sleepDays + alarmDays).max()
    }

    // MARK: - Per-day content

    @ViewBuilder
    private func dayContent(for day: Date, clipTopY: CGFloat) -> some View {
        let runs = recordedRuns(on: day)

        if let night = night(on: day) {
            statsFoldingCards(night, runs: runs, clipTopY: clipTopY)

            VStack(spacing: 0) {
                deleteNightButton(night)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        } else if !runs.isEmpty {
            alarmOnlyFoldingCards(runs, clipTopY: clipTopY)
        } else {
            emptyDayCard(for: day)
                .padding(.horizontal, 16)
        }
    }

    private func statsFoldingCards(
        _ night: SleepNight,
        runs: [WakeRun],
        clipTopY: CGFloat
    ) -> some View {
        let baseline = personalScoreBaseline(for: night)

        return LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            KoalaFoldingCard(
                title: "Sleep score",
                trailing: baseline.map { signedScoreDelta(night.quality - $0.average) }
                    ?? "First night",
                clipTopY: clipTopY
            ) {
                personalDeltaCard(night, baseline: baseline)
            }
            .accessibilityIdentifier("stats.card.sleep-score")

            KoalaFoldingCard(
                title: "Sleep window",
                trailing: night.wakeTime.formatted(.dateTime.weekday(.abbreviated).day()),
                clipTopY: clipTopY
            ) {
                horizontalNightCard(night)
            }
            .accessibilityIdentifier("stats.card.sleep-window")

            KoalaFoldingCard(
                title: "Sleep stages",
                trailing: night.phaseSummary.total > 0
                    ? "\(timeAsleep(night).koalaDurationLabel) asleep"
                    : "Not estimated",
                clipTopY: clipTopY
            ) {
                if night.phaseSummary.total > 0 {
                    stagesCard(night)
                } else {
                    StatsQuietEmptyState(
                        symbol: "chart.xyaxis.line",
                        title: "No stage estimate",
                        detail: "Stage data is unavailable for this night."
                    )
                }
            }
            .accessibilityIdentifier("stats.card.sleep-stages")

            recordedMorningFoldingCards(runs, clipTopY: clipTopY)
        }
    }

    private func alarmOnlyFoldingCards(
        _ runs: [WakeRun],
        clipTopY: CGFloat
    ) -> some View {
        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
            KoalaFoldingCard(
                title: "Sleep data",
                trailing: "Not tracked",
                clipTopY: clipTopY
            ) {
                StatsQuietEmptyState(
                    symbol: "moon.zzz",
                    title: "No sleep tracked",
                    detail: "Your alarm records are still saved below."
                )
            }
            .accessibilityIdentifier("stats.card.sleep-empty")

            recordedMorningFoldingCards(runs, clipTopY: clipTopY)
        }
    }

    @ViewBuilder
    private func recordedMorningFoldingCards(
        _ runs: [WakeRun],
        clipTopY: CGFloat
    ) -> some View {
        let completedRuns = runs.filter { $0.state == .complete }

        KoalaFoldingCard(
            title: "Alarm history",
            trailing: alarmHistoryTrailing(for: runs),
            clipTopY: clipTopY
        ) {
            if runs.isEmpty {
                StatsQuietEmptyState(
                    symbol: "alarm",
                    title: "No alarm run recorded",
                    detail: "No Koala alarm is attached to this morning."
                )
            } else {
                StatsRecordedAlarmList(
                    records: runs.map { run in
                        StatsRecordedAlarmSnapshot(
                            run: run,
                            completion: wakeCompletions.record(for: run.id)
                        )
                    }
                )
            }
        }
        .accessibilityIdentifier("stats.card.alarm-history")

        KoalaFoldingCard(
            title: "Morning energy",
            trailing: energyTrailing(for: runs),
            clipTopY: clipTopY
        ) {
            if runs.isEmpty {
                StatsMorningEnergyCard(energy: nil)
            } else if runs.count == 1 {
                StatsMorningEnergyCard(energy: morningEnergy(for: runs[0]))
            } else {
                StatsMorningEnergyList(
                    records: runs.map {
                        StatsMorningEnergyRecord(
                            id: $0.id,
                            scheduledFor: $0.scheduledFor,
                            energy: morningEnergy(for: $0)
                        )
                    }
                )
            }
        }
        .accessibilityIdentifier("stats.card.morning-energy")

        KoalaFoldingCard(
            title: "Morning quests",
            trailing: completedRuns.isEmpty
                ? "Not recorded"
                : "\(completedRuns.count) recorded",
            clipTopY: clipTopY
        ) {
            if completedRuns.isEmpty {
                StatsQuietEmptyState(
                    symbol: "checkmark.seal",
                    title: "No completed quest",
                    detail: "No Morning Quest is attached to this day."
                )
            } else {
                VStack(spacing: 18) {
                    ForEach(Array(completedRuns.enumerated()), id: \.element.id) { index, run in
                        if completedRuns.count > 1 {
                            Text("\(run.scheduledFor.koalaTimeLabel()) alarm")
                                .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                                .tracking(0.7)
                                .foregroundStyle(KoalaTheme.inkMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        completedQuestAwardCard(run: run)

                        if index < completedRuns.count - 1 {
                            Rectangle()
                                .fill(KoalaTheme.cardTrack)
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("stats.card.completed-quest")
    }

    // MARK: - Selected card compositions

    private func personalDeltaCard(
        _ night: SleepNight,
        baseline: StatsScoreBaseline?
    ) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("THIS NIGHT")
                        .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Text("\(night.quality)")
                        .font(KoalaTypography.system(size: 58, weight: .heavy, design: .rounded, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                        .monospacedDigit()
                }

                Spacer(minLength: 8)

                if let baseline {
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("\(baseline.count)-NIGHT AVG")
                            .font(KoalaTypography.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(0.7)
                            .foregroundStyle(KoalaTheme.inkMuted)
                        Text("\(baseline.average)")
                            .font(KoalaTypography.system(size: 32, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkMuted)
                            .monospacedDigit()
                    }
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(KoalaTheme.cardTrack)
                    Capsule(style: .continuous)
                        .fill(KoalaTheme.iris)
                        .frame(width: geometry.size.width * CGFloat(min(1, max(0, Double(night.quality) / 100))))
                }
            }
            .frame(height: 8)

            if let baseline {
                HStack {
                    Text("Your range \(baseline.minimum)–\(baseline.maximum)")
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Spacer()
                    Text(scoreRelationship(night.quality - baseline.average))
                        .foregroundStyle(KoalaTheme.iris)
                }
                .font(KoalaTypography.system(size: 12, weight: .bold, design: .rounded))
            } else {
                Text("Your personal range starts with another tracked night.")
                    .font(KoalaTypography.system(size: 12, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            baseline.map {
                "Sleep score \(night.quality). Recent average \($0.average). \(scoreRelationship(night.quality - $0.average))."
            } ?? "Sleep score \(night.quality). First tracked night."
        )
    }

    private func horizontalNightCard(_ night: SleepNight) -> some View {
        let asleep = timeAsleep(night)
        let fraction = min(1, max(0, asleep / max(1, night.duration)))
        let goalDeltaMinutes = Int(((asleep / 60) - store.alarmSettings.sleepGoalHours * 60).rounded())

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(night.duration.koalaDurationLabel)
                    .font(KoalaTypography.system(size: 38, weight: .heavy, design: .rounded, role: .display))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()
                Spacer(minLength: 8)
                Text(goalDeltaMinutes == 0
                     ? "on goal"
                     : "\(goalDeltaMinutes > 0 ? "+" : "−")\(abs(goalDeltaMinutes))m goal")
                    .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.iris)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(KoalaTheme.cardTrack)
                    Capsule(style: .continuous)
                        .fill(KoalaTheme.iris)
                        .frame(width: geometry.size.width * CGFloat(fraction))
                    Capsule(style: .continuous)
                        .fill(KoalaTheme.ink)
                        .frame(width: max(12, geometry.size.width * CGFloat(min(0.12, 1 - fraction))))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: 15)

            HStack {
                Text(timeText(night.bedtime))
                    .foregroundStyle(KoalaTheme.inkMuted)
                Spacer()
                Text("\(asleep.koalaDurationLabel) asleep")
                    .foregroundStyle(KoalaTheme.ink)
                Spacer()
                Text(timeText(night.wakeTime))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }
            .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Sleep window \(night.duration.koalaDurationLabel), from \(timeText(night.bedtime)) to \(timeText(night.wakeTime)), \(asleep.koalaDurationLabel) asleep."
        )
    }

    private func completedQuestAwardCard(run: WakeRun) -> some View {
        let details = questDetails(for: run.wakeMission)
        let xp = wakeCompletions.record(for: run.id)?.missionAwardedXP
            ?? progression.awardedXP(sourceEventID: .wakeMission(runID: run.id))
            ?? 0
        let recordStatus = questRecordStatus(for: run)

        return VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(details.title)
                        .font(KoalaTypography.system(size: 25, weight: .heavy, design: .rounded, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(details.detail)
                        .font(KoalaTypography.system(size: 12, weight: .semibold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }

                Spacer(minLength: 10)

                Image(systemName: "checkmark")
                    .font(KoalaTypography.system(size: 17, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(KoalaTheme.ink, in: Circle())
            }

            Rectangle()
                .fill(KoalaTheme.cardTrack)
                .frame(height: 1)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("QUEST RECORD")
                        .font(KoalaTypography.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(0.7)
                        .foregroundStyle(KoalaTheme.inkMuted)
                    Text(recordStatus)
                        .font(KoalaTypography.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.iris)
                }
                Spacer()
                if xp > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("+\(xp)")
                            .font(KoalaTypography.system(size: 32, weight: .heavy, design: .rounded, role: .display))
                            .foregroundStyle(KoalaTheme.ink)
                            .monospacedDigit()
                        Text("XP")
                            .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.iris)
                    }
                } else {
                    Text("Saved")
                        .font(KoalaTypography.system(size: 24, weight: .heavy, design: .rounded, role: .display))
                        .foregroundStyle(KoalaTheme.ink)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(details.title) complete. \(details.detail). \(xp) experience points earned. \(recordStatus)."
        )
    }

    // MARK: - Hero (score + status)

    private func heroCard(_ night: SleepNight) -> some View {
        let band = scoreBand(for: night.quality)
        return VStack(spacing: 10) {
            Text("\(night.quality)")
                .font(KoalaTypography.system(size: 64, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
                .padding(.top, 2)

            Text(band.label)
                .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(band.color)

            Text(comparisonLabel(for: night))
                .font(KoalaTypography.system(size: 15, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
                .padding(.top, 2)
                .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Key stats (2×2)

    private func statGrid(_ night: SleepNight) -> some View {
        let goal = store.alarmSettings.sleepGoalHours
        let reached = night.hours >= goal
        let deficit = max(0, goal - night.hours) * 3_600

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                statTile(label: "Time asleep", value: timeAsleep(night).koalaDurationLabel)
                statTile(label: "Time in bed", value: night.duration.koalaDurationLabel)
            }
            HStack(spacing: 12) {
                statTile(label: "Wake-ups", value: "\(night.disturbances)")
                statTile(
                    label: "Sleep goal",
                    value: reached ? "Reached" : "\(deficit.koalaDurationLabel) short",
                    valueColor: reached ? KoalaTheme.goodGreen : KoalaTheme.amber
                )
            }
        }
    }

    private func statTile(label: String, value: String, valueColor: Color = KoalaTheme.ink) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(KoalaTypography.system(size: 15, weight: .bold))
                .foregroundStyle(KoalaTheme.inkMuted)
            Text(value)
                .font(KoalaTypography.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            KoalaTheme.cardTrack.opacity(0.56),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    // MARK: - Snoring / talking

    private func sleepSoundsCard(_ night: SleepNight) -> some View {
        let events = night.soundEvents.sorted { $0.startDate < $1.startDate }
        let selectedEvent = selectedSoundEvent(in: events)

        return VStack(alignment: .leading, spacing: 14) {
            if let recording = night.audioRecording {
                fullRecordingPlaybackRow(night: night, recording: recording, events: events)

                if !events.isEmpty {
                    soundEventList(night: night, recording: recording, events: events)
                }
            } else if let selectedEvent {
                soundPlaybackPanel(night: night, recording: nil, event: selectedEvent, events: events)
                if events.count > 1 {
                    soundEventList(night: night, recording: nil, events: events)
                }
            } else {
                soundEmptyRow(
                    symbol: "mic.slash.fill",
                    title: "No audio playback",
                    detail: "This night was saved before local audio recording was enabled."
                )
            }
        }
    }

    private func soundPlaybackPanel(
        night: SleepNight,
        recording: SleepAudioRecording?,
        event: SleepSoundEventSegment,
        events: [SleepSoundEventSegment]
    ) -> some View {
        let isPlaying = recording.map {
            recordingPlayer.playingID == $0.id && recordingPlayer.playingEventID == event.id
        } ?? false

        return soundAudioRow(
            isPlaying: isPlaying,
            tint: event.kind.tint,
            duration: event.duration,
            waveform: {
                SleepSoundWaveformStrip(night: night, event: event, events: events, barTint: .white, drawsBackground: false, showsEventHighlights: false)
            },
            action: {
                guard let recording else { return }
                toggleSoundEvent(recording, event)
            }
        )
        .accessibilityLabel(isPlaying ? "Pause event audio" : "Play event audio")
    }

    private func soundEventList(
        night: SleepNight,
        recording: SleepAudioRecording?,
        events: [SleepSoundEventSegment]
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if events.count > 1 {
                Text("Detected periods")
                    .font(KoalaTypography.system(size: 13, weight: .heavy))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .padding(.top, 2)
            }

            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                soundEventRow(
                    night: night,
                    recording: recording,
                    event,
                    events: events,
                    isSelected: event.id == selectedSoundEvent(in: events)?.id
                )

                if index < events.count - 1 {
                    Divider()
                        .overlay(KoalaTheme.cardTrack)
                        .padding(.leading, 58)
                }
            }
        }
    }

    private func soundEventRow(
        night: SleepNight,
        recording: SleepAudioRecording?,
        _ event: SleepSoundEventSegment,
        events: [SleepSoundEventSegment],
        isSelected: Bool
    ) -> some View {
        let isPlaying = recording.map {
            recordingPlayer.playingID == $0.id && recordingPlayer.playingEventID == event.id
        } ?? false

        return soundAudioRow(
            isPlaying: isPlaying,
            tint: event.kind.tint,
            duration: event.duration,
            waveform: {
                SleepSoundWaveformStrip(night: night, event: event, events: events, barTint: .white, drawsBackground: false, showsEventHighlights: false)
            },
            action: {
                guard let recording else {
                    selectedSoundEventID = event.id
                    return
                }
                toggleSoundEvent(recording, event)
            }
        )
        .padding(.horizontal, isSelected ? 8 : 0)
        .padding(.vertical, isSelected ? 6 : 0)
        .background(isSelected ? event.kind.tint.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityLabel("\(soundEventTitle(event, in: events, style: .selected)), \(event.duration.koalaDurationLabel)")
    }

    private func fullRecordingPlaybackRow(
        night: SleepNight,
        recording: SleepAudioRecording,
        events: [SleepSoundEventSegment]
    ) -> some View {
        let isPlaying = recordingPlayer.playingID == recording.id && recordingPlayer.playingEventID == nil

        return soundAudioRow(
            isPlaying: isPlaying,
            tint: KoalaTheme.sky,
            duration: recording.duration,
            waveform: {
                SleepSoundWaveformStrip(night: night, event: nil, events: events, barTint: .white, drawsBackground: false, showsEventHighlights: false)
            },
            action: {
                recordingPlayer.toggle(recording)
            }
        )
        .accessibilityLabel(isPlaying ? "Pause full recording" : "Play full recording")
    }

    private func soundAudioRow<Waveform: View>(
        isPlaying: Bool,
        tint: Color,
        duration: TimeInterval,
        @ViewBuilder waveform: () -> Waveform,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(.white)
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(KoalaTypography.system(size: 17, weight: .heavy))
                        .foregroundStyle(tint)
                        .offset(x: isPlaying ? 0 : 1)
                }
                .frame(width: 44, height: 44)

                waveform()
                    .frame(height: 34)
                    .frame(maxWidth: .infinity)

                Text(duration.koalaDurationLabel)
                    .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(minWidth: 36, alignment: .trailing)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                LinearGradient(
                    colors: [tint, tint.opacity(0.88)],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: Capsule()
            )
            .shadow(color: tint.opacity(0.22), radius: 10, y: 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func selectedSoundEvent(in events: [SleepSoundEventSegment]) -> SleepSoundEventSegment? {
        if let selectedSoundEventID,
           let event = events.first(where: { $0.id == selectedSoundEventID }) {
            return event
        }
        return events.first
    }

    private func toggleSoundEvent(_ recording: SleepAudioRecording, _ event: SleepSoundEventSegment) {
        Haptics.impact(.light)
        selectedSoundEventID = event.id
        recordingPlayer.toggle(recording, event: event)
    }

    private func soundEmptyRow(symbol: String, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 14, weight: .heavy))
                .foregroundStyle(KoalaTheme.inkMuted)
                .frame(width: 38, height: 38)
                .background(KoalaTheme.cardTrack, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func soundCountLabel(_ count: Int) -> String {
        count == 1 ? "1 event" : "\(count) events"
    }

    private enum SoundEventTitleStyle {
        case selected
        case row
    }

    private func soundEventTitle(
        _ event: SleepSoundEventSegment,
        in events: [SleepSoundEventSegment],
        style: SoundEventTitleStyle
    ) -> String {
        let sameKind = events.filter { $0.kind == event.kind }
        guard sameKind.count > 1,
              let index = sameKind.firstIndex(where: { $0.id == event.id })
        else {
            return event.kind.label
        }

        switch style {
        case .selected:
            return "\(event.kind.label) \(index + 1) of \(sameKind.count)"
        case .row:
            return "\(event.kind.label) \(index + 1)"
        }
    }

    // MARK: - Sleep stages

    @ViewBuilder
    private func stagesCard(_ night: SleepNight) -> some View {
        let summary = night.phaseSummary
        if summary.total > 0 {
            VStack(alignment: .leading, spacing: 0) {
                SleepStageTimeline(night: night, order: stageOrder)
                    .frame(height: 174)

                HStack(alignment: .top, spacing: 8) {
                    ForEach(stageOrder, id: \.self) { phase in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(stageColor(phase))
                                    .frame(width: 10, height: 10)
                                Text(stageName(phase))
                                    .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(KoalaTheme.inkSub)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            Text(summary.duration(for: phase).koalaDurationLabel)
                                .font(KoalaTypography.system(size: 16, weight: .heavy, design: .rounded))
                                .foregroundStyle(KoalaTheme.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 16)
            }
        }
    }

    // MARK: - Insight

    private func insightCard(_ night: SleepNight) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image("KoalaCharacter")
                .resizable()
                .scaledToFit()
                .frame(width: 40, height: 40)
                .clipShape(Circle())

            Text(insightText(for: night))
                .font(KoalaTypography.system(size: 16, weight: .semibold))
                .foregroundStyle(KoalaTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [KoalaTheme.lavender.opacity(0.16), KoalaTheme.teal.opacity(0.12)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private func emptyDayCard(for day: Date) -> some View {
        HomeCard {
            VStack(spacing: 12) {
                Image(systemName: "moon.zzz.fill")
                    .font(KoalaTypography.system(size: 34, weight: .bold))
                    .foregroundStyle(KoalaTheme.lavender)
                Text("No sleep tracked")
                    .font(KoalaTypography.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Nothing logged for \(dayControlLabel(day)). Swipe or pick another day, or track a night to fill it in.")
                    .font(KoalaTypography.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
        }
    }

    private func deleteNightButton(_ night: SleepNight) -> some View {
        Button(role: .destructive) {
            nightPendingDeletion = night
        } label: {
            Text("Delete this night's data")
                .font(KoalaTypography.system(size: 13, weight: .semibold))
                .foregroundStyle(KoalaTheme.coral.opacity(0.92))
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        .accessibilityLabel("Delete this night's data")
    }

    // MARK: - Stage helpers (top-to-bottom chart order)

    private let stageOrder: [SleepPhaseKind] = [.awake, .rem, .core, .deep]

    private func stageName(_ phase: SleepPhaseKind) -> String {
        switch phase {
        case .awake: "Awake"
        case .core: "Light"
        case .rem: "REM"
        case .deep: "Deep"
        }
    }

    private func stageColor(_ phase: SleepPhaseKind) -> Color {
        switch phase {
        case .awake: KoalaTheme.awakeBar
        case .core: KoalaTheme.lightBar
        case .rem: KoalaTheme.remBar
        case .deep: KoalaTheme.deepBar
        }
    }

    // MARK: - Derived values

    private struct StatsScoreBaseline {
        let average: Int
        let minimum: Int
        let maximum: Int
        let count: Int
    }

    private struct StatsQuestDetails {
        let title: String
        let detail: String
    }

    private func night(on day: Date) -> SleepNight? {
        store.nights.first { cal.isDate($0.sleepDay(calendar: cal), inSameDayAs: day) }
    }

    private func recordedRuns(on day: Date) -> [WakeRun] {
        WakeAlarmPresentation.recordedRuns(
            on: day,
            from: wakeAlarms.state.wakeRuns,
            calendar: cal
        )
    }

    private func personalScoreBaseline(for night: SleepNight) -> StatsScoreBaseline? {
        let scores = store.nights
            .filter { $0.id != night.id && $0.wakeTime < night.wakeTime }
            .sorted { $0.wakeTime > $1.wakeTime }
            .prefix(7)
            .map(\.quality)
        guard !scores.isEmpty,
              let minimum = scores.min(),
              let maximum = scores.max()
        else { return nil }
        let average = Int((Double(scores.reduce(0, +)) / Double(scores.count)).rounded())
        return StatsScoreBaseline(
            average: average,
            minimum: minimum,
            maximum: maximum,
            count: scores.count
        )
    }

    private func alarmHistoryTrailing(for runs: [WakeRun]) -> String {
        guard !runs.isEmpty else { return "Not recorded" }
        guard runs.count == 1, let run = runs.first else {
            return "\(runs.count) alarms"
        }
        return StatsWakeHistorySnapshot.make(run).durationLabel
    }

    private func energyTrailing(for runs: [WakeRun]) -> String {
        guard !runs.isEmpty else { return "Not recorded" }
        if runs.count == 1, let run = runs.first, let energy = morningEnergy(for: run) {
            return "\(energy) / 5"
        }
        let answeredCount = runs.filter { morningEnergy(for: $0) != nil }.count
        return answeredCount == 1 ? "1 check-in" : "\(answeredCount) check-ins"
    }

    private func morningEnergy(for run: WakeRun) -> Int? {
        guard let record = wakeCompletions.record(for: run.id),
              case let .answered(energy) = record.checkInState
        else { return nil }
        return energy
    }

    private func questDetails(for occurrence: WakeMissionOccurrence) -> StatsQuestDetails {
        switch occurrence {
        case let .objectHunt(objectHunt):
            StatsQuestDetails(
                title: "Object Hunt",
                detail: objectHunt.selectedTarget.displayName
            )
        case .makeBed:
            StatsQuestDetails(
                title: "Make the Bed",
                detail: "Morning reset verified"
            )
        case let .handstand(configuration):
            StatsQuestDetails(
                title: "Handstand",
                detail: "\(configuration.holdDurationSeconds)-second hold"
            )
        }
    }

    private func questRecordStatus(for run: WakeRun) -> String {
        switch run.questVerificationOutcome {
        case .verifiedOnline:
            "Verified"
        case .bypassedUnavailable:
            "Saved offline"
        case .manualAttestation:
            "Saved manually"
        case nil:
            "Recorded"
        }
    }

    private func signedScoreDelta(_ delta: Int) -> String {
        if delta == 0 { return "Usual" }
        return "\(delta > 0 ? "+" : "−")\(abs(delta))"
    }

    private func scoreRelationship(_ delta: Int) -> String {
        if delta >= 3 { return "above usual" }
        if delta <= -3 { return "below usual" }
        return "around usual"
    }

    private func timeText(_ date: Date) -> String {
        date.koalaTimeLabel()
    }

    private func deleteNight(_ night: SleepNight) {
        Haptics.impact(.medium)

        withAnimation(.snappy(duration: 0.28)) {
            store.deleteNight(id: night.id)
            if store.nights.isEmpty {
                selectedDay = today
                visibleMonth = today
                isCalendarExpanded = false
            }
        }
    }

    /// Total time actually asleep = time in bed minus awake time (falls back to the
    /// full in-bed window when a night has no stage estimates).
    private func timeAsleep(_ night: SleepNight) -> TimeInterval {
        let summary = night.phaseSummary
        guard summary.total > 0 else { return night.duration }
        return summary.rem + summary.core + summary.deep
    }

    private func comparisonLabel(for night: SleepNight) -> String {
        let avg = store.insights.averageQuality
        guard avg > 0, store.nights.count > 1 else { return "Your first tracked night" }
        let diff = Double(night.quality) - avg
        if diff >= 3 { return "Better than your average" }
        if diff <= -3 { return "Below your average" }
        return "Right around your average"
    }

    private func insightText(for night: SleepNight) -> String {
        let name = store.alarmSettings.mascotName
        let summary = night.phaseSummary
        let deepPct = summary.total > 0 ? summary.deep / summary.total : 0
        let goal = store.alarmSettings.sleepGoalHours

        if night.quality >= 80 && night.disturbances <= 1 {
            return "\(name) had a calm, unbroken night — recovery looked strong."
        }
        if night.disturbances >= 4 {
            return "\(night.disturbances) wake-ups broke the night up. An earlier wind-down may help you settle deeper."
        }
        if deepPct >= 0.18 {
            return "Lots of deep sleep tonight — \(Int((deepPct * 100).rounded()))% of your night — that's when your body repairs."
        }
        if night.hours < goal {
            return "You landed a little under your \(Int(goal.rounded()))h goal. A slightly earlier bedtime closes the gap."
        }
        return "A steady night overall. Keep your routine consistent to build on it."
    }

    private struct ScoreBand { let label: String; let color: Color }

    private func scoreBand(for score: Int) -> ScoreBand {
        switch score {
        case 85...: ScoreBand(label: "Excellent", color: KoalaTheme.goodGreen)
        case 70..<85: ScoreBand(label: "Great sleep", color: KoalaTheme.teal)
        case 55..<70: ScoreBand(label: "Fair night", color: KoalaTheme.amber)
        default: ScoreBand(label: "Rough night", color: KoalaTheme.coral)
        }
    }

    private func nightDotColor(_ day: Date) -> Color? {
        if let night = night(on: day) {
            return scoreBand(for: night.quality).color
        }
        return recordedRuns(on: day).isEmpty ? nil : KoalaTheme.iris
    }

    // MARK: - Calendar helpers

    private func weekDays(of day: Date) -> [Date] {
        let start = cal.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    private func monthDays(_ month: Date) -> [Date?] {
        let comps = cal.dateComponents([.year, .month], from: month)
        guard let first = cal.date(from: comps),
              let range = cal.range(of: .day, in: .month, for: first) else { return [] }
        let weekdayOfFirst = cal.component(.weekday, from: first)
        let leading = (weekdayOfFirst - cal.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: leading)
        for offset in range {
            days.append(cal.date(byAdding: .day, value: offset - 1, to: first))
        }
        return days
    }

    private func shiftMonth(_ delta: Int) {
        guard let next = cal.date(byAdding: .month, value: delta, to: visibleMonth) else { return }
        Haptics.impact(.light)
        withAnimation(.snappy(duration: 0.28)) { visibleMonth = next }
    }

    private var weekdayHeaders: [String] {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        // Reorder so the header starts on the calendar's first weekday (Monday).
        return (0..<7).map { symbols[(cal.firstWeekday - 1 + $0) % 7] }
    }

    private func weekdayLetter(_ day: Date) -> String {
        cal.veryShortStandaloneWeekdaySymbols[cal.component(.weekday, from: day) - 1]
    }

    private func dayControlLabel(_ day: Date) -> String {
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func monthYearLabel(_ month: Date) -> String {
        month.formatted(.dateTime.month(.wide).year())
    }

    private func timeLabel(_ date: Date) -> String {
        date.koalaTimeLabel()
    }
}

extension Calendar {
    /// Monday-first calendar used across the Stats date selector.
    static var koalaWeek: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        return calendar
    }
}

private struct StatsWakeHistorySnapshot {
    struct Event: Identifiable {
        let id: String
        let date: Date
        let label: String
    }

    let events: [Event]
    let timelineStart: Date
    let timelineEnd: Date
    let didFinish: Bool

    var duration: TimeInterval {
        max(0, timelineEnd.timeIntervalSince(timelineStart))
    }

    var durationLabel: String {
        didFinish ? duration.koalaDurationLabel : "In progress"
    }

    static func make(_ run: WakeRun) -> StatsWakeHistorySnapshot {
        var events: [Event] = []
        if let ringingStartedAt = run.ringingStartedAt {
            events.append(
                Event(
                    id: "ringing",
                    date: ringingStartedAt,
                    label: "rang"
                )
            )
        } else {
            events.append(
                Event(
                    id: "scheduled",
                    date: run.scheduledFor,
                    label: "scheduled"
                )
            )
        }
        if let missionStartedAt = run.missionStartedAt {
            events.append(
                Event(
                    id: "mission",
                    date: missionStartedAt,
                    label: "quest"
                )
            )
        }
        if let finishedAt = run.finishedAt {
            events.append(
                Event(
                    id: "finished",
                    date: finishedAt,
                    label: run.state == .complete ? "done" : "ended"
                )
            )
        }
        events.sort { $0.date < $1.date }
        let start = events.first?.date ?? run.scheduledFor
        let end = events.last?.date ?? start
        return StatsWakeHistorySnapshot(
            events: events,
            timelineStart: start,
            timelineEnd: end,
            didFinish: run.finishedAt != nil
        )
    }
}

private struct StatsRecordedAlarmSnapshot: Identifiable {
    let id: WakeRunID
    let scheduledFor: Date
    let state: WakeRunState
    let history: StatsWakeHistorySnapshot
    let wakeCheck: WakeCheckRecord?

    init(run: WakeRun, completion: WakeCompletionRecord?) {
        id = run.id
        scheduledFor = run.scheduledFor
        state = run.state
        history = StatsWakeHistorySnapshot.make(run)
        wakeCheck = completion?.wakeCheck
    }

    var statusLabel: String {
        switch state {
        case .scheduled:
            "Scheduled"
        case .ringing:
            "Ringing"
        case .mission:
            "Quest in progress"
        case .complete:
            "Completed"
        case .emergency:
            "Ended early"
        }
    }

    var statusColor: Color {
        switch state {
        case .complete:
            KoalaTheme.iris
        case .emergency:
            KoalaTheme.coral
        case .scheduled, .ringing, .mission:
            KoalaTheme.amber
        }
    }
}

private struct StatsRecordedAlarmList: View {
    let records: [StatsRecordedAlarmSnapshot]

    var body: some View {
        VStack(spacing: 18) {
            ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
                VStack(alignment: .leading, spacing: 14) {
                    if records.count > 1 {
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            Text(record.scheduledFor.koalaTimeLabel())
                                .font(KoalaTypography.system(size: 24, weight: .heavy, design: .rounded, role: .display))
                                .foregroundStyle(KoalaTheme.ink)
                                .monospacedDigit()
                            Text(record.statusLabel)
                                .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(record.statusColor)
                            Spacer(minLength: 8)
                            Text(record.history.durationLabel)
                                .font(KoalaTypography.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(KoalaTheme.inkMuted)
                        }
                    }

                    StatsTimeToWakeStrip(snapshot: record.history)

                    if let wakeCheck = record.wakeCheck {
                        StatsWakeCheckRow(record: wakeCheck)
                    }
                }

                if index < records.count - 1 {
                    Rectangle()
                        .fill(KoalaTheme.cardTrack)
                        .frame(height: 1)
                }
            }
        }
    }
}

private struct StatsWakeCheckRow: View {
    let record: WakeCheckRecord

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "alarm.waves.left.and.right")
                .font(KoalaTypography.system(size: 13, weight: .heavy))
                .foregroundStyle(statusColor)
                .frame(width: 30, height: 30)
                .background(statusColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Text("Wake Check")
                .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)

            Spacer(minLength: 8)

            Text(statusLabel)
                .font(KoalaTypography.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(statusColor)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 46)
        .background(KoalaTheme.cardTrack.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wake Check \(statusLabel)")
    }

    private var statusLabel: String {
        switch record.state {
        case .pending:
            "Scheduled \(record.scheduledFor.koalaTimeLabel())"
        case .completed:
            record.resolvedAt.map { "Completed \($0.koalaTimeLabel())" } ?? "Completed"
        case .emergency:
            "Ended early"
        case .schedulingFailed:
            "Not scheduled"
        }
    }

    private var statusColor: Color {
        switch record.state {
        case .completed:
            KoalaTheme.iris
        case .pending:
            KoalaTheme.amber
        case .emergency, .schedulingFailed:
            KoalaTheme.coral
        }
    }
}

private struct StatsTimeToWakeStrip: View {
    let snapshot: StatsWakeHistorySnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(snapshot.durationLabel)
                    .font(KoalaTypography.system(size: 38, weight: .heavy, design: .rounded, role: .display))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()
                if snapshot.didFinish {
                    Text("to finish")
                        .font(KoalaTypography.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(KoalaTheme.inkMuted)
                }
            }

            GeometryReader { geometry in
                let trackCenterY: CGFloat = 12
                let labelCenterY: CGFloat = 39
                let markerPositions = snapshot.events.map {
                    markerX(for: $0, width: geometry.size.width)
                }

                ZStack(alignment: .topLeading) {
                    Capsule(style: .continuous)
                        .fill(KoalaTheme.cardTrack)
                        .frame(width: geometry.size.width, height: 8)
                        .position(x: geometry.size.width / 2, y: trackCenterY)

                    if snapshot.didFinish,
                       let firstMarkerX = markerPositions.first,
                       let lastMarkerX = markerPositions.last {
                        Capsule(style: .continuous)
                            .fill(KoalaTheme.iris.opacity(0.7))
                            .frame(width: max(0, lastMarkerX - firstMarkerX), height: 8)
                            .position(
                                x: (firstMarkerX + lastMarkerX) / 2,
                                y: trackCenterY
                            )
                    }

                    ForEach(Array(snapshot.events.enumerated()), id: \.element.id) { index, event in
                        let markerX = markerX(for: event, width: geometry.size.width)

                        Circle()
                            .fill(index == 0 ? KoalaTheme.ink : KoalaTheme.iris)
                            .frame(width: 13, height: 13)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .position(x: markerX, y: trackCenterY)

                        VStack(spacing: 5) {
                            Text(event.date.koalaTimeLabel())
                                .font(KoalaTypography.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(KoalaTheme.ink)
                            Text(event.label)
                                .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(KoalaTheme.inkMuted)
                        }
                        .fixedSize()
                        .position(x: markerX, y: labelCenterY)
                    }
                }
            }
            .frame(height: 70)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private func markerX(for event: StatsWakeHistorySnapshot.Event, width: CGFloat) -> CGFloat {
        guard snapshot.duration > 0 else { return width / 2 }
        let fraction = event.date.timeIntervalSince(snapshot.timelineStart) / snapshot.duration
        return min(width - 30, max(30, width * CGFloat(fraction)))
    }

    private var accessibilityLabel: String {
        let events = snapshot.events
            .map { "\($0.label) at \($0.date.koalaTimeLabel())" }
            .joined(separator: ", ")
        return "Alarm history. \(snapshot.durationLabel). \(events)."
    }
}

private enum StatsMorningFeeling: Int {
    case exhausted = 1
    case tired
    case okay
    case refreshed
    case energized

    var title: String {
        switch self {
        case .exhausted: "Exhausted"
        case .tired: "Tired"
        case .okay: "Okay"
        case .refreshed: "Refreshed"
        case .energized: "Energized"
        }
    }

    var accessibilityLabel: String {
        "\(title), \(rawValue) out of 5"
    }
}

private struct StatsMorningEnergyRecord: Identifiable {
    let id: WakeRunID
    let scheduledFor: Date
    let energy: Int?
}

private struct StatsMorningEnergyList: View {
    let records: [StatsMorningEnergyRecord]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(records) { record in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.scheduledFor.koalaTimeLabel())
                            .font(KoalaTypography.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                            .monospacedDigit()
                        Text("alarm")
                            .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                    .frame(width: 62, alignment: .leading)

                    HStack(spacing: 5) {
                        ForEach(1...5, id: \.self) { value in
                            Capsule(style: .continuous)
                                .fill(
                                    value <= (record.energy ?? 0)
                                        ? KoalaTheme.iris
                                        : KoalaTheme.cardTrack
                                )
                                .frame(maxWidth: .infinity)
                                .frame(height: 6)
                        }
                    }

                    Text(feelingLabel(for: record.energy))
                        .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(record.energy == nil ? KoalaTheme.inkMuted : KoalaTheme.iris)
                        .frame(width: 64, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 58)
                .background(KoalaTheme.cardTrack.opacity(0.62), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilityLabel(for: record))
            }
        }
    }

    private func feelingLabel(for energy: Int?) -> String {
        energy.flatMap(StatsMorningFeeling.init(rawValue:))?.title.lowercased()
            ?? "not saved"
    }

    private func accessibilityLabel(for record: StatsMorningEnergyRecord) -> String {
        let time = record.scheduledFor.koalaTimeLabel()
        guard let feeling = record.energy.flatMap(StatsMorningFeeling.init(rawValue:)) else {
            return "\(time) alarm. No morning energy check-in saved."
        }
        return "\(time) alarm. \(feeling.accessibilityLabel)."
    }
}

private struct StatsMorningEnergyCard: View {
    let energy: Int?

    private let symbols = ["○", "◔", "◑", "◕", "●"]

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 7) {
                ForEach(1...5, id: \.self) { value in
                    Text(symbols[value - 1])
                        .font(KoalaTypography.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(value == energy ? KoalaTheme.iris : KoalaTheme.inkMuted.opacity(0.42))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            value == energy ? KoalaTheme.iris.opacity(0.11) : KoalaTheme.cardTrack,
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                }
            }

            HStack {
                Text(energy == nil ? "No check-in saved" : "Morning check-in")
                    .foregroundStyle(KoalaTheme.inkMuted)
                Spacer()
                if let energy, let feeling = StatsMorningFeeling(rawValue: energy) {
                    Text(feeling.title.lowercased())
                        .foregroundStyle(KoalaTheme.iris)
                }
            }
            .font(KoalaTypography.system(size: 12, weight: .bold, design: .rounded))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            energy.flatMap(StatsMorningFeeling.init(rawValue:))?.accessibilityLabel
                ?? "No morning energy check-in saved."
        )
    }
}

private struct StatsQuietEmptyState: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(KoalaTheme.inkMuted)
                .frame(width: 40, height: 40)
                .background(KoalaTheme.cardTrack, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(KoalaTypography.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text(detail)
                    .font(KoalaTypography.system(size: 12, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Sleep-stage timeline

/// A true nightly hypnogram: horizontal blocks show time spent in a stage and
/// vertical bridges make each transition easy to follow at a glance.
private struct SleepStageTimeline: View {
    let night: SleepNight
    let order: [SleepPhaseKind]

    private let labelWidth: CGFloat = 46
    private let laneSpacing: CGFloat = 32
    private let segmentHeight: CGFloat = 25

    private func color(_ phase: SleepPhaseKind) -> Color {
        switch phase {
        case .awake: KoalaTheme.awakeBar
        case .core: KoalaTheme.lightBar
        case .rem: KoalaTheme.remBar
        case .deep: KoalaTheme.deepBar
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 0) {
                ForEach(order, id: \.self) { phase in
                    Text(label(phase))
                        .font(KoalaTypography.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(KoalaTheme.inkSub)
                        .frame(width: labelWidth, height: laneSpacing, alignment: .leading)
                }
            }

            VStack(spacing: 8) {
                GeometryReader { _ in
                    Canvas { context, size in
                        drawGrid(in: &context, size: size)
                        drawSegments(in: &context, size: size)
                    }
                }
                .frame(height: laneSpacing * CGFloat(order.count))

                GeometryReader { geometry in
                    ForEach(Array(timeTicks.enumerated()), id: \.offset) { _, tick in
                        Text(tick.koalaTimeLabel())
                            .font(KoalaTypography.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .fixedSize()
                            .position(
                                x: tickX(tick, width: geometry.size.width),
                                y: geometry.size.height / 2
                            )
                    }
                }
                .frame(height: 20)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func drawGrid(in context: inout GraphicsContext, size: CGSize) {
        for index in order.indices {
            let y = laneSpacing * (CGFloat(index) + 0.5)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(KoalaTheme.cardTrack), lineWidth: 1)
        }
    }

    private func drawSegments(in context: inout GraphicsContext, size: CGSize) {
        let segments = visibleSegments
        guard !segments.isEmpty else { return }

        for (current, next) in zip(segments, segments.dropFirst()) {
            let x = xPosition(for: min(current.endDate, next.startDate), width: size.width)
            let startY = laneCenter(current.phase)
            let endY = laneCenter(next.phase)
            let bridge = CGRect(
                x: x - 1.5,
                y: min(startY, endY),
                width: 3,
                height: abs(endY - startY)
            )
            context.fill(
                Path(roundedRect: bridge, cornerRadius: 1.5),
                with: .color(color(next.phase).opacity(0.34))
            )
        }

        for segment in segments {
            let startX = xPosition(for: max(segment.startDate, night.bedtime), width: size.width)
            let endX = xPosition(for: min(segment.endDate, night.wakeTime), width: size.width)
            let width = max(3, endX - startX)
            let rect = CGRect(
                x: min(startX, max(0, size.width - width)),
                y: laneCenter(segment.phase) - segmentHeight / 2,
                width: min(width, size.width),
                height: segmentHeight
            )
            context.fill(
                Path(roundedRect: rect, cornerRadius: 6),
                with: .color(color(segment.phase))
            )
        }
    }

    private var visibleSegments: [SleepPhaseSegment] {
        night.phaseSegments
            .filter { $0.endDate > night.bedtime && $0.startDate < night.wakeTime }
            .sorted { $0.startDate < $1.startDate }
    }

    private var timeTicks: [Date] {
        let duration = max(night.duration, 1)
        let calendar = Calendar.current
        return (1...3).compactMap { index in
            let raw = night.bedtime.addingTimeInterval(duration * Double(index) / 3)
            let startOfHour = calendar.dateInterval(of: .hour, for: raw)?.start ?? raw
            let minutes = calendar.component(.minute, from: raw)
            let rounded = minutes >= 30
                ? calendar.date(byAdding: .hour, value: 1, to: startOfHour) ?? startOfHour
                : startOfHour
            return rounded > night.bedtime && rounded <= night.wakeTime ? rounded : nil
        }
        .reduce(into: [Date]()) { ticks, date in
            if ticks.last != date { ticks.append(date) }
        }
    }

    private func xPosition(for date: Date, width: CGFloat) -> CGFloat {
        let progress = date.timeIntervalSince(night.bedtime) / max(night.duration, 1)
        return width * CGFloat(min(1, max(0, progress)))
    }

    private func tickX(_ date: Date, width: CGFloat) -> CGFloat {
        // Keep the final label inside the plot while preserving its actual time position.
        min(width - 18, max(18, xPosition(for: date, width: width)))
    }

    private func laneCenter(_ phase: SleepPhaseKind) -> CGFloat {
        let index = order.firstIndex(of: phase) ?? 0
        return laneSpacing * (CGFloat(index) + 0.5)
    }

    private func label(_ phase: SleepPhaseKind) -> String {
        switch phase {
        case .awake: "Awake"
        case .rem: "REM"
        case .core: "Light"
        case .deep: "Deep"
        }
    }

    private var accessibilitySummary: String {
        let summary = night.phaseSummary
        return order
            .map { "\(label($0)) \(summary.duration(for: $0).koalaDurationLabel)" }
            .joined(separator: ", ")
    }
}

private struct SleepSoundWaveformStrip: View {
    let night: SleepNight
    let event: SleepSoundEventSegment?
    let events: [SleepSoundEventSegment]
    var barTint: Color?
    var drawsBackground = true
    var showsEventHighlights = true

    var body: some View {
        Canvas { context, size in
            let centerY = size.height / 2
            let (windowStart, windowEnd) = waveformWindow
            let total = max(windowEnd.timeIntervalSince(windowStart), 1)

            if showsEventHighlights {
                for soundEvent in events where soundEvent.endDate >= windowStart && soundEvent.startDate <= windowEnd {
                    let startProgress = bounded(soundEvent.startDate.timeIntervalSince(windowStart) / total, lower: 0, upper: 1)
                    let eventWidth = size.width * CGFloat(soundEvent.duration / total)
                    let x = size.width * CGFloat(startProgress)
                    let rect = CGRect(
                        x: x,
                        y: 6,
                        width: min(max(12, eventWidth), max(0, size.width - x)),
                        height: max(0, size.height - 12)
                    )
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: 12),
                        with: .color(soundEvent.kind.tint.opacity(soundEvent.id == event?.id ? 0.18 : 0.10))
                    )
                }
            }

            var dotted = Path()
            dotted.move(to: CGPoint(x: 0, y: centerY))
            dotted.addLine(to: CGPoint(x: size.width, y: centerY))
            context.stroke(
                dotted,
                with: .color((barTint ?? KoalaTheme.inkMuted).opacity(barTint == nil ? 0.24 : 0.34)),
                style: StrokeStyle(lineWidth: barTint == nil ? 2 : 1.6, lineCap: .round, dash: [1, 6])
            )

            let samples = night.audioSamples.filter { $0.timestamp >= windowStart && $0.timestamp <= windowEnd }
            let barCount = max(barTint == nil ? 24 : 32, Int(size.width / (barTint == nil ? 7 : 5)))
            let sampleBuckets = binnedSampleStrengths(
                samples,
                count: barCount,
                windowStart: windowStart,
                total: total
            )
            let realStrengths = sampleBuckets.compactMap { $0 }
            let realMin = realStrengths.min() ?? 0
            let realMax = realStrengths.max() ?? 0
            let realSpread = realMax - realMin
            let useSamples = realStrengths.count >= min(8, max(1, barCount / 3)) && realSpread > 0.05
            let step = size.width / CGFloat(max(barCount - 1, 1))
            let lineWidth = barTint == nil ? min(4, max(2.25, step * 0.34)) : min(3.2, max(1.9, step * 0.42))

            for index in 0..<barCount {
                let progress = Double(index) / Double(max(barCount - 1, 1))
                let date = windowStart.addingTimeInterval(total * progress)
                let fallback = fallbackStrength(index: index, progress: progress, date: date)
                let strength: Double
                if useSamples, let realStrength = sampleBuckets[index] {
                    strength = normalizedRealStrength(realStrength, lower: realMin, upper: realMax)
                } else if useSamples {
                    strength = fallback * 0.62
                } else {
                    strength = fallback
                }

                let height = min(size.height - 10, max(8, CGFloat(strength) * (size.height - 8)))
                let x = CGFloat(index) * step
                var bar = Path()
                bar.move(to: CGPoint(x: x, y: centerY - height / 2))
                bar.addLine(to: CGPoint(x: x, y: centerY + height / 2))
                context.stroke(
                    bar,
                    with: .color((barTint ?? tint(for: date)).opacity(barTint == nil ? opacity(for: date) : 0.82)),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
            }
        }
        .background {
            if drawsBackground {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(KoalaTheme.cardTrack.opacity(0.46))
            }
        }
        .accessibilityHidden(true)
    }

    private var waveformWindow: (start: Date, end: Date) {
        if let event {
            return (
                maxDate(night.bedtime, event.startDate.addingTimeInterval(-90)),
                minDate(night.wakeTime, event.endDate.addingTimeInterval(90))
            )
        }
        return (night.bedtime, night.wakeTime)
    }

    private func binnedSampleStrengths(
        _ samples: [SleepAudioSample],
        count: Int,
        windowStart: Date,
        total: TimeInterval
    ) -> [Double?] {
        guard count > 0 else { return [] }

        var buckets = Array<Double?>(repeating: nil, count: count)
        for sample in samples {
            let progress = bounded(sample.timestamp.timeIntervalSince(windowStart) / total, lower: 0, upper: 1)
            let index = min(count - 1, max(0, Int((Double(count - 1) * progress).rounded())))
            let strength = sampleStrength(sample)
            buckets[index] = max(buckets[index] ?? 0, strength)
        }
        return buckets
    }

    private func sampleStrength(_ sample: SleepAudioSample) -> Double {
        let signalScore = normalized(sample.signalToNoiseRatio, floor: 3, ceiling: 22)
        let peakScore = normalized(sample.peakPower - sample.noiseFloorPower, floor: 4, ceiling: 26)
        let averageScore = normalized(sample.averagePower - sample.noiseFloorPower, floor: 3, ceiling: 22)
        let variationScore = normalized(sample.loudnessVariation, floor: 0.8, ceiling: 8)
        let transientScore = bounded(sample.transientScore, lower: 0, upper: 1)
        let restlessScore = bounded(sample.restlessnessScore, lower: 0, upper: 1)

        return bounded(
            signalScore * 0.22
                + peakScore * 0.22
                + averageScore * 0.13
                + variationScore * 0.18
                + transientScore * 0.17
                + restlessScore * 0.08,
            lower: 0.05,
            upper: 1
        )
    }

    private func normalizedRealStrength(_ strength: Double, lower: Double, upper: Double) -> Double {
        let spread = max(upper - lower, 0.01)
        return bounded(0.16 + ((strength - lower) / spread) * 0.78, lower: 0.10, upper: 0.94)
    }

    private func fallbackStrength(index: Int, progress: Double, date: Date) -> Double {
        let activity = activityBase(at: date)
        let cadence = abs(sin(Double(index) * 0.91 + progress * .pi)) * 0.36
        let jitter = abs(sin(Double(index) * 2.17 + 0.35)) * 0.22
        let taper = event.map { eventEnvelope($0, at: date) } ?? 1

        return bounded(activity * (0.62 + cadence + jitter) * taper, lower: 0.09, upper: 0.94)
    }

    private func activityBase(at date: Date) -> Double {
        if let event {
            return contains(date, in: event) ? 0.42 + event.confidence * 0.38 : 0.15
        }

        if let soundEvent = events.first(where: { contains(date, in: $0) }) {
            return 0.34 + soundEvent.confidence * 0.36
        }

        return 0.26
    }

    private func eventEnvelope(_ event: SleepSoundEventSegment, at date: Date) -> Double {
        guard contains(date, in: event) else { return 0.55 }

        let progress = bounded(date.timeIntervalSince(event.startDate) / max(event.duration, 1), lower: 0, upper: 1)
        return 0.68 + sin(progress * .pi) * 0.32
    }

    private func tint(for date: Date) -> Color {
        if let event, contains(date, in: event) {
            return event.kind.tint
        }

        if let soundEvent = events.first(where: { contains(date, in: $0) }) {
            return soundEvent.kind.tint
        }

        return KoalaTheme.inkSub
    }

    private func opacity(for date: Date) -> Double {
        if let event {
            return contains(date, in: event) ? 0.84 : 0.38
        }
        return events.contains(where: { contains(date, in: $0) }) ? 0.78 : 0.46
    }

    private func contains(_ date: Date, in event: SleepSoundEventSegment) -> Bool {
        date >= event.startDate && date <= event.endDate
    }

    private func normalized(_ value: Double, floor: Double, ceiling: Double) -> Double {
        bounded((value - floor) / (ceiling - floor), lower: 0, upper: 1)
    }

    private func bounded(_ value: Double, lower: Double, upper: Double) -> Double {
        min(max(value.isFinite ? value : lower, lower), upper)
    }

    private func minDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs < rhs ? lhs : rhs
    }

    private func maxDate(_ lhs: Date, _ rhs: Date) -> Date {
        lhs > rhs ? lhs : rhs
    }
}

@MainActor
private final class SleepRecordingPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playingID: SleepAudioRecording.ID?
    @Published private(set) var playingEventID: SleepSoundEventSegment.ID?
    @Published var errorMessage: String?

    private var player: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    func toggle(_ recording: SleepAudioRecording) {
        if playingID == recording.id {
            stop()
        } else {
            play(recording)
        }
    }

    func toggle(_ recording: SleepAudioRecording, event: SleepSoundEventSegment) {
        if playingID == recording.id, playingEventID == event.id {
            stop()
        } else {
            play(recording, event: event)
        }
    }

    func play(_ recording: SleepAudioRecording) {
        play(recording, event: nil)
    }

    func play(_ recording: SleepAudioRecording, event: SleepSoundEventSegment?) {
        stop()
        errorMessage = nil

        guard let url = SleepAudioRecordingStore.url(for: recording),
              FileManager.default.fileExists(atPath: url.path)
        else {
            errorMessage = "Recording file not found."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)

            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            if let event {
                player.currentTime = max(0, min(player.duration, event.startDate.timeIntervalSince(recording.startedAt)))
            }
            guard player.play() else {
                errorMessage = "Recording could not be played."
                return
            }
            self.player = player
            playingID = recording.id
            playingEventID = event?.id
            if let event {
                scheduleStop(after: min(event.duration + 1.0, max(1, player.duration - player.currentTime)))
            }
        } catch {
            errorMessage = "Recording could not be played."
        }
    }

    func stop() {
        guard player != nil || stopTask != nil || playingID != nil || playingEventID != nil else {
            return
        }

        stopTask?.cancel()
        stopTask = nil
        player?.stop()
        player = nil
        if playingID != nil {
            playingID = nil
        }
        if playingEventID != nil {
            playingEventID = nil
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.player = nil
            self.playingID = nil
            self.playingEventID = nil
            self.stopTask?.cancel()
            self.stopTask = nil
        }
    }

    private func scheduleStop(after seconds: TimeInterval) {
        stopTask = Task { [weak self] in
            let nanoseconds = UInt64(max(0.2, seconds) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.stop()
            }
        }
    }
}
