import XCTest
@testable import Koala

final class OnboardingSleepProfileTests: XCTestCase {
    func testLegacyProfileWithoutBlockersDecodesWithSafeDefaults() throws {
        let data = try XCTUnwrap(#"{"primaryGoal":"fixSchedule"}"#.data(using: .utf8))

        let profile = try JSONDecoder().decode(SleepProfile.self, from: data)

        XCTAssertEqual(profile.primaryGoal, .fixSchedule)
        XCTAssertTrue(profile.blockers.isEmpty)
        XCTAssertNil(profile.recommendedHabitTitle)
        XCTAssertNil(profile.attributionSource)
        XCTAssertNil(profile.attributionOtherDetail)
        XCTAssertNil(profile.morningPersonIdentity)
        XCTAssertNil(profile.ageRange)
        XCTAssertNil(profile.alarmFirstThought)
        XCTAssertNil(profile.wakeFeeling)
        XCTAssertNil(profile.wakeLatency)
    }

    func testOtherAttributionIsPersistedLocallyAndNormalized() throws {
        let profile = SleepProfile(
            attributionSource: .other,
            attributionOtherDetail: "  A podcast recommendation  "
        )

        let decoded = try JSONDecoder().decode(SleepProfile.self, from: JSONEncoder().encode(profile))

        XCTAssertEqual(decoded.attributionSource, .other)
        XCTAssertEqual(decoded.attributionOtherDetail, "A podcast recommendation")
    }

    func testSleepStyleAnswersChooseDeterministicFirstHabit() {
        let profile = SleepProfile(
            primaryGoal: .fallAsleepFaster,
            blockers: [.noise, .lateCaffeine, .phoneInBed, .noWindDownRoutine]
        )

        XCTAssertEqual(profile.primaryBlocker, .noWindDownRoutine)
        XCTAssertEqual(profile.recommendedHabitTitle, "Screen-free wind-down")
    }

    func testPersonalWakeProfileRoundTrips() throws {
        let profile = SleepProfile(
            morningPersonIdentity: .notYet,
            ageRange: .age25To34,
            alarmFirstThought: .fiveMoreMinutes,
            wakeFeeling: .groggy,
            wakeLatency: .tenToFifteenMinutes
        )

        let decoded = try JSONDecoder().decode(
            SleepProfile.self,
            from: JSONEncoder().encode(profile)
        )

        XCTAssertEqual(decoded, profile)
    }

    @MainActor
    func testCompletingOnboardingPersistsAnswersAndSeedsFirstHabit() throws {
        let suiteName = "OnboardingSleepProfileTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let profile = SleepProfile(
            primaryGoal: .fixSchedule,
            blockers: [.noise, .inconsistentBedtime]
        )
        let store = KoalaStore(defaults: defaults)

        store.completeOnboarding(
            koalaName: "Kobi",
            bedtime: Date(),
            wakeTime: Date().addingTimeInterval(8 * 60 * 60),
            selectedSoundID: KoalaSeedData.freeSoundscapeID,
            sleepProfile: profile,
            microphonePermissionGranted: false,
            notificationPermissionGranted: false
        )

        XCTAssertEqual(store.habits.first?.title, "Same wake time")

        let reloadedStore = KoalaStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.sleepProfile, profile)
        XCTAssertEqual(reloadedStore.habits.first?.title, "Same wake time")
    }
}
