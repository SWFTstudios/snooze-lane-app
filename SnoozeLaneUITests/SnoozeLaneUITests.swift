import XCTest

final class SnoozeLaneUITests: XCTestCase {
    @MainActor
    func testFreshLaunchOffersPhoneSignIn() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Sign in with your phone"].waitForExistence(timeout: 20))
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.lifetime = .keepAlways
        add(screen)
    }
}
