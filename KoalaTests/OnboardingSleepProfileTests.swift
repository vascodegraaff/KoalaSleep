import XCTest
@testable import Koala

final class OnboardingSleepProfileTests: XCTestCase {
    func testAlarmPermissionGateRequiresAuthorizedStatus() {
        XCTAssertFalse(
            OnboardingAlarmPermissionGate.allowsQuestPreview(status: .notDetermined)
        )
        XCTAssertFalse(
            OnboardingAlarmPermissionGate.allowsQuestPreview(status: .denied)
        )
        XCTAssertTrue(
            OnboardingAlarmPermissionGate.allowsQuestPreview(status: .authorized)
        )
    }

    func testAlarmPermissionGateAllowsOnlyExplicitUITestOverride() {
        XCTAssertTrue(
            OnboardingAlarmPermissionGate.allowsQuestPreview(
                status: .notDetermined,
                isUITestAuthorizationGranted: true
            )
        )
    }

    @MainActor
    func testNewUsersStartWithFiveLivesAndKeepThemAfterRelaunch() throws {
        let suiteName = "NewUserLivesTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = KoalaStore(defaults: defaults)

        XCTAssertEqual(store.lives, KoalaStore.maximumLives)
        XCTAssertEqual(store.lives, 5)

        let reloadedStore = KoalaStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.lives, KoalaStore.maximumLives)
    }

    @MainActor
    func testExistingUsersWithoutLivesAreMigratedToFiveLives() throws {
        let suiteName = "ExistingUserLivesMigrationTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let storageKey = "koala.persisted-state.v1"

        _ = KoalaStore(defaults: defaults)
        let currentData = try XCTUnwrap(defaults.data(forKey: storageKey))
        var legacyState = try XCTUnwrap(
            JSONSerialization.jsonObject(with: currentData) as? [String: Any]
        )
        legacyState.removeValue(forKey: "lives")
        defaults.set(
            try JSONSerialization.data(withJSONObject: legacyState),
            forKey: storageKey
        )

        let migratedStore = KoalaStore(defaults: defaults)

        XCTAssertEqual(migratedStore.lives, KoalaStore.maximumLives)
        let migratedData = try XCTUnwrap(defaults.data(forKey: storageKey))
        let migratedState = try XCTUnwrap(
            JSONSerialization.jsonObject(with: migratedData) as? [String: Any]
        )
        XCTAssertEqual(migratedState["lives"] as? Int, KoalaStore.maximumLives)
    }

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
        XCTAssertNil(profile.gender)
        XCTAssertNil(profile.alarmFirstThought)
        XCTAssertNil(profile.wakeFeeling)
        XCTAssertNil(profile.wakeLatency)
        XCTAssertNil(profile.usualWakeTimeMinutesSinceMidnight)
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
            gender: .other,
            alarmFirstThought: .fiveMoreMinutes,
            wakeFeeling: .groggy,
            wakeLatency: .tenToFifteenMinutes,
            usualWakeTimeMinutesSinceMidnight: (8 * 60) + 15
        )

        let decoded = try JSONDecoder().decode(
            SleepProfile.self,
            from: JSONEncoder().encode(profile)
        )

        XCTAssertEqual(decoded, profile)
    }

    func testLegacyGenderValuesDecodeAsOther() throws {
        let profile = try JSONDecoder().decode(
            SleepProfile.self,
            from: #"{"gender":"non_binary"}"#.data(using: .utf8)!
        )

        XCTAssertEqual(profile.gender, .other)
    }

    func testWakeTimeGainUsesEarlierTargetAndSelectedWeeklySchedule() {
        let gain = WakeTimeGain(
            usualWakeTimeMinutes: 8 * 60,
            targetWakeTimeMinutes: (7 * 60) + 30
        )

        XCTAssertEqual(gain.dailyMinutes, 30)
        XCTAssertEqual(gain.weeklyMinutes(activeDays: 5), 2 * 60 + 30)
    }

    func testWakeTimeGainDoesNotClaimTimeWhenTargetIsLater() {
        let gain = WakeTimeGain(
            usualWakeTimeMinutes: 7 * 60,
            targetWakeTimeMinutes: 8 * 60
        )

        XCTAssertEqual(gain.dailyMinutes, 0)
        XCTAssertEqual(gain.weeklyMinutes(activeDays: 7), 0)
    }

    func testWakeTimeGainHandlesAnEarlierTargetAcrossMidnight() {
        let gain = WakeTimeGain(
            usualWakeTimeMinutes: 15,
            targetWakeTimeMinutes: (23 * 60) + 45
        )

        XCTAssertEqual(gain.dailyMinutes, 30)
    }

    func testWakeTimeGainClampsWeeklyScheduleToSevenDays() {
        let gain = WakeTimeGain(
            usualWakeTimeMinutes: 8 * 60,
            targetWakeTimeMinutes: 7 * 60
        )

        XCTAssertEqual(gain.weeklyMinutes(activeDays: -1), 0)
        XCTAssertEqual(gain.weeklyMinutes(activeDays: 9), 7 * 60)
    }

    func testSleepScheduleWindowDragPreservesDurationAcrossMidnight() {
        let shifted = SleepScheduleDialMath.shiftedWindow(
            bedtime: (23 * 60) + 15,
            wakeTime: (7 * 60) + 15,
            by: 2 * 60
        )

        XCTAssertEqual(shifted.bedtime, (1 * 60) + 15)
        XCTAssertEqual(shifted.wakeTime, (9 * 60) + 15)
    }

    func testSleepScheduleWindowDragUsesShortestDeltaAcrossMidnight() {
        XCTAssertEqual(
            SleepScheduleDialMath.shortestDelta(
                from: (23 * 60) + 45,
                to: 15
            ),
            30
        )
        XCTAssertEqual(
            SleepScheduleDialMath.shortestDelta(
                from: 15,
                to: (23 * 60) + 45
            ),
            -30
        )
    }

    func testUsualWakeTimeIsClampedWhenDecodingUnexpectedLegacyData() throws {
        let data = try XCTUnwrap(
            #"{"usualWakeTimeMinutesSinceMidnight":1800}"#.data(using: .utf8)
        )

        let profile = try JSONDecoder().decode(SleepProfile.self, from: data)

        XCTAssertEqual(profile.usualWakeTimeMinutesSinceMidnight, (24 * 60) - 1)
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

    @MainActor
    func testReturningAccountCompletionOnlyRemovesTheOnboardingGate() throws {
        let suiteName = "OnboardingReturningAccountTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = KoalaStore(defaults: defaults)
        let originalAlarmSettings = store.alarmSettings
        let originalHabits = store.habits
        let originalProfile = store.sleepProfile
        let originalSoundID = store.selectedSoundID

        store.completeOnboardingForReturningAccount()

        XCTAssertTrue(store.onboardingComplete)
        XCTAssertEqual(store.alarmSettings, originalAlarmSettings)
        XCTAssertEqual(store.habits, originalHabits)
        XCTAssertEqual(store.sleepProfile, originalProfile)
        XCTAssertEqual(store.selectedSoundID, originalSoundID)

        let reloadedStore = KoalaStore(defaults: defaults)
        XCTAssertTrue(reloadedStore.onboardingComplete)
        XCTAssertEqual(reloadedStore.alarmSettings, originalAlarmSettings)
        XCTAssertEqual(reloadedStore.habits, originalHabits)
        XCTAssertEqual(reloadedStore.sleepProfile, originalProfile)
        XCTAssertEqual(reloadedStore.selectedSoundID, originalSoundID)
    }
}

