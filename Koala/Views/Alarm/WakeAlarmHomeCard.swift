import SwiftUI

/// Compact alarm summary designed to sit among the existing white Home cards.
/// The owner decides how alarm management is presented through `onOpenManagement`.
struct WakeAlarmHomeCard: View {
    let alarms: [WakeAlarm]
    let now: Date
    let cardCornerRadius: CGFloat
    let showsCardShadow: Bool
    let onOpenManagement: () -> Void

    init(
        alarms: [WakeAlarm],
        now: Date = .now,
        cardCornerRadius: CGFloat = 32,
        showsCardShadow: Bool = true,
        onOpenManagement: @escaping () -> Void
    ) {
        self.alarms = alarms
        self.now = now
        self.cardCornerRadius = cardCornerRadius
        self.showsCardShadow = showsCardShadow
        self.onOpenManagement = onOpenManagement
    }

    var body: some View {
        Button(action: onOpenManagement) {
            HomeCard(
                padding: 20,
                cornerRadius: cardCornerRadius,
                showsShadow: showsCardShadow
            ) {
                if let nextAlarm = WakeAlarmPresentation.nextEnabledAlarm(in: alarms, after: now) {
                    enabledContent(alarm: nextAlarm.alarm, fireDate: nextAlarm.fireDate)
                } else {
                    emptyContent
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens alarm management.")
    }

    private func enabledContent(alarm: WakeAlarm, fireDate: Date) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "alarm.fill")
                    .font(KoalaTypography.system(size: 15, weight: .heavy))
                    .foregroundStyle(KoalaTheme.amber)
                    .frame(width: 34, height: 34)
                    .background(KoalaTheme.amber.opacity(0.15), in: Circle())

                Text("NEXT ALARM")
                    .font(KoalaTypography.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(KoalaTheme.inkMuted)

                Spacer(minLength: 8)

                Text("Manage")
                    .font(KoalaTypography.system(size: 14, weight: .bold))
                    .foregroundStyle(KoalaTheme.iris)

                Image(systemName: "chevron.right")
                    .font(KoalaTypography.system(size: 12, weight: .heavy))
                    .foregroundStyle(KoalaTheme.inkMuted)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(fireDate.koalaTimeLabel())
                    .font(KoalaTypography.system(size: 42, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                    .minimumScaleFactor(0.72)
                    .lineLimit(1)

                Text(WakeAlarmPresentation.scheduleSummary(for: alarm))
                    .font(KoalaTypography.system(size: 14, weight: .bold))
                    .foregroundStyle(KoalaTheme.inkSub)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                alarmBadge(
                    title: WakeAlarmPresentation.missionTitle(for: alarm.wakeMission),
                    symbol: missionSymbol(for: alarm.wakeMission),
                    tint: KoalaTheme.teal
                )
                alarmBadge(
                    title: AlarmSound.option(for: alarm.sound.soundID.rawValue).title,
                    symbol: "speaker.wave.2.fill",
                    tint: KoalaTheme.lavender
                )
            }

            Text(
                alarm.isSnoozeEnabled
                    ? "Up to 3 × 5 min snoozes · Morning Quest required"
                    : "No snooze · Morning Quest required"
            )
                .font(KoalaTypography.system(size: 13, weight: .semibold))
                .foregroundStyle(KoalaTheme.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "Next alarm, \(fireDate.formatted(date: .abbreviated, time: .omitted)) at \(fireDate.koalaTimeLabel()). "
                + "Morning Quest: \(WakeAlarmPresentation.missionTitle(for: alarm.wakeMission)). "
                + (
                    alarm.isSnoozeEnabled
                        ? "Up to three five-minute snoozes; Morning Quest required."
                        : "No snooze; Morning Quest required."
                )
        )
    }

    private var emptyContent: some View {
        HStack(spacing: 16) {
            Image(systemName: "alarm")
                .font(KoalaTypography.system(size: 22, weight: .heavy))
                .foregroundStyle(KoalaTheme.iris)
                .frame(width: 48, height: 48)
                .background(KoalaTheme.iris.opacity(0.13), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("Set a wake-up alarm")
                    .font(KoalaTypography.system(size: 19, weight: .heavy, design: .rounded))
                    .foregroundStyle(KoalaTheme.ink)
                Text("Choose a sound and a Morning Quest.")
                    .font(KoalaTypography.system(size: 13, weight: .semibold))
                    .foregroundStyle(KoalaTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Image(systemName: "plus")
                .font(KoalaTypography.system(size: 16, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(KoalaTheme.iris, in: Circle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("No upcoming alarms. Set a wake-up alarm.")
    }

    private func alarmBadge(title: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(title)
                .lineLimit(1)
        }
        .font(KoalaTypography.system(size: 12, weight: .bold))
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(tint.opacity(0.12), in: Capsule())
    }

    private func missionSymbol(for selection: WakeMissionSelection) -> String {
        switch selection {
        case .objectHunt:
            "camera.viewfinder"
        case .makeBed:
            "bed.double.fill"
        case .handstand:
            "figure.gymnastics"
        case .pool:
            "square.grid.2x2.fill"
        }
    }
}
