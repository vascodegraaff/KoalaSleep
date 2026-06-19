import SwiftUI

/// Weekly statistics screen — adapts "Koala Sleep Stats" to the Home theme
/// (navy background, white rounded cards, heavy rounded typography). All values
/// are derived from real `KoalaStore` data.
struct StatisticsView: View {
    @EnvironmentObject private var store: KoalaStore

    private var nights: [SleepNight] { store.recentNights } // oldest → newest, last 7

    var body: some View {
        ZStack(alignment: .top) {
            KoalaTheme.night.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    header

                    if nights.isEmpty {
                        NotEnoughDataView(message: "Track a night with Koala and your weekly score, stages, and habits will appear here.")
                    } else {
                        summarySection
                        scoreCard
                        stagesCard
                        stageTimelineCard
                        timeAsleepCard
                        habitsCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 36)
            }
            .safeAreaPadding(.top, 8)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Statistics")
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("This week")
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.secondaryText)
            }
            Spacer()
            HStack(spacing: 18) {
                Image(systemName: "chevron.left")
                    .foregroundStyle(.white)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.white.opacity(0.3))
            }
            .font(.system(size: 18, weight: .heavy))
            .padding(.top, 8)
        }
    }

    // MARK: - Summary (ring + stat grid)

    private var summarySection: some View {
        HStack(spacing: 18) {
            QualityRing(score: Int(store.insights.averageQuality.rounded()))

            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    summaryStat(emoji: "🌙", value: "\(nights.count)", label: "Nights")
                    summaryStat(emoji: "😴", value: store.insights.averageDurationLabel, label: "Avg asleep")
                }
                HStack(spacing: 8) {
                    summaryStat(emoji: "🛏️", value: averageBedtimeLabel, label: "Avg bedtime")
                    summaryStat(emoji: "🔔", value: "\(averageWakeUps)", label: "Avg wake-ups")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
    }

    private func summaryStat(emoji: String, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 7) {
                Text(emoji).font(.system(size: 20))
                Text(value)
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(label)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(KoalaTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Sleep score card

    private var scoreCard: some View {
        HomeCard {
            VStack(alignment: .leading, spacing: 0) {
                cardTitle("Sleep score")

                HStack(alignment: .top) {
                    scoreStat(emoji: "⏱️", value: "\(Int(store.insights.averageQuality.rounded()))", label: "Avg. score", color: KoalaTheme.ink)
                    Spacer()
                    scoreStat(emoji: "⭐", value: "\(bestNight)", label: "Best night", color: KoalaTheme.ink)
                    Spacer()
                    scoreStat(emoji: weekTrend >= 0 ? "▲" : "▼",
                              value: "\(weekTrend >= 0 ? "+" : "")\(weekTrend)",
                              label: "This week",
                              color: weekTrend >= 0 ? KoalaTheme.goodGreen : KoalaTheme.coral)
                }
                .padding(.top, 14)

                StatLineChart(
                    points: nights.map { (weekdayNarrow($0.date), Double($0.quality)) },
                    average: store.insights.averageQuality
                )
                .frame(height: 172)
                .padding(.top, 18)
            }
        }
    }

    private func scoreStat(emoji: String, value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Text(emoji).font(.system(size: 18))
                Text(value)
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
            }
            Text(label)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
    }

    // MARK: - Sleep stages card

    private var stagesCard: some View {
        let summary = SleepPhaseSummary(nights: nights)
        return HomeCard {
            VStack(alignment: .leading, spacing: 0) {
                cardTitle("Sleep stages")

                HStack(spacing: 10) {
                    stagePercent("Deep", summary.percentage(for: .deep), KoalaTheme.deepBar)
                    stagePercent("REM", summary.percentage(for: .rem), KoalaTheme.remBar)
                    stagePercent("Light", summary.percentage(for: .core), KoalaTheme.lightBar)
                }
                .padding(.top, 16)

                StageStackedBars(nights: nights, weekday: weekdayNarrow)
                    .frame(height: 172)
                    .padding(.top, 22)

                Divider().overlay(KoalaTheme.cardTrack).padding(.top, 18)

                Text(stageHeadline(summary))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .padding(.top, 16)
                Text(stageMessage(summary))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
    }

    private func stagePercent(_ name: String, _ fraction: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Circle().fill(color).frame(width: 11, height: 11)
                Text(name)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(KoalaTheme.inkSub)
            }
            Text("\(Int((fraction * 100).rounded()))%")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.ink)
            Capsule().fill(KoalaTheme.cardTrack).frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule().fill(color)
                            .frame(width: geo.size.width * CGFloat(min(1, fraction / 0.6)))
                    }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Stage transitions card (per-night hypnogram)

    @ViewBuilder
    private var stageTimelineCard: some View {
        if let night = nights.last, night.phaseSegments.count > 1 {
            let transitions = night.phaseSegments.count - 1
            HomeCard {
                VStack(alignment: .leading, spacing: 0) {
                    cardTitle("Stage transitions")
                    Text("\(timelineDateLabel(night.date)) · \(transitions) stage changes")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(KoalaTheme.inkMuted)
                        .padding(.top, 4)

                    StageHypnogram(night: night)
                        .padding(.top, 20)

                    timeAxis(night)
                        .padding(.top, 12)
                }
            }
        }
    }

    private func timeAxis(_ night: SleepNight) -> some View {
        let midpoint = night.bedtime.addingTimeInterval(night.duration / 2)
        return VStack(spacing: 4) {
            HStack {
                Text(timeLabel(night.bedtime))
                Spacer()
                Text(timeLabel(midpoint))
                Spacer()
                Text(timeLabel(night.wakeTime))
            }
            .font(.system(size: 14, weight: .heavy, design: .rounded))
            .foregroundStyle(KoalaTheme.inkSub)

            HStack {
                Text("Time you got to bed")
                Spacer()
                Text("Time out of bed")
            }
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(KoalaTheme.inkMuted)
        }
    }

    private func timeLabel(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    private func timelineDateLabel(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    // MARK: - Time asleep card

    private var timeAsleepCard: some View {
        HomeCard {
            VStack(alignment: .leading, spacing: 0) {
                cardTitle("Sleep regularity")
                HStack(spacing: 9) {
                    Text("🌙").font(.system(size: 22))
                    Text(store.insights.averageDurationLabel)
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundStyle(KoalaTheme.ink)
                }
                .padding(.top, 12)
                Text("Daily avg.")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .padding(.top, 4)

                SleepPeriodChart(nights: nights)
                    .frame(height: 224)
                    .padding(.top, 20)
            }
        }
    }

    // MARK: - Sleep habits card

    private var habitsCard: some View {
        HomeCard {
            VStack(alignment: .leading, spacing: 0) {
                cardTitle("Sleep habits")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 24) {
                    habitStat(emoji: "📊", value: "\(regularity)", unit: "%", label: "Regularity", color: KoalaTheme.ink)
                    habitStat(emoji: "🔔", value: "\(averageWakeUps)", unit: "", label: "Avg wake-ups", color: KoalaTheme.ink)
                    habitStat(emoji: "✅", value: "\(store.insights.completedHabitsToday)/\(store.insights.totalHabits)", unit: "", label: "Habits today", color: KoalaTheme.ink)
                    habitStat(emoji: "🛌", value: sleepDebtLabel, unit: "", label: "Sleep debt", color: KoalaTheme.amber)
                }
                .padding(.top, 18)
            }
        }
    }

    private func habitStat(emoji: String, value: String, unit: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                Text(emoji).font(.system(size: 22))
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(value)
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(color)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(KoalaTheme.inkMuted)
                    }
                }
            }
            Text(label)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 18, weight: .heavy, design: .rounded))
            .foregroundStyle(KoalaTheme.inkMuted)
    }

    // MARK: - Derived values

    private var bestNight: Int { nights.map(\.quality).max() ?? 0 }

    private var weekTrend: Int {
        guard let first = nights.first?.quality, let last = nights.last?.quality else { return 0 }
        return last - first
    }

    private var averageWakeUps: Int {
        guard !nights.isEmpty else { return 0 }
        return Int((Double(nights.map(\.disturbances).reduce(0, +)) / Double(nights.count)).rounded())
    }

    private var regularity: Int {
        max(0, min(100, 100 - store.insights.consistencyMinutes))
    }

    private var sleepDebtLabel: String {
        let goal = store.alarmSettings.sleepGoalHours
        let debtHours = nights.reduce(0.0) { $0 + max(0, goal - $1.hours) }
        return TimeInterval(debtHours * 3_600).koalaDurationLabel
    }

    private var averageBedtimeLabel: String {
        guard !nights.isEmpty else { return "--" }
        let calendar = Calendar.current
        let minutes = nights.map { night -> Int in
            let comps = calendar.dateComponents([.hour, .minute], from: night.bedtime)
            let m = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
            return m < 12 * 60 ? m + 24 * 60 : m
        }
        let avg = minutes.reduce(0, +) / minutes.count
        return clockLabel(avg)
    }

    private func clockLabel(_ minutesOfDay: Int) -> String {
        let total = ((minutesOfDay % (24 * 60)) + 24 * 60) % (24 * 60)
        var comps = DateComponents()
        comps.hour = total / 60
        comps.minute = total % 60
        let date = Calendar.current.date(from: comps) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    private func weekdayNarrow(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.narrow))
    }

    private func stageHeadline(_ summary: SleepPhaseSummary) -> String {
        summary.percentage(for: .deep) >= 0.13 ? "Deep sleep on point 🌿" : "Room for deeper sleep 🌱"
    }

    private func stageMessage(_ summary: SleepPhaseSummary) -> String {
        let deep = Int((summary.percentage(for: .deep) * 100).rounded())
        let name = store.alarmSettings.mascotName
        if summary.percentage(for: .deep) >= 0.13 {
            return "\(name) spent \(deep)% in deep sleep — right in the healthy range. Keep that wind-down routine."
        }
        return "\(name) spent \(deep)% in deep sleep this week. An earlier, calmer wind-down can lift it."
    }
}

