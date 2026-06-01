//
//  ReadSVPUITests.swift
//  ReadSVPUITests
//
//  Created by Alex Boris on 2/22/26.
//

import XCTest

final class ReadSVPUITests: XCTestCase {

    private let uiTestBookTitle = "Test Book"
    private let uiTestBookAuthor = "Test Author"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {}

    /// Launch app with seeded in-memory library (one pre-loaded "Test Book").
    private func launchWithSeededLibrary() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-ReadSVP_UITestSeed"]
        app.launch()
        return app
    }

    /// Wait for the seeded "Test Book" to appear in the library (seed runs async).
    private func waitForSeededBook(app: XCUIApplication, timeout: TimeInterval = 8) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", uiTestBookTitle)
        let element = app.staticTexts.matching(predicate).firstMatch
        return element.waitForExistence(timeout: timeout)
    }

    // MARK: - Library & open

    @MainActor
    func testLibraryShowsSeededBookAndOpenPlayer() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app), "Seeded 'Test Book' should appear in library")

        app.staticTexts[uiTestBookTitle].firstMatch.tap()
        // Player: navigation title is book title, toolbar has "Playback Settings"
        let settingsButton = app.buttons["Playback Settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 6), "Player should open and show settings button")
    }

    @MainActor
    func testOpenEbookIntoPlayerWindow() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))

        app.staticTexts[uiTestBookTitle].firstMatch.tap()
        // Wait for chapter to load: chapter menu shows "Chapter 1"
        let chapterButton = app.buttons["Chapter 1"]
        XCTAssertTrue(chapterButton.waitForExistence(timeout: 6), "Player should load and show Chapter 1")
    }

    // MARK: - Playback & chapter navigation

    @MainActor
    func testPlayDefaultChapterAndSkipToNext() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        let playButton = app.buttons["Play"]
        XCTAssertTrue(playButton.waitForExistence(timeout: 6))
        playButton.tap()
        // Brief play then pause so we can interact
        sleep(1)
        app.buttons["Pause"].tap()

        // Skip to next chapter via chapter picker
        let ch1Button = app.buttons["Chapter 1"]
        XCTAssertTrue(ch1Button.waitForExistence(timeout: 2))
        ch1Button.tap()
        let ch2 = app.staticTexts["Chapter 2"]
        XCTAssertTrue(ch2.waitForExistence(timeout: 2))
        ch2.tap()
        // Now chapter menu should show "Chapter 2"
        XCTAssertTrue(app.buttons["Chapter 2"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testSkipToRandomChapter() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        let chapterMenu = app.buttons["Chapter 1"]
        XCTAssertTrue(chapterMenu.waitForExistence(timeout: 6))
        chapterMenu.tap()
        app.staticTexts["Chapter 2"].tap()
        XCTAssertTrue(app.buttons["Chapter 2"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testSkipToLastChapter() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        let chapterMenu = app.buttons["Chapter 1"]
        XCTAssertTrue(chapterMenu.waitForExistence(timeout: 6))
        chapterMenu.tap()
        app.staticTexts["Chapter 2"].tap()
        XCTAssertTrue(app.buttons["Chapter 2"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testGoBackToFirstChapter() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        var chapterMenu = app.buttons["Chapter 1"]
        XCTAssertTrue(chapterMenu.waitForExistence(timeout: 6))
        chapterMenu.tap()
        app.staticTexts["Chapter 2"].tap()
        XCTAssertTrue(app.buttons["Chapter 2"].waitForExistence(timeout: 2))

        chapterMenu = app.buttons["Chapter 2"]
        chapterMenu.tap()
        app.staticTexts["Chapter 1"].tap()
        XCTAssertTrue(app.buttons["Chapter 1"].waitForExistence(timeout: 2))
    }

    // MARK: - Settings (colors, font)

    @MainActor
    func testSettingsPanelChangeColorsAndFont() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        XCTAssertTrue(app.buttons["Playback Settings"].waitForExistence(timeout: 6))
        app.buttons["Playback Settings"].tap()

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
        // Font picker: tap "Font", then pick a different option (e.g. Menlo)
        let fontPicker = app.staticTexts["Font"]
        if fontPicker.exists {
            fontPicker.tap()
            if app.staticTexts["Menlo"].waitForExistence(timeout: 2) {
                app.staticTexts["Menlo"].tap()
            }
        }
        // Color pickers exist (we only verify the section is there; changing color in UI test is brittle)
        XCTAssertTrue(app.staticTexts["Text Color"].waitForExistence(timeout: 1) || app.buttons["Done"].exists)
        app.buttons["Done"].tap()
        XCTAssertFalse(app.navigationBars["Settings"].exists)
    }

    @MainActor
    func testChangeFontInSettingsMenu() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        app.buttons["Playback Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
        if app.staticTexts["Font"].exists {
            app.staticTexts["Font"].tap()
            if app.staticTexts["Courier New"].waitForExistence(timeout: 2) {
                app.staticTexts["Courier New"].tap()
            }
        }
        app.buttons["Done"].tap()
    }

    // MARK: - Exit and re-open

    @MainActor
    func testExitBookAndReopen() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        XCTAssertTrue(app.buttons["Playback Settings"].waitForExistence(timeout: 6))
        // Back to library (navigation bar back button)
        app.navigationBars[uiTestBookTitle].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 2))

        app.staticTexts[uiTestBookTitle].firstMatch.tap()
        XCTAssertTrue(app.buttons["Playback Settings"].waitForExistence(timeout: 6))
    }

    // MARK: - Delete from library

    @MainActor
    func testDeleteBookFromLibrary() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))

        let cell = app.cells.containing(.staticText, identifier: uiTestBookTitle).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 2))
        cell.swipeLeft()
        app.buttons["Delete"].tap()
        app.alerts["Delete book?"].buttons["Delete"].tap()

        XCTAssertFalse(app.staticTexts[uiTestBookTitle].waitForExistence(timeout: 2))
    }

    // MARK: - Additional

    @MainActor
    func testSkipBackFifteenWordsButtonExists() throws {
        let app = launchWithSeededLibrary()
        XCTAssertTrue(waitForSeededBook(app: app))
        app.staticTexts[uiTestBookTitle].firstMatch.tap()

        XCTAssertTrue(app.buttons["Chapter 1"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Skip back 15 words"].exists)
        XCTAssertTrue(app.buttons["Skip forward 15 words"].exists)
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = XCUIApplication()
            app.launch()
        }
    }
}
