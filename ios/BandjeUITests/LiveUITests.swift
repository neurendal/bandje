// SPDX-License-Identifier: GPL-3.0-only
import XCTest

/// Live transcribe (specs/live-transcription.md 11): from the + menu with the fixture
/// microphone, words appear; "Record Too" makes a recording; Stop ends everything and the
/// recording opens as after any recording.
final class LiveUITests: XCTestCase {
    @MainActor
    func testLiveTranscribeThenRecordToo() throws {
        let mic = LaunchTests.fixtures.appending(path: "mic_60s.wav")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: mic.path), "run scripts/dev/make-fixtures.sh")
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--fake-mic", mic.path, "-AppleLanguages", "(en)"]
        app.launch()

        let plus = app.buttons["importButton"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        plus.tap()
        let item = app.buttons["liveTranscribe"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()

        // The live screen: words from the fixture appear (the element reads the committed text).
        let text = app.descendants(matching: .any)["liveText"]
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "label != 'Listening…' AND label != ''"), evaluatedWith: text)
        waitForExpectations(timeout: 90)
        XCTAssertTrue(app.buttons["liveTextSize"].exists)
        XCTAssertFalse(app.buttons["recordButton"].isHittable, "one record button on screen")

        // Record Too: the one-time notice first, then the recording runs under the live text.
        app.buttons["liveRecordToo"].tap()
        let consent = app.alerts.buttons["Understood, record"].firstMatch
        if consent.waitForExistence(timeout: 5) { consent.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["liveRecordingClock"].waitForExistence(timeout: 10))
        XCTAssertTrue(text.exists, "the live text runs on")
        sleep(3)

        // Pause stops the recording, not the live text (owner, 2026-12-11): the clock stands
        // still while new words keep coming; Resume goes on.
        let clock = app.descendants(matching: .any)["liveRecordingClock"]
        app.buttons["Pause"].tap()
        sleep(2)
        let clockAtPause = clock.label
        let textAtPause = text.label
        expectation(for: NSPredicate(format: "label != %@", textAtPause), evaluatedWith: text)
        waitForExpectations(timeout: 30)
        XCTAssertEqual(clock.label, clockAtPause, "the recording is paused")
        app.buttons["Resume"].tap()
        expectation(for: NSPredicate(format: "label != %@", clockAtPause), evaluatedWith: clock)
        waitForExpectations(timeout: 10)

        // Stop ends the recording and the live text; the new recording opens.
        app.buttons["stopButton"].tap()
        XCTAssertTrue(app.staticTexts["position"].waitForExistence(timeout: 15))
        XCTAssertFalse(text.exists)
    }

    /// ✕ closes the live screen; nothing is saved.
    @MainActor
    func testCloseSavesNothing() throws {
        let mic = LaunchTests.fixtures.appending(path: "mic_60s.wav")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: mic.path), "run scripts/dev/make-fixtures.sh")
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--fake-mic", mic.path, "-AppleLanguages", "(en)"]
        app.launch()
        app.buttons["importButton"].tap()
        app.buttons["liveTranscribe"].tap()
        let close = app.buttons["liveClose"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        sleep(3)
        close.tap()
        XCTAssertTrue(app.staticTexts["No recordings yet"].waitForExistence(timeout: 10))
    }
}