// MARK: - Charts (hand-rolled to match the design)

private struct QualityRing: View {
    let score: Int

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.12), lineWidth: 14)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, Double(score) / 100))))
                .stroke(
                    LinearGradient(colors: [KoalaTheme.iris, KoalaTheme.plum],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(score)")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Quality")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(KoalaTheme.secondaryText)
            }
        }
        .frame(width: 128, height: 128)
        .accessibilityLabel("Average quality \(score)")
    }
}

private struct StatLineChart: View {
    let points: [(label: String, value: Double)]
    let average: Double
    var domain: ClosedRange<Double> = 0...100

    private let inset: CGFloat = 12
    private let labelHeight: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let chartH = geo.size.height - labelHeight
            let n = points.count

            ZStack(alignment: .topLeading) {
                // average line
                Path { p in
                    let y = yPos(average, chartH)
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: w, y: y))
                }
                .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [2, 4]))
                .foregroundStyle(KoalaTheme.inkSub.opacity(0.6))

                // score line
                Path { p in
                    for (i, pt) in points.enumerated() {
                        let point = CGPoint(x: xPos(i, w, n), y: yPos(pt.value, chartH))
                        if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
                    }
                }
                .stroke(KoalaTheme.iris, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))

                // points
                ForEach(points.indices, id: \.self) { i in
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(KoalaTheme.remBar, lineWidth: 5))
                        .frame(width: 16, height: 16)
                        .position(x: xPos(i, w, n), y: yPos(points[i].value, chartH))
                }

                // x labels
                ForEach(points.indices, id: \.self) { i in
                    Text(points[i].label)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(i == points.count - 1 ? KoalaTheme.ink : KoalaTheme.inkMuted)
                        .position(x: xPos(i, w, n), y: geo.size.height - labelHeight / 2)
                }
            }
        }
    }

    private func xPos(_ i: Int, _ w: CGFloat, _ n: Int) -> CGFloat {
        guard n > 1 else { return w / 2 }
        return inset + (w - inset * 2) * CGFloat(i) / CGFloat(n - 1)
    }

    private func yPos(_ value: Double, _ h: CGFloat) -> CGFloat {
        let t = (value - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
        return 6 + (h - 12) * (1 - CGFloat(min(1, max(0, t))))
    }
}

