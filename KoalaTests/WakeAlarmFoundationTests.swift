import XCTest
@testable import Koala

@MainActor
final class WakeAlarmFoundationTests: XCTestCase {
    func testMissionAndSoundRemainIndependentAcrossCodingRoundTrip() throws {
        let request = WakeAlarmRequest(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            label: "Weekday wake-up",
            schedule: .relative(
                time: WakeAlarmTime(hour: 7, minute: 15),
                recurrence: .weekly([.monday, .wednesday, .friday])
            ),
            missionID: "object-hunt-kitchen",
            sound: WakeAlarmSoundSelection(
                id: "soft-chimes",
                resourceName: "koala-alarm-morning-chimes-v3.wav"
            )
        )

        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(WakeAlarmRequest.self, from: data)

        XCTAssertEqual(decoded, request)
        XCTAssertEqual(decoded.missionID, "object-hunt-kitchen")
        XCTAssertEqual(decoded.sound.id, "soft-chimes")
    }

    func testRequestValidationRejectsEmptyRepeatingDays() {
        let request = WakeAlarmRequest(
            schedule: .relative(
                time: WakeAlarmTime(hour: 7, minute: 0),
                recurrence: .weekly([])
            ),
            missionID: "object-hunt"
        )

        XCTAssertThrowsError(try request.validate()) { error in
            XCTAssertEqual(error as? WakeAlarmServiceError, .emptyWeeklyRecurrence)
        }
    }

    func testRouteQueueCoalescesRepeatedAlarmAndKeepsFIFOOrder() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PendingWakeRouteSignalStore(userDefaultsSuiteName: suiteName)

        let firstAlarmID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let secondAlarmID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let firstSignal = PendingWakeRouteSignal(
            id: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!,
            alarmID: firstAlarmID,
            missionID: "object-hunt-bedroom",
            soundID: "soft-chimes",
            createdAt: Date(timeIntervalSince1970: 1),
            origin: .alarmSystemAction
        )
        let secondSignal = PendingWakeRouteSignal(
            id: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!,
            alarmID: secondAlarmID,
            missionID: "object-hunt-kitchen",
            soundID: "sunrise-bells",
            createdAt: Date(timeIntervalSince1970: 2),
            origin: .alarmSystemAction
        )
        let replacement = PendingWakeRouteSignal(
            id: UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!,
            alarmID: firstAlarmID,
            missionID: "object-hunt-living-room",
            soundID: "deep-pulse",
            createdAt: Date(timeIntervalSince1970: 3),
            origin: .alarmSystemAction
        )

        try await store.publish(firstSignal)
        try await store.publish(secondSignal)
        try await store.publish(replacement)

        let pendingSignals = try await store.pendingSignals()
        let firstConsumedSignal = try await store.consumeNext()
        let replacementConsumedSignal = try await store.consume(alarmID: firstAlarmID)
        let remainingSignals = try await store.pendingSignals()