final class HomeMascotHealthStateResolverTests: XCTestCase {
    func testLifeCountsUseExpectedRiveStates() {
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 5), .victory)
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 4), .proud)
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 3), .idle)
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 2), .sleepy)
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 1), .tired)
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 0), .tired)
    }

    func testOutOfRangeLifeCountsClampToEndpointStates() {
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: 99), .victory)
        XCTAssertEqual(HomeMascotHealthStateResolver.state(forLives: -1), .tired)
    }
}

final class AccountSessionControllerTests: XCTestCase {
    override func tearDown() {
        AccountURLProtocolStub.handler = nil
        super.tearDown()
    }

    @MainActor
    func testExistingAccountAuthenticationSendsExistingOnlyAndAppliesSession() async throws {
        let userID = UUID()
        let recorder = AccountRequestRecorder(
            statusCode: 200,
            responseBody: Self.authResponse(userID: userID)
        )
        AccountURLProtocolStub.handler = recorder.handle
        let controller = makeAccountController()

        let didAuthenticate = await controller.exchangeProviderToken(
            provider: .apple,
            identityToken: String(repeating: "a", count: 64),
            displayName: nil,
            mode: .existingAccount
        )

        XCTAssertTrue(didAuthenticate)
        XCTAssertEqual(controller.user?.id, userID)
        XCTAssertNil(controller.errorMessage)
        XCTAssertEqual(try recorder.accountMode(), "existing_only")
    }

