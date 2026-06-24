import Foundation
import UserNotifications

enum ReminderState: Equatable {
    case idle
    case scheduled
    case denied
    case failed(String)
}

@MainActor
final class ReminderService: NSObject, ObservableObject {
    @Published private(set) var state: ReminderState = .idle

    /// Flipped to `true` when a wake-alarm notification presents in the foreground or
    /// is tapped. The UI observes this to route the user straight to the morning
    /// summary so they can end + save the session. Reset by the observer.
    @Published var wakeAlarmTriggered = false

    /// Identifier for the evening wind-down nudge (fires ~8h before wake).
    private static let windDownIdentifier = "koala.winddown"

    /// Identifier prefix for the morning wake-alarm notifications. All wake-alarm
    /// requests share this prefix so they can be cancelled together.
    nonisolated fileprivate static let wakeAlarmPrefix = "koala.wakealarm"

    override init() {
        super.init()
        // Become the notification delegate so wake alarms also present (with sound)
        // while the app is in the foreground — e.g. when Sleep Mode is open overnight.
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: - Wind-down reminder (evening)

    /// Schedules the recurring evening wind-down reminder ~8h before the wake time.
    /// This is distinct from the morning wake alarm: it nudges the user to start
    /// winding down, it does not wake them up.
    func scheduleBedtimeReminder(for alarm: AlarmSettings) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.windDownIdentifier])

        guard alarm.isEnabled, alarm.windDownReminderEnabled else {
            if !alarm.isEnabled {
                state = .idle
            }
            return
        }

        do {
            guard try await requestAuthorization(center) else {
                state = .denied
                return
            }

            let reminderDate = alarm.nextBedtimeDate.addingTimeInterval(-Double(alarm.windDownMinutesBeforeBedtime) * 60)
            let components = Calendar.current.dateComponents([.hour, .minute], from: reminderDate)

            let content = UNMutableNotificationContent()
            content.title = "Wind down with Koala"
            content.body = "Your sleep window starts around \(alarm.formattedNextBedtime). Keep the evening simple."
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(identifier: Self.windDownIdentifier, content: content, trigger: trigger)
            try await center.add(request)
            state = .scheduled
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: - Wake alarm (morning, gentle wake)

    /// Schedules notification-based "gentle wake" alarms for the NEXT occurrence of
    /// the configured wake time, plus a couple of softer nudges across the smart
    /// window leading up to it (window start and midpoint). Each notification plays
    /// the default sound.
    ///
    /// HONEST LIMITATION: a backgrounded or terminated iOS app cannot reliably play
    /// a loud, sustained custom alarm sound. These are local notifications with the
    /// default notification sound — a gentle reminder, not a guaranteed klaxon.
    ///
    // TODO: Upgrade path for a guaranteed loud alarm — request the Critical Alerts
    // entitlement (requires special Apple approval) and set
    // `content.sound = .defaultCriticalSound(withAudioVolume:)` / `content.interruptionLevel = .critical`.
    // Pair that with a foreground alarm-sound player (AVAudioPlayer on a looping
    // alarm asset with an audio session) for when the app is open at wake time.
    func scheduleWakeAlarm(_ settings: AlarmSettings) async {
        guard settings.isEnabled else {
            cancelWakeAlarm()
            state = .idle
            return
        }

        let center = UNUserNotificationCenter.current()
        do {
            guard try await requestAuthorization(center) else {
                state = .denied
                return
            }

            // Clear any previously scheduled wake alarms before re-scheduling.
            cancelWakeAlarm()

            let calendar = Calendar.current
            let firmWakeDate = nextWakeDate(for: settings, calendar: calendar)

            // Build smart-window nudges only when the user has enabled early smart
            // wake. The firm wake notification always remains exactly on target.
            let window = settings.smartWakeEnabled
                ? TimeInterval(max(0, settings.smartWindowMinutes) * 60)
                : 0
            var stages: [(offset: TimeInterval, title: String, body: String)] = []
            if window > 0 {
                stages.append((
                    offset: -window,
                    title: "Drifting toward morning 🌅",
                    body: "Koala noticed your wake window opening. Rise whenever you feel ready."
                ))
                stages.append((
                    offset: -window / 2,
                    title: "Easing awake ☁️",
                    body: "A gentle nudge — your wake-up time is getting close."
                ))
            }
            // The firm wake notification, exactly at the target time.
            stages.append((
                offset: 0,
                title: "Good morning ☀️",
                body: "Time to wake up gently. Koala is here to start the day with you."
            ))

            for (index, stage) in stages.enumerated() {
                let fireDate = firmWakeDate.addingTimeInterval(stage.offset)
                // Skip any stage already in the past (e.g. a tight window started before now).
                guard fireDate > Date() else { continue }

                let content = UNMutableNotificationContent()
                content.title = stage.title
                content.body = stage.body
                if
                    stage.offset == 0,
                    let soundName = AlarmToneGenerator.notificationSoundName(for: settings.alarmSound)
                {
                    content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: soundName))
                } else {
                    content.sound = .default
                }
                content.badge = 1
                // Time-sensitive lets the wake alarm break through most Focus / Do Not
                // Disturb modes (the firm wake fires at offset 0; nudges stay gentle).
                // Requires the Time Sensitive Notifications capability (entitlement);
                // without it iOS silently downgrades to .active, so this is safe.
                content.interruptionLevel = stage.offset == 0 && settings.timeSensitiveNotificationsEnabled
                    ? .timeSensitive
                    : .active

                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "\(Self.wakeAlarmPrefix).\(index)",
                    content: content,
                    trigger: trigger
                )
                try await center.add(request)
            }

            state = .scheduled
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Removes all pending wake-alarm notifications. Safe to call even if none exist.
    func cancelWakeAlarm() {
        let center = UNUserNotificationCenter.current()
        // A small, stable set of identifiers covers every stage we ever schedule
        // (window start, midpoint, firm wake).
        let identifiers = (0..<8).map { "\(Self.wakeAlarmPrefix).\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    // MARK: - Helpers

    private func requestAuthorization(_ center: UNUserNotificationCenter) async throws -> Bool {
        // .criticalAlert is intentionally NOT requested — it needs a special entitlement.
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Returns the next future occurrence of the configured wake time. If today's
    /// wake time has already passed, rolls forward to tomorrow.
    private func nextWakeDate(for settings: AlarmSettings, calendar: Calendar) -> Date {
        let base = calendar.date(
            bySettingHour: settings.wakeHour,
            minute: settings.wakeMinute,
            second: 0,
            of: Date()
        ) ?? settings.wakeDate

        if base > Date() {
            return base
        }
        return calendar.date(byAdding: .day, value: 1, to: base) ?? base
    }
}

// MARK: - Foreground presentation + tap handling

extension ReminderService: UNUserNotificationCenterDelegate {
    /// Present wake alarms (banner + sound) even while the app is in the foreground,
    /// and flag a wake alarm so the UI can route to the morning summary.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if notification.request.identifier.hasPrefix(Self.wakeAlarmPrefix) {
            await MainActor.run { self.wakeAlarmTriggered = true }
            return [.banner, .sound, .list]
        }
        // Non-wake notifications (e.g. the evening wind-down nudge) present quietly
        // while the app is open — no sound, so they don't jar a user winding down.
        return [.banner, .list]
    }

    /// When the user taps a wake alarm, flag it so the UI opens the morning summary
    /// where they can end the session and see their stats.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.notification.request.identifier.hasPrefix(Self.wakeAlarmPrefix) {
            await MainActor.run { self.wakeAlarmTriggered = true }
        }
    }
}
