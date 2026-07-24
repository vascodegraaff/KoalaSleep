import XCTest
@testable import Koala

final class WakeAlarmPresentationTests: XCTestCase {
    func testObjectHuntPreviewModeCannotUseWakeCompletionPresentation() {
        let preview = ObjectHuntMissionPresentationMode.preview(.book)

        XCTAssertTrue(preview.isPreview)
        XCTAssertTrue(preview.allowsInteractiveDismiss)
        XCTAssertFalse(preview.showsEmergencyExit)
        XCTAssertEqual(preview.completionDisposition, .dismissPreview)
        XCTAssertEqual(preview.eyebrowTitle, "KOALA SLEEP")
    }

    func testPersistedWakeRunModeRemainsMissionGated() {
        let wakeRun = ObjectHuntMissionPresentationMode.wakeRun(WakeRunID())

        XCTAssertFalse(wakeRun.isPreview)
        XCTAssertFalse(wakeRun.allowsInteractiveDismiss)
        XCTAssertTrue(wakeRun.showsEmergencyExit)
        XCTAssertEqual(wakeRun.completionDisposition, .finishWakeRun)
        XCTAssertEqual(wakeRun.eyebrowTitle, "WAKE-UP QUEST")
    }

    func testObjectHuntTargetsHaveRecognizableEmoji() {
        XCTAssertEqual(ObjectHuntTarget.objectHuntCases.count, 24)
        XCTAssertEqual(ObjectHuntTarget.allCases.count, 25)
        XCTAssertEqual(ObjectHuntTarget.toothbrush.emoji, "🪥")
        XCTAssertEqual(ObjectHuntTarget.runningFaucet.emoji, "🚰")
        XCTAssertEqual(ObjectHuntTarget.mug.emoji, "☕️")
        XCTAssertEqual(ObjectHuntTarget.book.emoji, "📖")
        XCTAssertEqual(ObjectHuntTarget.shoes.emoji, "👟")
        XCTAssertEqual(ObjectHuntTarget.plant.emoji, "🪴")
        XCTAssertEqual(ObjectHuntTarget.madeBed.emoji, "🛏️")
        XCTAssertFalse(ObjectHuntTarget.objectHuntCases.contains(.madeBed))
        XCTAssertTrue(ObjectHuntTarget.allCases.allSatisfy { !$0.emoji.isEmpty })
        XCTAssertTrue(ObjectHuntTarget.allCases.allSatisfy { !$0.displayName.isEmpty })
        XCTAssertEqual(ObjectHuntTarget.book.questPrompt, "Find a book")
        XCTAssertEqual(ObjectHuntTarget.shoes.questPrompt, "Find your shoes")
        XCTAssertEqual(
            ObjectHuntTarget.madeBed.questPrompt,
            "Make your bed, then take a photo"
        )
    }

    func testNextEnabledAlarmIgnoresDisabledAndExpiredOneTimeAlarms() throws {
        let now = date(year: 2026, month: 7, day: 20, hour: 6, minute: 30)
        let expired = try alarm(
            label: "Expired",
            isEnabled: true,
            schedule: .oneTime(
                OneTimeAlarmSchedule(
                    fireDate: date(year: 2026, month: 7, day: 20, hour: 6, minute: 0)
                )
            )
        )
        let disabled = try alarm(
            label: "Disabled",
            isEnabled: false,
            schedule: .oneTime(
                OneTimeAlarmSchedule(
                    fireDate: date(year: 2026, month: 7, day: 20, hour: 6, minute: 45)
                )
            )
        )
        let enabled = try alarm(
            label: "Next",
            isEnabled: true,
            schedule: .oneTime(
                OneTimeAlarmSchedule(
                    fireDate: date(year: 2026, month: 7, day: 20, hour: 7, minute: 0)
                )
            )
        )

        let result = WakeAlarmPresentation.nextEnabledAlarm(
            in: [expired, disabled, enabled],
            after: now,
            calendar: calendar
        )

        XCTAssertEqual(result?.alarm.id, enabled.id)
        XCTAssertEqual(
            result?.fireDate,
            date(year: 2026, month: 7, day: 20, hour: 7, minute: 0)
        )
    }

