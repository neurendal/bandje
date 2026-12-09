// SPDX-License-Identifier: GPL-3.0-only
import XCTest

/// Library folders (../specs/folders.md): make a folder, move a recording into it, open it, go back,
/// hide the folders behind the toolbar button, and delete the folder in two steps.
final class FolderUITests: XCTestCase {
    @MainActor
    func testFolderLifecycle() throws {
        let audio = LaunchTests.fixtures.appending(path: "import_nl.m4a")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: audio.path), "run scripts/dev/make-fixtures.sh")
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--import", audio.path, "-AppleLanguages", "(en)", "-showFoldersInList", "YES"]
        app.launch()

        // The import opens the player; back to the list.
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 15))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let recording = app.staticTexts["import_nl"].firstMatch
        XCTAssertTrue(recording.waitForExistence(timeout: 5))

        // No folders yet: the recording's menu offers Create Folder…, which moves it there.
        recording.press(forDuration: 1.2)
        let create = app.buttons["createFolderForRecording"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let name = app.textFields["folderNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Hoofdstuk")
        app.buttons["saveFolder"].tap()

        // The folder row is at the top; the recording is no longer loose.
        let folderRow = app.buttons["folderRow"].firstMatch
        XCTAssertTrue(folderRow.waitForExistence(timeout: 5))
        let top = XCTAttachment(screenshot: app.screenshot())
        top.name = "top"
        top.lifetime = .keepAlways
        add(top)
        XCTAssertTrue(folderRow.label.contains("Hoofdstuk"))
        XCTAssertTrue(recording.waitForNonExistence(timeout: 5))

        // Open the folder: the recording is there. Back: the top again.
        folderRow.tap()
        let inside = app.staticTexts["import_nl"].firstMatch
        XCTAssertTrue(inside.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "folder-open"
        shot.lifetime = .keepAlways
        add(shot)
        // A recording in the pushed folder opens the player; back to the folder, then to the top
        // with the system back button (folders.md 10.2).
        inside.tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(inside.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["folderRow"].firstMatch.waitForExistence(timeout: 5))

        // Export: the folder's menu, the options, then the share sheet with the file.
        app.buttons["folderRow"].firstMatch.press(forDuration: 1.2)
        let exportItem = app.buttons["Export…"].firstMatch
        XCTAssertTrue(exportItem.waitForExistence(timeout: 5))
        exportItem.tap()
        let share = app.buttons["exportFolderShare"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let activity = app.otherElements["ActivityListView"]
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        let close = activity.buttons["Close"].firstMatch
        if close.exists { close.tap() } else { activity.swipeDown(velocity: .fast) }
        XCTAssertTrue(activity.waitForNonExistence(timeout: 5))
        // Closing the share sheet can take the export sheet with it; else close that too.
        if share.exists { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(share.waitForNonExistence(timeout: 5))

        // Delete in two steps: the word must match.
        app.buttons["folderRow"].firstMatch.press(forDuration: 1.2)
        let deleteItem = app.buttons["Delete…"].firstMatch
        XCTAssertTrue(deleteItem.waitForExistence(timeout: 5))
        deleteItem.tap()
        let step1 = app.buttons["deleteFolderStep1"].firstMatch
        XCTAssertTrue(step1.waitForExistence(timeout: 5))
        step1.tap()
        let field = app.alerts.firstMatch.textFields.firstMatch  // alert text fields have no identifier
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let confirm = app.buttons["deleteFolderConfirm"].firstMatch
        field.typeText("NOPE")
        XCTAssertFalse(confirm.isEnabled)
        field.clearAndType("delete")
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["No recordings yet"].waitForExistence(timeout: 10))
    }

    /// Folders hidden from the list: a toolbar button opens them.
    @MainActor
    func testHiddenFoldersButton() throws {
        let audio = LaunchTests.fixtures.appending(path: "import_nl.m4a")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: audio.path), "run scripts/dev/make-fixtures.sh")
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--import", audio.path, "-AppleLanguages", "(en)", "-showFoldersInList", "NO"]
        app.launch()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 15))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["importButton"].tap()
        let newFolder = app.buttons["newFolder"]
        XCTAssertTrue(newFolder.waitForExistence(timeout: 5))
        newFolder.tap()
        let name = app.textFields["folderNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Werk")
        app.buttons["saveFolder"].tap()

        // Not in the list; the toolbar button shows the folders.
        XCTAssertFalse(app.buttons["folderRow"].firstMatch.waitForExistence(timeout: 2))
        let button = app.buttons["foldersButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.buttons["folderRow"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["import_nl"].exists)
    }

    /// iPad: a folder pushes in the sidebar; a recording in it opens in the detail column beside it,
    /// and the sidebar's back button returns to the top (folders.md 10.2).
    @MainActor
    func testIPadFolderOpensRecordingBeside() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        let audio = LaunchTests.fixtures.appending(path: "import_nl.m4a")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: audio.path), "run scripts/dev/make-fixtures.sh")
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--import", audio.path, "-AppleLanguages", "(en)", "-showFoldersInList", "YES"]
        // Lying down: list and recording side by side (standing, the sidebar steps aside).
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 15))
        // The list row (a button whose label starts with the title), not the cassette's label.
        let inList = NSPredicate(format: "label BEGINSWITH 'import_nl'")
        let row = app.buttons.matching(inList).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1.2)
        let create = app.buttons["createFolderForRecording"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let name = app.textFields["folderNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Hoofdstuk")
        app.buttons["saveFolder"].tap()
        let folderRow = app.buttons["folderRow"].firstMatch
        XCTAssertTrue(folderRow.waitForExistence(timeout: 5))

        folderRow.tap()
        let inside = app.buttons.matching(inList).firstMatch
        XCTAssertTrue(inside.waitForExistence(timeout: 5))
        inside.tap()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["detailTitle"].label, "import_nl")
        XCTAssertTrue(inside.exists)  // the folder stays in the sidebar beside the player
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "ipad-folder"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.buttons["folderRow"].firstMatch.waitForExistence(timeout: 5))
    }

    /// Select two recordings, move them into a folder, then delete both there with the typed word
    /// (folders.md 10.6).
    @MainActor
    func testSelectMoveAndDeleteSeveral() throws {
        let nl = LaunchTests.fixtures.appending(path: "import_nl.m4a")
        let en = LaunchTests.fixtures.appending(path: "import_en.wav")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: nl.path) && FileManager.default.fileExists(atPath: en.path),
                          "run scripts/dev/make-fixtures.sh")
        let app = XCUIApplication()
        app.launchArguments = ["--reset", "--import", nl.path + "|" + en.path, "-AppleLanguages", "(en)", "-showFoldersInList", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["detailTitle"].waitForExistence(timeout: 20))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["import_nl"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["import_en"].firstMatch.waitForExistence(timeout: 5))

        // A folder to move them into.
        app.buttons["importButton"].tap()
        app.buttons["newFolder"].tap()
        let name = app.textFields["folderNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Werk")
        app.buttons["saveFolder"].tap()
        XCTAssertTrue(app.buttons["folderRow"].firstMatch.waitForExistence(timeout: 5))

        // Select both (long press › Select, then tap the other), Move to Folder › Werk: Select
        // ends, both are in the folder. No Select button in the bar (owner, 8 Dec).
        XCTAssertFalse(app.buttons["selectButton"].exists)
        selectFromMenu(app, "import_nl")  // ticks it
        app.staticTexts["import_en"].firstMatch.tap()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "select"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["moveToFolder"].tap()
        let werk = app.buttons["Werk"].firstMatch
        XCTAssertTrue(werk.waitForExistence(timeout: 5))
        werk.tap()
        XCTAssertTrue(app.staticTexts["import_nl"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["import_en"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["selectDone"].waitForNonExistence(timeout: 5))

        // In the folder: a search while selecting ends Select (nothing hidden stays ticked).
        app.buttons["folderRow"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["import_nl"].firstMatch.waitForExistence(timeout: 5))
        selectFromMenu(app, "import_nl")  // ticks it
        app.swipeDown()  // the search field
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("import_en")
        // Select ended: the bottom bar is the record button again, not Move/Delete.
        XCTAssertTrue(app.buttons["deleteSelected"].waitForNonExistence(timeout: 5))
        search.clearAndType("")
        let close = app.buttons["Close"].firstMatch
        if close.exists { close.tap() } else { app.buttons["Cancel"].firstMatch.tap() }

        // Select both, delete in two steps (a wrong word keeps the button off).
        XCTAssertTrue(app.staticTexts["import_nl"].firstMatch.waitForExistence(timeout: 5))
        selectFromMenu(app, "import_nl")  // ticks it
        app.staticTexts["import_en"].firstMatch.tap()
        app.buttons["deleteSelected"].tap()
        let step1 = app.buttons["deleteManyStep1"].firstMatch
        XCTAssertTrue(step1.waitForExistence(timeout: 5))
        step1.tap()
        let field = app.alerts.firstMatch.textFields.firstMatch  // alert text fields have no identifier
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let confirm = app.buttons["deleteManyConfirm"].firstMatch
        field.typeText("NOPE")
        XCTAssertFalse(confirm.isEnabled)
        field.clearAndType("DELETE")
        XCTAssertTrue(confirm.isEnabled)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["import_nl"].firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["import_en"].firstMatch.waitForNonExistence(timeout: 5))
    }

    /// Long press on a recording's row, then Select in its menu: Select starts with that one ticked.
    @MainActor
    private func selectFromMenu(_ app: XCUIApplication, _ title: String) {
        app.staticTexts[title].firstMatch.press(forDuration: 1.2)
        let select = app.buttons["selectFromMenu"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        select.tap()
        XCTAssertTrue(app.buttons["selectDone"].waitForExistence(timeout: 5))
    }
}

private extension XCUIElement {
    func clearAndType(_ text: String) {
        tap()
        if let value = value as? String, !value.isEmpty {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        typeText(text)
    }
}
