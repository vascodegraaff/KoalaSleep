import SwiftUI

/// A setup preview that contrasts a familiar alarm loop with the concrete
/// alarm-to-Morning-Quest handoff Koala is about to configure.
///
/// The wake times and gain are derived from onboarding choices. The intermediate
/// minute marks are illustrative and are labelled as such in the UI.
struct OnboardingMorningComparisonView: View {
    private enum RevealPhase: Int {
        case initial
        case familiarMorning
        case koalaMorning
        case gain
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealPhase = RevealPhase.initial
    @State private var displayedGain = 0

    let targetWakeTime: Date
    let usualWakeTime: Date
    let dailyMinutesGained: Int
    let weeklyMinutesGained: Int
    let activeDayCount: Int
    let usualMorningBeat: String
    let showsSnoozeLoop: Bool

    var body: some View {
        let showsFamiliarMorning = hasReached(.familiarMorning)
        let showsKoalaMorning = hasReached(.koalaMorning)
        let showsGain = hasReached(.gain)

        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                MorningTimelineColumn(
                    title: showsSnoozeLoop ? "Snooze loop" : "Usual morning",
                    titleTint: KoalaTheme.coral,
                    events: familiarEvents,
                    connectorProgress: showsFamiliarMorning ? 1 : 0,
                    revealsEvents: showsFamiliarMorning,
                    animationsEnabled: !reduceMotion
                )

                MorningTimelineColumn(
                    title: "Koala morning",
                    titleTint: KoalaTheme.goodGreen,
                    events: koalaEvents,
                    callout: gainCallout,
                    connectorProgress: showsKoalaMorning ? 1 : 0,
                    revealsEvents: showsKoalaMorning,
                    revealsCallout: showsGain,
                    displayedGain: dailyMinutesGained > 0
                        ? (reduceMotion ? dailyMinutesGained : displayedGain)
                        : nil,
                    animationsEnabled: !reduceMotion
                )
            }

            Label(weeklySummary, systemImage: "calendar")
                .font(KoalaTypography.style(.caption, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkSub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(showsGain ? 1 : 0)
                .offset(y: showsGain ? 0 : 5)
        }
        .padding(15)
        .frame(maxWidth: .infinity)
        .background(
            Color.white.opacity(0.90),
            in: RoundedRectangle(cornerRadius: 27, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 27, style: .continuous)
                .stroke(Color.white, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.07), radius: 18, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.morning-comparison")
        .accessibilityValue(showsGain ? "complete" : "animating")
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.28),
            value: showsGain
        )
        .task(id: reduceMotion) {
            await playRevealSequence()
        }
    }

    private func hasReached(_ phase: RevealPhase) -> Bool {
        if reduceMotion {
            return true
        }
        return revealPhase.rawValue >= phase.rawValue
    }

    @MainActor
    private func playRevealSequence() async {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            revealPhase = reduceMotion ? .gain : .initial
            displayedGain = reduceMotion ? dailyMinutesGained : 0
        }

        guard !reduceMotion else { return }

