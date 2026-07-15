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
        XCTAssertTrue(app.buttons["Subscribe"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Restore purchases"].waitForExistence(timeout: 3))
    }
}