private struct StageStackedBars: View {
    let nights: [SleepNight]
    let weekday: (Date) -> String

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(nights) { night in
                VStack(spacing: 8) {
                    column(night)
                    Text(weekday(night.date))
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(isLast(night) ? KoalaTheme.ink : KoalaTheme.inkMuted)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func column(_ night: SleepNight) -> some View {
        let s = night.phaseSummary
        let total = max(s.total, 1)
        return GeometryReader { geo in
            let h = geo.size.height
            VStack(spacing: 0) {
                seg(s.awake / total, h, Color(hex: 0xcdd3dd))
                seg(s.deep / total, h, KoalaTheme.deepBar)
                seg(s.rem / total, h, KoalaTheme.remBar)
                seg(s.core / total, h, KoalaTheme.lightBar)
            }
            .frame(width: 26)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func seg(_ fraction: Double, _ h: CGFloat, _ color: Color) -> some View {
        Rectangle().fill(color).frame(height: h * CGFloat(fraction))
    }

    private func isLast(_ night: SleepNight) -> Bool { night.id == nights.last?.id }
}

/// Per-night "hypnogram": one lane per sleep stage (Awake / REM / Light / Deep),
/// with each stage segment drawn as a rounded lozenge positioned by time and the
/// transitions between stages drawn as gradient risers — mirroring the stepped
/// stage-transition timeline from modern sleep trackers, adapted to the light card.
private struct StageHypnogram: View {
    let night: SleepNight

    /// Lane order, top → bottom.
    private let lanes: [SleepPhaseKind] = [.awake, .rem, .core, .deep]

    private let labelHeight: CGFloat = 26
    private let trackHeight: CGFloat = 30
    private let laneSpacing: CGFloat = 14
    private let riserWidth: CGFloat = 7

    private var laneBlock: CGFloat { labelHeight + trackHeight }
    private var totalHeight: CGFloat {
        laneBlock * CGFloat(lanes.count) + laneSpacing * CGFloat(lanes.count - 1)
    }

    private var segments: [SleepPhaseSegment] {
        night.phaseSegments.sorted { $0.startDate < $1.startDate }
    }

    var body: some View {
        canvas
            .frame(height: totalHeight)
            .overlay(alignment: .topLeading) { laneLabels }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
    }

    // MARK: Shapes (tracks, risers, lozenges)

    private var canvas: some View {
        Canvas { context, size in
            let width = size.width
            let start = night.bedtime
            let total = max(night.wakeTime.timeIntervalSince(start), 1)
            func x(_ date: Date) -> CGFloat {
                CGFloat(date.timeIntervalSince(start) / total) * width
            }

            // 1) Empty lane tracks.
            for index in lanes.indices {
                let rect = CGRect(x: 0, y: trackTop(index), width: width, height: trackHeight)
                context.fill(capsule(rect), with: .color(KoalaTheme.cardTrack))
            }

            let segs = segments

            // 2) Transition risers (drawn behind lozenges so the lozenge caps sit on top).
            if segs.count > 1 {
                for i in 0..<(segs.count - 1) {
                    let from = segs[i]
                    let to = segs[i + 1]
                    guard from.phase != to.phase else { continue }
                    let yFrom = trackCenter(laneIndex(from.phase))
                    let yTo = trackCenter(laneIndex(to.phase))
                    let bx = min(max(x(to.startDate), riserWidth / 2), width - riserWidth / 2)
                    let yTop = min(yFrom, yTo)
                    let yBottom = max(yFrom, yTo)
                    let rect = CGRect(x: bx - riserWidth / 2, y: yTop, width: riserWidth, height: yBottom - yTop)
                    let topColor = yFrom <= yTo ? color(from.phase) : color(to.phase)
                    let bottomColor = yFrom <= yTo ? color(to.phase) : color(from.phase)
                    context.fill(
                        capsule(rect),
                        with: .linearGradient(
                            Gradient(colors: [topColor, bottomColor]),
                            startPoint: CGPoint(x: bx, y: yTop),
                            endPoint: CGPoint(x: bx, y: yBottom)
                        )
                    )
                }
            }

            // 3) Stage lozenges.
            for segment in segs {
                let index = laneIndex(segment.phase)
                var x0 = x(segment.startDate)
                var x1 = x(segment.endDate)
                if x1 - x0 < trackHeight { // keep brief stages legible as a rounded blip
                    let mid = (x0 + x1) / 2
                    x0 = mid - trackHeight / 2
                    x1 = mid + trackHeight / 2
                }
                x0 = max(0, x0)
                x1 = min(width, x1)
                let rect = CGRect(x: x0, y: trackTop(index), width: max(trackHeight, x1 - x0), height: trackHeight)
                context.fill(capsule(rect), with: .color(color(segment.phase)))
            }
        }
    }

    // MARK: Lane labels overlay

    private var laneLabels: some View {
        VStack(alignment: .leading, spacing: laneSpacing) {
            ForEach(lanes) { phase in
                VStack(alignment: .leading, spacing: 0) {
                    laneLabel(phase)
                        .frame(height: labelHeight, alignment: .leading)
                    Color.clear.frame(height: trackHeight)
                }
            }
        }
    }

    private func laneLabel(_ phase: SleepPhaseKind) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color(phase)).frame(width: 9, height: 9)
            Text(laneName(phase))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.inkSub)
            Text("· " + night.phaseSummary.duration(for: phase).koalaDurationLabel)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(KoalaTheme.inkMuted)
        }
        .padding(.trailing, 8)
        .background(KoalaTheme.cardSurface) // keep text crisp over any riser passing behind
    }

