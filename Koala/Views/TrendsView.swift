import Charts
import SwiftUI

struct TrendsView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var paywallFeature: PremiumFeature?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Trends",
                        title: "Sleep patterns",
                        subtitle: "Review duration, quality, wake-ups, and signals from your recent logs.",
                        symbol: "chart.xyaxis.line"
                    )

                    durationChart
                    if subscriptions.hasPremium {
                        qualityChart
                        factorSummary
                    } else {
                        PremiumLockedPanel(feature: .advancedTrends) {
                            paywallFeature = .advancedTrends
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Trends")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $paywallFeature) { feature in
                PaywallView(feature: feature)
            }
        }
    }

    private var durationChart: some View {
        SleepDurationChart(nights: store.recentNights, averageDurationLabel: store.insights.averageDurationLabel)
    }

    private var qualityChart: some View {
        SleepQualityChart(
            nights: store.recentNights,
            averageQuality: store.insights.averageQuality,
            averageWakeUps: averageWakeUps,
            sourceCount: sourceCount
        )
    }

    private var factorSummary: some View {
        SleepFactorSummary(factorAverages: factorAverages)
    }

    private var averageWakeUps: Int {
        guard !store.recentNights.isEmpty else { return 0 }
        return store.recentNights.map(\.disturbances).reduce(0, +) / store.recentNights.count
    }

    private var sourceCount: Int {
        Set(store.recentNights.map(\.source)).count
    }

    private var factorAverages: [(factor: SleepFactor, average: Double)] {
        let entries = store.recentNights.flatMap { night in
            night.factors.map { factor in (factor, night.quality) }
        }
        return Dictionary(grouping: entries, by: { $0.0 })
            .map { factor, values in
                (factor, Double(values.map(\.1).reduce(0, +)) / Double(values.count))
            }
            .sorted { $0.average > $1.average }
    }
}

struct InsightsView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var paywallFeature: PremiumFeature?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Insights",
                        title: "Sleep analysis",
                        subtitle: "Review duration, quality, and sleep phases estimated from microphone restlessness patterns or manual logs.",
                        symbol: "chart.xyaxis.line"
                    )

                    summaryGrid
                    durationChart
                    phaseBreakdownPanel
                    recentHistoryPanel

                    if subscriptions.hasPremium {
                        qualityChart
                        factorSummary
                    } else {
                        PremiumLockedPanel(feature: .advancedTrends) {
                            paywallFeature = .advancedTrends
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Insights")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $paywallFeature) { feature in
                PaywallView(feature: feature)
            }
        }
    }

    private var summaryGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            StatTile(
                title: "Average sleep",
                value: store.insights.averageDurationLabel,
                detail: "Last 7 nights",
                symbol: "clock.fill",
                tint: KoalaTheme.teal
            )
            StatTile(
                title: "Average quality",
                value: "\(Int(store.insights.averageQuality.rounded()))",
                detail: "Rest score",
                symbol: "sparkles",
                tint: KoalaTheme.gold
            )
            StatTile(
                title: "Wake-ups",
                value: "\(averageWakeUps)",
                detail: "Nightly average",
                symbol: "bell.slash.fill",
                tint: KoalaTheme.coral
            )
            StatTile(
                title: "Best signal",
                value: store.insights.bestFactor?.label ?? "Learning",
                detail: "From logged nights",
                symbol: store.insights.bestFactor?.symbol ?? "sparkles",
                tint: store.insights.bestFactor?.tint ?? KoalaTheme.lavender
            )
        }
    }

    private var durationChart: some View {
        SleepDurationChart(nights: store.recentNights, averageDurationLabel: store.insights.averageDurationLabel)
    }

    private var phaseBreakdownPanel: some View {
        SleepPhaseBreakdownPanel(nights: store.recentNights)
    }

    private var recentHistoryPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Recent nights")
            if store.recentNights.isEmpty {
                Text("No sleep notes yet.")
                    .font(.callout)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
            } else {
                ForEach(store.recentNights.reversed()) { night in
                    SleepHistoryRow(night: night)
                }
            }
        }
    }

    private var qualityChart: some View {
        SleepQualityChart(
            nights: store.recentNights,
            averageQuality: store.insights.averageQuality,
            averageWakeUps: averageWakeUps,
            sourceCount: sourceCount
        )
    }

    private var factorSummary: some View {
        SleepFactorSummary(factorAverages: factorAverages)
    }

    private var averageWakeUps: Int {
        guard !store.recentNights.isEmpty else { return 0 }
        return store.recentNights.map(\.disturbances).reduce(0, +) / store.recentNights.count
    }

    private var sourceCount: Int {
        Set(store.recentNights.map(\.source)).count
    }

    private var factorAverages: [(factor: SleepFactor, average: Double)] {
        let entries = store.recentNights.flatMap { night in
            night.factors.map { factor in (factor, night.quality) }
        }
        return Dictionary(grouping: entries, by: { $0.0 })
            .map { factor, values in
                (factor, Double(values.map(\.1).reduce(0, +)) / Double(values.count))
            }
            .sorted { $0.average > $1.average }
    }
}

