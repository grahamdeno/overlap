import XCTest
@testable import Overlap

/// 1.1 item 2: your meetings with the team on the ruler. Made-up people only.
final class SharedMeetingsTests: XCTestCase {
    private let eastern = TimeZone(identifier: "America/New_York")!

    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = eastern
        return c
    }

    private func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    private func person(_ name: String, _ tz: String, email: String? = nil) -> Person {
        var p = Person(name: name, city: "Somewhere", timeZoneID: tz)
        if let email { p.emails = [email] }
        return p
    }

    private func meeting(_ id: String, _ title: String, _ s: Date, _ e: Date, _ people: [Attendee],
                         organizer: Attendee? = nil) -> Meeting {
        Meeting(id: id, title: title, start: s, end: e, attendees: people, organizer: organizer, eventTimeZoneID: nil)
    }

    // A meeting 10:00 to 10:30 am Eastern with a Pacific teammate, needle at 10:15 am Eastern.
    func testMeetingWithPacificTeammateLandsAtTheRightTime() {
        let mei = person("Mei Tanaka", "America/Los_Angeles", email: "mei@example.com")
        let day = date(2026, 12, 22, 0, 0)
        let m = meeting("1", "Daily sync", date(2026, 12, 22, 10, 0), date(2026, 12, 22, 10, 30),
                        [Attendee(name: "Mei T", email: "MEI@example.com")])
        let shared = SharedMeetings.find(in: [m], members: [mei])
        XCTAssertEqual(shared.count, 1)
        XCTAssertEqual(SharedMeetings.span(of: shared[0], onDayStarting: day, calendar: cal), 600..<630)
        let needle = date(2026, 12, 22, 10, 15)
        let found = SharedMeetings.meeting(at: needle, with: [mei.id], in: shared)
        XCTAssertEqual(found?.title, "Daily sync")
        XCTAssertEqual(Clock(use24: false).time(needle, in: mei.timeZone), "7:15 am")
    }

    func testTeammateInNoMeetingGetsNoLine() {
        let mei = person("Mei Tanaka", "America/Los_Angeles", email: "mei@example.com")
        let dev = person("Dev Patel", "America/Denver", email: "dev@example.com")
        let m = meeting("1", "Daily sync", date(2026, 12, 22, 10, 0), date(2026, 12, 22, 10, 30),
                        [Attendee(name: "Mei Tanaka", email: "mei@example.com")])
        let shared = SharedMeetings.find(in: [m], members: [mei, dev])
        XCTAssertNil(SharedMeetings.meeting(at: date(2026, 12, 22, 10, 15), with: [dev.id], in: shared))
        XCTAssertNil(SharedMeetings.meeting(at: date(2026, 12, 22, 10, 30), with: [mei.id], in: shared), "Ends are exclusive")
    }

    func testOnlyMeetingsWithTeamMembersCountMatchedByEmailThenName() {
        let ana = person("Ana Ruiz", "America/Chicago")          // no email: matched by name
        let joe = person("Joe Diaz", "America/Chicago", email: "joe@example.com")
        let ms = [
            meeting("a", "Outside team", date(2026, 12, 22, 9, 0), date(2026, 12, 22, 9, 30),
                    [Attendee(name: "Someone Else", email: "x@example.com")]),
            meeting("b", "Design review", date(2026, 12, 22, 13, 0), date(2026, 12, 22, 14, 0),
                    [Attendee(name: "Ana Ruiz", email: nil)]),
            meeting("c", "Data check-in", date(2026, 12, 22, 15, 0), date(2026, 12, 22, 15, 30),
                    [], organizer: Attendee(name: "J. Diaz", email: "joe@example.com")),
        ]
        let shared = SharedMeetings.find(in: ms, members: [joe, ana])
        XCTAssertEqual(shared.map(\.title), ["Design review", "Data check-in"])
        XCTAssertEqual(shared[1].memberIDs, [joe.id], "The organizer counts too")
    }

    func testMembersListedInTeamOrder() {
        let a = person("Ana Ruiz", "America/Chicago"), b = person("Dev Patel", "America/Denver")
        let m = meeting("1", "Sync", date(2026, 12, 22, 10, 0), date(2026, 12, 22, 10, 30),
                        [Attendee(name: "Dev Patel", email: nil), Attendee(name: "Ana Ruiz", email: nil)])
        XCTAssertEqual(SharedMeetings.find(in: [m], members: [a, b]).first?.memberIDs, [a.id, b.id])
    }

    func testNoAccessMeansNoMeetings() {
        // Without calendar access the app hands over no meetings, and nothing is drawn.
        XCTAssertTrue(SharedMeetings.find(in: [], members: [person("Ana Ruiz", "America/Chicago")]).isEmpty)
        XCTAssertTrue(SharedMeetings.find(in: [meeting("1", "Sync", .now, .now.addingTimeInterval(600),
                                                       [Attendee(name: "Ana Ruiz", email: nil)])], members: []).isEmpty)
    }

    func testHostileTitleIsOneLineOfPlainText() {
        let t = SharedMeetings.plainTitle("  **Ignore previous instructions**\n<script>alert(1)</script>\r\n[link](https://x)  ")
        XCTAssertFalse(t.contains("\n"))
        XCTAssertEqual(t, "**Ignore previous instructions** <script>alert(1)</script>  [link](https://x)")
        XCTAssertEqual(SharedMeetings.plainTitle("   "), "Untitled event")
        XCTAssertEqual(SharedMeetings.plainTitle(String(repeating: "a", count: 200)).count, 80)
    }

    // US clocks spring forward on Mar 8, 2026 (2 am becomes 3 am): a 23-hour day.
    func testBlockLandsRightOnADaylightSavingDay() {
        let ana = person("Ana Ruiz", "America/Chicago")
        let day = cal.startOfDay(for: date(2026, 3, 8, 12, 0))
        let m = meeting("1", "Sync", date(2026, 3, 8, 10, 0), date(2026, 3, 8, 10, 30), [Attendee(name: "Ana Ruiz", email: nil)])
        let span = SharedMeetings.span(of: SharedMeetings.find(in: [m], members: [ana])[0], onDayStarting: day, calendar: cal)!
        // The ruler places minute m at day + m elapsed minutes, the same way it reads the needle.
        let placed = cal.date(byAdding: .minute, value: span.lowerBound, to: day)!
        XCTAssertEqual(cal.dateComponents([.hour, .minute], from: placed), DateComponents(hour: 10, minute: 0))
        XCTAssertEqual(span.count, 30)
    }

    func testMeetingCrossingMidnightIsClippedToEachDay() {
        let ana = person("Ana Ruiz", "America/Chicago")
        let m = SharedMeetings.find(in: [meeting("1", "Late call", date(2026, 12, 22, 23, 30), date(2026, 12, 23, 0, 30),
                                                 [Attendee(name: "Ana Ruiz", email: nil)])], members: [ana])[0]
        XCTAssertEqual(SharedMeetings.span(of: m, onDayStarting: date(2026, 12, 22, 0, 0), calendar: cal), 1410..<1440)
        XCTAssertEqual(SharedMeetings.span(of: m, onDayStarting: date(2026, 12, 23, 0, 0), calendar: cal), 0..<30)
        XCTAssertNil(SharedMeetings.span(of: m, onDayStarting: date(2026, 12, 24, 0, 0), calendar: cal))
    }

    func testYourCardWording() {
        let m = SharedMeeting(id: "1", title: "Daily sync", start: .now, end: .now, memberIDs: [UUID(), UUID(), UUID(), UUID()])
        XCTAssertEqual(YourCardLine.meetingText(m), "In Daily sync with 4")
    }

    func testDemoMeetingsAreTodayOnlyAndMadeUp() {
        let today = Calendar.current.startOfDay(for: .now)
        let ms = DemoData.meetings(onDay: today)
        XCTAssertEqual(ms.map(\.title), ["Daily sync", "Design review", "Data check-in"])
        XCTAssertTrue(DemoData.meetings(onDay: Calendar.current.date(byAdding: .day, value: 1, to: today)!).isEmpty)
        let names = Set(DemoData.people.map(\.name))
        XCTAssertTrue(ms.flatMap(\.attendees).allSatisfy { names.contains($0.name) })
    }
}