    // MARK: Geometry & mapping helpers

    private func laneIndex(_ phase: SleepPhaseKind) -> Int {
        lanes.firstIndex(of: phase) ?? 0
    }

    private func trackTop(_ index: Int) -> CGFloat {
        CGFloat(index) * (laneBlock + laneSpacing) + labelHeight
    }

    private func trackCenter(_ index: Int) -> CGFloat {
        trackTop(index) + trackHeight / 2
    }

    private func capsule(_ rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2, style: .continuous)
    }

    private func color(_ phase: SleepPhaseKind) -> Color {
        switch phase {
        case .awake: KoalaTheme.awakeBar
        case .rem: KoalaTheme.remBar
        case .core: KoalaTheme.lightBar
        case .deep: KoalaTheme.deepBar
        }
    }

    private func laneName(_ phase: SleepPhaseKind) -> String {
        phase == .core ? "Light" : phase.shortLabel
    }

    private var accessibilitySummary: String {
        let summary = night.phaseSummary
        let parts = lanes.map { "\(laneName($0)) \(summary.duration(for: $0).koalaDurationLabel)" }
        return "Sleep stage timeline. " + parts.joined(separator: ", ")
    }
}

/// Floating "sleep period" chart: each bar spans that night's bedtime → wake time,
/// with dashed average-bedtime/wake gridlines and a quality % + date under each bar.
private struct SleepPeriodChart: View {
    let nights: [SleepNight]