private struct SleepDurationChart: View {
    let nights: [SleepNight]
    let averageDurationLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Duration", action: averageDurationLabel)
            Chart(nights) { night in
                BarMark(
                    x: .value("Night", night.date, unit: .day),
                    y: .value("Hours", night.hours)
                )
                .foregroundStyle(KoalaTheme.teal.gradient)
                .cornerRadius(7)
                RuleMark(y: .value("Goal", 8))
                    .foregroundStyle(KoalaTheme.amber.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))
            }
            .chartYScale(domain: 0...10)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisGridLine().foregroundStyle(.white.opacity(0.05))
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.06))
                    AxisValueLabel {
                        if let doubleValue = value.as(Double.self) {
                            Text("\(Int(doubleValue))h")
                                .foregroundStyle(KoalaTheme.secondaryText)
                        }
                    }
                }
            }
            .frame(height: 220)
        }
        .padding(18)
        .koalaPanel()
    }
}

private struct SleepQualityChart: View {
    let nights: [SleepNight]
    let averageQuality: Double
    let averageWakeUps: Int
    let sourceCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Quality and wake-ups", action: "\(Int(averageQuality.rounded())) avg")
            Chart(nights) { night in
                LineMark(
                    x: .value("Night", night.date, unit: .day),
                    y: .value("Quality", night.quality)
                )
                .foregroundStyle(KoalaTheme.lavender)
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("Night", night.date, unit: .day),
                    y: .value("Quality", night.quality)
                )
                .foregroundStyle(KoalaTheme.lavender)
                .symbolSize(58)
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisGridLine().foregroundStyle(.white.opacity(0.05))
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.06))
                    AxisValueLabel {
                        if let intValue = value.as(Int.self) {
                            Text("\(intValue)")
                                .foregroundStyle(KoalaTheme.secondaryText)
                        }
                    }
                }
            }
            .frame(height: 190)

            HStack(spacing: 12) {
                StatTile(title: "Wake-ups", value: "\(averageWakeUps)", detail: "Nightly average", symbol: "bell.slash.fill", tint: KoalaTheme.coral)
                StatTile(title: "Sources", value: "\(sourceCount)", detail: "Connected inputs", symbol: "point.3.connected.trianglepath.dotted", tint: KoalaTheme.sky)
            }
        }
        .padding(18)
        .koalaPanel()
    }
}

private struct SleepFactorSummary: View {
    let factorAverages: [(factor: SleepFactor, average: Double)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Signals")
            ForEach(factorAverages, id: \.factor) { item in
                HStack(spacing: 12) {
                    Image(systemName: item.factor.symbol)
                        .foregroundStyle(item.factor.tint)
                        .frame(width: 32, height: 32)
                        .background(item.factor.tint.opacity(0.13))
                        .clipShape(Circle())
                    Text(item.factor.label)
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Spacer()
                    Text("\(Int(item.average.rounded()))")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(item.factor.tint)
                }
                .padding(.vertical, 6)
            }
        }
        .padding(18)
        .koalaPanel()
    }
}

private struct SleepPhaseBreakdownPanel: View {
    let nights: [SleepNight]

    private var segments: [SleepPhaseSegment] {
        nights.flatMap(\.phaseSegments)
    }

