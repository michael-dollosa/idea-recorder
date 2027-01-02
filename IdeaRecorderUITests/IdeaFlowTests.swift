import XCTest

/// Walks through the app with made-up sample content and keeps a screenshot of each screen.
final class IdeaFlowTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-sample-data"]
    }

    @MainActor
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Scales the image down to one pixel and reads it: 0 is black, 1 is white.
    private func averageBrightness(of image: UIImage) -> CGFloat {
        guard let source = image.cgImage,
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return 1 }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let pixel = context.data?.load(as: UInt8.self) else { return 1 }
        return CGFloat(pixel) / 255
    }

    @MainActor
    func testCaptureOrganizeRemindAndDelete() {
        app.launch()
        XCTAssertTrue(app.staticTexts["You like bringing people together"].waitForExistence(timeout: 15))
        capture("1-dashboard")
        app.swipeUp()
        capture("2-dashboard-charts")
        // Scrolling down shrinks the tab bar, and it comes back at the top.
        for _ in 0..<5 where !app.tabBars.buttons["Ideas"].exists { app.swipeDown() }

        app.tabBars.buttons["Ideas"].tap()
        XCTAssertTrue(app.staticTexts["Ideas"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["newIdea"].tap()
        let editor = app.textViews["ideaText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("um a walking club at lunch, remind me tomorrow to invite people")
        capture("3-capture")

        // Both actions sit at the bottom, clear of the keyboard.
        let save = app.buttons["saveIdea"], cancel = app.buttons["cancelIdea"]
        XCTAssertTrue(save.isHittable && cancel.isHittable)
        XCTAssertGreaterThan(save.frame.minY, app.frame.height * 0.4)
        XCTAssertEqual(save.frame.midY, cancel.frame.midY, accuracy: 2)
        if app.keyboards.firstMatch.exists {
            XCTAssertLessThanOrEqual(save.frame.maxY, app.keyboards.firstMatch.frame.minY)
        }

        // Cancelling with text asks first, so a stray tap can't lose the idea.
        cancel.tap()
        XCTAssertTrue(app.buttons["Discard Idea"].waitForExistence(timeout: 5))
        capture("3b-discard")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(app.buttons["Discard Idea"].waitForNonExistence(timeout: 5))
        save.tap()

        XCTAssertTrue(app.staticTexts["Lunch walk club"].waitForExistence(timeout: 10))
        capture("4-idea")
        app.buttons["Add Reminder"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }

        app.tabBars.buttons["Reminders"].tap()
        let reminder = app.staticTexts["Invite people to the walk"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        capture("5-reminders")
        // Tapping the text opens the idea; only the circle completes the reminder.
        reminder.tap()
        XCTAssertTrue(app.staticTexts["Lunch walk club"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Ideas"].tap()
        app.buttons["More"].firstMatch.tap()
        app.buttons["Delete Idea"].firstMatch.tap()
        let confirm = app.buttons.matching(identifier: "Delete Idea").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Neighborhood tool library"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Lunch walk club"].exists)
        capture("6-ideas")
    }

    /// The layout has to hold up at the largest text size and in Dark Mode.
    @MainActor
    func testLargeTextAndDarkMode() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launchArguments.append("-dark")
        app.launch()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 15))
        capture("7-dashboard-large-text-dark")
        XCTAssertLessThan(averageBrightness(of: app.screenshot().image), 0.4, "Dark Mode isn't on")
    }

    /// Buttons filled with the accent color turn white in Dark Mode, so their symbols must turn dark.
    @MainActor
    func testEditorsInDarkMode() {
        app.launchArguments.append("-dark")
        app.launch()
        XCTAssertTrue(app.buttons["newIdea"].waitForExistence(timeout: 15))
        capture("9-dark-dashboard")
        app.buttons["newIdea"].tap()
        let editor = app.textViews["ideaText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("lunch walks")
        capture("10-dark-capture")
        app.buttons["saveIdea"].tap()
        XCTAssertTrue(app.staticTexts["Lunch walk club"].waitForExistence(timeout: 10))
        capture("11-dark-idea")
        app.buttons["Edit"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Edit Idea"].waitForExistence(timeout: 5))
        capture("12-dark-edit")
    }

    @MainActor
    func testSettingsChangeNameThemeAndColor() {
        app.launch()
        let tab = app.tabBars.buttons["Settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15))
        tab.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let name = app.textFields["name"]
        XCTAssertEqual(name.value as? String, "Dolee")
        XCTAssertTrue(app.buttons["Automatic"].isSelected)
        XCTAssertTrue(app.buttons["Radiant Earth"].isSelected)

        app.buttons["Light"].tap()
        capture("13-settings-light")
        XCTAssertGreaterThan(averageBrightness(of: app.screenshot().image), 0.6)
        app.buttons["Dark"].tap()
        capture("14-settings-dark")
        XCTAssertLessThan(averageBrightness(of: app.screenshot().image), 0.4)

        app.buttons["Luminous Blue"].tap()
        XCTAssertTrue(app.buttons["Luminous Blue"].isSelected)

        name.tap()
        name.typeText(" B\n")
        XCTAssertEqual(name.value as? String, "Dolee B")
        app.tabBars.buttons["Dashboard"].tap()
        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 5))
        capture("15-dashboard-dark-blue")
        app.tabBars.buttons["Settings"].tap()
        XCTAssertEqual(app.textFields["name"].value as? String, "Dolee B")
    }

    /// The real app, with no sample content and the real Apple Intelligence check.
    @MainActor
    func testFirstLaunchIsEmptyAndWorks() {
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["No Ideas Yet"].waitForExistence(timeout: 15))
        capture("8-first-launch")
    }
}
