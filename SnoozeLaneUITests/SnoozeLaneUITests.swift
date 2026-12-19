import XCTest

final class SnoozeLaneUITests: XCTestCase {
    @MainActor
    func testFreshLaunchOffersPhoneSignIn() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Sign in with your phone"].waitForExistence(timeout: 20))
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.lifetime = .keepAlways
        screen.name = "Sign in"
        add(screen)
        let next = app.buttons["Send verification code"]
        XCTAssertTrue(next.exists)
        XCTAssertFalse(next.isEnabled)
        app.buttons["countryPicker"].tap()
        XCTAssertTrue(app.navigationBars["Country or region"].waitForExistence(timeout: 10))
        let countries = XCTAttachment(screenshot: app.screenshot())
        countries.name = "Country or region"
        countries.lifetime = .keepAlways
        add(countries)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(next.isEnabled)
    }
}
