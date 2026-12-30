import XCTest

final class NavigationTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
    }

    override func tearDown() {
        app.terminate()
    }

    private func button(_ title: String) -> XCUIElement {
        let target = app.windows.firstMatch.buttons[title].firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 8), "Missing button: \(title)")
        return target
    }

    func testSettingsNavigation() {
        button("Turn on Incognito").click()
        button("Turn off Incognito").click()
        button("Settings").click()
        button("Appearance").click()
        XCTAssertTrue(app.buttons["Reset appearance"].waitForExistence(timeout: 5))
        let settings = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        settings.lifetime = .keepAlways
        add(settings)
        button("Device sync").click()
        XCTAssertTrue(app.buttons["Choose folder"].waitForExistence(timeout: 5))
        button("Downloads").click()
        XCTAssertTrue(app.buttons["Clear cache"].waitForExistence(timeout: 5))
        button("Modules").click()
        XCTAssertTrue(app.textFields["Search sources"].waitForExistence(timeout: 5))
        button("Search").click()
        let search = app.textFields["Search anime"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("Frieren")
        button("Clear").click()
        button("Schedule").click()
        button("Back").click()
        button("Home").click()
        XCTAssertTrue(app.buttons["Watch"].waitForExistence(timeout: 20))
        let home = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        home.lifetime = .keepAlways
        add(home)
    }
}
