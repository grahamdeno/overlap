import XCTest

final class FirstUseAuditTests: XCTestCase {
    private var app: XCUIApplication!
    private var shotPrefix = ""

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        if let tz = ProcessInfo.processInfo.environment["AUDIT_PREFIX"] {
            shotPrefix = tz + "_"
        }
        if let cs = ProcessInfo.processInfo.environment["AUDIT_CONTENT_SIZE"], !cs.isEmpty {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", cs]
        }
        // NEVER pass -OverlapDemo: we always test from a genuine fresh install.
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = shotPrefix + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func wait(_ seconds: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func tapIfExists(_ el: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        if el.waitForExistence(timeout: timeout) {
            el.tap()
            return true
        }
        return false
    }

    private func typeInto(_ field: XCUIElement, text: String, clearFirst: Bool = false) {
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Missing text field")
        field.tap()
        wait(0.3)
        if clearFirst, let existing = field.value as? String, !existing.isEmpty {
            let deleteString = String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 2)
            field.typeText(deleteString)
            wait(0.2)
        }
        field.typeText(text)
        wait(0.4)
    }

    private func addPersonInEditor(name: String, citySearch: String, pickPrefix: String, nickname: String? = nil, takeShot: String? = nil) {
        let nameField = app.textFields["Name"]
        typeInto(nameField, text: name)
        if let nickname {
            let nickField = app.textFields["Nickname"]
            if nickField.waitForExistence(timeout: 2) {
                typeInto(nickField, text: nickname)
            }
        }
        let cityField = app.textFields["City or zone, like Stuttgart or CET"]
        typeInto(cityField, text: citySearch)
        wait(0.5)
        let match = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", pickPrefix)).firstMatch
        if match.waitForExistence(timeout: 3) {
            match.tap()
            wait(0.4)
        }
        if let takeShot {
            shot(takeShot)
        }
        let saveBtn = app.navigationBars.buttons["Save"]
        if saveBtn.waitForExistence(timeout: 3) && saveBtn.isEnabled {
            saveBtn.tap()
            wait(0.7)
        }
    }

    private func openEditTeam() {
        let teamsBtn = app.buttons["Teams"]
        XCTAssertTrue(teamsBtn.waitForExistence(timeout: 5), "Teams button not found")
        teamsBtn.tap()
        wait(0.5)
        let editBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit '")).firstMatch
        XCTAssertTrue(editBtn.waitForExistence(timeout: 3), "Edit team menu item not found")
        editBtn.tap()
        wait(0.6)
    }

    // MARK: - Journey 1: First screen
    func testJourney1_FirstScreen() {
        app.launch()
        _ = app.staticTexts["See your team's time next to yours"].waitForExistence(timeout: 8)
        wait(1.0)
        shot("j1_01_first_screen")

        // What happens if a new user taps Copy times on the empty first screen?
        if tapIfExists(app.buttons["Copy times"], timeout: 3) {
            wait(0.5)
            shot("j1_02_copy_on_empty")
            wait(2.2)
        }

        // Open Teams menu on empty screen
        if tapIfExists(app.buttons["Teams"], timeout: 3) {
            wait(0.5)
            shot("j1_03_teams_menu_empty")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
            wait(0.4)
        }
    }