    private var summary: SleepPhaseSummary {
        SleepPhaseSummary(nights: nights)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle("Sleep phases", action: sourceLabel)

            if segments.isEmpty {
                Text("Save a sleep session with microphone sampling or add a manual night to estimate REM, core, deep, and awake time.")
                    .font(.callout)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                SleepPhaseStrip(summary: summary)
                    .frame(height: 14)

                Text(sourceDetail)
                    .font(.caption)
                    .foregroundStyle(KoalaTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 10) {
                    ForEach(summary.primaryStages) { phase in
                        SleepPhaseSummaryRow(phase: phase, duration: summary.duration(for: phase), percentage: summary.percentage(for: phase))
                    }
                }
            }
        }
        .padding(18)
        .koalaPanel()
    }

    private var sourceLabel: String {
        guard !segments.isEmpty else { return "No data" }
        let sources = Set(segments.map(\.source))
        if sources == [.koalaAudioEstimate] { return "Audio estimate" }
        if sources == [.manualEstimate] { return "Manual estimate" }
        if sources == [.sleepWindowEstimate] { return "Window estimate" }
        return "Mixed estimates"
    }

    private var sourceDetail: String {
        let sources = Set(segments.map(\.source))
        if sources == [.koalaAudioEstimate] {
            return SleepPhaseSource.koalaAudioEstimate.detail + " Raw audio is not saved, and this is not a clinical sleep-stage measurement."
        }
        if sources == [.manualEstimate] {
            return SleepPhaseSource.manualEstimate.detail + " This is not a clinical sleep-stage measurement."
        }
        if sources == [.sleepWindowEstimate] {
            return SleepPhaseSource.sleepWindowEstimate.detail + " This is not a clinical sleep-stage measurement."
        }
        return "Some nights use microphone metrics and others use non-audio estimates. These are not clinical sleep-stage measurements."
    }
}

private struct SleepPhaseSummaryRow: View {
    let phase: SleepPhaseKind
    let duration: TimeInterval
    let percentage: Double

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: phase.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(phase.tint)
                .frame(width: 30, height: 30)
                .background(phase.tint.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(phase.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(KoalaTheme.primaryText)
                Text("\(Int((percentage * 100).rounded()))%")
                    .font(.caption)
                    .foregroundStyle(KoalaTheme.secondaryText)
            }

            Spacer()

            Text(duration.koalaDurationLabel)
                .font(.headline.weight(.bold))
                .foregroundStyle(phase.tint)
        }
    }
}

private struct SleepPhaseStrip: View {
    let summary: SleepPhaseSummary

    private var visiblePhases: [SleepPhaseKind] {
        summary.primaryStages.filter { summary.duration(for: $0) > 0 }
    }

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 2
            let availableWidth = max(proxy.size.width - CGFloat(max(0, visiblePhases.count - 1)) * spacing, 0)

            HStack(spacing: spacing) {
                ForEach(visiblePhases) { phase in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(phase.tint)
                        .frame(width: max(3, availableWidth * summary.percentage(for: phase)))
                        .accessibilityLabel("\(phase.label) \(summary.duration(for: phase).koalaDurationLabel)")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct SleepHistoryRow: View {
    let night: SleepNight

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(night.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(night.sleepWindow)
                        .font(.subheadline)
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(night.duration.koalaDurationLabel)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(KoalaTheme.teal)
                    Text("\(night.quality) rest")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
            }

            Text(night.note)
                .font(.callout)
                .foregroundStyle(KoalaTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if !night.factors.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(night.factors) { factor in
                        FactorChip(factor: factor, isSelected: true)
                    }
                }
            }

            if !night.phaseSegments.isEmpty {
                SleepPhaseMiniSummary(night: night)
            }
        }
        .padding(16)
        .koalaPanel(radius: 18)
    }
}

private struct SleepPhaseMiniSummary: View {
    let night: SleepNight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SleepPhaseStrip(summary: night.phaseSummary)
                .frame(height: 9)

            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(KoalaTheme.lavender)
                VStack(alignment: .leading, spacing: 3) {
                    Text(night.phaseSourceLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(night.phaseSummary.compactLabel)
                        .font(.caption)
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(night.audioSampleSummary)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(KoalaTheme.mutedText)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.top, 2)
    }
}
