import XCTest

/// Screenshot harness for the `figma-app-flow` skill.
///
/// Each test method launches the app in a deterministic scenario (driven by the
/// `-KOALA_*` launch arguments wired in `AppConfiguration` / `KoalaStore.makeForLaunch`)
/// and saves one `XCTAttachment` screenshot per UI state, named after its manifest
/// `nodeKey` (with `/` rewritten to `__`). `scripts/capture.sh` then extracts those
/// attachments into `design/figma-export/screens/<nodeKey>.png`.
///
/// Every expected state is asserted before it is captured. This makes a changed label
/// or navigation path fail the export instead of silently leaving a stale frame on the
/// flow board. When you add a screen to the app, add a `snap(...)` step here and a
/// matching entry to `flow-manifest.json`.
@MainActor
final class KoalaFlowSnapshotTests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - Diagnostics

    func testMainTabOrderAndDestinations() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"])

        let titles = ["Stats", "Alarm", "Home", "Leaderboard", "Profile"]
        let tabs = titles.map { app.buttons["tab.\($0)"] }
        for tab in tabs {
            XCTAssertTrue(tab.waitForExistence(timeout: 12))
        }
        XCTAssertEqual(tabs.map(\.frame.minX), tabs.map(\.frame.minX).sorted())

        tabs[1].tap()
        XCTAssertTrue(app.navigationBars["Wake-up alarms"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Done"].exists)

        tabs[3].tap()
        XCTAssertTrue(
            app.staticTexts["WEEKLY LEAGUES"].waitForExistence(timeout: 8)
                || app.staticTexts["YOUR WEEKLY LEAGUE"].waitForExistence(timeout: 2)
        )
        XCTAssertFalse(app.buttons["Back to Profile"].exists)
    }

    func testHomeCardsFoldIntoOneReplacingSummary() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"])

        XCTAssertTrue(waitForTab("Home", 12))
        let tonight = anyMatch("Tonight")
        let lastNight = anyMatch("Last night")
        XCTAssertTrue(tonight.waitForExistence(timeout: 5))
        XCTAssertTrue(lastNight.waitForExistence(timeout: 5))

        let initialTonightY = tonight.frame.minY
        let initialLastNightY = lastNight.frame.minY
        XCTAssertGreaterThan(initialLastNightY, initialTonightY)

        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.84))
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.26))
        bottom.press(
            forDuration: 0.12,
            thenDragTo: top,
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        settle(0.5)

        XCTAssertLessThan(tonight.frame.minY, initialTonightY)
        XCTAssertLessThan(lastNight.frame.minY, initialLastNightY)
        XCTAssertGreaterThanOrEqual(lastNight.frame.minY, tonight.frame.minY)
        snap("screen/home-card-folding")

        let foldingLastNightY = lastNight.frame.minY
        bottom.press(
            forDuration: 0.12,
            thenDragTo: top,
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        settle(0.5)

        XCTAssertLessThan(lastNight.frame.minY, foldingLastNightY)
        XCTAssertTrue(
            !tonight.isHittable || tonight.frame.maxY <= lastNight.frame.minY,
            "The next compact summary should replace the previous pinned header."
        )
        snap("screen/home-card-replacement")
    }

    /// Not part of the capture set — prints the accessibility trees of the screens whose
    /// controls were hard to address, so labels can be wired exactly. Run with:
    ///   -only-testing:KoalaUITests/KoalaFlowSnapshotTests/testDumpTrees
    func testDumpTrees() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"])
        _ = waitForTab("Home", 12)
        settle()

        _ = tapTab("Stats"); settle(1.0)
        print("===TREE:STATS===\n\(app.debugDescription)\n===END===")

        _ = tapTab("Alarm"); settle(1.0)
        print("===TREE:ALARM===\n\(app.debugDescription)\n===END===")

        _ = tapTab("Leaderboard"); settle(1.0)
        print("===TREE:LEADERBOARD===\n\(app.debugDescription)\n===END===")

        _ = tapTab("Profile"); settle(1.0)
        print("===TREE:PROFILE===\n\(app.debugDescription)\n===END===")

        _ = tapTab("Home"); settle(0.6)
        if tap("Start sleep") {
            _ = tap("OK")
            _ = anyIdentifier("sleep-mode.current-time").waitForExistence(timeout: 6)
            settle(1.0)
        }
        print("===TREE:SLEEPMODE===\n\(app.debugDescription)\n===END===")
    }

    /// Exercises the shipping sleep journey using only UI-test time compression:
    /// configuration -> active tracking -> saved night -> Good Morning -> achievement
    /// -> Challenges -> Home. Audio audibility remains a physical-device check, but the
    /// preview control state and persisted selection are verified here.
    func testCompleteSleepToMorningJourney() {
        addPermissionMonitor()
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SLEEP_JOURNEY",
        ])

        let startSleep = app.buttons["sleep-journey.start-open"]
        XCTAssertTrue(startSleep.waitForExistence(timeout: 12))
        XCTAssertEqual(startSleep.label, "Start sleep")
        startSleep.tap()

        XCTAssertTrue(app.alerts["Remember"].waitForExistence(timeout: 5))
        app.alerts["Remember"].buttons["OK"].tap()

        XCTAssertTrue(anyIdentifier("sleep-mode.current-time").waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Sleep session"].exists)
        XCTAssertFalse(app.staticTexts["Sleep tracking"].exists)
        let sleepSound = anyIdentifier("sleep-mode.sleep-aid")
        XCTAssertTrue(sleepSound.exists)
        XCTAssertTrue(sleepSound.valueString.contains("No sound"))
        XCTAssertTrue(sleepSound.valueString.contains("Off"))
        XCTAssertTrue(anyIdentifier("sleep-mode.sleeping-character").exists)
        XCTAssertTrue(anyIdentifier("sleep-mode.db-level").exists)
        XCTAssertFalse(anyIdentifier("sleep-mode.wake-time").exists)
        XCTAssertFalse(anyIdentifier("sleep-mode.wake-chime").exists)

        let endSession = anyIdentifier("sleep-mode.end-session")
        XCTAssertTrue(endSession.waitForExistence(timeout: 5))
        endSession.tap()
        if !anyIdentifier("good-morning.summary").waitForExistence(timeout: 2) {
            // Some simulator runtimes do not expose SwiftUI's default accessibility
            // action through XCUIElement.tap(); exercise the shipping drag gesture.
            let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            bottom.press(
                forDuration: 0.25,
                thenDragTo: top,
                withVelocity: .slow,
                thenHoldForDuration: 0
            )
        }

        XCTAssertTrue(anyIdentifier("good-morning.summary").waitForExistence(timeout: 8))
        XCTAssertEqual(anyIdentifier("good-morning.score").valueString, "1 out of 100")
        XCTAssertEqual(anyIdentifier("good-morning.duration").label, "8 hr")
        XCTAssertTrue(anyMatch("10 experience points earned").exists)

        let refreshed = app.buttons["good-morning.feeling.refreshed"]
        XCTAssertTrue(refreshed.waitForExistence(timeout: 5))
        refreshed.tap()
        XCTAssertEqual(refreshed.valueString, "Selected")

        let summaryCTA = app.buttons["good-morning.primary-action"]
        XCTAssertTrue(summaryCTA.waitForExistence(timeout: 5))
        XCTAssertEqual(summaryCTA.label, "See sleep insights")
        summaryCTA.tap()

        XCTAssertTrue(app.staticTexts["Challenge complete"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["First night"].exists)

        let challenges = app.buttons["achievement.open-challenges"]
        XCTAssertTrue(challenges.waitForExistence(timeout: 5))
        challenges.tap()

        XCTAssertTrue(anyIdentifier("challenges.board").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["1 of 9 unlocked"].exists)
        XCTAssertFalse(
            app.staticTexts["Challenge complete"].waitForExistence(timeout: 2),
            "The completed-night achievement must be presented exactly once."
        )

        XCTAssertTrue(tap("Back"))
        XCTAssertTrue(tapTab("Home"))
        XCTAssertTrue(startSleep.waitForExistence(timeout: 8))
        XCTAssertEqual(startSleep.label, "Start sleep")
        XCTAssertTrue(anyMatch("Sleep score 1").waitForExistence(timeout: 5))
    }

    // MARK: - Scenarios

    /// Cold-launch splash (no skip flags so the splash is visible).
    func testCaptureSplash() {
        launch(["-KOALA_HOLD_SPLASH"])
        // The harness-only flag freezes this transient state for a deterministic capture.
        _ = waitFor("Koala Sleep", 3)
        snap("screen/splash")
    }

    func testExistingAccountButtonPresentsProviderSheet() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_FORCE_ONBOARDING"])

        guard waitFor("Transform into a morning person in 21 days", 10) else {
            XCTFail("Onboarding did not appear")
            return
        }

        XCTAssertTrue(tap("Sign in to an existing account"))
        XCTAssertTrue(waitFor("Welcome back", 5))
        XCTAssertTrue(app.buttons["account.signin.apple"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["account.signin.google"].waitForExistence(timeout: 3))
        settle()
        snap("sheet/onboarding-existing-account")

        app.terminate()
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_FORCE_ONBOARDING",
            "-KOALA_ACCOUNT_AUTH_RESULT", "not-found",
        ])
        XCTAssertTrue(waitFor("Transform into a morning person in 21 days", 10))
        XCTAssertTrue(tap("Sign in to an existing account"))
        XCTAssertTrue(app.buttons["account.signin.apple"].waitForExistence(timeout: 5))
        app.buttons["account.signin.apple"].tap()
        XCTAssertTrue(waitFor("No Koala account found", 5))
        settle()
        snap("sheet/onboarding-account-not-found")
    }

    func testCaptureOnboardingAlarmRehearsal() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_FORCE_ONBOARDING",
            "-KOALA_ONBOARDING_REHEARSAL_SNAPSHOT",
        ])

        XCTAssertTrue(
            anyIdentifier("onboarding.alarm-rehearsal.gateway").waitForExistence(timeout: 12)
        )
        settle()
        snap("cover/onboarding-alarm-rehearsal")

        XCTAssertTrue(tap("Start Quest"))
        XCTAssertTrue(
            anyIdentifier("onboarding.alarm-rehearsal.active-alarm")
                .waitForExistence(timeout: 10)
        )
        settle()
        snap("cover/onboarding-alarm-rehearsal-quest")
    }

    /// The complete chaptered onboarding route. This intentionally captures every
    /// routable screen with deterministic selections, including UI-test checkout.
    func testCaptureOnboarding() {
        addPermissionMonitor()
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_FORCE_ONBOARDING"])

        func capture(_ name: String) {
            settle(0.45)
            snap("screen/onboarding-\(name)")
        }

        func advance(_ title: String? = nil) {
            let didAdvance = title.map { tap($0) } ?? tapOnboardingPrimary()
            XCTAssertTrue(didAdvance, "Unable to advance onboarding with \(title ?? "primary action")")
            settle(0.25)
        }

        guard waitFor("Transform into a morning person in 21 days", 10) else {
            XCTFail("Onboarding did not appear"); return
        }
        capture("promise"); advance("Get Started")
        capture("pain_hook"); advance()
        capture("morning_loop"); advance()
        capture("desired_morning"); advance()
        capture("reframe"); advance()
        capture("loop_transformation"); advance()
        capture("sleep_pattern"); advance()
        capture("roadmap"); advance()
        capture("meet"); advance()
        capture("name_koala"); advance()
        capture("morning_person"); XCTAssertTrue(tap("Not yet")); advance()
        capture("age_range"); XCTAssertTrue(tap("25–34")); advance()
        capture("morning_reality"); XCTAssertTrue(tap("I keep hitting snooze")); advance()
        capture("first_alarm_thought"); XCTAssertTrue(tap("Just five more minutes")); advance()
        capture("wake_feeling"); XCTAssertTrue(tap("Groggy")); advance()
        capture("wake_latency"); XCTAssertTrue(tap("10–15 minutes")); advance()
        capture("emotional_cost"); XCTAssertTrue(tap("My energy")); advance()
        capture("goal"); XCTAssertTrue(tap("Wake up easier")); advance()
        capture("blockers"); XCTAssertTrue(tap("I use my phone in bed")); advance()
        capture("schedule"); advance()
        capture("alarm_sound"); XCTAssertTrue(tap("Low pulse")); advance()
        capture("attribution"); XCTAssertTrue(tap("App Store")); advance()
        capture("quest_intro"); advance()
        capture("camera_trust"); advance()
        capture("quest_choice"); XCTAssertTrue(tap("Object Hunt")); advance()
        capture("quest_preview"); advance(); advance()
        capture("first_achievement"); advance("See league progress")
        capture("xp_levels"); advance("Continue to sleep tracking")
        capture("sleep_tracking"); advance()
        capture("habit_momentum"); advance("See my 21-day path")
        capture("milestones"); advance("Make my promise")
        capture("commitment_lock")
        XCTAssertTrue(drawSignature())
        advance()
        capture("permissions"); advance()
        XCTAssertTrue(waitFor("Calculating your 21-day sleep reset", 8))
        capture("building_plan")
        XCTAssertTrue(waitFor("Your 21-day sleep reset is ready", 8))
        capture("plan_reveal"); advance()
        capture("ready"); advance()
        capture("premium_bridge"); advance("Keep my plan")
        capture("purchase_success"); advance("Create my account")
        capture("account_provider"); advance("Continue with Apple")
        capture("profile_identity")
        let firstName = app.textFields["First name"]
        XCTAssertTrue(firstName.waitForExistence(timeout: 5))
        firstName.tap()
        firstName.typeText("Vasco")
        advance("Continue")
        capture("notification_education"); advance("Not now")
        capture("home_handoff"); advance("Go to Home")
        XCTAssertTrue(waitForTab("Home", 12), "Onboarding did not hand off to Home")
    }

    /// The live StoreKit paywall is captured separately because the deterministic
    /// onboarding harness skips the real purchase and advances to its success state.
    func testCaptureOnboardingPaywall() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_ONBOARDING_PAYWALL_SNAPSHOT",
        ])

        XCTAssertTrue(
            anyIdentifier("paywall.trial-timeline").waitForExistence(timeout: 12),
            "Onboarding paywall did not reveal the eligible trial timeline"
        )
        settle()
        snap("screen/onboarding-paywall_timeline")

        let continueButton = app.buttons["paywall.timeline.continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 5))
        continueButton.tap()
        XCTAssertTrue(app.staticTexts["Annual"].waitForExistence(timeout: 5))
        settle()
        snap("screen/onboarding-paywall")
    }

    func testCaptureMainPaywall() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_PAYWALL_SNAPSHOT",
        ])

        XCTAssertTrue(
            anyIdentifier("paywall.trial-timeline").waitForExistence(timeout: 12)
        )
        settle()
        snap("screen/paywall-timeline")

        XCTAssertTrue(tap("See plans & pricing"))
        XCTAssertTrue(waitFor("Annual", 6))
        settle()
        snap("screen/paywall-plans")
    }

    func testCaptureTransientSurfaces() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
            "-KOALA_MORNING_CHECK_IN_SNAPSHOT",
        ])
        XCTAssertTrue(waitFor("How awake do you feel?", 12))
        settle()
        snap("sheet/morning-check-in")
        XCTAssertTrue(tap("Energy 4 out of 5"))
        settle(0.35)
        snap("sheet/morning-check-in-selected")

        app.terminate()
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
            "-KOALA_MICROPHONE_HELP_SNAPSHOT",
        ])
        XCTAssertTrue(waitFor("Microphone is off", 12))
        settle()
        snap("cover/microphone-permission-help")

        app.terminate()
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
            "-KOALA_ANALYTICS_PROMPT_SNAPSHOT",
        ])
        XCTAssertTrue(app.alerts["Share app analytics?"].waitForExistence(timeout: 12))
        settle()
        snap("alert/analytics-consent")
    }

    func testCaptureHomeAndStatsSurfaces() {
        let args = ["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"]

        launch(args + ["-KOALA_HOME_PHASE", "night"])
        XCTAssertTrue(waitForTab("Home", 12))
        settle()
        snap("screen/dashboard-populated")

        app.terminate()
        launch(args + ["-KOALA_HOME_PHASE", "day"])
        XCTAssertTrue(waitForTab("Home", 12))
        settle()
        snap("screen/dashboard-day")
        captureHomeProgressionSheets()
        captureStats()
    }

    func testCaptureSleepModeSurfaces() {
        let args = [
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
            "-KOALA_HOME_PHASE", "night",
        ]

        launch(args + ["-KOALA_PLACEMENT_REMINDER_SNAPSHOT"])
        XCTAssertTrue(app.alerts["Remember"].waitForExistence(timeout: 12))
        settle()
        snap("alert/remember")

        app.terminate()
        launch(args + ["-KOALA_ACTIVE_SLEEP_SNAPSHOT"])
        XCTAssertTrue(anyIdentifier("sleep-mode.sleep-aid").waitForExistence(timeout: 12))
        settle()
        snap("cover/sleep-mode-active")
        anyIdentifier("sleep-mode.sleep-aid")
            .coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
            .tap()
        XCTAssertTrue(waitFor("Sleep sound", 6))
        settle()
        snap("sheet/sleep-mode-sound-picker")

        app.terminate()
        launch(args + ["-KOALA_MORNING_SUMMARY_SNAPSHOT"])
        XCTAssertTrue(anyIdentifier("good-morning.summary").waitForExistence(timeout: 12))
        settle()
        snap("cover/sleep-mode-morning")
    }

    func testCaptureAlarmSurfaces() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
        ])
        XCTAssertTrue(waitForTab("Home", 12))
        captureAlarm(expectPopulated: true)
    }

    func testCaptureLeagueSurfaces() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
        ])
        XCTAssertTrue(waitForTab("Home", 12))
        XCTAssertTrue(tapTab("Leaderboard"))
        XCTAssertTrue(
            waitFor("Weekly league", 8) || waitFor("Sleep rhythm standings", 2),
            "Leaderboard tab did not load"
        )
        captureLeague()
    }

    func testCaptureProfileSurfaces() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
        ])
        XCTAssertTrue(waitForTab("Home", 12))
        captureProfile()
    }

    func testCaptureHomeNightSurface() {
        launchSeededMain(extraArgs: ["-KOALA_HOME_PHASE", "night"])
        snap("screen/dashboard-populated")
    }

    func testCaptureHomeDayProgressionSurfaces() {
        launchSeededMain(extraArgs: ["-KOALA_HOME_PHASE", "day"])
        snap("screen/dashboard-day")
        captureHomeProgressionSheets()
    }

    func testCaptureStatsSurfaces() {
        launchSeededMain()
        captureStats()
    }

    func testCapturePlacementAlertSurface() {
        launchSeededMain(extraArgs: ["-KOALA_PLACEMENT_REMINDER_SNAPSHOT"])
        XCTAssertTrue(app.alerts["Remember"].waitForExistence(timeout: 10))
        settle()
        snap("alert/remember")
    }

    func testCaptureActiveSleepSurfaces() {
        launchSeededMain(extraArgs: ["-KOALA_ACTIVE_SLEEP_SNAPSHOT"])
        XCTAssertTrue(anyIdentifier("sleep-mode.sleep-aid").waitForExistence(timeout: 12))
        settle()
        snap("cover/sleep-mode-active")
        anyIdentifier("sleep-mode.sleep-aid")
            .coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
            .tap()
        XCTAssertTrue(waitFor("Sleep sound", 6))
        settle()
        snap("sheet/sleep-mode-sound-picker")
    }

    func testCaptureMorningSummarySurface() {
        launchSeededMain(extraArgs: ["-KOALA_MORNING_SUMMARY_SNAPSHOT"])
        XCTAssertTrue(anyIdentifier("good-morning.summary").waitForExistence(timeout: 12))
        settle()
        snap("cover/sleep-mode-morning")
    }

    func testCaptureAlarmListSurfaces() {
        launchSeededMain(openingTab: "Alarm")
        XCTAssertTrue(waitFor("Morning reset", 6))
        snap("screen/alarm-populated")
        XCTAssertTrue(tap("Alarm options"))
        XCTAssertTrue(waitFor("Delete", 5))
        settle(0.35)
        snap("popup/alarm-options")
        XCTAssertTrue(tap("Delete"))
        XCTAssertTrue(app.alerts["Delete alarm?"].waitForExistence(timeout: 5))
        settle()
        snap("alert/alarm-delete")
    }

    func testCaptureNewAlarmSheetSurface() {
        launchSeededMain(openingTab: "Alarm")
        XCTAssertTrue(tap("Add alarm"))
        XCTAssertTrue(waitFor("New alarm", 6))
        settle()
        snap("sheet/alarm-editor-new")
    }

    func testCaptureAlarmEditorSurfaces() {
        launchSeededMain(openingTab: "Alarm")
        XCTAssertTrue(tap("Morning reset"))
        XCTAssertTrue(waitFor("Edit alarm", 6))
        settle()
        snap("screen/alarm-editor")

        XCTAssertTrue(tap("Sound"))
        XCTAssertTrue(waitFor("Alarm sound", 6))
        settle()
        snap("screen/alarm-sound-picker")
        XCTAssertTrue(back(from: "Alarm sound"))
        XCTAssertTrue(waitFor("Edit alarm", 5))

        XCTAssertTrue(tap("Quest"))
        XCTAssertTrue(waitFor("Wake-up quest", 6))
        settle()
        snap("screen/alarm-quest-picker")
        let objectTargets = app.buttons
            .matching(NSPredicate(format: "label == %@", "Objects"))
            .firstMatch
        XCTAssertTrue(objectTargets.waitForExistence(timeout: 5))
        objectTargets.tap()
        XCTAssertTrue(waitFor("Choose objects", 6))
        settle()
        snap("sheet/alarm-object-targets")
    }

    func testCaptureLeagueJoinSurface() {
        launchSeededMain(
            extraArgs: ["-KOALA_LEAGUE_JOIN_SNAPSHOT"],
            openingTab: "Leaderboard"
        )
        XCTAssertTrue(waitFor("Join this week’s league", 10))
        settle()
        snap("screen/league-join")
    }

    func testCaptureLeagueActiveSurface() {
        launchSeededMain(
            extraArgs: ["-KOALA_LEAGUE_ACTIVE_SNAPSHOT"],
            openingTab: "Leaderboard"
        )
        XCTAssertTrue(waitFor("Sleep rhythm standings", 10))
        settle()
        snap("screen/league-active")
    }

    func testCaptureLeagueMemberSurfaces() {
        launchSeededMain(
            extraArgs: ["-KOALA_LEAGUE_ACTIVE_SNAPSHOT"],
            openingTab: "Leaderboard"
        )
        XCTAssertTrue(waitFor("Sleep rhythm standings", 10))
        captureLeagueSheets()
    }

    func testCaptureProfileOverviewAndSettingsSurfaces() {
        launchSeededMain(openingTab: "Profile")
        XCTAssertTrue(waitFor("Profile", 8))
        settle()
        snap("screen/account-populated")
        XCTAssertTrue(
            scrollUpUntilHittable(best("Wake-up alarms"), maxSwipes: 6),
            "Profile settings remained below the fold"
        )
        settle()
        snap("screen/account-settings")
    }

    func testCaptureProfileAccountSheetSurface() {
        launchSeededMain(openingTab: "Profile")
        XCTAssertTrue(tap("Sign In"))
        XCTAssertTrue(waitFor("Your Koala account", 6))
        settle()
        snap("sheet/account-sign-in")
    }

    func testCaptureProfileChallengesSurface() {
        launchSeededMain(openingTab: "Profile")
        XCTAssertTrue(tap("Challenges"))
        XCTAssertTrue(anyIdentifier("challenges.board").waitForExistence(timeout: 6))
        settle()
        snap("screen/challenges-board")
    }

    func testCaptureProfileSoundSheetSurface() {
        launchSeededMain(openingTab: "Profile")
        let sound = best("Sleep sound")
        XCTAssertTrue(scrollUpUntilHittable(sound, maxSwipes: 8))
        sound.tap()
        XCTAssertTrue(waitFor("Played while you drift off", 6))
        settle()
        snap("sheet/sound-picker")
    }

    func testCaptureProfileNameSheetSurface() {
        launchSeededMain(openingTab: "Profile")
        let koalaName = best("Koala's name")
        XCTAssertTrue(scrollUpUntilHittable(koalaName, maxSwipes: 8))
        koalaName.tap()
        XCTAssertTrue(waitFor("Name your koala", 6))
        settle()
        snap("sheet/koala-name")
    }

    /// Main app, seeded with demo nights so every data surface is populated, plus the
    /// sheets / covers reachable from all five tabs.
    func testCaptureMainPopulated() {
        addPermissionMonitor()
        let args = ["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"]

        // --- Segment A: nighttime Home + the Sleep Mode flow ---
        launch(args + ["-KOALA_HOME_PHASE", "night"])
        guard waitForTab("Home", 12) else { XCTFail("Tab shell did not appear"); return }
        settle()
        snap("screen/dashboard-populated")
        captureSleepMode()

        // Relaunch fresh: the Sleep Mode cover is hard to dismiss deterministically, so we
        // start clean rather than risk a lingering cover corrupting the tab captures.
        app.terminate()

        // --- Segment B: daytime Home + Stats + Alarm + Leaderboard + Profile ---
        launch(args + ["-KOALA_HOME_PHASE", "day"])
        guard waitForTab("Home", 12) else { return }
        settle()
        snap("screen/dashboard-day")
        captureHomeProgressionSheets()

        captureStats()
        captureAlarm(expectPopulated: true)

        XCTAssertTrue(tapTab("Leaderboard"))
        XCTAssertTrue(
            waitFor("Weekly league", 8) || waitFor("Sleep rhythm standings", 2),
            "Leaderboard tab did not load"
        )
        captureLeague()

        captureProfile()
    }

    /// Empty / first-run data states (no seeded nights).
    func testCaptureEmptyStates() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING"])

        guard waitForTab("Home", 12) else { XCTFail("Tab shell did not appear"); return }
        settle()
        snap("screen/dashboard-empty")

        XCTAssertTrue(tapTab("Stats"))
        XCTAssertTrue(waitFor("Stats", 8))
        settle()
        snap("screen/stats-empty")

        captureAlarm(expectPopulated: false)

        XCTAssertTrue(tapTab("Profile"))
        XCTAssertTrue(waitFor("Profile", 8))
        settle()
        snap("screen/account-empty")
    }

    /// The production Bricolage + Work Sans system across the five agreed
    /// typography surfaces.
    func testCaptureTypographyStudy() {
        func capture(
            screen: String,
            waitFor expectedElement: String,
            onboarding: Bool = false
        ) {
            app?.terminate()

            var args = [
                "-KOALA_SKIP_SPLASH",
                "-KOALA_SEED_DEMO",
                "-KOALA_HOME_PHASE", "day",
                "-KOALA_TYPOGRAPHY_SCREEN", screen,
            ]
            args.append(onboarding ? "-KOALA_FORCE_ONBOARDING" : "-KOALA_SKIP_ONBOARDING")

            launch(args)
            if !onboarding {
                let targetTab = screen == "profile" ? "Profile" : "Home"
                XCTAssertTrue(
                    tapTab(targetTab),
                    "\(screen) could not select the \(targetTab) tab"
                )
            }
            XCTAssertTrue(
                waitFor(expectedElement, 12),
                "\(screen) did not reach \(expectedElement)"
            )
            settle(1.0)
            snap("screen/typography-production/\(screen)")
        }

        capture(
            screen: "home",
            waitFor: "Track tonight’s sleep"
        )
        capture(
            screen: "onboarding-explainer",
            waitFor: "Look for patterns, not perfect scores",
            onboarding: true
        )
        capture(
            screen: "onboarding-question",
            waitFor: "What’s your age range?",
            onboarding: true
        )
        capture(
            screen: "profile",
            waitFor: "Profile"
        )
        capture(
            screen: "streaks",
            waitFor: "home.streak.sheet"
        )
    }

    /// Achievement completion covers. These are event-driven in the live app, so the app
    /// exposes a UI-test-only root hook to render a specific unlocked achievement.
    func testCaptureAchievementUnlocks() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO", "-KOALA_ACHIEVEMENT_SNAPSHOT", "streak-7"])
        guard waitFor("Streak unlocked", 8) else {
            XCTFail("Streak achievement snapshot did not load")
            return
        }
        settle()
        snap("cover/achievement-streak")

        app.terminate()

        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO", "-KOALA_ACHIEVEMENT_SNAPSHOT", "score-90"])
        guard waitFor("Challenge complete", 8) else {
            XCTFail("Challenge achievement snapshot did not load")
            return
        }
        settle()
        snap("cover/achievement-challenge")
    }

    /// Object Hunt setup and mission loop. The simulator cannot provide a rear-camera
    /// feed, so these launch hooks render the shipping mission UI in deterministic
    /// camera/checking/failure/success states without touching AVFoundation.
    func testCaptureQuestScreens() {
        launch(["-KOALA_QUEST_SNAPSHOT", "configuration"])
        guard waitFor("Select your objects", 8) else {
            XCTFail("Quest configuration snapshot did not load")
            return
        }
        settle()
        snap("screen/quest-configuration")

        let missionStates: [(route: String, waitFor: String, key: String)] = [
            ("camera", "Camera viewfinder", "cover/quest-camera"),
            ("checking", "Checking photo", "cover/quest-checking"),
            ("failure", "Object not found", "cover/quest-failure"),
            ("success", "Nice work!", "cover/quest-success"),
        ]

        for state in missionStates {
            app.terminate()
            launch(["-KOALA_QUEST_SNAPSHOT", state.route])
            XCTAssertTrue(
                waitFor(state.waitFor, 8),
                "\(state.route) quest snapshot did not reach \(state.waitFor)"
            )
            settle()
            snap(state.key)
        }

        let makeBedStates: [(route: String, waitFor: String, key: String)] = [
            ("makeBedConfiguration", "Wake-up quest", "screen/make-bed-configuration"),
            ("makeBedCamera", "Camera viewfinder", "cover/make-bed-camera"),
            ("makeBedChecking", "Checking photo", "cover/make-bed-checking"),
            ("makeBedFailure", "Bed not confirmed", "cover/make-bed-failure"),
            ("makeBedSuccess", "Nice work!", "cover/make-bed-success"),
        ]

        for state in makeBedStates {
            app.terminate()
            launch(["-KOALA_QUEST_SNAPSHOT", state.route])
            XCTAssertTrue(
                waitFor(state.waitFor, 8),
                "\(state.route) quest snapshot did not reach \(state.waitFor)"
            )
            settle()
            snap(state.key)
        }

        let handstandStates: [(route: String, waitFor: String, key: String)] = [
            ("handstandReady", "handstand-mission", "cover/handstand-ready"),
            ("handstandPreparing", "handstand-mission", "cover/handstand-preparing"),
            ("handstandRecording", "handstand-mission", "cover/handstand-recording"),
            ("handstandChecking", "handstand-mission", "cover/handstand-checking"),
            ("handstandFailure", "handstand-mission", "cover/handstand-failure"),
            ("handstandSuccess", "handstand-mission", "cover/handstand-success"),
        ]

        for state in handstandStates {
            app.terminate()
            launch(["-KOALA_QUEST_SNAPSHOT", state.route])
            XCTAssertTrue(
                waitFor(state.waitFor, 8),
                "\(state.route) quest snapshot did not reach \(state.waitFor)"
            )
            settle()
            snap(state.key)
        }
    }

    // MARK: - Sleep Mode flow (shared)

    private func captureSleepMode() {
        // Start a session from Home: "Start sleep" -> "Remember" alert -> Sleep Mode.
        let startSleep = app.buttons["sleep-journey.start-open"]
        XCTAssertTrue(startSleep.waitForExistence(timeout: 8))
        XCTAssertTrue(
            scrollUpUntilHittable(startSleep, maxSwipes: 3),
            "Start sleep remained hidden behind the folding Home cards"
        )
        startSleep.tap()

        let placementAlert = app.alerts["Remember"]
        if !placementAlert.waitForExistence(timeout: 2) {
            startSleep.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        guard placementAlert.waitForExistence(timeout: 5) else {
            XCTFail("Start sleep did not present the placement reminder")
            return
        }
        snap("alert/remember")
        placementAlert.buttons["OK"].tap()

        XCTAssertTrue(anyIdentifier("sleep-mode.sleep-aid").waitForExistence(timeout: 8))
        settle()
        snap("cover/sleep-mode-active")

        // Sleep aid sound picker
        let sleepAid = anyIdentifier("sleep-mode.sleep-aid")
        sleepAid.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let sleepAidSheetTitle = app.staticTexts["Sleep sound"]
        XCTAssertTrue(sleepAidSheetTitle.waitForExistence(timeout: 5))
        settle()
        snap("sheet/sleep-mode-sound-picker")
        XCTAssertTrue(tap("Rain on Leaves"))
        XCTAssertTrue(waitUntilGone("Sleep sound", 5))
        XCTAssertTrue(sleepAid.valueString.contains("Rain on Leaves"))

        XCTAssertTrue(anyIdentifier("sleep-mode.sleeping-character").exists)
        XCTAssertTrue(anyIdentifier("sleep-mode.db-level").exists)
        XCTAssertFalse(anyIdentifier("sleep-mode.wake-chime").exists)
        XCTAssertFalse(anyIdentifier("sleep-mode.wake-time").exists)

        // Slide up the "Slide to stop" handle -> morning summary. Slide-to-confirm needs a
        // deliberate, slow drag across most of the screen height.
        let endSession = app.buttons["sleep-mode.end-session"].firstMatch
        XCTAssertTrue(endSession.waitForExistence(timeout: 5))
        endSession.tap()
        if !anyIdentifier("good-morning.summary").waitForExistence(timeout: 2) {
            let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            bottom.press(
                forDuration: 0.25,
                thenDragTo: top,
                withVelocity: .slow,
                thenHoldForDuration: 0
            )
        }
        XCTAssertTrue(anyIdentifier("good-morning.summary").waitForExistence(timeout: 8))
        settle()
        snap("cover/sleep-mode-morning")
        // No teardown needed — the caller relaunches the app after this segment.
    }

    private func captureStats() {
        XCTAssertTrue(tapTab("Stats"))
        XCTAssertTrue(waitFor("Sleep stages", 8), "Stats tab did not load a populated night")
        settle()
        snap("screen/stats-populated")

        // Month calendar expands inline from the day header.
        let dateSelector = anyIdentifier("stats.date-selector")
        XCTAssertTrue(dateSelector.waitForExistence(timeout: 5))
        dateSelector.tap()
        settle()
        snap("sheet/stats-month-calendar")
        dateSelector.tap()
        settle(0.4)

        app.swipeUp(velocity: .slow)
        settle()
        snap("screen/stats-details")

        let deleteNight = best("Delete this night's data")
        XCTAssertTrue(scrollUpUntilHittable(deleteNight, maxSwipes: 6))
        deleteNight.tap()
        let deleteAlert = app.alerts["Delete this night's data?"]
        XCTAssertTrue(deleteAlert.waitForExistence(timeout: 5))
        settle()
        snap("alert/stats-delete-night")
        deleteAlert.buttons["Cancel"].tap()
    }

    private func captureAlarm(expectPopulated: Bool) {
        XCTAssertTrue(tapTab("Alarm"))
        XCTAssertTrue(
            app.navigationBars["Wake-up alarms"].waitForExistence(timeout: 8),
            "Alarm tab did not load"
        )
        settle()

        if expectPopulated {
            XCTAssertTrue(waitFor("Morning reset", 5), "Seeded alarm is missing")
            snap("screen/alarm-populated")

            XCTAssertTrue(tap("Alarm options"))
            XCTAssertTrue(waitFor("Delete", 5))
            settle(0.35)
            snap("popup/alarm-options")
            XCTAssertTrue(tap("Delete"))
            XCTAssertTrue(app.alerts["Delete alarm?"].waitForExistence(timeout: 5))
            settle()
            snap("alert/alarm-delete")
            app.alerts["Delete alarm?"].buttons["Cancel"].tap()

            XCTAssertTrue(tap("Add alarm"))
            XCTAssertTrue(waitFor("New alarm", 6))
            settle()
            snap("sheet/alarm-editor-new")
            XCTAssertTrue(tap("Cancel"))
            XCTAssertTrue(waitUntilGone("New alarm", 5))

            XCTAssertTrue(tap("Morning reset"))
            XCTAssertTrue(waitFor("Edit alarm", 6))
            settle()
            snap("screen/alarm-editor")

            XCTAssertTrue(tap("Sound"))
            XCTAssertTrue(waitFor("Alarm sound", 6))
            settle()
            snap("screen/alarm-sound-picker")
            XCTAssertTrue(back(from: "Alarm sound"))
            XCTAssertTrue(waitFor("Edit alarm", 5))

            XCTAssertTrue(tap("Quest"))
            XCTAssertTrue(waitFor("Wake-up quest", 6))
            settle()
            snap("screen/alarm-quest-picker")
            let objectTargets = app.buttons
                .matching(NSPredicate(format: "label == %@", "Objects"))
                .firstMatch
            XCTAssertTrue(objectTargets.waitForExistence(timeout: 5))
            objectTargets.tap()
            XCTAssertTrue(waitFor("Choose objects", 6))
            settle()
            snap("sheet/alarm-object-targets")
            XCTAssertTrue(tap("Done"))
            XCTAssertTrue(waitUntilGone("Choose objects", 5))
            XCTAssertTrue(back(from: "Wake-up quest"))
            XCTAssertTrue(waitFor("Edit alarm", 5))
            XCTAssertTrue(tap("Cancel"))
            XCTAssertTrue(waitUntilGone("Edit alarm", 5))
        } else {
            XCTAssertTrue(waitFor("No alarms yet", 5), "Empty Alarm state is missing")
            snap("screen/alarm-empty")
        }
    }

    private func captureProfile() {
        XCTAssertTrue(tapTab("Profile"))
        XCTAssertTrue(waitFor("Profile", 8), "Profile tab did not load")
        settle()
        snap("screen/account-populated")

        XCTAssertTrue(tap("Sign In"))
        XCTAssertTrue(waitFor("Your Koala account", 6))
        settle()
        snap("sheet/account-sign-in")
        XCTAssertTrue(tap("Close"))
        XCTAssertTrue(waitUntilGone("Your Koala account", 5))

        XCTAssertTrue(tap("Challenges"))
        XCTAssertTrue(anyIdentifier("challenges.board").waitForExistence(timeout: 6))
        settle()
        snap("screen/challenges-board")
        XCTAssertTrue(tap("Back"))
        settle(0.4)

        XCTAssertTrue(
            scrollUpUntilHittable(best("Wake-up alarms"), maxSwipes: 5),
            "Profile settings remained below the fold"
        )
        settle()
        snap("screen/account-settings")

        XCTAssertTrue(tap("Sleep sound"))
        XCTAssertTrue(waitFor("Played while you drift off", 6))
        settle()
        snap("sheet/sound-picker")
        XCTAssertTrue(tap("Cancel"))
        XCTAssertTrue(waitUntilGone("Played while you drift off", 5))

        XCTAssertTrue(
            scrollUpUntilHittable(best("Koala's name"), maxSwipes: 3),
            "Koala name setting remained below the fold"
        )
        XCTAssertTrue(tap("Koala's name"))
        XCTAssertTrue(waitFor("Name your koala", 6))
        settle()
        snap("sheet/koala-name")
        XCTAssertTrue(tap("Cancel"))
        XCTAssertTrue(waitUntilGone("Name your koala", 5))
    }

    private func captureLeague() {
        if waitFor("Join this week’s league", 2) {
            settle()
            snap("screen/league-join")
            guard tap("Join this week’s league") else {
                XCTFail("Unable to join the weekly league")
                return
            }
            guard waitFor("Sleep rhythm standings", 8) || waitFor("YOUR WEEKLY LEAGUE", 2) else {
                XCTFail("Joined league did not reveal the standings")
                return
            }
            settle()
            snap("screen/league-active")
            captureLeagueSheets()
            return
        }

        // League participation is intentionally persistent. If a prior test run joined,
        // capture that state first, leave, then capture the deterministic join state.
        guard waitFor("Sleep rhythm standings", 5) || waitFor("YOUR WEEKLY LEAGUE", 2) else {
            XCTFail("Leaderboard showed neither its join nor standings state")
            return
        }
        settle()
        snap("screen/league-active")
        captureLeagueSheets()
        guard scrollUpUntilHittable(best("Leave weekly league"), maxSwipes: 6) else {
            XCTFail("Leave weekly league remained below the fold")
            return
        }
        XCTAssertTrue(tap("Leave weekly league"))
        guard waitFor("Join this week’s league", 5) else {
            XCTFail("Leaving the weekly league did not restore the join state")
            return
        }
        settle()
        snap("screen/league-join")
    }

    private func captureHomeProgressionSheets() {
        let streakButton = anyIdentifier("home.streak-details")
        XCTAssertTrue(streakButton.waitForExistence(timeout: 5))
        streakButton.tap()
        XCTAssertTrue(anyIdentifier("home.streak.sheet").waitForExistence(timeout: 6))
        settle()
        snap("sheet/home-streak")
        app.buttons["home.streak.sheet.close"].tap()
        XCTAssertTrue(waitUntilGone(anyIdentifier("home.streak.sheet"), 5))

        let xpButton = anyIdentifier("home.xp-details")
        XCTAssertTrue(xpButton.waitForExistence(timeout: 5))
        xpButton.tap()
        XCTAssertTrue(anyIdentifier("home.xp.sheet").waitForExistence(timeout: 6))
        settle()
        snap("sheet/home-xp")
        app.buttons["home.xp.sheet.close"].tap()
        XCTAssertTrue(waitUntilGone(anyIdentifier("home.xp.sheet"), 5))
    }

    private func captureLeagueSheets() {
        let member = app.buttons
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "View member details"))
            .firstMatch
        XCTAssertTrue(member.waitForExistence(timeout: 5))
        member.tap()
        XCTAssertTrue(waitFor("LEAGUE MEMBER", 6))
        settle()
        snap("sheet/league-member")

        let badge = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH[c] %@ AND label ENDSWITH[c] %@", "View ", " badge"))
            .firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 5))
        badge.tap()
        XCTAssertTrue(waitFor("Close badge details", 6))
        settle()
        snap("sheet/league-badge")
    }

    // MARK: - Launch

    private func launchSeededMain(
        extraArgs: [String] = [],
        openingTab: String? = nil
    ) {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
        ] + extraArgs)
        XCTAssertTrue(waitForTab("Home", 12))
        if let openingTab {
            XCTAssertTrue(tapTab(openingTab))
        }
    }

    private func launch(_ extraArgs: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-KOALA_UITEST"] + extraArgs
        app.launch()
    }

    private func addPermissionMonitor() {
        addUIInterruptionMonitor(withDescription: "System permission dialog") { alert in
            for label in ["Allow", "OK", "Allow While Using App", "Don’t Allow"] {
                let b = alert.buttons[label]
                if b.exists { b.tap(); return true }
            }
            return false
        }
    }

    // MARK: - Element helpers

    /// Any element whose label/identifier contains `value` (case-insensitive). Rows in
    /// this app expose combined labels like "Wake time, 7:15 AM", so substring matching
    /// is the reliable way to address them.
    private func anyMatch(_ value: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", value, value))
            .firstMatch
    }

    private func anyIdentifier(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// Best element to tap for `value`: prefer a real button (exact, then substring),
    /// then fall back to any matching element. Tapping the button avoids hitting an inner
    /// static text that isn't itself hittable.
    private func best(_ value: String) -> XCUIElement {
        let candidates: [XCUIElement] = [
            app.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", value, value)).firstMatch,
            app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", value)).firstMatch,
            app.cells.matching(NSPredicate(format: "label CONTAINS[c] %@", value)).firstMatch,
            anyMatch(value),
        ]
        for c in candidates where c.exists { return c }
        return candidates.last!
    }

    @discardableResult
    private func waitFor(_ value: String, _ timeout: TimeInterval = 8) -> Bool {
        anyMatch(value).waitForExistence(timeout: timeout)
    }

    @discardableResult
    private func waitUntilGone(_ value: String, _ timeout: TimeInterval = 8) -> Bool {
        let element = anyMatch(value)
        return waitUntilGone(element, timeout)
    }

    @discardableResult
    private func waitUntilGone(
        _ element: XCUIElement,
        _ timeout: TimeInterval = 8
    ) -> Bool {
        guard element.exists else { return true }

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element.exists { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return !element.exists
    }

    @discardableResult
    private func tap(_ value: String, _ timeout: TimeInterval = 6) -> Bool {
        guard anyMatch(value).waitForExistence(timeout: timeout) else { return false }
        let e = best(value)
        if e.isHittable {
            e.tap()
        } else {
            e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        return true
    }

    @discardableResult
    private func scrollUpUntilHittable(
        _ element: XCUIElement,
        maxSwipes: Int
    ) -> Bool {
        guard element.waitForExistence(timeout: 5) else { return false }

        func isClearOfFloatingTabBar() -> Bool {
            let homeTab = app.buttons["tab.Home"]
            guard homeTab.exists else { return element.isHittable }
            return element.isHittable && element.frame.maxY < homeTab.frame.minY - 8
        }

        if isClearOfFloatingTabBar() { return true }

        for _ in 0..<maxSwipes {
            app.swipeUp(velocity: .slow)
            settle(0.35)
            if isClearOfFloatingTabBar() { return true }
        }
        return isClearOfFloatingTabBar()
    }

    @discardableResult
    private func tapOnboardingPrimary(_ timeout: TimeInterval = 6) -> Bool {
        let button = app.buttons["onboarding.primary-action"]
        guard button.waitForExistence(timeout: timeout) else { return false }
        button.tap()
        return true
    }

    @discardableResult
    private func pressAndHold(
        _ value: String,
        duration: TimeInterval,
        timeout: TimeInterval = 6
    ) -> Bool {
        guard anyMatch(value).waitForExistence(timeout: timeout) else { return false }
        let element = best(value)
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: duration)
        return true
    }

    @discardableResult
    private func drawSignature(timeout: TimeInterval = 6) -> Bool {
        let pad = anyIdentifier("onboarding.commitment-signature")
        guard pad.waitForExistence(timeout: timeout) else { return false }
        let start = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.68))
        let end = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.34))
        start.press(
            forDuration: 0.08,
            thenDragTo: end,
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        return true
    }

    // Tab buttons carry accessibilityIdentifier "tab.<Title>".
    @discardableResult
    private func waitForTab(_ title: String, _ timeout: TimeInterval = 8) -> Bool {
        app.buttons["tab.\(title)"].waitForExistence(timeout: timeout)
    }

    @discardableResult
    private func tapTab(_ title: String) -> Bool {
        let b = app.buttons["tab.\(title)"]
        guard b.waitForExistence(timeout: 6) else { return false }
        b.tap()
        return true
    }

    @discardableResult
    private func back() -> Bool {
        let nav = app.navigationBars.buttons.firstMatch
        if nav.waitForExistence(timeout: 3) { nav.tap(); return true }
        return false
    }

    @discardableResult
    private func back(from navigationTitle: String) -> Bool {
        let navigationBar = app.navigationBars[navigationTitle]
        guard navigationBar.waitForExistence(timeout: 3) else { return false }
        let button = navigationBar.buttons.firstMatch
        guard button.waitForExistence(timeout: 3) else { return false }
        button.tap()
        return true
    }

    @discardableResult
    private func swipeSheetDown() -> Bool {
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92))
        top.press(
            forDuration: 0.15,
            thenDragTo: bottom,
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        return true
    }

    private func settle(_ seconds: TimeInterval = 0.7) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @discardableResult
    private func snap(_ key: String) -> Bool {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = key.replacingOccurrences(of: "/", with: "__")
        attachment.lifetime = .keepAlways
        add(attachment)
        print("KOALASNAP \(key)")
        return true
    }
}

private extension XCUIElement {
    var valueString: String {
        (value as? String) ?? ""
    }
}