        do {
            try await Task.sleep(for: .milliseconds(160))
            withAnimation(.easeInOut(duration: 0.68)) {
                revealPhase = .familiarMorning
            }

            try await Task.sleep(for: .milliseconds(840))
            withAnimation(.easeInOut(duration: 0.58)) {
                revealPhase = .koalaMorning
            }

            try await Task.sleep(for: .milliseconds(310))
            Haptics.impact(.light)

            try await Task.sleep(for: .milliseconds(390))
            withAnimation(.spring(response: 0.48, dampingFraction: 0.66)) {
                revealPhase = .gain
            }

            await countUpGain()
        } catch {
            return
        }
    }

    @MainActor
    private func countUpGain() async {
        guard dailyMinutesGained > 0 else { return }

        let stepCount = min(max(dailyMinutesGained, 1), 18)
        for step in 1...stepCount {
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(28))
            let progress = Double(step) / Double(stepCount)
            withAnimation(.linear(duration: 0.06)) {
                displayedGain = Int((Double(dailyMinutesGained) * progress).rounded())
            }
        }
    }

    private var familiarEvents: [MorningTimelineEvent] {
        let midpoint = max(1, dailyMinutesGained / 2)

        if dailyMinutesGained > 0, showsSnoozeLoop {
            return [
                MorningTimelineEvent(
                    time: timeLabel(targetWakeTime),
                    label: "Alarm",
                    symbol: "bell.fill",
                    tint: KoalaTheme.amber,
                    horizontalOffset: -2
                ),
                MorningTimelineEvent(
                    time: timeLabel(addingMinutes(midpoint, to: targetWakeTime)),
                    label: usualMorningBeat,
                    symbol: "zzz",
                    tint: KoalaTheme.coral,
                    horizontalOffset: 6
                ),
                MorningTimelineEvent(
                    time: timeLabel(usualWakeTime),
                    label: "Out of bed",
                    symbol: "figure.walk",
                    tint: KoalaTheme.coral,
                    horizontalOffset: -3
                ),
            ]
        }

        return [
            MorningTimelineEvent(
                time: timeLabel(usualWakeTime),
                label: "Alarm",
                symbol: "bell.fill",
                tint: KoalaTheme.amber,
                horizontalOffset: -2
            ),
            MorningTimelineEvent(
                time: timeLabel(addingMinutes(1, to: usualWakeTime)),
                label: "Morning starts",
                symbol: "sunrise.fill",
                tint: KoalaTheme.lavender,
                horizontalOffset: 4
            ),
        ]
    }

    private var koalaEvents: [MorningTimelineEvent] {
        [
            MorningTimelineEvent(
                time: timeLabel(targetWakeTime),
                label: "Alarm",
                symbol: "bell.fill",
                tint: KoalaTheme.teal
            ),
            MorningTimelineEvent(
                time: timeLabel(addingMinutes(1, to: targetWakeTime)),
                label: "Morning Quest",
                symbol: "checkmark",
                tint: KoalaTheme.goodGreen
            ),
            MorningTimelineEvent(
                time: timeLabel(addingMinutes(2, to: targetWakeTime)),
                label: "Morning started",
                symbol: "sun.max.fill",
                tint: KoalaTheme.goodGreen
            ),
        ]
    }

    private var gainCallout: MorningTimelineCallout {
        guard dailyMinutesGained > 0 else {
            return MorningTimelineCallout(value: "PLAN", label: "READY")
        }
        return MorningTimelineCallout(
            value: "\(dailyMinutesGained) MIN",
            label: "GAINED"
        )
    }

    private var weeklySummary: String {
        guard dailyMinutesGained > 0 else {
            return "Your repeatable wake-up plan is ready"
        }

        let mornings = activeDayCount == 1 ? "morning" : "mornings"
        return "\(durationLabel(weeklyMinutesGained)) across \(activeDayCount) \(mornings) each week"
    }

    private func addingMinutes(_ minutes: Int, to date: Date) -> Date {
        Calendar.current.date(byAdding: .minute, value: minutes, to: date) ?? date
    }

    private func timeLabel(_ date: Date) -> String {
        date.koalaTimeLabel()
    }

    private func durationLabel(_ minutes: Int) -> String {
        let clampedMinutes = max(0, minutes)
        let hours = clampedMinutes / 60
        let remainder = clampedMinutes % 60

        if hours == 0 {
            return "\(remainder) min"
        }
        if remainder == 0 {
            return "\(hours) hr"
        }
        return "\(hours)h \(remainder)m"
    }
}

private struct MorningTimelineEvent {
    let time: String
    let label: String
    let symbol: String
    let tint: Color
    var horizontalOffset: CGFloat = 0
}

private struct MorningTimelineCallout {
    let value: String
    let label: String
}

private struct MorningTimelineColumn: View {
    private enum Metrics {
        static let rowHeight: CGFloat = 58
        static let nodeSize: CGFloat = 32
        static let railWidth: CGFloat = 40
    }

    let title: String
    let titleTint: Color
    let events: [MorningTimelineEvent]
    var callout: MorningTimelineCallout?
    var connectorProgress: CGFloat = 1
    var revealsEvents = true
    var revealsCallout = true
    var displayedGain: Int?
    var animationsEnabled = false

