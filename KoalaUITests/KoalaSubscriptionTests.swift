import XCTest

@MainActor
final class KoalaSubscriptionTests: XCTestCase {
    func testPaywallShowsMonthlyAndAnnualPlans() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-KOALA_UITEST",
            "-KOALA_SKIP_SPLASH",
            "-KOALA_SKIP_ONBOARDING",
            "-KOALA_PAYWALL_SNAPSHOT"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["Koala Plus"].firstMatch.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Annual"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Monthly"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Start 7-day free trial"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Restore purchases"].waitForExistence(timeout: 3))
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

        XCTAssertTrue(app.buttons["Start 7-day free trial"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Continue free"].exists)
        XCTAssertFalse(app.buttons["Close paywall"].exists)
        XCTAssertTrue(app.buttons["Restore purchases"].exists)
    }
}
