import SwiftUI

/// Single-night statistics screen. Pick any night from the week strip (which
/// expands into a full month calendar) and the whole page — score, sleep-pattern
/// curve, key stats, stage breakdown, and insight — describes that one night.
/// All values come from real `KoalaStore` data.
struct StatisticsView: View {
    @EnvironmentObject private var store: KoalaStore

    @State private var selectedDay = Calendar.koalaWeek.startOfDay(for: Date())
    @State private var visibleMonth = Calendar.koalaWeek.startOfDay(for: Date())
    @State private var isCalendarExpanded = false
    @State private var didInitSelection = false

    private var cal: Calendar { .koalaWeek }
    private var today: Date { cal.startOfDay(for: Date()) }

    private var selectedNight: SleepNight? { night(on: selectedDay) }

    var body: some View {
        ZStack(alignment: .top) {
            KoalaTheme.night.ignoresSafeArea()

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
                selectedDay = cal.startOfDay(for: last.date)
                visibleMonth = selectedDay
            }
            didInitSelection = true
        }
        .onChange(of: selectedDay) { _, _ in
            // One light tick per day change — covers both swipes and date-strip taps.
            Haptics.impact(.light)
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
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .rotationEffect(.degrees(isCalendarExpanded ? 180 : 0))
                }
            }
            .buttonStyle(.plain)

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
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.white.opacity(0.12), in: Circle())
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
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.secondaryText)

                VStack(spacing: 5) {
                    Text("\(cal.component(.day, from: day))")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(isSelected ? KoalaTheme.ink : (isFuture ? .white.opacity(0.3) : .white))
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
                            .stroke(.white.opacity(0.28), lineWidth: 1)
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
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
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
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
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
        let earliest = store.nights.map { cal.startOfDay(for: $0.date) }.min()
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
                sleepPatternCard(night)
                statGrid(night)
                stagesCard(night)
                insightCard(night)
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
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .padding(.top, 2)

                Text(band.label)
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(band.color)

                Text(comparisonLabel(for: night))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Sleep pattern (depth curve)

    @ViewBuilder
    private func sleepPatternCard(_ night: SleepNight) -> some View {
        if night.phaseSegments.count > 1 {
            HomeCard {
                VStack(alignment: .leading, spacing: 0) {
                    cardTitle("Sleep pattern")
                    SleepDepthCurve(night: night)
                        .frame(height: 150)
                        .padding(.top, 18)
                    HStack {
                        Text(timeLabel(night.bedtime))
                        Spacer()
                        Text(timeLabel(night.wakeTime))
                    }
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .padding(.top, 14)
                }
            }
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
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(KoalaTheme.inkMuted)
            Text(value)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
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

    // MARK: - Sleep stages

    @ViewBuilder
    private func stagesCard(_ night: SleepNight) -> some View {
        let summary = night.phaseSummary
        if summary.total > 0 {
            HomeCard {
                VStack(alignment: .leading, spacing: 0) {
                    cardTitle("Sleep stages")

                    StageBar(summary: summary, order: stageOrder)
                        .frame(height: 12)
                        .padding(.top, 16)

                    VStack(spacing: 0) {
                        ForEach(Array(stageOrder.enumerated()), id: \.element) { index, phase in
                            HStack(spacing: 11) {
                                Circle().fill(stageColor(phase)).frame(width: 11, height: 11)
                                Text(stageName(phase))
                                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                                    .foregroundStyle(KoalaTheme.inkSub)
                                Spacer()
                                Text(summary.duration(for: phase).koalaDurationLabel)
                                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                                    .foregroundStyle(KoalaTheme.ink)
                            }
                            .padding(.vertical, 13)
                            if index < stageOrder.count - 1 {
                                Divider().overlay(KoalaTheme.cardTrack)
                            }
                        }
                    }
                    .padding(.top, 18)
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
                .font(.system(size: 16, weight: .semibold))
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
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(KoalaTheme.lavender)
                Text("No sleep tracked")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Nothing logged for \(dayControlLabel(day)). Swipe or pick another day, or track a night to fill it in.")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
        }
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(KoalaTheme.inkMuted)
    }

    // MARK: - Stage helpers (mockup order/naming: Awake · Light · Dream · Deep)

    private let stageOrder: [SleepPhaseKind] = [.awake, .core, .rem, .deep]

    private func stageName(_ phase: SleepPhaseKind) -> String {
        switch phase {
        case .awake: "Awake"
        case .core: "Light"
        case .rem: "Dream"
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
        store.nights.first { cal.isDate($0.date, inSameDayAs: day) }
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

// MARK: - Sleep depth curve

/// A single smooth "depth" curve for one night: the line rides high when the
/// sleeper is near waking and dips toward Deep, built from the night's phase
/// segments. The precise per-stage durations live in the Sleep stages card below,
/// so this stays a calm shape rather than a dense hypnogram.
private struct SleepDepthCurve: View {
    let night: SleepNight

    /// 0 = shallowest (Awake) … 3 = deepest (Deep), matching the app's lane order.
    private func depth(_ phase: SleepPhaseKind) -> Double {
        switch phase {
        case .awake: 0
        case .rem: 1
        case .core: 2
        case .deep: 3
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let segments = night.phaseSegments.sorted { $0.startDate < $1.startDate }
            let start = night.bedtime
            let total = max(night.wakeTime.timeIntervalSince(start), 1)

            let points = curvePoints(segments: segments, width: w, height: h, start: start, total: total)
            let line = smoothPath(points)

            ZStack {
                // soft fill under the curve
                fillPath(from: line, points: points, height: h)
                    .fill(LinearGradient(
                        colors: [KoalaTheme.teal.opacity(0.22), KoalaTheme.teal.opacity(0.02)],
                        startPoint: .top, endPoint: .bottom
                    ))

                // the curve itself
                line.stroke(
                    LinearGradient(
                        colors: [KoalaTheme.lavender, KoalaTheme.teal],
                        startPoint: .leading, endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sleep pattern from \(night.bedtime.formatted(date: .omitted, time: .shortened)) to \(night.wakeTime.formatted(date: .omitted, time: .shortened))")
    }

    /// Sample the night's depth on an even time grid, then moving-average smooth it so
    /// short Awake/Dream blips become gentle rises rather than tall spikes — a calm wave,
    /// not a noisy hypnogram. The exact stage durations live in the Sleep stages card.
    private func curvePoints(segments: [SleepPhaseSegment], width: CGFloat, height: CGFloat, start: Date, total: TimeInterval) -> [CGPoint] {
        func y(_ level: Double) -> CGFloat { 10 + (height - 20) * CGFloat(level / 3) }
        guard !segments.isEmpty else {
            return [CGPoint(x: 0, y: height / 2), CGPoint(x: width, y: height / 2)]
        }

        let sampleCount = 90
        func depthAt(_ t: TimeInterval) -> Double {
            let time = start.addingTimeInterval(t)
            for segment in segments where time >= segment.startDate && time < segment.endDate {
                return depth(segment.phase)
            }
            return depth(time < segments[0].startDate ? segments[0].phase : (segments.last?.phase ?? .core))
        }

        let raw: [Double] = (0..<sampleCount).map { i in
            depthAt(total * Double(i) / Double(sampleCount - 1))
        }

        let window = 7
        let smoothed: [Double] = (0..<sampleCount).map { i in
            let lo = max(0, i - window), hi = min(sampleCount - 1, i + window)
            return raw[lo...hi].reduce(0, +) / Double(hi - lo + 1)
        }

        return (0..<sampleCount).map { i in
            CGPoint(x: width * CGFloat(i) / CGFloat(sampleCount - 1), y: y(smoothed[i]))
        }
    }

    /// Catmull-Rom → cubic Bézier so the line glides through every point.
    private func smoothPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        for i in 0..<(points.count - 1) {
            let p0 = i == 0 ? points[0] : points[i - 1]
            let p1 = points[i]
            let p2 = points[i + 1]
            let p3 = (i + 2 < points.count) ? points[i + 2] : p2
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }

    private func fillPath(from line: Path, points: [CGPoint], height: CGFloat) -> Path {
        var path = line
        if let lastX = points.last?.x, let firstX = points.first?.x {
            path.addLine(to: CGPoint(x: lastX, y: height))
            path.addLine(to: CGPoint(x: firstX, y: height))
            path.closeSubpath()
        }
        return path
    }
}

// MARK: - Stage proportion bar

/// A single rounded bar split into stage-colored segments by their share of the
/// night — a compact legend/visual companion to the stage duration rows.
private struct StageBar: View {
    let summary: SleepPhaseSummary
    let order: [SleepPhaseKind]

    private func color(_ phase: SleepPhaseKind) -> Color {
        switch phase {
        case .awake: KoalaTheme.awakeBar
        case .core: KoalaTheme.lightBar
        case .rem: KoalaTheme.remBar
        case .deep: KoalaTheme.deepBar
        }
    }

    var body: some View {
        GeometryReader { geo in
            let total = max(summary.total, 1)
            let visible = order.filter { summary.duration(for: $0) > 0 }
            HStack(spacing: 2) {
                ForEach(visible, id: \.self) { phase in
                    color(phase)
                        .frame(width: max(6, geo.size.width * CGFloat(summary.duration(for: phase) / total)))
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
            .clipShape(Capsule())
        }
    }
}