        XCTAssertEqual(pendingSignals, [secondSignal, replacement])
        XCTAssertEqual(firstConsumedSignal, secondSignal)
        XCTAssertEqual(replacementConsumedSignal, replacement)
        XCTAssertTrue(remainingSignals.isEmpty)
    }

    func testPublishingRealAlarmRecoversFromCorruptStaleQueue() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storageKey = "pending"
        defaults.set(Data("not-json".utf8), forKey: storageKey)
        let store = PendingWakeRouteSignalStore(
            userDefaultsSuiteName: suiteName,
            storageKey: storageKey
        )
        let signal = PendingWakeRouteSignal(
            alarmID: UUID(),
            missionID: "object-hunt",
            soundID: "system-default",
            origin: .alarmSystemAction
        )

        try await store.publish(signal)

        let pendingSignals = try await store.pendingSignals()
        XCTAssertEqual(pendingSignals, [signal])
    }

    func testPeekKeepsRouteDurableUntilExactSignalIsAcknowledged() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PendingWakeRouteSignalStore(userDefaultsSuiteName: suiteName)
        let signal = PendingWakeRouteSignal(
            alarmID: UUID(),
            missionID: "object-hunt",
            soundID: "system-default",
            origin: .alarmSystemAction
        )

        try await store.publish(signal)

        let firstPeek = try await store.peekNext()
        let secondPeek = try await store.peekNext()
        let didAcknowledge = try await store.acknowledge(signalID: signal.id)
        let afterAcknowledge = try await store.peekNext()
        let duplicateAcknowledge = try await store.acknowledge(signalID: signal.id)

        XCTAssertEqual(firstPeek, signal)
        XCTAssertEqual(secondPeek, signal)
        XCTAssertTrue(didAcknowledge)
        XCTAssertNil(afterAcknowledge)
        XCTAssertFalse(duplicateAcknowledge)
    }

    func testWakeRoutePersistsAppOwnedSnoozeContext() async throws {
        let suiteName = "koala.tests.pending-wake-routes.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PendingWakeRouteSignalStore(userDefaultsSuiteName: suiteName)
        let sourceAlarmID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let alertAlarmID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let signal = PendingWakeRouteSignal(
            alarmID: sourceAlarmID,
            alertAlarmID: alertAlarmID,
            missionID: "object-hunt",
            soundID: "soft-chimes",
            snoozesRemaining: 2,
            origin: .alarmSystemAction
        )

        try await store.publish(signal)

        let pendingSignal = try await store.peekNext()
        let persisted = try XCTUnwrap(pendingSignal)
        XCTAssertEqual(persisted.alarmID, sourceAlarmID)
        XCTAssertEqual(persisted.alertAlarmID, alertAlarmID)
        XCTAssertEqual(persisted.snoozesRemaining, 2)
    }

    func testOnboardingAlarmRouteIsDisposableAndSeparateFromWakeRunQueue() async throws {
        let suiteName = "koala.tests.pending-onboarding-alarm.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let onboardingStore = PendingOnboardingAlarmTestSignalStore(
            userDefaultsSuiteName: suiteName
        )
        let wakeRouteStore = PendingWakeRouteSignalStore(
            userDefaultsSuiteName: suiteName
        )
        let signal = PendingOnboardingAlarmTestSignal(
            alarmID: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            missionID: "object-hunt:book",
            soundID: "deep-pulse",
            createdAt: Date(timeIntervalSince1970: 4)
        )

        try await onboardingStore.publish(signal)

        let pendingSignal = try await onboardingStore.pendingSignal()
        let productionSignals = try await wakeRouteStore.pendingSignals()
        let consumedSignal = try await onboardingStore.consume()
        let remainingSignal = try await onboardingStore.pendingSignal()

        XCTAssertEqual(pendingSignal, signal)
        XCTAssertTrue(productionSignals.isEmpty)
        XCTAssertEqual(consumedSignal, signal)
        XCTAssertNil(remainingSignal)
    }

    func testMissionGuardReusesThenReplacesAndCancelsSystemBackup() async throws {
        let suiteName = "koala.tests.mission-guard.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let now = Date(timeIntervalSince1970: 2_000)
        let controller = WakeMissionGuardController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "guards",
            rearmDelay: 90,
            now: { now }
        )
        let sourceAlarmID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        let sound = WakeAlarmSoundSelection(
            id: "classic-beep",
            resourceName: "koala-alarm-clear-signal-v3.wav"
        )

        let firstGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound
        )
        let reusedGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound
        )
        let replacementGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound,
            replacingGuardAlarmID: firstGuardID
        )
        let expeditedGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound,
            replacingCurrentGuard: true,
            delay: WakeMissionGuardController.dismissalRearmDelay
        )
        let restoredGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound,
            replacingCurrentGuard: true
        )

        let scheduledRequests = await scheduler.guardRequests()
        let cancelledAfterReplacement = await scheduler.cancelledAlarmIDs()
        let schedulerEvents = await scheduler.events()
        let guardsAfterReplacement = await controller.registeredGuardAlarmIDs()
        XCTAssertEqual(firstGuardID, reusedGuardID)
        XCTAssertNotEqual(replacementGuardID, firstGuardID)
        XCTAssertNotEqual(expeditedGuardID, replacementGuardID)
        XCTAssertNotEqual(restoredGuardID, expeditedGuardID)
        XCTAssertEqual(scheduledRequests.count, 4)
        XCTAssertEqual(scheduledRequests[0].sourceAlarmID, sourceAlarmID)
        XCTAssertEqual(scheduledRequests[0].fireDate, now.addingTimeInterval(90))
        XCTAssertEqual(
            scheduledRequests[2].fireDate,
            now.addingTimeInterval(WakeMissionGuardController.dismissalRearmDelay)
        )
        XCTAssertEqual(scheduledRequests[3].fireDate, now.addingTimeInterval(90))
        XCTAssertEqual(
            cancelledAfterReplacement,
            [firstGuardID, replacementGuardID, expeditedGuardID]
        )
        XCTAssertEqual(
            schedulerEvents,
            [
                "schedule:\(firstGuardID.uuidString)",
                "schedule:\(replacementGuardID.uuidString)",
                "cancel:\(firstGuardID.uuidString)",
                "schedule:\(expeditedGuardID.uuidString)",
                "cancel:\(replacementGuardID.uuidString)",
                "schedule:\(restoredGuardID.uuidString)",
                "cancel:\(expeditedGuardID.uuidString)"
            ]
        )
        XCTAssertEqual(guardsAfterReplacement, [restoredGuardID])

        try await controller.cancelGuard(for: sourceAlarmID)

        let cancelledAfterCompletion = await scheduler.cancelledAlarmIDs()
        let guardsAfterCompletion = await controller.registeredGuardAlarmIDs()
        XCTAssertEqual(
            cancelledAfterCompletion,
            [firstGuardID, replacementGuardID, expeditedGuardID, restoredGuardID]
        )
        XCTAssertTrue(guardsAfterCompletion.isEmpty)
    }

    func testMissionGuardKeepsExistingBackupWhenReplacementSchedulingFails() async throws {
        let suiteName = "koala.tests.mission-guard-failure.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let controller = WakeMissionGuardController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "guards",
            now: { Date(timeIntervalSince1970: 2_000) }
        )
        let sourceAlarmID = UUID(
            uuidString: "45454545-4545-4545-4545-454545454545"
        )!
        let sound = WakeAlarmSoundSelection(
            id: "classic-beep",
            resourceName: "koala-alarm-clear-signal-v3.wav"
        )
        let existingGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound
        )

        await scheduler.failNextMissionGuardSchedule()
        do {
            _ = try await controller.arm(
                sourceAlarmID: sourceAlarmID,
                missionID: "object-hunt",
                sound: sound,
                replacingCurrentGuard: true,
                delay: WakeMissionGuardController.dismissalRearmDelay
            )
            XCTFail("Expected the replacement registration to fail")
        } catch {
            // The existing guard must remain live and tracked.
        }

        let registeredGuardIDs = await controller.registeredGuardAlarmIDs()
        let scheduledAlarmIDs = try await scheduler.scheduledAlarms().map(\.id)
        let cancelledAlarmIDs = await scheduler.cancelledAlarmIDs()

        XCTAssertEqual(registeredGuardIDs, [existingGuardID])
        XCTAssertEqual(scheduledAlarmIDs, [existingGuardID])
        XCTAssertTrue(cancelledAlarmIDs.isEmpty)
    }

    func testFiredNewestGuardDoesNotReuseOlderUncancelledPredecessor() async throws {
        let suiteName = "koala.tests.mission-guard-cancel-failure.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let controller = WakeMissionGuardController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "guards",
            now: { Date(timeIntervalSince1970: 2_000) }
        )
        let sourceAlarmID = UUID(
            uuidString: "46464646-4646-4646-4646-464646464646"
        )!
        let sound = WakeAlarmSoundSelection(id: "classic-beep")
        let firstGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound
        )

        await scheduler.failNextCancellation()
        let secondGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound,
            replacingCurrentGuard: true
        )
        let thirdGuardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "object-hunt",
            sound: sound,
            replacingGuardAlarmID: secondGuardID
        )

        let requests = await scheduler.guardRequests()
        let registeredGuardIDs = await controller.registeredGuardAlarmIDs()

        XCTAssertEqual(requests.count, 3)
        XCTAssertNotEqual(thirdGuardID, firstGuardID)
        XCTAssertNotEqual(thirdGuardID, secondGuardID)
        XCTAssertEqual(registeredGuardIDs, [thirdGuardID])
    }

    func testGeneratedAlarmTonesUseMasteredV3ResourcesNearFullScale() throws {
        for sound in AlarmSound.options {
            let url = try XCTUnwrap(AlarmToneGenerator.playerURL(for: sound))
            let data = try Data(contentsOf: url)
            XCTAssertTrue(sound.fileName.hasSuffix("-v3.wav"))
            XCTAssertGreaterThan(data.count, 44)

            var peak = 0
            var squaredSampleSum = 0.0
            var sampleCount = 0
            for byteOffset in stride(from: 44, to: data.count - 1, by: 2) {
                let bits = UInt16(data[byteOffset])
                    | UInt16(data[byteOffset + 1]) << 8
                let magnitude = abs(Int(Int16(bitPattern: bits)))
                peak = max(peak, magnitude)
                let normalizedSample = Double(Int16(bitPattern: bits))
                    / Double(Int16.max)
                squaredSampleSum += normalizedSample * normalizedSample
                sampleCount += 1
            }

            let normalizedPeak = Double(peak) / Double(Int16.max)
            let rms = sqrt(squaredSampleSum / Double(sampleCount))
            XCTAssertGreaterThanOrEqual(
                normalizedPeak,
                0.97,
                sound.id
            )
            XCTAssertLessThan(normalizedPeak, 1, sound.id)
            XCTAssertGreaterThanOrEqual(
                rms,
                0.18,
                "\(sound.id) is mastered too quietly"
            )
            print(
                "Alarm level \(sound.id): "
                    + String(format: "peak %.2f dBFS, RMS %.2f dBFS",
                             20 * log10(normalizedPeak),
                             20 * log10(rms))
            )
        }
    }

    func testAlarmReconciliationPreservesRegisteredMissionGuard() async throws {
        let suiteName = "koala.tests.mission-guard-resync.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let now = Date(timeIntervalSince1970: 2_000)
        let controller = WakeMissionGuardController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "guards",
            now: { now }
        )
        let snoozeController = WakeAlarmSnoozeController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "snoozes",
            now: { now }
        )
        let sourceAlarmID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
        let guardID = try await controller.arm(
            sourceAlarmID: sourceAlarmID,
            missionID: "make-bed",
            sound: WakeAlarmSoundSelection(id: "classic-beep")
        )
        defaults.set(
            AlarmToneGenerator.soundResourceVersion,
            forKey: "sound-version"
        )
        let coordinator = WakeAlarmCoordinator(
            scheduler: scheduler,
            missionGuardController: controller,
            snoozeController: snoozeController,
            defaults: defaults,
            soundResourceVersionKey: "sound-version",
            now: { now }
        )
        let alarm = WakeAlarm(
            id: AlarmID(sourceAlarmID),
            label: "Wake up",
            schedule: .oneTime(
                OneTimeAlarmSchedule(fireDate: now.addingTimeInterval(3_600))
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("classic-beep")),
            wakeMission: .makeBed
        )

        await coordinator.synchronize([alarm])

        let preservedIDs = await scheduler.lastPreservedAlarmIDs()
        XCTAssertEqual(preservedIDs, [guardID])
    }

    func testApplyingDisabledAlarmCancelsItsSystemRegistration() async throws {
        let suiteName = "koala.tests.subscription-expiry-cancellation.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let now = Date(timeIntervalSince1970: 2_000)
        let missionGuardController = WakeMissionGuardController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "guards",
            now: { now }
        )
        let snoozeController = WakeAlarmSnoozeController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "snoozes",
            now: { now }
        )
        let wakeCheckController = WakeCheckAlarmController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "wake-checks"
        )
        let alarmID = UUID(uuidString: "56565656-5656-5656-5656-565656565656")!
        await scheduler.seedAlertingAlarm(id: alarmID)
        let coordinator = WakeAlarmCoordinator(
            scheduler: scheduler,
            missionGuardController: missionGuardController,
            snoozeController: snoozeController,
            wakeCheckController: wakeCheckController,
            defaults: defaults,
            soundResourceVersionKey: "sound-version",
            alarmPresentationVersionKey: "presentation-version",
            now: { now }
        )
        let disabledAlarm = WakeAlarm(
            id: AlarmID(alarmID),
            label: "Expired plan alarm",
            isEnabled: false,
            schedule: .oneTime(
                OneTimeAlarmSchedule(fireDate: now.addingTimeInterval(3_600))
            ),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("classic-beep")),
            wakeMission: .makeBed
        )

        try await coordinator.apply(disabledAlarm)

        let cancelledIDs = await scheduler.cancelledAlarmIDs()
        XCTAssertEqual(cancelledIDs, [alarmID])
    }

    func testSnoozeSchedulesFiveMinuteAlarmBeforeStoppingCurrentAlert() async throws {
        let suiteName = "koala.tests.snooze.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let now = Date(timeIntervalSince1970: 2_000)
        let controller = WakeAlarmSnoozeController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "snoozes",
            now: { now }
        )
        let sourceAlarmID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        await scheduler.seedAlertingAlarm(id: sourceAlarmID)

        let snoozeID = try await controller.snooze(
            sourceAlarmID: sourceAlarmID,
            alertAlarmID: sourceAlarmID,
            label: "Morning reset",
            missionID: "object-hunt",
            sound: WakeAlarmSoundSelection(id: "classic-beep"),
            snoozesRemaining: 3
        )

        let requests = await scheduler.snoozeRequests()
        let request = try XCTUnwrap(requests.first)
        let events = await scheduler.events()
        let registeredSnoozeID = await controller.snoozeAlarmID(for: sourceAlarmID)
        XCTAssertEqual(request.id, snoozeID)
        XCTAssertEqual(request.sourceAlarmID, sourceAlarmID)
        XCTAssertEqual(request.fireDate, now.addingTimeInterval(5 * 60))
        XCTAssertEqual(request.snoozesRemaining, 2)
        XCTAssertEqual(
            events,
            ["snooze:\(snoozeID.uuidString)", "stop:\(sourceAlarmID.uuidString)"]
        )
        XCTAssertEqual(registeredSnoozeID, snoozeID)
    }

    func testRepeatedSnoozeIntentDeliveryReusesScheduledAlarm() async throws {
        let suiteName = "koala.tests.snooze-idempotency.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let now = Date(timeIntervalSince1970: 3_000)
        let controller = WakeAlarmSnoozeController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "snoozes",
            now: { now }
        )
        let sourceAlarmID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        await scheduler.seedAlertingAlarm(id: sourceAlarmID)

        let firstID = try await controller.snooze(
            sourceAlarmID: sourceAlarmID,
            alertAlarmID: sourceAlarmID,
            label: "Wake up",
            missionID: "make-bed",
            sound: WakeAlarmSoundSelection(id: "classic-beep"),
            snoozesRemaining: 3
        )
        let repeatedID = try await controller.snooze(
            sourceAlarmID: sourceAlarmID,
            alertAlarmID: sourceAlarmID,
            label: "Wake up",
            missionID: "make-bed",
            sound: WakeAlarmSoundSelection(id: "classic-beep"),
            snoozesRemaining: 3
        )

        let requests = await scheduler.snoozeRequests()
        XCTAssertEqual(repeatedID, firstID)
        XCTAssertEqual(requests.count, 1)
    }

    func testSnoozeRejectsAnAttemptPastTheThreeUseLimit() async throws {
        let suiteName = "koala.tests.snooze-limit.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let controller = WakeAlarmSnoozeController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName
        )
        let sourceAlarmID = UUID()

        do {
            _ = try await controller.snooze(
                sourceAlarmID: sourceAlarmID,
                alertAlarmID: sourceAlarmID,
                label: "Wake up",
                missionID: "handstand",
                sound: WakeAlarmSoundSelection(id: "classic-beep"),
                snoozesRemaining: 0
            )
            XCTFail("Expected the bounded snooze controller to reject a fourth use.")
        } catch {
            XCTAssertEqual(
                error as? WakeAlarmServiceError,
                .invalidSnoozeCount(0)
            )
        }
    }

    func testWakeCheckSchedulesOnceAndRestoresItsRegistration() async throws {
        let suiteName = "koala.tests.wake-check.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let controller = WakeCheckAlarmController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "wake-checks"
        )
        let runID = WakeRunID()
        let sourceAlarmID = AlarmID()
        let systemAlarmID = UUID()
        let fireDate = Date(timeIntervalSince1970: 5_000)

        let firstID = try await controller.schedule(
            runID: runID,
            sourceAlarmID: sourceAlarmID,
            systemAlarmID: systemAlarmID,
            fireDate: fireDate,
            label: "Are you still up?",
            sound: WakeAlarmSoundSelection(id: "classic-beep")
        )
        let repeatedID = try await controller.schedule(
            runID: runID,
            sourceAlarmID: sourceAlarmID,
            systemAlarmID: systemAlarmID,
            fireDate: fireDate,
            label: "Are you still up?",
            sound: WakeAlarmSoundSelection(id: "classic-beep")
        )
        let restoredController = WakeCheckAlarmController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "wake-checks"
        )

        let requests = await scheduler.snoozeRequests()
        let request = try XCTUnwrap(requests.first)
        let restoredIDs = await restoredController.registeredWakeCheckAlarmIDs()

        XCTAssertEqual(firstID, systemAlarmID)
        XCTAssertEqual(repeatedID, systemAlarmID)
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(request.sourceAlarmID, sourceAlarmID.rawValue)
        XCTAssertEqual(request.fireDate, fireDate)
        XCTAssertEqual(request.snoozesRemaining, 0)
        XCTAssertEqual(WakeCheckRoute.runID(from: request.missionID), runID)
        XCTAssertEqual(restoredIDs, [systemAlarmID])
    }

    func testWakeCheckReportsAlertingRegistrationAndCancelsIt() async throws {
        let suiteName = "koala.tests.wake-check-alerting.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let scheduler = MissionGuardSchedulerSpy()
        let controller = WakeCheckAlarmController(
            scheduler: scheduler,
            userDefaultsSuiteName: suiteName,
            storageKey: "wake-checks"
        )
        let runID = WakeRunID()
        let systemAlarmID = UUID()
        _ = try await controller.schedule(
            runID: runID,
            sourceAlarmID: AlarmID(),
            systemAlarmID: systemAlarmID,
            fireDate: Date(timeIntervalSince1970: 6_000),
            label: "Are you still up?",
            sound: WakeAlarmSoundSelection(id: "classic-beep")
        )
        await scheduler.seedAlertingAlarm(id: systemAlarmID)

        let alerting = try await controller.alertingRegistrations()
        XCTAssertEqual(
            alerting,
            [AlertingWakeCheckRegistration(runID: runID, systemAlarmID: systemAlarmID)]
        )

        try await controller.stopIfAlerting(for: runID)
        try await controller.cancel(for: runID)

        let registeredIDs = await controller.registeredWakeCheckAlarmIDs()
        let events = await scheduler.events()
        XCTAssertTrue(registeredIDs.isEmpty)
        XCTAssertEqual(
            events,
            ["snooze:\(systemAlarmID.uuidString)", "stop:\(systemAlarmID.uuidString)"]
        )
    }

    func testRhythmProgressRequiresFiveConsistentNightsForWeeklyGoal() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let nights = try (20...24).map {
            try rhythmNight(wakeDay: $0, wakeMinuteOffset: 0)
        }

        let progress = RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: [],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 5)
        XCTAssertTrue(progress.isWeeklyGoalComplete)
        XCTAssertEqual(progress.weekStreak, 1)
    }

    func testRhythmProgressCombinesTrackingAndAlarmWithoutDoubleCountingDay() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let nights = try (20...23).map {
            try rhythmNight(wakeDay: $0, wakeMinuteOffset: 0)
        }
        let thursdayAlarm = try completedWakeRun(
            scheduledFor: rhythmDate(year: 2026, month: 7, day: 23, hour: 7, minute: 15),
            completionDelay: 5 * 60
        )
        let fridayAlarm = try completedWakeRun(
            scheduledFor: rhythmDate(year: 2026, month: 7, day: 24, hour: 7, minute: 15),
            completionDelay: 12 * 60
        )

        let progress = RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: [thursdayAlarm, fridayAlarm],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 5)
        XCTAssertEqual(progress.qualifyingDays.count, 5)
    }

    func testRhythmProgressRejectsLateAlarmAndOffScheduleNight() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let offScheduleNight = try rhythmNight(
            wakeDay: 23,
            wakeMinuteOffset: 75
        )
        let lateAlarm = try completedWakeRun(
            scheduledFor: rhythmDate(year: 2026, month: 7, day: 24, hour: 7, minute: 15),
            completionDelay: 31 * 60
        )

        let progress = RhythmProgressEvaluator.progress(
            nights: [offScheduleNight],
            wakeRuns: [lateAlarm],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 0)
        XCTAssertFalse(progress.isWeeklyGoalComplete)
        XCTAssertEqual(progress.weekStreak, 0)
    }

    func testRhythmProgressCountsConsecutiveCompletedWeeks() throws {
        let calendar = rhythmCalendar
        let now = try rhythmDate(year: 2026, month: 7, day: 24, hour: 12)
        let settings = AlarmSettings(wakeHour: 7, wakeMinute: 15, sleepGoalHours: 8)
        let nights = try (15...24).map {
            try rhythmNight(wakeDay: $0, wakeMinuteOffset: 0)
        }

        let progress = RhythmProgressEvaluator.progress(
            nights: nights,
            wakeRuns: [],
            settings: settings,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(progress.currentWeekCount, 5)
        XCTAssertEqual(progress.weekStreak, 2)
    }

    func testBrandNewRhythmIsNeverBehindPace() throws {
        let progress = RhythmProgressEvaluator.progress(
            nights: [],
            wakeRuns: [],
            settings: AlarmSettings(),
            now: try rhythmDate(year: 2026, month: 7, day: 24, hour: 12),
            calendar: rhythmCalendar
        )

        XCTAssertFalse(progress.isBehindPace)
    }

    private var rhythmCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        return calendar
    }

    private func rhythmDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int = 0
    ) throws -> Date {
        try XCTUnwrap(
            rhythmCalendar.date(
                from: DateComponents(
                    year: year,
                    month: month,
                    day: day,
                    hour: hour,
                    minute: minute
                )
            )
        )
    }

    private func rhythmNight(
        wakeDay: Int,
        wakeMinuteOffset: Int
    ) throws -> SleepNight {
        let wakeTarget = try rhythmDate(
            year: 2026,
            month: 7,
            day: wakeDay,
            hour: 7,
            minute: 15
        )
        let wakeTime = wakeTarget.addingTimeInterval(
            TimeInterval(wakeMinuteOffset * 60)
        )
        let bedtime = wakeTime.addingTimeInterval(-8 * 60 * 60)

        return SleepNight(
            date: rhythmCalendar.startOfDay(for: wakeTime),
            bedtime: bedtime,
            wakeTime: wakeTime,
            quality: 80,
            disturbances: 0,
            factors: [],
            note: "",
            source: .phone
        )
    }

    private func completedWakeRun(
        scheduledFor: Date,
        completionDelay: TimeInterval
    ) throws -> WakeRun {
        let alarm = WakeAlarm(
            label: "Rhythm test",
            schedule: .oneTime(OneTimeAlarmSchedule(fireDate: scheduledFor)),
            sound: AlarmSoundSelection(soundID: AlarmSoundID("test")),
            wakeMission: .objectHunt(.allV1Targets)
        )
        var state = try AlarmDomainState(alarms: [alarm])
        let run = try state.scheduleWakeRun(
            for: alarm.id,
            scheduledFor: scheduledFor,
            createdAt: scheduledFor
        )
        try state.transitionWakeRun(
            withID: run.id,
            to: .ringing,
            at: scheduledFor
        )
        try state.transitionWakeRun(
            withID: run.id,
            to: .mission,
            at: scheduledFor
        )
        try state.completeWakeRun(
            withID: run.id,
            verificationOutcome: .verifiedOnline,
            at: scheduledFor.addingTimeInterval(completionDelay)
        )
        return try XCTUnwrap(state.wakeRun(withID: run.id))
    }
}

