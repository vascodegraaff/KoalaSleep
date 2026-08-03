import XCTest
@testable import Koala

final class WakeAlarmPresentationTests: XCTestCase {
    func testSharedMissionCatalogIncludesHandstand() {
        XCTAssertTrue(WakeAlarmMissionKind.allCases.contains(.handstand))
        XCTAssertEqual(WakeAlarmMissionKind.handstand.title, "Handstand")
        XCTAssertTrue(
            WakeAlarmMissionKind.allCases.allSatisfy {
                !$0.title.isEmpty
                    && !$0.alarmEditorDetail.isEmpty
                    && !$0.onboardingDetail.isEmpty
                    && !$0.symbol.isEmpty
                    && !$0.artworkAssetName.isEmpty
            }
        )
    }

    func testObjectHuntPreviewModeCannotUseWakeCompletionPresentation() {
        let preview = ObjectHuntMissionPresentationMode.preview(.book)

        XCTAssertTrue(preview.isPreview)
        XCTAssertTrue(preview.allowsInteractiveDismiss)
        XCTAssertEqual(preview.completionDisposition, .dismissPreview)
        XCTAssertEqual(preview.eyebrowTitle, "KOALA SLEEP")
    }

    func testPersistedWakeRunModeRemainsMissionGated() {
        let wakeRun = ObjectHuntMissionPresentationMode.wakeRun(WakeRunID())

        XCTAssertFalse(wakeRun.isPreview)
        XCTAssertFalse(wakeRun.allowsInteractiveDismiss)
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

    func testPreviewTargetPolicyUsesOnlyTheConfiguredPool() {
        let selection = ObjectHuntMissionTargetPolicy.selection(
            selectedTarget: .book,
            availableTargets: [.book, .mug]
        )

        XCTAssertEqual(selection.activeTarget, .book)
        XCTAssertEqual(selection.orderedTargets, [.mug, .book])
        XCTAssertFalse(selection.orderedTargets.contains(.plant))
    }

    func testPreviewTargetPolicyDoesNotIntroduceAnUnselectedObject() {
        let selection = ObjectHuntMissionTargetPolicy.selection(
            selectedTarget: .book,
            availableTargets: [.mug]
        )

        XCTAssertEqual(selection.activeTarget, .mug)
        XCTAssertEqual(selection.orderedTargets, [.mug])
    }

    func testMakeBedPreviewAlwaysUsesItsSingleFixedTarget() {
        let selection = ObjectHuntMissionTargetPolicy.selection(
            selectedTarget: .madeBed,
            availableTargets: Set(ObjectHuntTarget.objectHuntCases)
        )

        XCTAssertEqual(selection.activeTarget, .madeBed)
        XCTAssertEqual(selection.orderedTargets, [.madeBed])
    }

    func testNewAlarmDraftDoesNotAssumeObjectOwnership() {
        let draft = WakeAlarmDraft(
            alarm: nil,
            now: date(year: 2026, month: 7, day: 20, hour: 5, minute: 0),
            calendar: calendar
        )

        XCTAssertTrue(draft.objectHuntTargets.isEmpty)
        XCTAssertTrue(draft.isSnoozeEnabled)
        XCTAssertNil(draft.makeAlarm(id: AlarmID(), calendar: calendar))
    }

    func testRingingPresentationUsesPersistedSnoozeContext() throws {
        let sourceAlarm = try alarm(
            label: "Morning reset",
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 7, minute: 15),
                    weekdays: [.monday, .tuesday]
                )
            )
        )
        let alertAlarmID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let signal = PendingWakeRouteSignal(
            alarmID: sourceAlarm.id.rawValue,
            alertAlarmID: alertAlarmID,
            missionID: "object-hunt",
            soundID: "soft-chimes",
            snoozesRemaining: 2,
            origin: .alarmSystemAction
        )

        let presentation = WakeAlarmRingingPresentation(
            alarm: sourceAlarm,
            signal: signal
        )

        XCTAssertEqual(presentation.alertAlarmID, alertAlarmID)
        XCTAssertEqual(presentation.snoozesRemaining, 2)
        XCTAssertEqual(presentation.missionTitle, "Object Hunt")
    }

    func testRingingPresentationHidesSnoozeWhenAlarmDisablesIt() throws {
        var sourceAlarm = try alarm(
            label: "No snooze",
            schedule: .oneTime(
                OneTimeAlarmSchedule(
                    fireDate: date(year: 2026, month: 7, day: 21, hour: 7, minute: 15)
                )
            )
        )
        sourceAlarm.isSnoozeEnabled = false
        let signal = PendingWakeRouteSignal(
            alarmID: sourceAlarm.id.rawValue,
            missionID: "object-hunt",
            soundID: "soft-chimes",
            snoozesRemaining: WakeAlarmSnoozePolicy.maximumCount,
            origin: .alarmSystemAction
        )

        let presentation = WakeAlarmRingingPresentation(
            alarm: sourceAlarm,
            signal: signal
        )

        XCTAssertNil(presentation.snoozesRemaining)
    }

    func testRingingInstructionMatchesEveryMorningQuestType() throws {
        let objectHunt = WakeMissionSelection.objectHunt(
            try ObjectHuntConfiguration(targetPool: [.book, .mug])
        )
        let rotation = try WakeMissionSelection.combining([
            objectHunt,
            .handstand(.provisionalDefault),
        ])
        let cases: [(WakeMissionSelection, String)] = [
            (objectHunt, "Complete Object Hunt quest to turn off your alarm."),
            (.makeBed, "Complete Make the Bed quest to turn off your alarm."),
            (
                .handstand(.provisionalDefault),
                "Complete Handstand quest to turn off your alarm."
            ),
            (rotation, "Complete your Morning Quest to turn off your alarm."),
        ]

        for (wakeMission, expectedInstruction) in cases {
            let sourceAlarm = WakeAlarm(
                label: "Morning reset",
                schedule: .oneTime(
                    OneTimeAlarmSchedule(
                        fireDate: date(
                            year: 2026,
                            month: 7,
                            day: 21,
                            hour: 7,
                            minute: 15
                        )
                    )
                ),
                sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
                wakeMission: wakeMission
            )
            let signal = PendingWakeRouteSignal(
                alarmID: sourceAlarm.id.rawValue,
                missionID: "test-mission",
                soundID: "soft-chimes",
                origin: .alarmSystemAction
            )

            let presentation = WakeAlarmRingingPresentation(
                alarm: sourceAlarm,
                signal: signal
            )

            XCTAssertEqual(presentation.missionInstruction, expectedInstruction)
        }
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

    func testAlarmManagementOrderUsesTimeInsteadOfEnabledState() throws {
        let now = date(year: 2026, month: 7, day: 20, hour: 5, minute: 0)
        let enabledLater = try alarm(
            label: "Later enabled alarm",
            isEnabled: true,
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 8, minute: 0),
                    weekdays: Set(AlarmWeekday.allCases)
                )
            )
        )
        let disabledEarlier = try alarm(
            label: "Earlier disabled alarm",
            isEnabled: false,
            schedule: .repeating(
                try RepeatingAlarmSchedule(
                    time: AlarmLocalTime(hour: 6, minute: 30),
                    weekdays: Set(AlarmWeekday.allCases)
                )
            )
        )

        let ordered = WakeAlarmPresentation.alarmsOrderedByTime(
            [enabledLater, disabledEarlier],
            after: now,
            calendar: calendar
        )

        XCTAssertEqual(ordered.map(\.id), [disabledEarlier.id, enabledLater.id])
    }

    func testRecordedRunsKeepOfflineCompletionsVisibleAndSortEveryAlarm() throws {
        let firstAlarm = try alarm(
            label: "First alarm",
            schedule: .oneTime(
                .init(fireDate: date(year: 2026, month: 8, day: 2, hour: 8, minute: 0))
            )
        )
        let secondAlarm = try alarm(
            label: "Second alarm",
            schedule: .oneTime(
                .init(fireDate: date(year: 2026, month: 8, day: 2, hour: 9, minute: 0))
            )
        )
        var state = try AlarmDomainState(alarms: [firstAlarm, secondAlarm])
        let firstID = WakeRunID()
        let secondID = WakeRunID()

        _ = try state.scheduleWakeRun(
            for: secondAlarm.id,
            id: secondID,
            scheduledFor: date(year: 2026, month: 8, day: 2, hour: 9, minute: 0),
            createdAt: date(year: 2026, month: 8, day: 2, hour: 8, minute: 55)
        )
        _ = try state.transitionWakeRun(
            withID: secondID,
            to: .ringing,
            at: date(year: 2026, month: 8, day: 2, hour: 9, minute: 0)
        )
        _ = try state.transitionWakeRun(
            withID: secondID,
            to: .mission,
            at: date(year: 2026, month: 8, day: 2, hour: 9, minute: 1)
        )
        _ = try state.completeWakeRun(
            withID: secondID,
            verificationOutcome: .verifiedOnline,
            at: date(year: 2026, month: 8, day: 2, hour: 9, minute: 2)
        )

        _ = try state.scheduleWakeRun(
            for: firstAlarm.id,
            id: firstID,
            scheduledFor: date(year: 2026, month: 8, day: 2, hour: 8, minute: 0),
            createdAt: date(year: 2026, month: 8, day: 2, hour: 7, minute: 55)
        )
        _ = try state.transitionWakeRun(
            withID: firstID,
            to: .ringing,
            at: date(year: 2026, month: 8, day: 2, hour: 8, minute: 0)
        )
        _ = try state.transitionWakeRun(
            withID: firstID,
            to: .mission,
            at: date(year: 2026, month: 8, day: 2, hour: 8, minute: 1)
        )
        _ = try state.completeWakeRun(
            withID: firstID,
            verificationOutcome: .bypassedUnavailable,
            at: date(year: 2026, month: 8, day: 2, hour: 8, minute: 3)
        )

        let recorded = WakeAlarmPresentation.recordedRuns(
            on: date(year: 2026, month: 8, day: 2, hour: 12, minute: 0),
            from: state.wakeRuns,
            calendar: calendar
        )
        let completed = WakeAlarmPresentation.completedRuns(
            on: date(year: 2026, month: 8, day: 2, hour: 12, minute: 0),
            from: state.wakeRuns,
            calendar: calendar
        )

        XCTAssertEqual(recorded.map(\.id), [firstID, secondID])
        XCTAssertEqual(completed.map(\.id), [firstID, secondID])
        XCTAssertEqual(recorded.first?.questVerificationOutcome, .bypassedUnavailable)
        XCTAssertFalse(try XCTUnwrap(recorded.first).awardsQuestXP)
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
            wakeCheckDelay: .fifteenMinutes,
            isSnoozeEnabled: false,
            isSleepTrackingEnabled: true
        )

        let draft = WakeAlarmDraft(
            alarm: alarm,
            now: date(year: 2026, month: 7, day: 20, hour: 5, minute: 0),
            calendar: calendar
        )
        let restored = try XCTUnwrap(draft.makeAlarm(id: alarm.id, calendar: calendar))

        XCTAssertEqual(restored, alarm)
        XCTAssertEqual(draft.wakeCheckDelay, .fifteenMinutes)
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

        XCTAssertEqual(draft.missionKinds, [.handstand])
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

        XCTAssertEqual(draft.missionKinds, [.makeBed])
        XCTAssertEqual(restored, alarm)
        XCTAssertEqual(WakeAlarmPresentation.missionTitle(for: .makeBed), "Make the Bed")
        XCTAssertEqual(
            WakeAlarmPresentation.missionSummary(for: .makeBed),
            "Make the Bed · photo check"
        )
    }

    func testEditorDraftRestoresAndPersistsMissionRotation() throws {
        let objectHunt = WakeMissionSelection.objectHunt(
            try ObjectHuntConfiguration(targetPool: [.book, .mug])
        )
        let selection = try WakeMissionSelection.combining([
            objectHunt,
            .handstand(.provisionalDefault)
        ])
        let alarm = WakeAlarm(
            label: "Quest rotation",
            schedule: .oneTime(
                .init(fireDate: date(year: 2026, month: 7, day: 21, hour: 7, minute: 10))
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("soft-chimes")),
            wakeMission: selection
        )

        let draft = WakeAlarmDraft(
            alarm: alarm,
            now: date(year: 2026, month: 7, day: 20, hour: 5, minute: 0),
            calendar: calendar
        )
        let restored = try XCTUnwrap(draft.makeAlarm(id: alarm.id, calendar: calendar))

        XCTAssertEqual(draft.missionKinds, [.objectHunt, .handstand])
        XCTAssertEqual(draft.objectHuntTargets, [.book, .mug])
        XCTAssertEqual(restored, alarm)
        XCTAssertEqual(
            WakeAlarmPresentation.missionTitle(for: restored.wakeMission),
            "2 Morning Quest rotation"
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