    func testRepeatingOccurrenceUsesTheNextSelectedWeekday() throws {
        // July 20, 2026 is a Monday. At 7:30, Monday's 7:00 alarm has passed,
        // so a Monday/Wednesday schedule should next fire on Wednesday.
        let now = date(year: 2026, month: 7, day: 20, hour: 7, minute: 30)
        let repeating = try alarm(
            label: "Work alarm",
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 7, minute: 0),
                    weekdays: [.monday, .wednesday]
                )
            )
        )

        XCTAssertEqual(
            WakeAlarmPresentation.nextOccurrence(
                for: repeating,
                after: now,
                calendar: calendar
            ),
            date(year: 2026, month: 7, day: 22, hour: 7, minute: 0)
        )
    }

    func testWeekdaySummaryRecognizesCommonAndCustomSets() {
        XCTAssertEqual(
            WakeAlarmPresentation.weekdaySummary(
                for: [.monday, .tuesday, .wednesday, .thursday, .friday],
                calendar: calendar
            ),
            "Weekdays"
        )
        XCTAssertEqual(
            WakeAlarmPresentation.weekdaySummary(
                for: [.saturday, .sunday],
                calendar: calendar
            ),
            "Weekends"
        )
        XCTAssertEqual(
            WakeAlarmPresentation.weekdaySummary(
                for: [.monday, .wednesday],
                calendar: calendar
            ),
            "Mon, Wed"
        )
    }

    func testEditorDraftRestoresObjectHuntConfigurationWithoutResettingBehavior() throws {
        let alarm = WakeAlarm(
            label: "Kitchen wake-up",
            isEnabled: false,
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 6, minute: 45),
                    weekdays: [.monday, .wednesday, .friday]
                )
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("bright-bells")),
            wakeMission: .objectHunt(
                try ObjectHuntConfiguration(targetPool: [.mug, .book])
            ),
            isSleepTrackingEnabled: true
        )

        let draft = WakeAlarmDraft(
            alarm: alarm,
            now: date(year: 2026, month: 7, day: 20, hour: 5, minute: 0),
            calendar: calendar
        )
        let restored = try XCTUnwrap(draft.makeAlarm(id: alarm.id, calendar: calendar))

        XCTAssertEqual(restored, alarm)
    }

    func testEditorDraftUsesFixedHandstandConfiguration() throws {
        let configuration = try HandstandMissionConfiguration(
            preparationDurationSeconds: 7,
            holdDurationSeconds: 30,
            supportPolicy: .usualSafePractice
        )
        let alarm = WakeAlarm(
            label: "Practice",
            schedule: .oneTime(
                .init(fireDate: date(year: 2026, month: 7, day: 21, hour: 7, minute: 10))
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .handstand(configuration)
        )

        let draft = WakeAlarmDraft(
            alarm: alarm,
            now: date(year: 2026, month: 7, day: 20, hour: 5, minute: 0),
            calendar: calendar
        )
        let restored = try XCTUnwrap(draft.makeAlarm(id: alarm.id, calendar: calendar))

        XCTAssertEqual(draft.missionKind, .handstand)
        XCTAssertEqual(restored.wakeMission, .handstand(.provisionalDefault))
        XCTAssertEqual(
            HandstandMissionConfiguration.provisionalDefault.holdDurationSeconds,
            10
        )
    }

    func testEditorDraftRestoresMakeBedAsItsOwnQuest() throws {
        let alarm = WakeAlarm(
            label: "Make the bed",
            schedule: .oneTime(
                .init(fireDate: date(year: 2026, month: 7, day: 21, hour: 7, minute: 10))
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .makeBed
        )

        let draft = WakeAlarmDraft(
            alarm: alarm,
            now: date(year: 2026, month: 7, day: 20, hour: 5, minute: 0),
            calendar: calendar
        )
        let restored = try XCTUnwrap(draft.makeAlarm(id: alarm.id, calendar: calendar))

        XCTAssertEqual(draft.missionKind, .makeBed)
        XCTAssertEqual(restored, alarm)
        XCTAssertEqual(WakeAlarmPresentation.missionTitle(for: .makeBed), "Make the Bed")
        XCTAssertEqual(
            WakeAlarmPresentation.missionSummary(for: .makeBed),
            "Make the Bed · photo check"
        )
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int
    ) -> Date {
        calendar.date(
            from: DateComponents(
                year: year,
                month: month,
                day: day,
                hour: hour,
                minute: minute
            )
        )!
    }

    private func alarm(
        label: String,
        isEnabled: Bool = true,
        schedule: AlarmSchedule
    ) throws -> WakeAlarm {
        WakeAlarm(
            label: label,
            isEnabled: isEnabled,
            schedule: schedule,
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: .objectHunt(
                try ObjectHuntConfiguration(targetPool: [.mug, .book])
            ),
            isSleepTrackingEnabled: false
        )
    }
}
