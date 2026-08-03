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

    func testCaptureOnboardingMorningPlan() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_FORCE_ONBOARDING",
            "-KOALA_ONBOARDING_MORNING_PLAN_SNAPSHOT",
        ])

        XCTAssertTrue(
            anyIdentifier("onboarding.morning-plan").waitForExistence(timeout: 8)
        )
        XCTAssertTrue(waitFor("Your Morning Plan", 3))
        XCTAssertTrue(
            app.buttons["onboarding.primary-action"].isHittable
        )
        settle()
        snap("screen/onboarding-plan_reveal")
    }

    func testCaptureOnboardingAlarmPermission() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_FORCE_ONBOARDING",
            "-KOALA_ONBOARDING_ALARM_PERMISSION_SNAPSHOT",
        ])

        XCTAssertTrue(
            anyIdentifier("onboarding.alarm-permission").waitForExistence(timeout: 8)
        )
        XCTAssertEqual(
            anyIdentifier("onboarding.alarm-permission.status").value as? String,
            "notDetermined"
        )
        XCTAssertEqual(
            app.buttons["onboarding.primary-action"].label,
            "Enable Alarm Access"
        )
        let promptPreview = anyIdentifier("onboarding.alarm-permission.prompt-preview")
        XCTAssertEqual(
            promptPreview.label,
            "Allow “Koala Sleep” to schedule alarms and timers?"
        )
        XCTAssertEqual(
            promptPreview.value as? String,
            "This will allow the app to schedule alarms and timers that can play sounds and appear on screen even if a Focus is active. Koala Sleep uses alarms to wake you on time."
        )
        settle()
        snap("screen/onboarding-alarm_permission")
    }

    func testCaptureWakeAlarmRinging() {
        launch(["-KOALA_WAKE_ALARM_RINGING_SNAPSHOT"])

        XCTAssertTrue(
            app.descendants(matching: .any)["wake-alarm.ringing"]
                .waitForExistence(timeout: 12)
        )
        XCTAssertFalse(app.staticTexts["Morning reset"].exists)
        XCTAssertFalse(app.staticTexts["Morning chimes"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["wake-moment.sound"].exists)
        XCTAssertTrue(app.staticTexts["It's time to wake up"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["wake-alarm.mascot"].exists)
        XCTAssertTrue(app.buttons["wake-alarm.snooze"].exists)
        XCTAssertTrue(app.buttons["wake-alarm.start-mission"].exists)
        XCTAssertEqual(app.scrollViews.count, 0)
        settle()
        snap("cover/alarm-ringing")
    }

    func testOnboardingMorningComparisonAnimationCompletes() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_FORCE_ONBOARDING",
            "-KOALA_TYPOGRAPHY_SCREEN",
            "onboarding-morning-comparison",
        ])

        let comparison = anyIdentifier("onboarding.morning-comparison")
        XCTAssertTrue(comparison.waitForExistence(timeout: 8))

        let completion = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "complete"),
            object: comparison
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [completion], timeout: 5),
            .completed,
            "The morning comparison animation did not reach its completed state."
        )
    }

    func testSleepScheduleDialEditsWakeTimeAndMovesWholeWindow() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_FORCE_ONBOARDING",
            "-KOALA_TYPOGRAPHY_SCREEN",
            "onboarding-question",
        ])

        for answer in [
            "25–34",
            "I keep hitting snooze",
            "Just five more minutes",
            "Groggy",
            "10–15 minutes",
            "My energy",
            "Wake up easier",
            "I use my phone in bed",
        ] {
            XCTAssertTrue(tap(answer), "Unable to select \(answer)")
            XCTAssertTrue(tapOnboardingPrimary(), "Unable to continue after \(answer)")
            settle(0.2)
        }
        XCTAssertTrue(tapOnboardingPrimary(), "Unable to continue past usual wake time")

        let bedtimeHandle = anyIdentifier("sleep-schedule.bedtime-handle")
        let wakeHandle = anyIdentifier("sleep-schedule.wake-handle")
        let sleepWindow = anyIdentifier("sleep-schedule.window")
        XCTAssertTrue(bedtimeHandle.waitForExistence(timeout: 6))
        XCTAssertTrue(wakeHandle.waitForExistence(timeout: 6))
        XCTAssertTrue(sleepWindow.waitForExistence(timeout: 6))

        let initialWakeValue = wakeHandle.value as? String
        wakeHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(
                forDuration: 0.08,
                thenDragTo: wakeHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1.5)),
                withVelocity: .slow,
                thenHoldForDuration: 0
            )
        settle(0.3)
        XCTAssertNotEqual(wakeHandle.value as? String, initialWakeValue)

        let bedtimeBeforeWindowDrag = bedtimeHandle.value as? String
        let wakeBeforeWindowDrag = wakeHandle.value as? String
        sleepWindow.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.56))
            .press(
                forDuration: 0.08,
                thenDragTo: sleepWindow.coordinate(withNormalizedOffset: CGVector(dx: 0.76, dy: 0.76)),
                withVelocity: .slow,
                thenHoldForDuration: 0
            )
        settle(0.3)

        XCTAssertNotEqual(bedtimeHandle.value as? String, bedtimeBeforeWindowDrag)
        XCTAssertNotEqual(wakeHandle.value as? String, wakeBeforeWindowDrag)
    }

    func testMainTabOrderAndDestinations() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"])

        let titles = ["Stats", "Alarm", "Home", "Profile"]
        let tabs = titles.map { app.buttons["tab.\($0)"] }
        for tab in tabs {
            XCTAssertTrue(tab.waitForExistence(timeout: 12))
        }
        XCTAssertEqual(tabs.map(\.frame.minX), tabs.map(\.frame.minX).sorted())
        XCTAssertFalse(app.buttons["tab.Leaderboard"].exists)

        tabs[1].tap()
        XCTAssertTrue(app.navigationBars["Alarms"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Done"].exists)

        tabs[3].tap()
        XCTAssertTrue(app.staticTexts["Profile"].waitForExistence(timeout: 8))
    }

    func testLeagueRemainsAvailableBehindLaunchFlag() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SEED_DEMO",
            "-KOALA_ENABLE_LEAGUES",
        ])

        let leaderboardTab = app.buttons["tab.Leaderboard"]
        XCTAssertTrue(leaderboardTab.waitForExistence(timeout: 12))
        leaderboardTab.tap()
        XCTAssertTrue(
            app.staticTexts["WEEKLY LEAGUE"].waitForExistence(timeout: 8)
                || app.staticTexts["YOUR WEEKLY LEAGUE"].waitForExistence(timeout: 2)
        )
        XCTAssertFalse(app.buttons["Back to Profile"].exists)
    }

    func testHomeCardsFoldIntoOneReplacingSummary() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"])

        XCTAssertTrue(waitForTab("Home", 12))
        // Match the folding-card headers exactly. A broad "Alarm" query can
        // resolve the persistent Alarm tab instead, whose frame never scrolls.
        let alarm = app.staticTexts["Alarm"]
        let weeklySleep = app.staticTexts["Weekly sleep"]
        XCTAssertTrue(alarm.waitForExistence(timeout: 5))
        XCTAssertTrue(weeklySleep.waitForExistence(timeout: 5))

        let initialAlarmY = alarm.frame.minY
        let initialWeeklySleepY = weeklySleep.frame.minY
        XCTAssertGreaterThan(initialWeeklySleepY, initialAlarmY)

        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.84))
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.26))
        bottom.press(
            forDuration: 0.12,
            thenDragTo: top,
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        settle(0.5)

        XCTAssertLessThan(alarm.frame.minY, initialAlarmY)
        XCTAssertLessThan(weeklySleep.frame.minY, initialWeeklySleepY)
        XCTAssertGreaterThanOrEqual(weeklySleep.frame.minY, alarm.frame.minY)
        snap("screen/home-card-folding")

        let foldingWeeklySleepY = weeklySleep.frame.minY
        bottom.press(
            forDuration: 0.12,
            thenDragTo: top,
            withVelocity: .slow,
            thenHoldForDuration: 0
        )
        settle(0.5)

        XCTAssertLessThan(weeklySleep.frame.minY, foldingWeeklySleepY)
        XCTAssertTrue(
            !alarm.isHittable || alarm.frame.maxY <= weeklySleep.frame.minY,
            "The next compact summary should replace the previous pinned header."
        )
        snap("screen/home-card-replacement")
    }

    func testHomeAndStatsUseSelectedCardSet() {
        launchSeededMain()

        for identifier in [
            "home.card.alarm",
            "home.card.weekly-sleep",
            "home.card.consistency",
            "home.card.weekly-quests",
        ] {
            XCTAssertTrue(anyIdentifier(identifier).waitForExistence(timeout: 6), identifier)
        }
        XCTAssertFalse(anyMatch("Last night").exists)

        XCTAssertTrue(tapTab("Stats"))
        for identifier in [
            "stats.card.sleep-score",
            "stats.card.sleep-window",
            "stats.card.sleep-stages",
            "stats.card.alarm-history",
            "stats.card.morning-energy",
            "stats.card.completed-quest",
        ] {
            XCTAssertTrue(anyIdentifier(identifier).waitForExistence(timeout: 8), identifier)
        }
        for seededDetail in [
            "Sleep score 86",
            "Sleep window 8h 4m",
            "Alarm history. 3m",
            "Refreshed, 4 out of 5",
            "Object Hunt complete. Water bottle. 30 experience points earned",
        ] {
            XCTAssertTrue(
                anyMatch(seededDetail).waitForExistence(timeout: 8),
                "Missing realistic demo detail: \(seededDetail)"
            )
        }
        XCTAssertFalse(anyMatch("Snoring & talking").exists)
        XCTAssertFalse(anyMatch("Kobi's insight").exists)
    }

    func testHomeAndStatsShowAlarmRecordsWithoutSleepTracking() {
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_STATS_ALARM_ONLY",
        ])

        XCTAssertTrue(waitForTab("Home", 12))
        XCTAssertTrue(anyIdentifier("home.card.weekly-quests").waitForExistence(timeout: 6))
        XCTAssertTrue(
            anyMatch("1 / 7").waitForExistence(timeout: 6),
            "A completed offline morning should count once on Home."
        )

        XCTAssertTrue(tapTab("Stats"))
        XCTAssertTrue(anyMatch("No sleep tracked").waitForExistence(timeout: 8))
        XCTAssertTrue(anyIdentifier("stats.card.alarm-history").waitForExistence(timeout: 8))
        XCTAssertTrue(anyMatch("2 alarms").waitForExistence(timeout: 8))
        XCTAssertTrue(anyMatch("Wake Check Completed").waitForExistence(timeout: 8))

        app.swipeUp(velocity: .slow)
        XCTAssertTrue(anyIdentifier("stats.card.morning-energy").waitForExistence(timeout: 6))
        XCTAssertTrue(anyMatch("Tired, 2 out of 5").waitForExistence(timeout: 6))

        app.swipeUp(velocity: .slow)
        XCTAssertTrue(anyIdentifier("stats.card.completed-quest").waitForExistence(timeout: 6))
        XCTAssertTrue(anyMatch("Saved offline").waitForExistence(timeout: 6))
    }

    func testStatsCalendarAndPagingRemainResponsive() {
        launchSeededMain(openingTab: "Stats")
        XCTAssertTrue(waitFor("Sleep stages", 8), "Stats tab did not load a populated night")

        let dateSelector = anyIdentifier("stats.date-selector")
        XCTAssertTrue(dateSelector.waitForExistence(timeout: 5))

        // Repeated taps exercise animation interruption instead of waiting for each
        // calendar expansion/collapse to finish before starting the next one.
        let togglePoint = dateSelector.coordinate(
            withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)
        )
        for _ in 0..<4 {
            togglePoint.tap()
        }
        settle(0.5)
        XCTAssertTrue(dateSelector.isHittable)

        // Mirror the quick day paging from the reported recording.
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.48))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.48))
        for _ in 0..<4 {
            right.press(
                forDuration: 0.05,
                thenDragTo: left,
                withVelocity: .fast,
                thenHoldForDuration: 0
            )
        }

        settle(0.5)
        XCTAssertTrue(dateSelector.isHittable)
        XCTAssertTrue(
            waitFor("No sleep tracked", 2) || waitFor("Sleep stages", 2),
            "Stats content did not settle after rapid paging"
        )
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
    /// configuration -> active tracking -> saved night -> achievement -> Challenges ->
    /// Home. Audio audibility remains a physical-device check, but the
    /// preview control state and persisted selection are verified here.
    func testCompleteSleepJourney() {
        addPermissionMonitor()
        launch([
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_SLEEP_JOURNEY",
        ])

        let startSleep = app.buttons["Track tonight’s sleep"]
        XCTAssertTrue(startSleep.waitForExistence(timeout: 12))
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
        endSession.press(forDuration: 1.5)

        XCTAssertTrue(app.staticTexts["Challenge complete"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["First night"].exists)

        let challenges = app.buttons["achievement.open-challenges"]
        XCTAssertTrue(challenges.waitForExistence(timeout: 5))
        challenges.tap()

        XCTAssertTrue(anyIdentifier("challenges.board").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["First night"].waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.staticTexts["Challenge complete"].waitForExistence(timeout: 2),
            "The completed-night achievement must be presented exactly once."
        )

        XCTAssertTrue(tap("Back"))
        XCTAssertTrue(tapTab("Home"))
        XCTAssertTrue(startSleep.waitForExistence(timeout: 8))
        XCTAssertEqual(startSleep.label, "Track tonight’s sleep")
        XCTAssertFalse(anyIdentifier("sleep-mode.current-time").exists)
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

        XCTAssertTrue(tap("Start Morning Quest"))
        XCTAssertTrue(
            anyIdentifier("onboarding.alarm-rehearsal.active-alarm")
                .waitForExistence(timeout: 10)
        )
        XCTAssertTrue(
            app.buttons["Shuffle object"].waitForExistence(timeout: 5),
            "A multi-object onboarding pool must expose shuffle in the alarm quest."
        )
        settle()
        snap("cover/onboarding-alarm-rehearsal-quest")
    }

    /// The active chaptered onboarding route. This intentionally captures every
    /// active screen with deterministic selections, including UI-test checkout.
    func testCaptureOnboardingBeforeAfterHero() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_FORCE_ONBOARDING"])

        guard waitFor("Transform into a morning person in 21 days", 10) else {
            XCTFail("Onboarding did not appear")
            return
        }
        XCTAssertTrue(tap("Get Started"))
        XCTAssertTrue(
            anyIdentifier("onboarding.before-after").waitForExistence(timeout: 3),
            "The before-and-after outcome screen did not appear after the opening promise."
        )
        XCTAssertTrue(app.buttons["Continue"].isHittable)
        settle(0.45)
        snap("screen/onboarding-before_after")
        XCTAssertTrue(tap("Continue"))
        XCTAssertTrue(
            anyIdentifier("onboarding.research-proof").waitForExistence(timeout: 3),
            "The research proof screen did not appear after Before/After."
        )
        settle(0.45)
        snap("screen/onboarding-research_proof")
        XCTAssertTrue(tap("Let’s Go"))
        XCTAssertTrue(
            waitFor("Consistently wake up on time", 3),
            "The research proof screen did not continue to Sleep Pattern."
        )
    }

    func testCaptureOnboarding() {
        addPermissionMonitor()
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_FORCE_ONBOARDING"])

        func capture(_ name: String) {
            // Several onboarding screens animate their header, controls, or standalone
            // content after the route changes. Capture the settled destination rather
            // than an in-flight transition keyframe.
            settle(0.9)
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
        XCTAssertTrue(
            anyIdentifier("onboarding.before-after").waitForExistence(timeout: 3),
            "The before-and-after outcome screen did not appear after the opening promise."
        )
        capture("before_after"); advance()
        XCTAssertTrue(
            anyIdentifier("onboarding.research-proof").waitForExistence(timeout: 3),
            "The research proof screen did not appear after Before/After."
        )
        capture("research_proof"); advance("Let’s Go")
        capture("sleep_pattern"); advance()
        capture("roadmap"); advance()
        XCTAssertTrue(
            anyIdentifier("onboarding.partner-prelude").waitForExistence(timeout: 3),
            "The sleep-partner anticipation screen did not appear before Kobi's reveal."
        )
        capture("partner_prelude"); advance()
        XCTAssertTrue(
            anyIdentifier("onboarding.koala-name").waitForExistence(timeout: 3),
            "Kobi's name field did not appear after the character reveal."
        )
        capture("meet"); advance()
        capture("morning_person"); XCTAssertTrue(tap("Not yet")); advance()
        capture("age_range"); XCTAssertTrue(tap("25–34")); advance()
        capture("gender"); XCTAssertTrue(tap("Woman")); advance()
        capture("morning_reality"); XCTAssertTrue(tap("I keep hitting snooze")); advance()
        capture("first_alarm_thought"); XCTAssertTrue(tap("Just five more minutes")); advance()
        capture("wake_feeling"); XCTAssertTrue(tap("Groggy")); advance()
        capture("wake_latency"); XCTAssertTrue(tap("10–15 minutes")); advance()
        capture("emotional_cost"); XCTAssertTrue(tap("My energy")); advance()
        capture("goal"); XCTAssertTrue(tap("Wake up easier")); advance()
        capture("blockers"); XCTAssertTrue(tap("I use my phone in bed")); advance()
        capture("usual_wake_time"); advance()
        capture("schedule"); advance()
        settle(1.9) // Let the two timelines and gain counter reach their final state.
        capture("time_gained"); advance()
        capture("alarm_sound"); XCTAssertTrue(tap("Low pulse")); advance()
        capture("attribution"); XCTAssertTrue(tap("App Store")); advance()
        capture("quest_intro"); advance()
        capture("camera_trust"); advance()
        XCTAssertTrue(
            waitFor("Choose your Morning Quests", 3),
            "Camera trust did not continue to Morning Quest selection."
        )
        capture("quest_choice")
        XCTAssertTrue(
            waitFor("Handstand", 5),
            "Handstand should be available in the onboarding mission selection."
        )
        XCTAssertTrue(tap("Handstand"))
        advance()
        XCTAssertTrue(
            anyIdentifier("onboarding.alarm-permission").waitForExistence(timeout: 3),
            "Selecting Handstand should require Alarm access before its preview."
        )
        XCTAssertFalse(app.staticTexts["Preview Handstand"].exists)
        XCTAssertEqual(
            anyIdentifier("onboarding.alarm-permission.status").value as? String,
            "notDetermined"
        )
        capture("alarm_permission")
        advance()
        XCTAssertTrue(
            waitFor("Preview Handstand", 3),
            "The Handstand preview should open only after Alarm access is enabled."
        )
        XCTAssertTrue(tap("Back"))
        XCTAssertTrue(waitFor("Choose your Morning Quests", 3))
        XCTAssertTrue(tap("Object Hunt")); advance()
        capture("quest_target")
        XCTAssertTrue(tap("Toothbrush"))
        XCTAssertTrue(tap("Running Faucet"))
        advance()
        XCTAssertTrue(
            anyIdentifier("onboarding.alarm-permission").waitForExistence(timeout: 3),
            "Object Hunt should also pass through the Alarm access gate."
        )
        XCTAssertEqual(
            anyIdentifier("onboarding.alarm-permission.status").value as? String,
            "authorized"
        )
        advance()
        capture("quest_preview"); advance(); advance()
        capture("first_achievement"); advance("Continue")
        capture("habit_momentum"); advance("Continue")
        capture("milestones"); advance("Continue")
        capture("commitment_lock")
        XCTAssertTrue(drawSignature())
        advance()
        capture("permissions"); advance()
        app.tap()
        XCTAssertTrue(waitFor("Analyzing your answers…", 8))
        capture("building_plan")
        XCTAssertTrue(waitFor("Your Morning Plan", 8))
        capture("plan_reveal"); advance()
        capture("purchase_success"); advance("Create my account")
        capture("account_provider"); advance("Continue with Apple")
        capture("profile_identity")
        let firstName = app.textFields["First name"]
        XCTAssertTrue(firstName.waitForExistence(timeout: 5))
        firstName.tap()
        firstName.typeText("Vasco")
        advance("Continue")
        capture("notification_education"); advance("Not now")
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
        captureHomeProgressionSurfaces()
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
        captureHomeProgressionSurfaces()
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

        XCTAssertTrue(tap("Morning Quest"))
        XCTAssertTrue(waitFor("Morning Quest", 6))
        settle()
        snap("screen/alarm-quest-picker")
        XCTAssertTrue(
            waitFor("Preview", 5),
            "Morning Quest selection should expose an explicit preview action above the save action."
        )
        let objectTargets = app.buttons["Configure Object Hunt"]
        XCTAssertTrue(objectTargets.waitForExistence(timeout: 5))
        objectTargets.tap()
        XCTAssertTrue(waitFor("Choose objects", 6))
        settle()
        snap("sheet/alarm-object-targets")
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

        // --- Segment B: daytime Home + Stats + Alarm + Profile ---
        launch(args + ["-KOALA_HOME_PHASE", "day"])
        guard waitForTab("Home", 12) else { return }
        settle()
        snap("screen/dashboard-day")
        captureHomeProgressionSurfaces()

        captureStats()
        captureAlarm(expectPopulated: true)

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
            waitFor: "Consistently wake up on time",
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
        guard waitFor("Choose objects", 8) else {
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
            ("makeBedConfiguration", "Morning Quest", "screen/make-bed-configuration"),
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
            if state.route == "makeBedConfiguration" {
                XCTAssertTrue(
                    app.buttons["Preview Make the Bed"].waitForExistence(timeout: 5),
                    "A single selected Morning Quest should expose a direct preview action."
                )
            }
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
        // Start a session from Home: "Track tonight’s sleep" -> "Remember" alert -> Sleep Mode.
        let startSleep = app.buttons["Track tonight’s sleep"]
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
            app.navigationBars["Alarms"].waitForExistence(timeout: 8),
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

            XCTAssertTrue(tap("Morning Quest"))
            XCTAssertTrue(waitFor("Morning Quest", 6))
            settle()
            snap("screen/alarm-quest-picker")
            let objectTargets = app.buttons["Configure Object Hunt"]
            XCTAssertTrue(objectTargets.waitForExistence(timeout: 5))
            objectTargets.tap()
            XCTAssertTrue(waitFor("Choose objects", 6))
            settle()
            snap("sheet/alarm-object-targets")
            XCTAssertTrue(tap("Done"))
            XCTAssertTrue(waitUntilGone("Choose objects", 5))
            XCTAssertTrue(back(from: "Morning Quest"))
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

    private func captureHomeProgressionSurfaces() {
        let livesButton = anyIdentifier("home.lives")
        XCTAssertTrue(livesButton.waitForExistence(timeout: 5))
        livesButton.tap()
        XCTAssertTrue(anyIdentifier("home.lives.screen").waitForExistence(timeout: 6))
        XCTAssertFalse(anyIdentifier("home.streak.sheet").exists)
        settle()
        snap("cover/home-hearts")
        app.buttons["home.lives.screen.dismiss"].tap()
        XCTAssertTrue(waitUntilGone(anyIdentifier("home.lives.screen"), 5))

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
