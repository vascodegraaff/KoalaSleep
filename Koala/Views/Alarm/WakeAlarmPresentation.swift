import Foundation

/// Shared, side-effect-free presentation helpers for the alarm UI.
///
/// Scheduling remains the responsibility of the AlarmKit adapter. These helpers only
/// answer UI questions such as which enabled alarm is next and how a schedule should
/// be described to the user.
enum WakeAlarmPresentation {
    static func alarmsOrderedByTime(
        _ alarms: [WakeAlarm],
        after date: Date = .now,
        calendar: Calendar = .current
    ) -> [WakeAlarm] {
        alarms.sorted { left, right in
            let leftDate = nextOccurrence(for: left, after: date, calendar: calendar)
            let rightDate = nextOccurrence(for: right, after: date, calendar: calendar)

            switch (leftDate, rightDate) {
            case let (leftDate?, rightDate?):
                return leftDate < rightDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return left.label.localizedCaseInsensitiveCompare(right.label) == .orderedAscending
            }
        }
    }

    static func recordedRuns(
        on day: Date,
        from runs: [WakeRun],
        calendar: Calendar = .current
    ) -> [WakeRun] {
        runs
            .filter { calendar.isDate($0.scheduledFor, inSameDayAs: day) }
            .sorted { lhs, rhs in
                if lhs.scheduledFor != rhs.scheduledFor {
                    return lhs.scheduledFor < rhs.scheduledFor
                }
                return lhs.createdAt < rhs.createdAt
            }
    }

    static func completedRuns(
        on day: Date,
        from runs: [WakeRun],
        calendar: Calendar = .current
    ) -> [WakeRun] {
        recordedRuns(on: day, from: runs, calendar: calendar)
            .filter { $0.state == .complete }
    }

    static func nextEnabledAlarm(
        in alarms: [WakeAlarm],
        after date: Date = .now,
        calendar: Calendar = .current
    ) -> (alarm: WakeAlarm, fireDate: Date)? {
        alarms
            .filter(\.isEnabled)
            .compactMap { alarm in
                nextOccurrence(for: alarm, after: date, calendar: calendar).map {
                    (alarm: alarm, fireDate: $0)
                }
            }
            .min { $0.fireDate < $1.fireDate }
    }

    static func nextOccurrence(
        for alarm: WakeAlarm,
        after date: Date = .now,
        calendar: Calendar = .current
    ) -> Date? {
        switch alarm.schedule {
        case let .oneTime(schedule):
            return schedule.fireDate > date ? schedule.fireDate : nil

        case let .repeating(schedule):
            return schedule.weekdays.compactMap { weekday in
                var components = DateComponents()
                components.calendar = calendar
                components.timeZone = calendar.timeZone
                components.weekday = weekday.rawValue
                components.hour = schedule.time.hour
                components.minute = schedule.time.minute
                components.second = 0

                return calendar.nextDate(
                    after: date,
                    matching: components,
                    matchingPolicy: .nextTime,
                    repeatedTimePolicy: .first,
                    direction: .forward
                )
            }
            .min()
        }
    }

    static func scheduleSummary(
        for alarm: WakeAlarm,
        calendar: Calendar = .current
    ) -> String {
        switch alarm.schedule {
        case let .oneTime(schedule):
            return schedule.fireDate.formatted(date: .abbreviated, time: .omitted)

        case let .repeating(schedule):
            return weekdaySummary(for: schedule.weekdays, calendar: calendar)
        }
    }

    static func timeText(
        for alarm: WakeAlarm,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let date: Date
        switch alarm.schedule {
        case let .oneTime(schedule):
            date = schedule.fireDate
        case let .repeating(schedule):
            date = calendar.date(
                bySettingHour: schedule.time.hour,
                minute: schedule.time.minute,
                second: 0,
                of: referenceDate
            ) ?? referenceDate
        }

        return date.koalaTimeLabel()
    }

    static func weekdaySummary(
        for weekdays: Set<AlarmWeekday>,
        calendar: Calendar = .current
    ) -> String {
        if weekdays == Set(AlarmWeekday.allCases) {
            return "Every day"
        }

        let workweek: Set<AlarmWeekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
        if weekdays == workweek {
            return "Weekdays"
        }

        let weekend: Set<AlarmWeekday> = [.saturday, .sunday]
        if weekdays == weekend {
            return "Weekends"
        }

        return orderedWeekdays(calendar: calendar)
            .filter(weekdays.contains)
            .map { shortWeekdayName(for: $0, calendar: calendar) }
            .joined(separator: ", ")
    }

    static func orderedWeekdays(calendar: Calendar = .current) -> [AlarmWeekday] {
        (0..<7).compactMap { offset in
            let rawValue = ((calendar.firstWeekday - 1 + offset) % 7) + 1
            return AlarmWeekday(rawValue: rawValue)
        }
    }

    static func shortWeekdayName(
        for weekday: AlarmWeekday,
        calendar: Calendar = .current
    ) -> String {
        let names = calendar.shortWeekdaySymbols
        let index = weekday.rawValue - 1
        return names.indices.contains(index) ? names[index] : String(weekday.rawValue)
    }

    static func veryShortWeekdayName(
        for weekday: AlarmWeekday,
        calendar: Calendar = .current
    ) -> String {
        let names = calendar.veryShortWeekdaySymbols
        let index = weekday.rawValue - 1
        return names.indices.contains(index) ? names[index] : String(weekday.rawValue)
    }

    static func fullWeekdayName(
        for weekday: AlarmWeekday,
        calendar: Calendar = .current
    ) -> String {
        let names = calendar.weekdaySymbols
        let index = weekday.rawValue - 1
        return names.indices.contains(index) ? names[index] : String(weekday.rawValue)
    }

    static func objectHuntTargets(from selection: WakeMissionSelection) -> Set<ObjectHuntTarget> {
        switch selection {
        case let .objectHunt(configuration):
            return configuration.targetPool
        case .makeBed, .handstand:
            return []
        case let .pool(pool):
            return pool.missions.reduce(into: []) { result, mission in
                result.formUnion(objectHuntTargets(from: mission))
            }
        }
    }

    static func missionSummary(for selection: WakeMissionSelection) -> String {
        switch selection {
        case let .objectHunt(configuration):
            let targetCount = configuration.targetPool.count
            return targetCount == 1
                ? "Object Hunt · 1 object"
                : "Object Hunt · \(targetCount) objects"
        case .makeBed:
            return "Make the Bed · photo check"
        case let .handstand(configuration):
            return "Handstand · \(configuration.holdDurationSeconds)-second hold"
        case let .pool(pool):
            return "\(pool.missions.count) Morning Quests · rotation"
        }
    }

    static func missionTitle(for selection: WakeMissionSelection) -> String {
        switch selection {
        case .objectHunt:
            "Object Hunt"
        case .makeBed:
            "Make the Bed"
        case .handstand:
            "Handstand"
        case let .pool(pool):
            "\(pool.missions.count) Morning Quest rotation"
        }
    }
}