    var body: some View {
        VStack(spacing: 10) {
            Text(title.uppercased())
                .font(KoalaTypography.style(.caption2, weight: .black))
                .tracking(0.8)
                .foregroundStyle(titleTint)
                .lineLimit(1)
                .minimumScaleFactor(0.74)

            ZStack(alignment: .topLeading) {
                MorningTimelineConnector(
                    events: events,
                    rowHeight: Metrics.rowHeight,
                    nodeSize: Metrics.nodeSize,
                    railWidth: Metrics.railWidth,
                    progress: connectorProgress
                )

                VStack(spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.offset) { index, event in
                        eventRow(event, index: index)
                    }
                }
            }

            if let callout {
                VStack(spacing: 2) {
                    Text(displayedGain.map { "\($0) MIN" } ?? callout.value)
                        .font(KoalaTypography.style(.headline, weight: .black))
                        .foregroundStyle(KoalaTheme.goodGreen)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .contentTransition(.numericText(value: Double(displayedGain ?? 0)))

                    Text(callout.label)
                        .font(KoalaTypography.style(.caption2, weight: .black))
                        .tracking(1)
                        .foregroundStyle(KoalaTheme.goodGreen.opacity(0.84))
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(
                    KoalaTheme.goodGreen.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(KoalaTheme.goodGreen.opacity(0.18), lineWidth: 1)
                }
                .opacity(revealsCallout ? 1 : 0)
                .scaleEffect(revealsCallout ? 1 : 0.86)
                .offset(y: revealsCallout ? 0 : 8)
                .animation(
                    animationsEnabled
                        ? .spring(response: 0.48, dampingFraction: 0.66)
                        : nil,
                    value: revealsCallout
                )
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 294, alignment: .top)
        .background(
            KoalaTheme.cardTrack.opacity(0.44),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func eventRow(_ event: MorningTimelineEvent, index: Int) -> some View {
        HStack(spacing: 7) {
            Image(systemName: event.symbol)
                .font(KoalaTypography.style(.caption, weight: .black))
                .foregroundStyle(event.tint)
                .frame(width: Metrics.nodeSize, height: Metrics.nodeSize)
                .background(Color.white, in: Circle())
                .overlay {
                    Circle().stroke(event.tint.opacity(0.16), lineWidth: 1)
                }
                .shadow(color: event.tint.opacity(0.20), radius: 7, y: 3)
                .frame(width: Metrics.railWidth)
                .offset(x: event.horizontalOffset)

            VStack(alignment: .leading, spacing: 1) {
                Text(event.time)
                    .font(KoalaTypography.style(.caption, weight: .black))
                    .foregroundStyle(KoalaTheme.ink)
                    .monospacedDigit()
                    .lineLimit(1)

                Text(event.label)
                    .font(KoalaTypography.style(.caption2, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
            }

            Spacer(minLength: 0)
        }
        .frame(height: Metrics.rowHeight)
        .opacity(revealsEvents ? 1 : 0)
        .scaleEffect(revealsEvents ? 1 : 0.72, anchor: .leading)
        .offset(y: revealsEvents ? 0 : 6)
        .animation(eventRevealAnimation(index: index), value: revealsEvents)
    }

    private func eventRevealAnimation(index: Int) -> Animation? {
        guard animationsEnabled else { return nil }
        return .spring(response: 0.42, dampingFraction: 0.68)
            .delay(Double(index) * 0.15)
    }

    private var accessibilitySummary: String {
        let eventSummary = events
            .map { "\($0.time), \($0.label)" }
            .joined(separator: ". ")
        let calloutSummary = callout.map { ". \($0.value) \($0.label.lowercased())" } ?? ""
        return "\(title). \(eventSummary)\(calloutSummary)"
    }
}

private struct MorningTimelineConnector: View, Animatable {
    let events: [MorningTimelineEvent]
    let rowHeight: CGFloat
    let nodeSize: CGFloat
    let railWidth: CGFloat
    var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            guard events.count > 1 else { return }

            var path = Path()
            for index in events.indices {
                let point = CGPoint(
                    x: (railWidth / 2) + events[index].horizontalOffset,
                    y: (rowHeight * CGFloat(index)) + (rowHeight / 2)
                )
                if index == events.startIndex {
                    path.move(to: point)
                } else {
                    path.addLine(to: point)
                }
            }

            let visiblePath = path.trimmedPath(
                from: 0,
                to: min(max(progress, 0), 1)
            )

            context.stroke(
                visiblePath,
                with: .linearGradient(
                    Gradient(colors: events.map(\.tint)),
                    startPoint: CGPoint(x: railWidth / 2, y: nodeSize / 2),
                    endPoint: CGPoint(x: railWidth / 2, y: rowHeight * CGFloat(events.count - 1))
                ),
                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(
            width: railWidth,
            height: rowHeight * CGFloat(events.count),
            alignment: .topLeading
        )
        .accessibilityHidden(true)
    }
}

#Preview("Morning comparison") {
    ZStack {
        KoalaTheme.gamifiedCanvas.ignoresSafeArea()
        OnboardingMorningComparisonView(
            targetWakeTime: Calendar.current.date(
                bySettingHour: 7,
                minute: 15,
                second: 0,
                of: Date()
            ) ?? Date(),
            usualWakeTime: Calendar.current.date(
                bySettingHour: 7,
                minute: 45,
                second: 0,
                of: Date()
            ) ?? Date(),
            dailyMinutesGained: 30,
            weeklyMinutesGained: 150,
            activeDayCount: 5,
            usualMorningBeat: "Just five more minutes",
            showsSnoozeLoop: true
        )
        .padding(22)
    }
    .preferredColorScheme(.light)
}
