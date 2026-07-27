import AVFoundation
import SwiftUI

/// Single-night statistics screen. Pick any night from the week strip (which
/// expands into a full month calendar) and the whole page — score, sleep stages,
/// key stats, sound events, and insight — describes that one night.
/// All values come from real `KoalaStore` data.
struct StatisticsView: View {
    @EnvironmentObject private var store: KoalaStore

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

    var body: some View {
        ZStack(alignment: .top) {
            KoalaTheme.appCanvas.ignoresSafeArea()

            VStack(spacing: 18) {
                // Pinned: the header and date selector stay fixed at the top — only the
                // cards below scroll, so the whole screen can't be dragged/bounced.
                VStack(spacing: 18) {
                    header
                    if !store.nights.isEmpty {
                        dateSelector
                    }
                }
                .padding(.horizontal, 16)
                .animation(.snappy(duration: 0.32), value: isCalendarExpanded)
                .animation(.snappy(duration: 0.28), value: selectedDay)

                if store.nights.isEmpty {
                    ScrollView(showsIndicators: false) {
                        NotEnoughDataView(message: "Track a night with Koala and your nightly score, sleep pattern, and stages will appear here.")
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
                            ScrollView(showsIndicators: false) {
                                dayContent(for: day)
                                    .padding(.horizontal, 16)
                                    // Clear the floating tab bar (the page doesn't inherit
                                    // the tab bar's bottom safe-area inset).
                                    .padding(.bottom, 96)
                            }
                            .scrollBounceBehavior(.basedOnSize)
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
            if let last = store.lastNight {
                selectedDay = last.sleepDay(calendar: cal)
                visibleMonth = selectedDay
            }
            didInitSelection = true
        }
        .onChange(of: selectedDay) { _, _ in
            // One light tick per day change — covers both swipes and date-strip taps.
            Haptics.impact(.light)
            selectedSoundEventID = nil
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
                withAnimation(.snappy(duration: 0.32)) {
                    if !isCalendarExpanded { visibleMonth = selectedDay }
                    isCalendarExpanded.toggle()
                }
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
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .top)),
                    removal: .opacity
                ))
        } else {
            weekStrip
        }
    }

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(weekDays(of: selectedDay), id: \.self) { day in
                weekDayCell(day)
            }
        }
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
    /// back, whichever is earlier) up to today, always including the selected day.
    private var dayWindow: [Date] {
        let earliest = store.nights.map { $0.sleepDay(calendar: cal) }.min()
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

    // MARK: - Per-day content

    @ViewBuilder
    private func dayContent(for day: Date) -> some View {
        if let night = night(on: day) {
            VStack(spacing: 18) {
                heroCard(night)
                stagesCard(night)
                statGrid(night)
                sleepSoundsCard(night)
                insightCard(night)
                deleteNightButton(night)
            }
        } else {
            emptyDayCard(for: day)
        }
    }

    // MARK: - Hero (koala + score + status)

    private func heroCard(_ night: SleepNight) -> some View {
        let band = scoreBand(for: night.quality)
        return HomeCard {
            VStack(spacing: 10) {
                Image("KoalaCharacter")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .background {
                        Circle()
                            .fill(RadialGradient(
                                colors: [band.color.opacity(0.22), .clear],
                                center: .center, startRadius: 4, endRadius: 92
                            ))
                            .frame(width: 188, height: 188)
                    }
                    .padding(.top, 4)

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
        .background(KoalaTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 6)
    }

    // MARK: - Snoring / talking

    private func sleepSoundsCard(_ night: SleepNight) -> some View {
        let events = night.soundEvents.sorted { $0.startDate < $1.startDate }
        let selectedEvent = selectedSoundEvent(in: events)

        return HomeCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    cardTitle("Snoring & talking")
                    Spacer()
                    if !events.isEmpty {
                        Text(soundCountLabel(events.count))
                            .font(KoalaTypography.system(size: 12, weight: .bold))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                }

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
            HomeCard(padding: 20) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("Sleep stages")
                            .font(KoalaTypography.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.ink)
                        Spacer(minLength: 8)
                        Text("\(timeAsleep(night).koalaDurationLabel) asleep")
                            .font(KoalaTypography.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkSub)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }

                    SleepStageTimeline(night: night, order: stageOrder)
                        .frame(height: 174)
                        .padding(.top, 18)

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
            )
        )
        .background(KoalaTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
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

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(KoalaTypography.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(KoalaTheme.inkMuted)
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

    private func night(on day: Date) -> SleepNight? {
        store.nights.first { cal.isDate($0.sleepDay(calendar: cal), inSameDayAs: day) }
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
        guard let night = night(on: day) else { return nil }
        return scoreBand(for: night.quality).color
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
        date.formatted(date: .omitted, time: .shortened)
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
                        Text(tick.formatted(date: .omitted, time: .shortened))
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
        stopTask?.cancel()
        stopTask = nil
        player?.stop()
        player = nil
        playingID = nil
        playingEventID = nil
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