private actor MissionGuardSchedulerSpy: WakeAlarmScheduling {
    private var snapshots: [SystemWakeAlarmSnapshot] = []
    private var recordedGuardRequests: [WakeMissionGuardRequest] = []
    private var recordedSnoozeRequests: [WakeAlarmSnoozeRequest] = []
    private var cancelledIDs: [UUID] = []
    private var preservedIDs: Set<UUID> = []
    private var operationEvents: [String] = []
    private var guardScheduleFailuresRemaining = 0
    private var cancellationFailuresRemaining = 0

    func authorizationStatus() async -> WakeAlarmAuthorizationStatus {
        .authorized
    }

    func requestAuthorization() async throws -> WakeAlarmAuthorizationStatus {
        .authorized
    }

    func scheduledAlarms() async throws -> [SystemWakeAlarmSnapshot] {
        snapshots
    }

    func schedule(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot {
        let snapshot = SystemWakeAlarmSnapshot(
            id: request.id,
            schedule: request.schedule,
            state: .scheduled
        )
        snapshots.append(snapshot)
        return snapshot
    }

    func scheduleTest(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot {
        try await schedule(request)
    }

    func scheduleSnooze(
        _ request: WakeAlarmSnoozeRequest
    ) async throws -> SystemWakeAlarmSnapshot {
        recordedSnoozeRequests.append(request)
        operationEvents.append("snooze:\(request.id.uuidString)")
        let snapshot = SystemWakeAlarmSnapshot(
            id: request.id,
            schedule: .fixed(request.fireDate),
            state: .scheduled
        )
        snapshots.append(snapshot)
        return snapshot
    }

    func scheduleMissionGuard(
        _ request: WakeMissionGuardRequest
    ) async throws -> SystemWakeAlarmSnapshot {
        recordedGuardRequests.append(request)
        operationEvents.append("schedule:\(request.id.uuidString)")
        if guardScheduleFailuresRemaining > 0 {
            guardScheduleFailuresRemaining -= 1
            throw WakeAlarmServiceError.systemFailure(
                operation: .schedule,
                reason: "Injected mission guard scheduling failure"
            )
        }
        let snapshot = SystemWakeAlarmSnapshot(
            id: request.id,
            schedule: .fixed(request.fireDate),
            state: .scheduled
        )
        snapshots.append(snapshot)
        return snapshot
    }

    func update(_ request: WakeAlarmRequest) async throws -> SystemWakeAlarmSnapshot {
        snapshots.removeAll { $0.id == request.id }
        return try await schedule(request)
    }

    func stop(id: UUID) async throws {
        operationEvents.append("stop:\(id.uuidString)")
        snapshots.removeAll { $0.id == id }
    }

    func cancel(id: UUID) async throws {
        operationEvents.append("cancel:\(id.uuidString)")
        if cancellationFailuresRemaining > 0 {
            cancellationFailuresRemaining -= 1
            throw WakeAlarmServiceError.systemFailure(
                operation: .cancel,
                reason: "Injected mission guard cancellation failure"
            )
        }
        cancelledIDs.append(id)
        snapshots.removeAll { $0.id == id }
    }

    func resync(
        desired requests: [WakeAlarmRequest],
        preserving alarmIDs: Set<UUID>
    ) async throws -> WakeAlarmResyncReport {
        preservedIDs = alarmIDs
        return WakeAlarmResyncReport(
            retainedAlarmIDs: [],
            scheduledAlarmIDs: [],
            cancelledAlarmIDs: [],
            failures: []
        )
    }

    func guardRequests() -> [WakeMissionGuardRequest] {
        recordedGuardRequests
    }

    func snoozeRequests() -> [WakeAlarmSnoozeRequest] {
        recordedSnoozeRequests
    }

    func seedAlertingAlarm(id: UUID) {
        snapshots.removeAll { $0.id == id }
        snapshots.append(
            SystemWakeAlarmSnapshot(
                id: id,
                schedule: nil,
                state: .alerting
            )
        )
    }

    func cancelledAlarmIDs() -> [UUID] {
        cancelledIDs
    }

    func lastPreservedAlarmIDs() -> Set<UUID> {
        preservedIDs
    }

    func events() -> [String] {
        operationEvents
    }

    func failNextMissionGuardSchedule() {
        guardScheduleFailuresRemaining += 1
    }

    func failNextCancellation() {
        cancellationFailuresRemaining += 1
    }
}