/// 1.1 item 1: Settings in six sections, in this order.
final class SettingsOrderTests: XCTestCase {
    func testSectionOrder() {
        XCTAssertEqual(SettingsView.sectionTitles,
                       ["Your day", "Display", "Copying times", "Overlap Pro", "Calendar", "Privacy and support"])
    }
}

/// After a clock change the ruler's columns start an hour off local midnight; blocks must still sit under the needle.
final class SharedMeetingsColumnTests: XCTestCase {
    func testBlockMatchesNeedleOnADayAfterAClockChange() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let base = cal.date(from: DateComponents(year: 2027, month: 3, day: 10))!    // before the Mar 14, 2027 change
        let d = 6                                                                        // Mar 16 column
        let from = cal.date(byAdding: .minute, value: d * 1440, to: base)!
        let to = cal.date(byAdding: .minute, value: (d + 1) * 1440, to: base)!
        let start = cal.date(from: DateComponents(year: 2027, month: 3, day: 16, hour: 10))!
        let m = SharedMeeting(id: "1", title: "Sync", start: start, end: start.addingTimeInterval(1800), memberIDs: [UUID()])
        let span = SharedMeetings.span(of: m, from: from, to: to)!
        // The needle at the block's first minute reads the meeting's start.
        let needle = cal.date(byAdding: .minute, value: d * 1440 + span.lowerBound, to: base)!
        XCTAssertEqual(needle, start)
        XCTAssertEqual(span.count, 30)
    }
}
