import XCTest

@MainActor
final class KoalaSubscriptionTests: XCTestCase {
    func testPaywallShowsAnnualTrialAndStandardWeeklyPlan() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-KOALA_UITEST",
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_PAYWALL_SNAPSHOT"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["Wake up 5x faster"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Annual"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["1-week free trial"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Then $34.99 / year"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["$2.92"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["What you get"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Weekly"].exists)
        XCTAssertTrue(app.buttons["See plans & pricing"].waitForExistence(timeout: 3))
        app.buttons["See plans & pricing"].tap()

        XCTAssertTrue(app.staticTexts["Weekly"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["$6.99 / week"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["No payment today. Easy to cancel."].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Monthly"].exists)

        let paywallScroll = app.scrollViews["paywall.scroll"]
        XCTAssertTrue(paywallScroll.waitForExistence(timeout: 3))
        paywallScroll.swipeUp()
        XCTAssertTrue(app.buttons["Start 1-week free trial"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Restore purchases"].waitForExistence(timeout: 3))

        paywallScroll.swipeDown()
        let weeklyPlan = app.buttons["paywall.plan.fallback_weekly"]
        XCTAssertTrue(weeklyPlan.waitForExistence(timeout: 3))
        weeklyPlan.tap()
        paywallScroll.swipeUp()
        XCTAssertTrue(app.buttons["Subscribe"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["No payment today. Easy to cancel."].exists)
        XCTAssertTrue(app.staticTexts["Wake up 5x faster"].exists)
    }

    func testOnboardingPaywallCannotBeDismissed() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-KOALA_UITEST",
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_ONBOARDING_PAYWALL_SNAPSHOT"
        ]
        app.launch()

        XCTAssertTrue(app.buttons["Choose my plan"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Continue free"].exists)
        XCTAssertFalse(app.buttons["Close paywall"].exists)
        app.buttons["Choose my plan"].tap()

        XCTAssertTrue(app.buttons["Start 1-week free trial"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Continue free"].exists)
        XCTAssertFalse(app.buttons["Close paywall"].exists)
        XCTAssertTrue(app.buttons["Back to trial timeline"].exists)
        XCTAssertTrue(app.buttons["Restore purchases"].exists)
    }

    func testReturningFreeUserIsBlockedBySubscriptionGate() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-KOALA_UITEST",
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_FORCE_FREE",
            "-KOALA_SUBSCRIPTION_GATE_TEST"
        ]
        app.launch()

        XCTAssertTrue(app.buttons["See plans & pricing"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Continue free"].exists)
        XCTAssertFalse(app.buttons["Close paywall"].exists)
        XCTAssertFalse(app.buttons["tab.Home"].exists)

        app.buttons["See plans & pricing"].tap()
        XCTAssertTrue(app.staticTexts["Unlock Koala Sleep"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Restore purchases"].exists)
        XCTAssertFalse(app.buttons["tab.Home"].exists)
    }
}