    // MARK: - Journey 2: Add coworkers by hand in several cities/countries
    func testJourney2_AddCoworkersByHand() {
        app.launch()
        _ = app.buttons["Add someone new"].waitForExistence(timeout: 8)
        wait(0.6)

        // Tap Add someone new from empty state
        app.buttons["Add someone new"].tap()
        wait(0.6)
        shot("j2_01_add_person_empty")

        // Test searching by country name ("Japan") and a non-listed major city ("Barcelona")
        let cityField = app.textFields["City or zone, like Stuttgart or CET"]
        typeInto(cityField, text: "Japan")
        wait(0.5)
        shot("j2_02_search_country_japan")

        typeInto(cityField, text: "Barcelona", clearFirst: true)
        wait(0.5)
        shot("j2_03_search_barcelona")

        // Now add Tokyo
        typeInto(cityField, text: "Tokyo", clearFirst: true)
        wait(0.4)
        let tokyoMatch = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tokyo'")).firstMatch
        if tokyoMatch.waitForExistence(timeout: 3) { tokyoMatch.tap() }
        wait(0.3)
        typeInto(app.textFields["Name"], text: "Kenji Sato")
        shot("j2_04_filled_tokyo")
        app.navigationBars.buttons["Save"].tap()
        wait(1.2)
        shot("j2_05_after_first_person")

        // Add more coworkers via Teams -> Edit My team -> Add someone new
        openEditTeam()
        shot("j2_06_team_editor_to_add_more")

        let coworkers: [(String, String, String)] = [
            ("Emma Clarke", "London", "London"),
            ("Priya Nair", "Bangalore", "Bangalore"),
            ("Lucas Silva", "São Paulo", "Sao Paulo"),
            ("Liam O'Connor", "Sydney", "Sydney"),
            ("Hannah Weber", "Berlin", "Berlin"),
            ("Sam Taylor", "New York", "New York")
        ]
        for (name, search, pick) in coworkers {
            if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
                wait(0.5)
                addPersonInEditor(name: name, citySearch: search, pickPrefix: pick)
            }
        }
        shot("j2_07_team_editor_filled")
        if tapIfExists(app.navigationBars.buttons["Done"], timeout: 3) {
            wait(1.0)
        }
        shot("j2_08_clock_with_global_team")
    }

    // MARK: - Journey 3a: Start from a meeting (refused)
    func testJourney3a_CalendarRefused() {
        app.launch()
        _ = app.buttons["Start from a meeting"].waitForExistence(timeout: 8)
        wait(0.6)
        app.buttons["Start from a meeting"].tap()
        wait(0.7)
        shot("j3a_01_reason_sheet")

        if tapIfExists(app.buttons["Continue"], timeout: 4) {
            wait(1.2)
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let alert = springboard.alerts.firstMatch
            if alert.waitForExistence(timeout: 5) {
                shot("j3a_02_system_permission_alert")
                let dontAllowCurly = alert.buttons["Don\u{2019}t Allow"]
                let dontAllowStraight = alert.buttons["Don't Allow"]
                if dontAllowCurly.exists {
                    dontAllowCurly.tap()
                } else if dontAllowStraight.exists {
                    dontAllowStraight.tap()
                } else {
                    alert.buttons.element(boundBy: 0).tap()
                }
            }
            wait(1.0)
            shot("j3a_03_calendar_off_sheet")
        }

        if tapIfExists(app.buttons["Add people yourself"], timeout: 4) {
            wait(0.8)
            shot("j3a_04_fallback_add_person")
        }
    }

    // MARK: - Journey 3b: Start from a meeting (allowed, nothing useful in calendar)
    func testJourney3b_CalendarAllowedEmpty() {
        app.launch()
        _ = app.buttons["Start from a meeting"].waitForExistence(timeout: 8)
        wait(0.6)
        app.buttons["Start from a meeting"].tap()
        wait(1.0)
        shot("j3b_01_allowed_no_meetings")

        if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
            wait(0.8)
            shot("j3b_02_allowed_empty_add_by_hand")
        }
    }

    // MARK: - Journey 4: Find a time that works for everyone, then send it
    func testJourney4_FindTimeAndSend() {
        app.launch()
        _ = app.buttons["Add someone new"].waitForExistence(timeout: 8)

        // First add London, Los Angeles, Berlin (which share working hours with New York)
        app.buttons["Add someone new"].tap()
        wait(0.5)
        addPersonInEditor(name: "Emma Clarke", citySearch: "London", pickPrefix: "London")

        openEditTeam()
        for (name, search, pick) in [("Maya Patel", "Los Angeles", "Los Angeles"), ("Hannah Weber", "Berlin", "Berlin")] {
            if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
                wait(0.5)
                addPersonInEditor(name: name, citySearch: search, pickPrefix: pick)
            }
        }
        _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 3)
        wait(1.2)
        shot("j4_01_shared_hours_clock")

        // Scrub the ruler to find a shared time
        let ruler = app.otherElements["Time"]
        if ruler.waitForExistence(timeout: 4) {
            let start = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
            let end = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end)
            wait(0.8)
            shot("j4_02_after_scrubbing_ruler")
        }

        // Tap Copy times
        if tapIfExists(app.buttons["Copy times"], timeout: 3) {
            wait(0.3)
            shot("j4_03_copied_times_preview")
            wait(2.2)
        }

        // Tap Now to return
        if tapIfExists(app.buttons["Back to now"], timeout: 3) {
            wait(0.8)
            shot("j4_04_back_to_now")
        }

        // Open date picker
        let dayBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day:'")).firstMatch
        if tapIfExists(dayBtn, timeout: 3) {
            wait(0.6)
            shot("j4_05_day_picker")
            _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 2)
            wait(0.4)
        }
    }

    // MARK: - Journey 5: Set a time in a coworker's zone, then get back to your own
    func testJourney5_CoworkerZoneAndBack() {
        app.launch()
        _ = app.buttons["Add someone new"].waitForExistence(timeout: 8)
        app.buttons["Add someone new"].tap()
        wait(0.5)
        addPersonInEditor(name: "Maya Patel", citySearch: "Los Angeles", pickPrefix: "Los Angeles")

        openEditTeam()
        if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
            wait(0.5)
            addPersonInEditor(name: "Emma Clarke", citySearch: "London", pickPrefix: "London")
        }
        _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 3)
        wait(1.0)
        shot("j5_01_before_setting_zone")

        // Tap right side (time) of Maya's Pacific row
        let pacificRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Maya'")).firstMatch
        if pacificRow.waitForExistence(timeout: 4) {
            pacificRow.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
            wait(0.8)
            shot("j5_02_setting_pacific_time")
        }

        // Scrub the ruler while setting in Pacific time
        let ruler = app.otherElements["Time"]
        if ruler.waitForExistence(timeout: 4) {
            let start = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.70, dy: 0.5))
            let end = ruler.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end)
            wait(0.8)
            shot("j5_03_scrubbed_in_pacific")
        }

        // Tap "You" card to switch back to your own zone
        let youCard = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'You.'")).firstMatch
        if youCard.waitForExistence(timeout: 4) {
            youCard.tap()
            wait(0.8)
            shot("j5_04_back_to_your_zone")
        }
    }

    // MARK: - Journey 6: Change or remove a person, and change the team
    func testJourney6_EditRemovePersonAndTeam() {
        app.launch()
        _ = app.buttons["Add someone new"].waitForExistence(timeout: 8)
        app.buttons["Add someone new"].tap()
        wait(0.5)
        addPersonInEditor(name: "Emma Clarke", citySearch: "London", pickPrefix: "London")

        openEditTeam()
        if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
            wait(0.5)
            addPersonInEditor(name: "Kenji Sato", citySearch: "Tokyo", pickPrefix: "Tokyo")
        }
        _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 3)
        wait(1.0)

        // Expand Emma's row by tapping the left side
        let emmaRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Emma'")).firstMatch
        if emmaRow.waitForExistence(timeout: 4) {
            emmaRow.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
            wait(0.6)
            shot("j6_01_expanded_row")

            // Tap Emma's NameLine at the bottom of the expanded row to edit
            emmaRow.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.85)).tap()
            wait(0.7)
            shot("j6_02_edit_person")
        }

        // Change nickname and save
        let nickField = app.textFields["Nickname"]
        if nickField.waitForExistence(timeout: 3) {
            typeInto(nickField, text: "Em")
            if tapIfExists(app.navigationBars.buttons["Save"], timeout: 3) {
                wait(0.8)
                shot("j6_03_after_edit_person")
            }
        }

        // Open Team editor: rename team & remove a person
        openEditTeam()
        let teamNameField = app.textFields["Team name"]
        if teamNameField.waitForExistence(timeout: 3) {
            typeInto(teamNameField, text: "Core Eng", clearFirst: true)
            wait(0.4)
        }
        let removeBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remove '")).firstMatch
        if tapIfExists(removeBtn, timeout: 3) {
            wait(0.5)
            shot("j6_04_team_editor_undo_bar")
        }
        _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 3)
        wait(0.8)
        shot("j6_05_renamed_team_after_remove")

        // Also delete the remaining person permanently via PersonEditor
        let kenjiRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Kenji' OR label CONTAINS 'Em'")).firstMatch
        if kenjiRow.waitForExistence(timeout: 4) {
            kenjiRow.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).tap()
            wait(0.5)
            kenjiRow.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.85)).tap()
            wait(0.6)
            app.swipeUp()
            wait(0.4)
            let delBtn = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete '")).firstMatch
            if tapIfExists(delBtn, timeout: 3) {
                wait(0.5)
                shot("j6_06_delete_confirm")
                if tapIfExists(app.buttons["Delete"], timeout: 3) {
                    wait(0.8)
                    shot("j6_07_after_delete_person")
                }
            }
        }
    }

    // MARK: - Journey 7: Free limit and Overlap Pro
    func testJourney7_FreeLimitAndPro() {
        app.launch()
        _ = app.buttons["Teams"].waitForExistence(timeout: 8)
        wait(0.6)

        // Hit free limit: Teams -> New team
        app.buttons["Teams"].tap()
        wait(0.5)
        if tapIfExists(app.buttons["New team"], timeout: 3) {
            wait(0.8)
            shot("j7_01_pro_sheet_new_team")
            _ = tapIfExists(app.buttons["Close"], timeout: 3)
            wait(0.5)
        }

        // Hit free limit: Choose a picture
        if tapIfExists(app.buttons["Add someone new"], timeout: 3) {
            wait(0.5)
            if tapIfExists(app.buttons["Choose a picture"], timeout: 3) {
                wait(0.8)
                shot("j7_02_pro_sheet_picture")
                _ = tapIfExists(app.buttons["Close"], timeout: 3)
                wait(0.4)
            }
            _ = tapIfExists(app.navigationBars.buttons["Cancel"], timeout: 3)
            wait(0.4)
        }

        // Open Settings and check Overlap Pro section
        if tapIfExists(app.buttons["Settings"], timeout: 3) {
            wait(0.6)
            shot("j7_03_settings_top")
            app.swipeUp()
            wait(0.5)
            shot("j7_04_settings_bottom")
            if tapIfExists(app.buttons["Overlap Pro"], timeout: 3) {
                wait(0.8)
                shot("j7_05_pro_sheet_settings")
                _ = tapIfExists(app.buttons["Close"], timeout: 3)
            }
        }
    }

    // MARK: - Journey 8: Small iPhone + Very Large Text (Journeys 1 & 2 + Calendar Reason + ProSheet)
    func testJourney8_SmallPhoneAndLargeText() {
        app.launch()
        wait(1.2)
        shot("j8_01_first_screen_small_ax3")

        // Check Start from a meeting reason sheet at AX3
        let startMeeting = app.buttons["Start from a meeting"]
        if startMeeting.waitForExistence(timeout: 4) && startMeeting.isHittable {
            startMeeting.tap()
            wait(0.8)
            shot("j8_02_calendar_reason_small_ax3")
            _ = tapIfExists(app.navigationBars.buttons["Cancel"], timeout: 3)
            wait(0.6)
        }

        // Check ProSheet at AX3 via Teams -> New team
        if tapIfExists(app.buttons["Teams"], timeout: 4) {
            wait(0.5)
            if tapIfExists(app.buttons["New team"], timeout: 3) {
                wait(0.8)
                shot("j8_03_pro_sheet_small_ax3")
                _ = tapIfExists(app.buttons["Close"], timeout: 3)
                wait(0.5)
            }
        }

        // Journey 2 on small iPhone + AX3: Add coworkers by hand
        let addBtn = app.buttons["Add someone new"]
        if addBtn.waitForExistence(timeout: 4) && addBtn.isHittable {
            addBtn.tap()
            wait(0.7)
            shot("j8_04_add_person_small_ax3")
            addPersonInEditor(name: "Emma Clarke", citySearch: "London", pickPrefix: "London", takeShot: "j8_05_add_person_filled_small_ax3")
            wait(1.0)
            shot("j8_06_clock_one_person_small_ax3")
        } else {
            // If Add someone new wasn't hittable on the empty screen, try via Teams -> Edit My team
            shot("j8_04_add_btn_not_hittable_small_ax3")
            openEditTeam()
            shot("j8_05_team_editor_small_ax3")
            if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
                wait(0.6)
                addPersonInEditor(name: "Emma Clarke", citySearch: "London", pickPrefix: "London")
            }
            _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 3)
            wait(1.0)
            shot("j8_06_clock_one_person_small_ax3")
        }

        // Add a second coworker (Tokyo) and inspect clock at AX3
        openEditTeam()
        if tapIfExists(app.buttons["Add someone new"], timeout: 4) {
            wait(0.5)
            addPersonInEditor(name: "Kenji Sato", citySearch: "Tokyo", pickPrefix: "Tokyo")
        }
        _ = tapIfExists(app.navigationBars.buttons["Done"], timeout: 3)
        wait(1.0)
        shot("j8_07_clock_two_people_small_ax3")
    }
}