    private let leftInset: CGFloat = 46
    private let labelsHeight: CGFloat = 28
    private let barWidth: CGFloat = 22

    var body: some View {
        GeometryReader { geo in
            canvas(size: geo.size)
        }
    }

    private func canvas(size: CGSize) -> some View {
        let beds = nights.map { since18($0.bedtime) }
        let wakes = nights.map { since18($0.wakeTime) }
        let lo = (beds.min() ?? 0) - 35
        let hi = (wakes.max() ?? 1_080) + 35
        let range = max(hi - lo, 60)
        let avgBed = beds.isEmpty ? 0 : beds.reduce(0, +) / Double(beds.count)
        let avgWake = wakes.isEmpty ? 0 : wakes.reduce(0, +) / Double(wakes.count)

        let width = size.width
        let chartH = size.height - labelsHeight
        let colWidth = nights.isEmpty ? 0 : (width - leftInset) / CGFloat(nights.count)

        func y(_ v: Double) -> CGFloat { CGFloat((v - lo) / range) * chartH }
        func colX(_ i: Int) -> CGFloat { leftInset + colWidth * (CGFloat(i) + 0.5) }

        return ZStack(alignment: .topLeading) {
            // dashed average lines + time labels
            dashedLine(at: y(avgBed), from: leftInset, to: width, label: label24(avgBed))
            dashedLine(at: y(avgWake), from: leftInset, to: width, label: label24(avgWake))

            // period bars (bedtime → wake time)
            ForEach(nights.indices, id: \.self) { i in
                let top = y(beds[i])
                let bottom = y(wakes[i])
                Capsule()
                    .fill(isLast(i) ? KoalaTheme.iris : KoalaTheme.iris.opacity(0.42))
                    .frame(width: barWidth, height: max(barWidth, bottom - top))
                    .position(x: colX(i), y: (top + bottom) / 2)
            }

            // bottom labels (single-letter weekday)
            ForEach(nights.indices, id: \.self) { i in
                Text(weekdayNarrow(nights[i].date))
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(isLast(i) ? KoalaTheme.ink : KoalaTheme.inkMuted)
                    .frame(width: colWidth)
                    .position(x: colX(i), y: chartH + labelsHeight / 2)
            }
        }
    }

    private func dashedLine(at yPos: CGFloat, from x0: CGFloat, to x1: CGFloat, label: String) -> some View {
        ZStack(alignment: .leading) {
            Path { p in
                p.move(to: CGPoint(x: x0, y: yPos))
                p.addLine(to: CGPoint(x: x1, y: yPos))
            }
            .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [3, 5]))
            .foregroundStyle(KoalaTheme.inkMuted.opacity(0.6))

            Text(label)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(KoalaTheme.inkSub)
                .position(x: x0 / 2, y: yPos)
        }
    }

    // minutes since 18:00 (so an evening→morning night is a single increasing span)
    private func since18(_ date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let offset = m - 18 * 60
        return Double(offset < 0 ? offset + 1_440 : offset)
    }

    private func label24(_ since18Value: Double) -> String {
        let mod = ((Int(since18Value.rounded()) + 18 * 60) % 1_440 + 1_440) % 1_440
        return String(format: "%02d:%02d", mod / 60, mod % 60)
    }

    private func weekdayNarrow(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.narrow))
    }

    private func isLast(_ i: Int) -> Bool { i == nights.count - 1 }
}
