import XCTest

/// First-use audit walk. Each test runs on a fresh install. A missing step is written down and the walk goes on.
final class AuditWalk: XCTestCase {
    let app = XCUIApplication()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    var out: String { ProcessInfo.processInfo.environment["AUDIT_OUT"] ?? "/tmp/overlap-audit" }
    var step = 0
    var journey = ""

    override func setUp() { continueAfterFailure = true }

    func start(_ name: String, meetings: Bool = false) {
        journey = name
        app.launchEnvironment["TZ"] = "America/New_York"
        if meetings { app.launchEnvironment["AUDIT_MEETINGS"] = "1" }
        if let size = ProcessInfo.processInfo.environment["AUDIT_TEXT"], !size.isEmpty {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launch()
        sleep(3)
    }

    func note(_ s: String) {
        let line = "\(journey) \(step): \(s)\n"
        let url = URL(fileURLWithPath: out + "/notes.txt")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
        else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }

    func shot(_ name: String) {
        step += 1
        usleep(700_000)
        let f = String(format: "%@-%02d-%@.png", journey, step, name)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out + "/" + f))
        note("shot \(name)")
    }

    @discardableResult
    func tap(_ e: XCUIElement, _ what: String, wait: TimeInterval = 5) -> Bool {
        guard e.waitForExistence(timeout: wait) else { note("MISSING \(what)"); return false }
        if e.isHittable { e.tap() } else { note("not hittable: \(what)"); e.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap() }
        return true
    }

    func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }
    func containing(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func type(_ field: XCUIElement, _ text: String, _ what: String) {
        guard tap(field, what) else { return }
        field.typeText(text)
    }

    var cityField: XCUIElement { app.textFields["City or zone, like Stuttgart or CET"].firstMatch }

    /// Scrolls the form in small steps until the city field is clear of the keyboard.
    func reachCity() {
        for _ in 0..<6 {
            let kb = app.keyboards.firstMatch
            let bottom = kb.exists ? kb.frame.minY : app.windows.firstMatch.frame.maxY
            if cityField.exists, cityField.frame.maxY < bottom - 10, cityField.frame.minY > 110 { return }
            let a = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.42))
            a.press(forDuration: 0.05, thenDragTo: a.withOffset(.init(dx: 0, dy: -110)))
            usleep(600_000)
        }
        note("city field not reached")
    }

    func fillPerson(_ name: String, _ city: String, pick: String? = nil, shots: String? = nil) {
        type(app.textFields["Name"].firstMatch, name, "Name field")
        if let shots { shot(shots + "-name") }
        reachCity()
        type(cityField, city, "city field")
        if let shots { shot(shots + "-city") }
        let choice = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", pick ?? city)).firstMatch
        tap(choice, "city choice \(city)")
        if let shots { shot(shots + "-picked") }
        note("Save enabled: \(button("Save").isEnabled)")
        tap(button("Save"), "Save")
        sleep(1)
    }

    /// The only on-screen way to add a second person: Teams menu, Edit, Add someone new.
    func openTeamEditor(_ team: String = "My team") {
        tap(button("Teams"), "Teams menu")
        sleep(1)
        shot("teams-menu")
        tap(button("Edit \(team)"), "Edit \(team)")
        sleep(1)
    }

    func dragRuler(_ dx: CGFloat) {
        let w = app.windows.firstMatch.frame
        let y = button("Copy times").frame.minY - 50
        let a = app.coordinate(withNormalizedOffset: .zero).withOffset(.init(dx: w.width * 0.75, dy: y))
        a.press(forDuration: 0.05, thenDragTo: a.withOffset(.init(dx: dx, dy: 0)))
        sleep(2)
    }

    // 1. By hand, start to finish: add three people, try a time, set a time in their zone, copy.
    func testA_ByHand() {
        start("A")
        shot("first-screen")
        tap(button("Add someone new"), "Add someone new")
        shot("add-person-empty")
        fillPerson("Alex Reed", "London", shots: "alex")
        shot("one-person-right-after")
        sleep(5)
        shot("one-person-settled")
        note("Visible buttons: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        openTeamEditor()
        shot("team-editor")
        tap(button("Add someone new"), "Add someone new in editor")
        fillPerson("Yuki Sato", "Tokyo")
        tap(button("Add someone new"), "Add someone new in editor")
        fillPerson("Maria Lopez", "Los Angeles")
        shot("team-editor-three")
        tap(button("Done"), "Done")
        sleep(1)
        shot("three-people")
        dragRuler(-200)
        shot("ruler-dragged")
        // Tap a row's time, where the person sees it.
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maria'")).firstMatch
        if row.waitForExistence(timeout: 3) {
            row.coordinate(withNormalizedOffset: .init(dx: 0.85, dy: 0.4)).tap(); sleep(1); shot("tapped-their-time")
            dragRuler(-120); shot("set-in-their-zone")
            row.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.3)).tap(); sleep(1); shot("tapped-their-name")
        } else { note("MISSING Maria row") }
        tap(button("Copy times"), "Copy times"); shot("copied")
        tap(button("Back to now"), "Now"); shot("back-to-now")
        tap(button("Settings"), "Settings"); shot("settings")
        app.swipeUp(); shot("settings-lower")
        tap(button("Done"), "Done")
        tap(button("Teams"), "Teams menu")
        tap(button("New team"), "New team"); sleep(2); shot("new-team-limit")
    }

    // 2. A place the search doesn't know, and a place typed but not picked.
    func testB_CityNotFound() {
        start("B")
        tap(button("Add someone new"), "Add someone new")
        type(app.textFields["Name"].firstMatch, "Rosa Marti", "Name field")
        reachCity()
        let f = cityField
        guard tap(f, "city field") else { return }
        var typed = ""
        for city in ["Barcelona", "India", "Texas", "Zzyzx", "Milwaukee"] {
            // Typing goes to the focused field; its placeholder is gone once it holds text.
            if !app.keyboards.firstMatch.exists { note("keyboard was gone before \(city)"); tap(app.textFields.matching(NSPredicate(format: "value == %@", typed)).firstMatch, "field again"); usleep(500_000) }
            app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count) + city)
            typed = city
            note("keyboard after \(city): \(app.keyboards.firstMatch.exists)")
            shot("search-\(city)")
            note("\(city): Save enabled \(button("Save").isEnabled)")
        }
        tap(button("Save"), "Save while not picked")
        shot("save-tapped-not-picked")
    }

    // 3. Calendar refused.
    func testC_CalendarDenied() {
        start("C")
        tap(button("Start from a meeting"), "Start from a meeting"); shot("why-calendar")
        tap(button("Continue"), "Continue"); sleep(2); shot("system-prompt")
        note("Prompt buttons: " + springboard.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        tap(springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch, "Don't Allow")
        sleep(2); shot("after-deny")
        tap(button("Add people yourself"), "Add people yourself"); sleep(2); shot("by-hand-after-deny")
    }

    // 4. Calendar allowed, nothing useful in it (a personal calendar).
    func testD_CalendarEmpty() {
        start("D")
        tap(button("Start from a meeting"), "Start from a meeting")
        tap(button("Continue"), "Continue"); sleep(2)
        tap(springboard.buttons["Allow Full Access"].firstMatch, "Allow Full Access"); sleep(2); shot("no-meetings")
        tap(button("Add someone new"), "Add someone new"); sleep(2); shot("by-hand-from-empty")
    }

    // 5. The main promise: start from a meeting.
    func testE_FromMeeting() {
        start("E", meetings: true)
        tap(button("Start from a meeting"), "Start from a meeting")
        tap(button("Continue"), "Continue"); sleep(2)
        tap(springboard.buttons["Allow Full Access"].firstMatch, "Allow Full Access"); sleep(2); shot("pick-meeting")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Platform Weekly'")).firstMatch, "Platform Weekly Sync"); sleep(1); shot("who")
        tap(app.buttons.matching(NSPredicate(format: "label MATCHES 'Add [0-9]+ .*'")).firstMatch, "Add n people"); sleep(1); shot("zones")
        // Priya's own invites say Asia/Kolkata. Does Other start there?
        app.swipeUp(); sleep(1); shot("zones-lower")
        tap(app.buttons.matching(identifier: "Other").element(boundBy: max(0, app.buttons.matching(identifier: "Other").count - 1)), "last Other"); sleep(1); shot("zones-other")
        tap(button("Cancel"), "Cancel"); sleep(1)
        tap(button("Done"), "Done with people unplaced"); sleep(2); shot("clock-after-setup")
        sleep(5); shot("clock-settled")
        note("Visible buttons: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'time zone'")).firstMatch, "need a time zone"); sleep(1)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Set all'")).firstMatch, "Set all"); sleep(1); shot("set-all")
        tap(button("Done"), "Done"); sleep(1); shot("everyone-placed")
    }

    // 6. A team in your own time zone: does the screen still mean anything?
    func testF_SameZone() {
        start("F")
        tap(button("Add someone new"), "Add someone new")
        fillPerson("Chris Hall", "Boston")
        sleep(5); shot("same-zone-only")
        openTeamEditor()
        tap(button("Add someone new"), "Add someone new in editor")
        fillPerson("Yuki Sato", "Tokyo")
        tap(button("Done"), "Done"); sleep(1); shot("no-shared-hours")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day:'")).firstMatch, "Day picker"); sleep(1); shot("day-picker")
    }

    // Short pass for a small phone and for very large text.
    func testG_Core() {
        start("G")
        shot("first-screen")
        tap(button("Add someone new"), "Add someone new")
        fillPerson("Alex Reed", "London", shots: "alex")
        sleep(5); shot("one-person")
        openTeamEditor(); shot("team-editor")
        tap(button("Add someone new"), "Add someone new in editor")
        fillPerson("Yuki Sato", "Tokyo")
        tap(button("Done"), "Done"); sleep(1); shot("two-people")
    }

    // Change someone's city by typing, and press Save without tapping the match.
    func testH_EditCityTypedOnly() {
        start("H")
        tap(button("Add someone new"), "Add someone new")
        fillPerson("Alex Reed", "London")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Alex'")).firstMatch
        tap(row, "Alex row")
        sleep(1)
        shot("row-open")
        // The person's line inside the open row, just above your card.
        row.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.83)).tap()
        sleep(2)
        shot("edit-open")
        let field = app.textFields.matching(NSPredicate(format: "value == 'London'")).firstMatch
        guard tap(field, "city field with London") else { return }
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "Tokyo")
        shot("typed-tokyo")
        note("Save enabled: \(button("Save").isEnabled)")
        tap(button("Save"), "Save"); sleep(2)
        shot("after-save")
        note("Rows: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
    }

    /// Can a person reach the buttons on the first screen and the two calendar steps at this text size?
    func testI_LargeTextStart() {
        start("I")
        func reach(_ label: String) {
            let b = button(label), w = app.windows.firstMatch.frame
            note("\(label): exists \(b.exists), hittable \(b.exists && b.isHittable), frame \(b.exists ? "\(b.frame)" : "-"), window \(w)")
        }
        shot("first-screen"); reach("Start from a meeting"); reach("Add someone new")
        app.swipeUp(); shot("first-screen-swiped"); reach("Start from a meeting"); reach("Add someone new")
        app.swipeDown()
        tap(button("Start from a meeting"), "Start from a meeting"); sleep(1)
        shot("why-calendar"); reach("Continue"); reach("Add people yourself")
        tap(button("Continue"), "Continue"); sleep(3)
        tap(springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch, "Don't Allow"); sleep(2)
        shot("calendar-off"); reach("Open Settings"); reach("Add people yourself")
    }

    // After the first person, add the second from the main screen.
    func testJ_AddSecondFromMain() {
        start("J")
        tap(button("Add someone new"), "Add someone new")
        fillPerson("Alex Reed", "London"); sleep(5); shot("one-person")
        let add = button("Add someone new")
        note("Add on main: exists \(add.exists), hittable \(add.exists && add.isHittable)")
        tap(add, "Add someone new on main")
        fillPerson("Rosa Marti", "Barcelona"); shot("two-people")
        note("Rows: " + app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | "))
    }
}
