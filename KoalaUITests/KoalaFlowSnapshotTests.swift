import XCTest

/// Screenshot harness for the `figma-app-flow` skill.
///
/// Each test method launches the app in a deterministic scenario (driven by the
/// `-KOALA_*` launch arguments wired in `AppConfiguration` / `KoalaStore.makeForLaunch`)
/// and saves one `XCTAttachment` screenshot per UI state, named after its manifest
/// `nodeKey` (with `/` rewritten to `__`). `scripts/capture.sh` then extracts those
/// attachments into `design/figma-export/screens/<nodeKey>.png`.
///
/// Steps are intentionally defensive: a control that can't be found is logged and
/// skipped rather than failing the whole run, so a single label change degrades to a
/// missing frame instead of an empty export. When you add a screen to the app, add a
/// `snap(...)` step here and a matching entry to `flow-manifest.json`.
@MainActor
final class KoalaFlowSnapshotTests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - Diagnostics

    /// Not part of the capture set — prints the accessibility trees of the screens whose
    /// controls were hard to address, so labels can be wired exactly. Run with:
    ///   -only-testing:KoalaUITests/KoalaFlowSnapshotTests/testDumpTrees
    func testDumpTrees() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"])
        _ = waitForTab("Home", 12)
        settle()

        _ = tapTab("Stats"); settle(1.0)
        print("===TREE:STATS===\n\(app.debugDescription)\n===END===")

        _ = tapTab("Profile"); settle(1.0)
        print("===TREE:PROFILE===\n\(app.debugDescription)\n===END===")

        _ = tapTab("Home"); settle(0.6)
        if tap("Start sleep") { _ = tap("OK"); _ = waitFor("Sleep session", 6); settle(1.0) }
        print("===TREE:SLEEPMODE===\n\(app.debugDescription)\n===END===")
    }

    // MARK: - Scenarios

    /// Cold-launch splash (no skip flags so the splash is visible).
    func testCaptureSplash() {
        launch([])
        // Splash is shown for ~1.15s before it crossfades; capture it immediately.
        _ = waitFor("Koala Sleep", 3)
        snap("screen/splash")
    }

    /// The onboarding steps (meet → goal → schedule → blockers → permissions → sound → plan → ready).
    func testCaptureOnboarding() {
        addPermissionMonitor()
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_FORCE_ONBOARDING"])

        guard waitFor("Meet your koala", 10) else {
            XCTFail("Onboarding did not appear"); return
        }
        snap("screen/onboarding-meet")

        if tap("Continue"), waitFor("What do you want help with?", 8) {
            settle()
            snap("screen/onboarding-goal")
        }

        if tap("Fall asleep faster"), tap("Continue"), waitFor("When do you sleep?", 8) {
            settle()
            snap("screen/onboarding-schedule")
        }

        if tap("Continue"), waitFor("What gets in the way?", 8) {
            settle()
            snap("screen/onboarding-blockers")
        }

        if tap("Continue"), waitFor("Notifications", 8) {
            settle()
            snap("screen/onboarding-permissions")
        }

        // Tapping the primary CTA fires the system permission prompt(s); the interruption
        // monitor + a follow-up interaction dismisses them, then the sleep-aid step opens.
        if tap("Enable & continue") {
            app.tap() // triggers the UI interruption monitor for any system alert
            if waitFor("Pick a sleep sound", 10) {
                settle()
                snap("screen/onboarding-sleepaid")
                if tap("Continue"), waitFor("Building tonight's plan", 10) {
                    settle()
                    snap("screen/onboarding-building")
                    if waitFor("Tonight's plan is ready", 12) {
                        settle()
                        snap("screen/onboarding-ready")
                    }
                }
            }
        }
    }

    /// Main app, seeded with demo nights so every data surface is populated, plus the
    /// sheets / covers reachable from the three tabs.
    func testCaptureMainPopulated() {
        let args = ["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO"]

        // --- Segment A: Home + the Sleep Mode flow ---
        launch(args)
        guard waitForTab("Home", 12) else { XCTFail("Tab shell did not appear"); return }
        settle()
        snap("screen/dashboard-populated")
        captureSleepMode()

        // Relaunch fresh: the Sleep Mode cover is hard to dismiss deterministically, so we
        // start clean rather than risk a lingering cover corrupting the tab captures.
        app.terminate()

        // --- Segment B: Stats + Profile (and their sheets) ---
        launch(args)
        guard waitForTab("Home", 12) else { return }
        settle()

        // Stats
        if tapTab("Stats"), waitFor("Sleep stages", 8) {
            settle()
            snap("screen/stats-populated")
            // Month calendar expands inline when the day-label header is tapped.
            if tap("Today") || tap("Yesterday") {
                settle()
                snap("sheet/stats-month-calendar")
                _ = tap("Today") || tap("Yesterday") // collapse again
            }
        }

        // Profile (Account) + its sheets
        if tapTab("Profile"), waitFor("Challenges", 8) {
            settle()
            snap("screen/account-populated")

            // Upper rows first (visible without scrolling).
            if tap("Challenges"), waitFor("unlocked", 6) {
                settle(); snap("screen/challenges-board")
                _ = back(); settle(0.4)
            }
            // Bedtime & alarm editor (shared sheet) + smart-wake window keyframes.
            if tap("Wake time"), waitFor("Bedtime & alarm", 6) {
                settle()
                snap("anim/alarm-window-expanded")   // smart wake on by default -> window visible
                if tap("Smart wake alarm") { settle(); snap("anim/alarm-window-collapsed") }
                _ = tap("Cancel")
                _ = waitUntilGone("Bedtime & alarm", 4)
                settle(0.4)
            }
            app.swipeUp(velocity: .slow)
            settle(0.5)
            if tap("Sleep sound"), waitFor("Rain on Leaves", 6) {
                settle(); snap("sheet/sound-picker"); _ = tap("Cancel"); _ = waitUntilGone("Cancel", 4); settle(0.4)
            }
            // "Koala's name" sits below the fold — scroll it into view first.
            app.swipeUp(velocity: .slow); settle(0.5)
            if tap("Koala's name"), waitFor("Name your koala", 6) {
                settle(); snap("sheet/koala-name"); _ = tap("Cancel"); settle(0.4)
            }
        }
    }

    /// Empty / first-run data states (no seeded nights).
    func testCaptureEmptyStates() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING"])

        guard waitForTab("Home", 12) else { XCTFail("Tab shell did not appear"); return }
        settle()
        snap("screen/dashboard-empty")

        if tapTab("Stats"), waitFor("Stats", 8) { settle(); snap("screen/stats-empty") }
        if tapTab("Profile"), waitFor("Profile", 8) { settle(); snap("screen/account-empty") }
    }

    /// Achievement completion covers. These are event-driven in the live app, so the app
    /// exposes a UI-test-only root hook to render a specific unlocked achievement.
    func testCaptureAchievementUnlocks() {
        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO", "-KOALA_ACHIEVEMENT_SNAPSHOT", "streak-7"])
        if waitFor("Streak unlocked", 8) {
            settle()
            snap("cover/achievement-streak")
        }

        app.terminate()

        launch(["-KOALA_SKIP_SPLASH", "-KOALA_SKIP_ONBOARDING", "-KOALA_SEED_DEMO", "-KOALA_ACHIEVEMENT_SNAPSHOT", "score-90"])
        if waitFor("Challenge complete", 8) {
            settle()
            snap("cover/achievement-challenge")
        }
    }

    // MARK: - Sleep Mode flow (shared)

    private func captureSleepMode() {
        // Start a session from Home: "Start sleep" -> "Remember" alert -> Sleep Mode.
        guard tap("Start sleep") else { return }
        if waitFor("Remember", 5) {
            snap("alert/remember")
            _ = tap("OK")
        }
        guard waitFor("Sleep session", 8) else { return }
        settle()
        snap("cover/sleep-mode-active")

        // Sleep aid sound picker
        if tap("Sleep aid"), waitFor("Sleep Aid", 5) {
            settle(); snap("sheet/sleep-mode-sound-picker")
            _ = swipeSheetDown()
        }
        // Wake-time wheel picker
        if tap("Wake alarm") {
            settle(); snap("cover/sleep-mode-wake-picker")
            _ = tap("Wake alarm") // collapse
        }
        // Slide up the "Slide to stop" handle -> morning summary. Slide-to-confirm needs a
        // deliberate, slow drag across most of the screen height.
        let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        bottom.press(forDuration: 0.4, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 0.1)
        if waitFor("Good morning!", 8) {
            settle(); snap("cover/sleep-mode-morning")
        }
        // No teardown needed — the caller relaunches the app after this segment.
    }

    // MARK: - Launch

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
    private func swipeSheetDown() -> Bool {
        app.swipeDown(velocity: .fast)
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