    @MainActor
    func testMissingExistingAccountReturnsSmallErrorAndDoesNotCreateLocalSession() async throws {
        let recorder = AccountRequestRecorder(
            statusCode: 404,
            responseBody: try JSONSerialization.data(withJSONObject: [
                "error": "No Koala account was found. Complete onboarding to create one.",
                "code": "account_not_found"
            ])
        )
        AccountURLProtocolStub.handler = recorder.handle
        let controller = makeAccountController()

        let didAuthenticate = await controller.exchangeProviderToken(
            provider: .apple,
            identityToken: String(repeating: "a", count: 64),
            displayName: nil,
            mode: .existingAccount
        )

        XCTAssertFalse(didAuthenticate)
        XCTAssertNil(controller.user)
        XCTAssertEqual(
            controller.errorMessage,
            "No Koala account found. Complete onboarding to create one."
        )
        XCTAssertEqual(try recorder.accountMode(), "existing_only")
    }

    @MainActor
    func testPostOnboardingAuthenticationAllowsAccountCreation() async throws {
        let recorder = AccountRequestRecorder(
            statusCode: 201,
            responseBody: Self.authResponse(userID: UUID())
        )
        AccountURLProtocolStub.handler = recorder.handle
        let controller = makeAccountController()

        let didAuthenticate = await controller.exchangeProviderToken(
            provider: .google,
            identityToken: String(repeating: "g", count: 64),
            displayName: "Ada",
            mode: .createIfNeeded
        )

        XCTAssertTrue(didAuthenticate)
        XCTAssertEqual(try recorder.accountMode(), "create_if_needed")
    }

    @MainActor
    private func makeAccountController() -> AccountSessionController {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AccountURLProtocolStub.self]
        return AccountSessionController(
            configuration: AccountAPIConfiguration(
                baseURL: URL(string: "https://accounts.example.test")!
            ),
            session: URLSession(configuration: configuration),
            tokenStore: TestRefreshTokenStore(),
            installationID: UUID(uuidString: "52caa773-9c0c-4d92-89ed-b60d793dc15c")!
        )
    }

    private static func authResponse(userID: UUID) -> Data {
        try! JSONSerialization.data(withJSONObject: [
            "user": [
                "id": userID.uuidString.lowercased(),
                "email": "ada@example.test",
                "display_name": "Ada Koala",
                "created_at": "2026-07-26T00:00:00Z"
            ],
            "tokens": [
                "access_token": "access-token",
                "refresh_token": "refresh-token-with-more-than-thirty-two-characters",
                "expires_in": 900
            ]
        ])
    }
}

private final class AccountRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let statusCode: Int
    private let responseBody: Data
    private var requestBody: Data?

    init(statusCode: Int, responseBody: Data) {
        self.statusCode = statusCode
        self.responseBody = responseBody
    }

    func handle(_ request: URLRequest) throws -> (HTTPURLResponse, Data) {
        let body = try Self.bodyData(from: request)
        lock.lock()
        requestBody = body
        lock.unlock()
        let response = try XCTUnwrap(
            HTTPURLResponse(
                url: request.url!,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )
        )
        return (response, responseBody)
    }

    func accountMode() throws -> String {
        lock.lock()
        defer { lock.unlock() }
        let data = try XCTUnwrap(requestBody)
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        return try XCTUnwrap(body["account_mode"] as? String)
    }

    private static func bodyData(from request: URLRequest) throws -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            throw URLError(.cannotDecodeContentData)
        }

        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count < 0 {
                throw stream.streamError ?? URLError(.cannotDecodeContentData)
            }
            if count == 0 {
                return data
            }
            data.append(buffer, count: count)
        }
    }
}

private final class AccountURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static var handler:
        ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.badServerResponse)
            )
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(
                self,
                didReceive: response,
                cacheStoragePolicy: .notAllowed
            )
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class TestRefreshTokenStore: RefreshTokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    func load() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    func save(_ token: String) {
        lock.lock()
        self.token = token
        lock.unlock()
    }

    func delete() {
        lock.lock()
        token = nil
        lock.unlock()
    }
}
