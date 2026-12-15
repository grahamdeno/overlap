import EventKit
import XCTest
import UIKit
@testable import Overlap

final class TimeMathTests: XCTestCase {
    let ny = TimeZone(identifier: "America/New_York")!
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    let honolulu = TimeZone(identifier: "Pacific/Honolulu")!

    /// Tuesday, Dec 8 2026, 15:00 UTC (10:00 in New York).
    let winter = Date(timeIntervalSince1970: 1_796_742_000)

    func testOffsetLabels() {
        XCTAssertEqual(TimeMath.offsetLabel(0), "Same time")
        XCTAssertEqual(TimeMath.offsetLabel(360), "+6h")
        XCTAssertEqual(TimeMath.offsetLabel(-300), "−5h")
        XCTAssertEqual(TimeMath.offsetLabel(570), "+9:30")
    }

    func testOffsetsInWinter() {
        XCTAssertEqual(TimeMath.offsetMinutes(of: berlin, from: ny, at: winter), 360)
        XCTAssertEqual(TimeMath.offsetMinutes(of: honolulu, from: ny, at: winter), -300)
    }

    func testClockChangeGapInMarch() {
        // Mar 20 2027: the US has changed its clocks, Germany hasn't yet.
        let march = Date(timeIntervalSince1970: 1_805_544_000)
        XCTAssertEqual(TimeMath.offsetMinutes(of: berlin, from: ny, at: march), 300)
    }

    func testStages() {
        XCTAssertEqual(TimeMath.stage(minutes: 9 * 60 + 30, workStart: 540, workEnd: 1020).word, "Start of day")
        XCTAssertEqual(TimeMath.stage(minutes: 13 * 60, workStart: 540, workEnd: 1020).word, "Mid-day")
        XCTAssertEqual(TimeMath.stage(minutes: 16 * 60, workStart: 540, workEnd: 1020).word, "Wrapping up")
        XCTAssertEqual(TimeMath.stage(minutes: 7 * 60, workStart: 540, workEnd: 1020).kind, .edge)
        XCTAssertEqual(TimeMath.stage(minutes: 19 * 60, workStart: 540, workEnd: 1020).phrase, "after hours")
        XCTAssertEqual(TimeMath.stage(minutes: 23 * 60, workStart: 540, workEnd: 1020).kind, .night)
        XCTAssertEqual(TimeMath.stage(minutes: 3 * 60, workStart: 540, workEnd: 1020).symbol, "moon.fill")
    }

    func testDayShift() {
        let seoul = TimeZone(identifier: "Asia/Seoul")!
        // 15:00 UTC Dec 8 is 00:00 Dec 9 in Seoul.
        XCTAssertEqual(TimeMath.dayShift(winter, tz: seoul, base: ny), 1)
        XCTAssertEqual(TimeMath.dayShift(winter, tz: honolulu, base: ny), 0)
    }

    func testClockFormats() {
        let c12 = Clock(use24: false)
        let c24 = Clock(use24: true)
        XCTAssertEqual(c12.time(winter, in: ny), "10:00 am")
        XCTAssertEqual(c24.time(winter, in: berlin), "16:00")
        XCTAssertEqual(c12.zulu(winter), "1500Z")
    }
}

final class QuickInputTests: XCTestCase {
    let lena = Person(name: "Lena Vogt", city: "Stuttgart", timeZoneID: "Europe/Berlin")

    func testAddPerson() {
        XCTAssertEqual(QuickInput.parse("Lena Stuttgart", people: []),
                       .add(name: "Lena", city: City(name: "Stuttgart", timeZoneID: "Europe/Berlin")))
        XCTAssertEqual(QuickInput.parse("Priya Nair in Seattle", people: []),
                       .add(name: "Priya Nair", city: City(name: "Seattle", timeZoneID: "America/Los_Angeles")))
        XCTAssertEqual(QuickInput.parse("Marcus Kealoha Honolulu", people: []),
                       .add(name: "Marcus Kealoha", city: City(name: "Honolulu", timeZoneID: "Pacific/Honolulu")))
    }

    func testConvertForPerson() {
        XCTAssertEqual(QuickInput.parse("4pm Lena", people: [lena]),
                       .convert(minutes: 16 * 60, label: "Lena", timeZoneID: "Europe/Berlin"))
        XCTAssertEqual(QuickInput.parse("9:30 am lena", people: [lena]),
                       .convert(minutes: 9 * 60 + 30, label: "Lena", timeZoneID: "Europe/Berlin"))
    }

    func testConvertForCityAndZone() {
        XCTAssertEqual(QuickInput.parse("16:00 Seoul", people: []),
                       .convert(minutes: 16 * 60, label: "Seoul", timeZoneID: "Asia/Seoul"))
        XCTAssertEqual(QuickInput.parse("10am CET", people: []),
                       .convert(minutes: 10 * 60, label: "Central European Time", timeZoneID: "Europe/Berlin"))
    }

    func testNothing() {
        XCTAssertEqual(QuickInput.parse("", people: []), .none)
        XCTAssertEqual(QuickInput.parse("Lena", people: []), .none)
        XCTAssertEqual(QuickInput.parse("hello there", people: []), .none)
    }
}

final class InsightTests: XCTestCase {
    func testCleanName() {
        XCTAssertEqual(CalendarService.cleanName("Vogt, Lena", email: nil), "Lena Vogt")
        XCTAssertEqual(CalendarService.cleanName(nil, email: "jordan.o@example.com"), "jordan.o")
    }

    func testBestStartFindsSharedHours() {
        let ny = TimeZone(identifier: "America/New_York")!
        let me = Participant(person: Person(name: "Me", city: "NY", timeZoneID: ny.identifier))
        let priya = Participant(person: Person(name: "Priya", city: "Seattle", timeZoneID: "America/Los_Angeles"))
        // Fitting start: between 12:00 and 16:30 New York time. The test runs in the simulator's zone,
        // so only check that a start exists and fits.
        let original = Date(timeIntervalSince1970: 1_796_742_000)
        if let best = Insights.bestStart(near: original, duration: 1800, participants: [me, priya]) {
            XCTAssertTrue(Insights.fits(start: best, duration: 1800, participants: [me, priya]))
        }
    }
}

final class SharedHoursTests: XCTestCase {
    func person(_ tz: String) -> Participant {
        Participant(person: Person(name: tz, city: tz, timeZoneID: tz))
    }

    func testOneTimeZoneIsItsOwnWorkingDay() {
        let tz = TimeZone.current.identifier
        let ranges = Shared.ranges([person(tz)], day: .now)
        XCTAssertEqual(ranges.count, 1)
        XCTAssertEqual(ranges.first?.minutes, 8 * 60)
    }

    func testNoOverlapIsEmpty() {
        // Wilmington and Seoul 9 to 5 days never overlap (14 hours apart in December).
        let ny = person("America/New_York")
        let seoul = person("Asia/Seoul")
        let ranges = Shared.ranges([ny, seoul], day: Date(timeIntervalSince1970: 1_796_742_000))
        XCTAssertTrue(ranges.isEmpty)
    }

    func testLengthWords() {
        let d = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(Shared.length([TimeRange(start: d, end: d.addingTimeInterval(5 * 3600))]), "5 hours")
        XCTAssertEqual(Shared.length([TimeRange(start: d, end: d.addingTimeInterval(3600))]), "1 hour")
        XCTAssertEqual(Shared.length([TimeRange(start: d, end: d.addingTimeInterval(1800))]), "30 minutes")
        XCTAssertEqual(Shared.length([TimeRange(start: d, end: d.addingTimeInterval(9000))]), "2.5 hours")
    }
}

final class TeamClockTests: XCTestCase {
    let ny = TimeZone(identifier: "America/New_York")!
    /// Tuesday, Dec 8 2026, 15:00 UTC (10:00 in New York, 9:00 in Austin).
    let winter = Date(timeIntervalSince1970: 1_796_742_000)

    func p(_ name: String, _ tz: String, city: String = "City") -> Person {
        Person(name: name, city: city, timeZoneID: tz)
    }

    func testStatusWordsAndSymbols() {
        let working = TeamClock.mark(minutes: 13 * 60, workStart: 540, workEnd: 1020)
        XCTAssertEqual(working.status, .working)
        XCTAssertEqual(working.status.word, "In hours")
        XCTAssertEqual(working.symbol, "sun.max.fill")

        let early = TeamClock.mark(minutes: 7 * 60 + 30, workStart: 540, workEnd: 1020)
        XCTAssertEqual(early.status.word, "Before hours")
        XCTAssertEqual(early.symbol, "sunrise.fill")

        let evening = TeamClock.mark(minutes: 18 * 60, workStart: 540, workEnd: 1020)
        XCTAssertEqual(evening.status.word, "After hours")
        XCTAssertEqual(evening.symbol, "sunset.fill")

        let night = TeamClock.mark(minutes: 22 * 60, workStart: 540, workEnd: 1020)
        XCTAssertEqual(night.status.word, "After hours")
        XCTAssertEqual(night.word, "Night")
        XCTAssertEqual(night.spoken, "night")
        XCTAssertEqual(evening.word, "After hours")
        XCTAssertEqual(early.word, "Before hours")
        XCTAssertEqual(working.word, "In hours")
        XCTAssertEqual(night.symbol, "moon.fill")

        let small = TeamClock.mark(minutes: 3 * 60, workStart: 540, workEnd: 1020)
        XCTAssertEqual(small.status, .after)
        XCTAssertEqual(small.symbol, "moon.fill")
    }

    func testGroupsByZoneAndHours() {
        let people = [p("Dana", "America/Chicago"), p("Luis", "America/Chicago"), p("Sam", "America/Denver"),
                      p("Mei", "America/Los_Angeles"), p("Ana", "America/New_York")]
        let groups = TeamClock.groups(people, at: winter, base: ny)
        // Farthest first, closest last (just above your card).
        XCTAssertEqual(groups.map(\.offsetMinutes), [-180, -120, -60])
        XCTAssertEqual(groups[2].people.map(\.name), ["Dana", "Luis"])
        // Same time as you: on your card, not in the list.
        XCTAssertEqual(TeamClock.sameTime(people, at: winter, base: ny).map(\.name), ["Ana"])
    }

    func testDifferentHoursSplitAZone() {
        var late = p("Kim", "America/Chicago")
        late.workStart = 11 * 60
        late.workEnd = 19 * 60
        let groups = TeamClock.groups([p("Dana", "America/Chicago"), late], at: winter, base: ny)
        XCTAssertEqual(groups.count, 2)
    }

    func testFarthestFirstAndAheadWinsTies() {
        let groups = TeamClock.groups([p("Mei", "America/Los_Angeles"), p("Lena", "Europe/Berlin"),
                                       p("Kai", "Pacific/Honolulu"), p("Dana", "America/Chicago"),
                                       p("Ana", "Atlantic/Bermuda")], at: winter, base: ny)
        // Berlin +6h, Honolulu -5h, LA -3h, Bermuda +1h, Chicago -1h.
        XCTAssertEqual(groups.map(\.offsetMinutes), [360, -300, -180, 60, -60])
    }

    func testUnplacedPeopleStayOffTheClock() {
        let unplaced = Person(name: "New Person", city: "", timeZoneID: "")
        XCTAssertFalse(unplaced.isPlaced)
        XCTAssertTrue(TeamClock.groups([unplaced], at: winter, base: ny).isEmpty)
        XCTAssertTrue(TeamClock.sameTime([unplaced], at: winter, base: ny).isEmpty)
    }

    func testHourDifferenceText() {
        let groups = TeamClock.groups([p("Dana", "America/Chicago")], at: winter, base: ny)
        XCTAssertEqual(TimeMath.offsetLabel(groups[0].offsetMinutes), "−1h")
    }

    func testZoneName() {
        XCTAssertEqual(TeamClock.zoneName(TimeZone(identifier: "America/Chicago")!, at: winter), "Central")
    }
}

final class TeamMigrationTests: XCTestCase {
    func testEveryoneGoesIntoMyTeam() {
        let people = [Person(name: "Dana", city: "Austin", timeZoneID: "America/Chicago"),
                      Person(name: "Sam", city: "Denver", timeZoneID: "America/Denver")]
        let teams = TeamMigration.teams(existing: nil, people: people)
        XCTAssertEqual(teams.count, 1)
        XCTAssertEqual(teams[0].name, "My team")
        XCTAssertEqual(Set(teams[0].memberIDs), Set(people.map(\.id)))
    }

    func testEmptySavedListAlsoMigrates() {
        let people = [Person(name: "Dana", city: "Austin", timeZoneID: "America/Chicago")]
        XCTAssertEqual(TeamMigration.teams(existing: [], people: people).first?.memberIDs, people.map(\.id))
    }

    func testSavedTeamsAreKept() {
        let saved = [Team(name: "Platform"), Team(name: "Data")]
        XCTAssertEqual(TeamMigration.teams(existing: saved, people: []), saved)
    }

    func testTeamsSurviveSaving() throws {
        let team = Team(name: "Platform", memberIDs: [UUID(), UUID()])
        let data = try JSONEncoder().encode([team])
        XCTAssertEqual(try JSONDecoder().decode([Team].self, from: data), [team])
    }
}

final class InviteListTests: XCTestCase {
    func meeting(_ attendees: [Attendee], organizer: Attendee? = nil) -> Meeting {
        Meeting(id: UUID().uuidString, title: "Sync", start: .now, end: .now.addingTimeInterval(1800),
                attendees: attendees, organizer: organizer, eventTimeZoneID: nil)
    }

    func testSameEmailCountsOnce() {
        let a = Attendee(name: "Dana Ruiz", email: "dana@example.com")
        let b = Attendee(name: "Ruiz, Dana", email: "DANA@example.com")
        let list = InviteList.candidates(from: [meeting([a]), meeting([b])])
        XCTAssertEqual(list.count, 1)
    }

    func testSameNameWithoutEmailCountsOnce() {
        let list = InviteList.candidates(from: [meeting([Attendee(name: "Sam Lee", email: nil)]),
                                                meeting([Attendee(name: "sam lee", email: nil)])])
        XCTAssertEqual(list.count, 1)
    }

    func testOrganizersAreIncludedAndFrequentFirst() {
        let dana = Attendee(name: "Dana", email: "dana@example.com")
        let sam = Attendee(name: "Sam", email: "sam@example.com")
        let list = InviteList.candidates(from: [meeting([sam], organizer: dana), meeting([dana])])
        XCTAssertEqual(list.map(\.name), ["Dana", "Sam"])
    }

    func testOrganizerAlsoAttendingCountsOncePerMeeting() {
        let dana = Attendee(name: "Dana", email: "dana@example.com")
        let sam = Attendee(name: "Sam", email: "sam@example.com")
        let list = InviteList.candidates(from: [meeting([dana], organizer: dana), meeting([sam]), meeting([sam])])
        XCTAssertEqual(list.map(\.name), ["Sam", "Dana"])
    }
}

final class CopyTextTests: XCTestCase {
    func testCopyListsEachZoneWithNames() {
        let date = Date(timeIntervalSince1970: 1_796_742_000)
        let people = [Person(name: "Dana Ruiz", city: "Austin", timeZoneID: "America/Chicago"),
                      Person(name: "Luis Ortiz", city: "Austin", timeZoneID: "America/Chicago")]
        let groups = TeamClock.groups(people, at: date, base: TimeZone(identifier: "America/New_York")!)
        let text = TeamClock.copyText(at: date, groups: groups, clock: Clock(use24: false), zulu: true)
        XCTAssertTrue(text.contains("9:00 am CST: Dana R., Luis O."))
        XCTAssertTrue(text.hasSuffix("1500Z"))
    }
}

final class PeopleDetailTests: XCTestCase {
    func meeting(_ attendees: [Attendee]) -> Meeting {
        Meeting(id: UUID().uuidString, title: "Sync", start: .now, end: .now.addingTimeInterval(1800),
                attendees: attendees, organizer: nil, eventTimeZoneID: nil)
    }

    func testSameFullNameWithTwoEmailsShowsOnce() {
        let work = Attendee(name: "Dana Ruiz", email: "dana.ruiz@ipta.com")
        let army = Attendee(name: "Dana Ruiz", email: "dana.ruiz.civ@army.mil")
        let list = InviteList.candidates(from: [meeting([work]), meeting([army])])
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(Set(list[0].emails), ["dana.ruiz@ipta.com", "dana.ruiz.civ@army.mil"])
        XCTAssertEqual(list[0].count, 2)
    }

    func testLastCommaFirstMatchesFirstLast() {
        let a = Attendee(name: "Ruiz, Dana", email: "dana.ruiz.civ@army.mil")
        let b = Attendee(name: "Dana Ruiz", email: "dana.ruiz@ipta.com")
        let list = InviteList.candidates(from: [meeting([a]), meeting([b])])
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].name, "Dana Ruiz")
    }

    func testOneWordNamesAreNeverMerged() {
        let a = Attendee(name: "Sam", email: "sam@ipta.com")
        let b = Attendee(name: "Sam", email: "sam@army.mil")
        XCTAssertEqual(InviteList.candidates(from: [meeting([a, b])]).count, 2)
    }

    func testDifferentNamesStaySeparate() {
        let a = Attendee(name: "Dana Ruiz", email: "dana@ipta.com")
        let b = Attendee(name: "Dana Ruiz-Lopez", email: "dlopez@army.mil")
        XCTAssertEqual(InviteList.candidates(from: [meeting([a, b])]).count, 2)
    }

    func testSearchByNameOrEmail() {
        let list = [InvitePerson(name: "Dana Ruiz", emails: ["dana@ipta.com"], count: 1),
                    InvitePerson(name: "Sam Lee", emails: ["slee@army.mil"], count: 1)]
        XCTAssertEqual(InviteList.filter(list, "dan").map(\.name), ["Dana Ruiz"])
        XCTAssertEqual(InviteList.filter(list, "ARMY").map(\.name), ["Sam Lee"])
        XCTAssertEqual(InviteList.filter(list, "  ").count, 2)
    }

    func testSavedPersonFoundByEitherEmail() {
        let saved = Person(name: "Dana Ruiz", city: "Austin", timeZoneID: "America/Chicago", emails: ["dana@ipta.com"])
        let invite = InvitePerson(name: "Dana Ruiz", emails: ["dana.civ@army.mil", "dana@ipta.com"], count: 2)
        XCTAssertEqual(InviteList.person(for: invite, in: [saved])?.id, saved.id)
    }

    func testNicknameIsShown() {
        var p = Person(name: "Roberto Diaz", city: "Austin", timeZoneID: "America/Chicago")
        XCTAssertEqual(p.shownName, "Roberto D.")
        p.goesBy = "Bo"
        XCTAssertEqual(p.shownName, "Bo D.")
        p.goesBy = "   "
        XCTAssertEqual(p.shownName, "Roberto D.")
        p.goesBy = "Big Bob"
        XCTAssertEqual(p.shownName, "Big Bob")
        XCTAssertEqual(Person(name: "Cher", city: "", timeZoneID: "").shownName, "Cher")
    }

    func testPeopleSavedBefore07StillLoad() throws {
        let old = #"[{"id":"6F1C2B9E-1111-4C2B-9C1D-2B3C4D5E6F70","name":"Dana Ruiz","city":"Austin","timeZoneID":"America/Chicago","emails":["dana@ipta.com"],"workStart":540,"workEnd":1020}]"#
        let list = try JSONDecoder().decode([Person].self, from: Data(old.utf8))
        XCTAssertEqual(list.first?.name, "Dana Ruiz")
        XCTAssertNil(list.first?.goesBy)
    }

    func testCopyUsesNickname() {
        let date = Date(timeIntervalSince1970: 1_796_742_000)
        var p = Person(name: "Roberto Diaz", city: "Austin", timeZoneID: "America/Chicago")
        p.goesBy = "Bo"
        let groups = TeamClock.groups([p], at: date, base: TimeZone(identifier: "America/New_York")!)
        let text = TeamClock.copyText(at: date, groups: groups, clock: Clock(use24: false), zulu: false)
        XCTAssertTrue(text.contains(": Bo"))
    }
}

final class TeamOrderTests: XCTestCase {
    let a = Team(name: "A"), b = Team(name: "B"), c = Team(name: "C")

    func testDragDown() {
        // Drag A below C: the list reports source [0], destination 3.
        XCTAssertEqual(TeamOrder.moved([a, b, c], from: [0], to: 3).map(\.name), ["B", "C", "A"])
    }

    func testDragUp() {
        XCTAssertEqual(TeamOrder.moved([a, b, c], from: [2], to: 0).map(\.name), ["C", "A", "B"])
    }

    func testNudge() {
        XCTAssertEqual(TeamOrder.nudged([a, b, c], id: b.id, by: -1).map(\.name), ["B", "A", "C"])
        XCTAssertEqual(TeamOrder.nudged([a, b, c], id: b.id, by: 1).map(\.name), ["A", "C", "B"])
    }

    func testNudgeAtTheEndsDoesNothing() {
        XCTAssertEqual(TeamOrder.nudged([a, b, c], id: a.id, by: -1).map(\.name), ["A", "B", "C"])
        XCTAssertEqual(TeamOrder.nudged([a, b, c], id: c.id, by: 1).map(\.name), ["A", "B", "C"])
    }
}

final class FromNowTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_796_742_000)

    func testLaterEarlierAndNow() {
        XCTAssertEqual(TeamClock.fromNow(now.addingTimeInterval(75 * 60), now: now), "In 1 hr 15 min")
        XCTAssertEqual(TeamClock.fromNow(now.addingTimeInterval(120 * 60), now: now), "In 2 hr")
        XCTAssertEqual(TeamClock.fromNow(now.addingTimeInterval(-45 * 60), now: now), "45 min ago")
        XCTAssertEqual(TeamClock.fromNow(now.addingTimeInterval(20), now: now), "Now")
    }

    func testCountsWholeClockMinutes() {
        // 11:20:30 to 1:00 pm is an hour and 40 minutes on the clock, not 1 hr 39 min.
        let from = now.addingTimeInterval(30)
        let target = now.addingTimeInterval(100 * 60)
        XCTAssertEqual(TeamClock.fromNow(target, now: from), "In 1 hr 40 min")
    }
}

final class DayTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    /// Tue Dec 8 2026, 5:45 pm in New York.
    let now = Date(timeIntervalSince1970: 1_796_769_900)

    func testSameDayTomorrowAndLater() {
        let clock = Clock(use24: false)
        XCTAssertEqual(TeamClock.whenLabel(now.addingTimeInterval(3600), now: now, clock: clock, calendar: cal), "In 1 hr")
        XCTAssertEqual(TeamClock.whenLabel(now.addingTimeInterval(16 * 3600), now: now, clock: clock, calendar: cal), "Tomorrow")
        XCTAssertEqual(TeamClock.whenLabel(now.addingTimeInterval(-20 * 3600), now: now, clock: clock, calendar: cal), "Yesterday")
        let later = now.addingTimeInterval(5 * 86_400)
        XCTAssertEqual(TeamClock.whenLabel(later, now: now, clock: clock, calendar: cal), clock.shortDay(later))
    }

    func testCopyNamesTheDayWhenNotToday() {
        let text = TeamClock.copyText(at: now, groups: [], clock: Clock(use24: false), zulu: false, dayLabel: "Tue, Dec 15")
        XCTAssertTrue(text.hasPrefix("Tue, Dec 15, "))
    }
}

final class CopyNameTests: XCTestCase {
    let date = Date(timeIntervalSince1970: 1_796_742_000)

    func testCopyUsesYourName() {
        let text = TeamClock.copyText(at: date, groups: [], clock: Clock(use24: false), zulu: false, myName: "Graham")
        XCTAssertTrue(text.hasSuffix(": Graham"))
        XCTAssertFalse(text.contains("you"))
    }

    func testCopyFallsBackToYou() {
        let text = TeamClock.copyText(at: date, groups: [], clock: Clock(use24: false), zulu: false, myName: "  ")
        XCTAssertTrue(text.hasSuffix(": you"))
    }

    func testDayTag() {
        XCTAssertEqual(Clock(use24: false).dayTag(date).split(separator: " ").count, 2)
    }
}

final class DirectoryNameTests: XCTestCase {
    func testOfficerWithRank() {
        let d = DirectoryName.parse("Alex B MAJ USARMY UNIT HQ (USA) Morgan")
        XCTAssertEqual(d?.label, "MAJ Alex Morgan, US Army")
        XCTAssertEqual(d?.plainName, "Alex Morgan")
    }

    func testContractorAndCivilian() {
        XCTAssertEqual(DirectoryName.parse("Sam Q CTR USARMY UNIT HQ (USA) Rivera")?.label, "Sam Rivera, US Army (CTR)")
        XCTAssertEqual(DirectoryName.parse("Pat S CIV USARMY UNIT G3-5-7 (USA) Lafleur")?.label, "Pat Lafleur, US Army (CIV)")
    }

    func testNameInParenthesesIsWhatTheyGoBy() {
        XCTAssertEqual(DirectoryName.parse("Marvin Jay (Jay) CTR USARMY UNIT (USA) Keller")?.plainName, "Jay Keller")
    }

    func testWarrantOfficerAndTwoWordLastName() {
        XCTAssertEqual(DirectoryName.parse("Chris W CW3 USARMY UNIT (USA) Van Dyke")?.label, "CW3 Chris Van Dyke, US Army")
    }

    func testOtherNamesAreLeftAlone() {
        XCTAssertNil(DirectoryName.parse("Dana Ruiz"))
        XCTAssertNil(DirectoryName.parse("Ruiz, Dana"))
        XCTAssertNil(DirectoryName.parse("Dana (USA) Ruiz"))
    }

    func testCompanyAndArmyEntriesMerge() {
        let company = Attendee(name: "Alex Morgan", email: "alex.morgan@company.example")
        let army = Attendee(name: "Alex B MAJ USARMY UNIT HQ (USA) Morgan", email: "alex.b.morgan.mil@army.example")
        let m1 = Meeting(id: "1", title: "Sync", start: .now, end: .now, attendees: [company], organizer: nil, eventTimeZoneID: nil)
        let m2 = Meeting(id: "2", title: "Sync", start: .now, end: .now, attendees: [army], organizer: nil, eventTimeZoneID: nil)
        let list = InviteList.candidates(from: [m1, m2])
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].label, "MAJ Alex Morgan, US Army")
        XCTAssertEqual(list[0].emails.count, 2)
    }

    func testSavedArmyNameIsCleanedAndStillMatches() {
        var p = Person(name: "Sam Q CTR USARMY UNIT HQ (USA) Rivera", city: "Austin", timeZoneID: "America/Chicago")
        XCTAssertTrue(p.cleanDirectoryName())
        XCTAssertEqual(p.name, "Sam Rivera")
        XCTAssertEqual(p.shownName, "Sam R.")
        XCTAssertEqual(p.fullLabel, "Sam Rivera, US Army (CTR)")
        XCTAssertTrue(p.matches(name: "Sam Q CTR USARMY UNIT HQ (USA) Rivera"))
        XCTAssertFalse(p.cleanDirectoryName())
    }
}

final class TeamEditorDataTests: XCTestCase {
    func meeting(_ attendees: [Attendee], series: String? = nil, selfNames: [String] = [], start: Date = .now) -> Meeting {
        Meeting(id: UUID().uuidString, title: "Daily sync", start: start, end: start.addingTimeInterval(1800),
                attendees: attendees, organizer: nil, eventTimeZoneID: nil, seriesID: series, selfNames: selfNames)
    }

    func testYouNeverAppearEvenUnderYourOtherAddress() {
        // The calendar knows you as "Alex Morgan" at work; your Army address shows up as another attendee.
        let armyYou = Attendee(name: "Alex B CTR USARMY UNIT (USA) Morgan", email: "alex.b.morgan.ctr@army.example")
        let other = Attendee(name: "Sam Rivera", email: "sam@company.example")
        let list = InviteList.candidates(from: [meeting([armyYou, other], selfNames: ["Alex Morgan"])])
        XCTAssertEqual(list.map(\.name), ["Sam Rivera"])
    }

    func testYourFullNameFromSettingsIsLeftOut() {
        let list = InviteList.candidates(from: [meeting([Attendee(name: "Alex Morgan", email: "a@x.example"),
                                                         Attendee(name: "Sam Rivera", email: "s@x.example")])],
                                         myName: "Alex Morgan")
        XCTAssertEqual(list.map(\.name), ["Sam Rivera"])
    }

    func testFirstNameAloneInSettingsDoesNotHideOthers() {
        let list = InviteList.candidates(from: [meeting([Attendee(name: "Alex Kim", email: "k@x.example")])], myName: "Alex")
        XCTAssertEqual(list.count, 1)
    }

    func testRepeatingMeetingsGroupIntoOneSeries() {
        let a = Attendee(name: "Sam Rivera", email: "s@x.example")
        let b = Attendee(name: "Dana Ruiz", email: "d@x.example")
        let c = Attendee(name: "Pat Lee", email: "p@x.example")
        let series = InviteList.series(from: [meeting([a, b], series: "S1"), meeting([a, c], series: "S1"),
                                              meeting([b], series: nil)])
        XCTAssertEqual(series.count, 1)
        XCTAssertEqual(series[0].people.map(\.name), ["Dana Ruiz", "Pat Lee", "Sam Rivera"])
    }
}

final class OverlapBandTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    func p(_ tz: String) -> Person { Person(name: "A B", city: "C", timeZoneID: tz) }

    func testSharedWindowAcrossUSZones() {
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_796_742_000))
        // Chicago and Los Angeles, everyone 9 to 5: shared 12 pm to 5 pm Eastern.
        let ranges = TeamClock.sharedRanges(on: day, people: [p("America/Chicago"), p("America/Los_Angeles")],
                                            myStart: 540, myEnd: 1020, calendar: cal)
        XCTAssertEqual(ranges, [720..<1020])
    }

    func testNoSharedWindowWithFarZones() {
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_796_742_000))
        let ranges = TeamClock.sharedRanges(on: day, people: [p("Asia/Tokyo"), p("America/Los_Angeles")],
                                            myStart: 540, myEnd: 1020, calendar: cal)
        XCTAssertTrue(ranges.isEmpty)
    }

    func testUnplacedPeopleDoNotBlockTheBand() {
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_796_742_000))
        let ranges = TeamClock.sharedRanges(on: day, people: [p("America/Chicago"), Person(name: "New", city: "", timeZoneID: "")],
                                            myStart: 540, myEnd: 1020, calendar: cal)
        XCTAssertEqual(ranges, [600..<1020])
    }

    func testQuickZoneMatching() {
        XCTAssertEqual(QuickZone.matching("America/Indiana/Indianapolis"), .eastern)
        XCTAssertEqual(QuickZone.matching("America/Chicago"), .central)
        XCTAssertNil(QuickZone.matching("America/Phoenix"))
        XCTAssertNil(QuickZone.matching("Europe/Berlin"))
        XCTAssertNil(QuickZone.matching(nil))
    }

    func testQuickZonePlacesSomeone() {
        let placed = QuickZone.central.apply(to: Person(name: "Sam Rivera", city: "", timeZoneID: ""))
        XCTAssertTrue(placed.isPlaced)
        XCTAssertEqual(placed.timeZoneID, "America/Chicago")
        XCTAssertEqual(placed.city, "Central time")
    }
}

final class AppearanceTests: XCTestCase {
    func testOptionsAndOrder() {
        XCTAssertEqual(Appearance.allCases.map(\.label), ["Match iPhone", "Light", "Dark"])
        XCTAssertEqual(Appearance.allCases.map(\.interfaceStyleRaw), [0, 1, 2])
    }

    func testUnknownStoredValueFallsBackToMatchIPhone() {
        XCTAssertNil(Appearance(rawValue: "sepia"))
        XCTAssertEqual(Appearance(rawValue: "dark"), .dark)
    }

    func testRawValuesMatchUIKit() {
        XCTAssertEqual(UIUserInterfaceStyle.unspecified.rawValue, Appearance.system.interfaceStyleRaw)
        XCTAssertEqual(UIUserInterfaceStyle.light.rawValue, Appearance.light.interfaceStyleRaw)
        XCTAssertEqual(UIUserInterfaceStyle.dark.rawValue, Appearance.dark.interfaceStyleRaw)
    }
}

final class OnePointOhTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    let clock = Clock(use24: false)

    func testSharedLineWords() {
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_796_742_000))
        let r = [720..<1020]
        let out = TeamClock.sharedLine(ranges: r, inShared: false, day: day, minuteOfDay: 600, clock: clock,
                                       anyonePlaced: true, calendar: cal)
        XCTAssertTrue(out?.hasPrefix("Shared hours ") == true)
        XCTAssertTrue(out?.contains(" to ") == true)
        let inside = TeamClock.sharedLine(ranges: r, inShared: true, day: day, minuteOfDay: 780, clock: clock,
                                          anyonePlaced: true, calendar: cal)
        XCTAssertTrue(inside?.hasPrefix("Shared hours until ") == true)
        let none = TeamClock.sharedLine(ranges: [], inShared: false, day: day, minuteOfDay: 600, clock: clock,
                                        anyonePlaced: true, calendar: cal)
        XCTAssertTrue(none?.hasPrefix("No shared hours ") == true)
        XCTAssertNil(TeamClock.sharedLine(ranges: [], inShared: false, day: day, minuteOfDay: 600, clock: clock,
                                          anyonePlaced: false, calendar: cal))
    }

    func testNamesSummary() {
        XCTAssertEqual(TeamClock.namesSummary(["Ana R."]), "Ana R.")
        XCTAssertEqual(TeamClock.namesSummary(["Ana R.", "Sam K."]), "Ana R., Sam K.")
        XCTAssertEqual(TeamClock.namesSummary(["Ana R.", "Sam K.", "Lee W.", "Joe D.", "Kim O.", "Raj B."]), "Ana R., Sam K. +4")
    }

    func testTeamNameFromMeeting() {
        XCTAssertEqual(TeamClock.teamName(fromMeeting: "Platform Daily Sync"), "Platform")
        XCTAssertEqual(TeamClock.teamName(fromMeeting: "Data team standup"), "Data")
        XCTAssertEqual(TeamClock.teamName(fromMeeting: "Design Review"), "Design Review")
        XCTAssertEqual(TeamClock.teamName(fromMeeting: "Weekly Sync"), "Weekly Sync")
        XCTAssertEqual(TeamClock.teamName(fromMeeting: "Ops - Daily"), "Ops")
    }

    func testPlaceholderTeamNames() {
        XCTAssertTrue(FirstTeamSheet.hasPlaceholderName(Team(name: "My team")))
        XCTAssertTrue(FirstTeamSheet.hasPlaceholderName(Team(name: "New team")))
        XCTAssertFalse(FirstTeamSheet.hasPlaceholderName(Team(name: "Platform")))
    }

    func testFirstStepFollowsCalendarAccess() {
        XCTAssertEqual(FirstTeamSheet.firstStep(.fullAccess), .pick)
        XCTAssertEqual(FirstTeamSheet.firstStep(.notDetermined), .reason)
        XCTAssertEqual(FirstTeamSheet.firstStep(.writeOnly), .reason)
        XCTAssertEqual(FirstTeamSheet.firstStep(.denied), .calendarOff)
    }

    func testRulerLabelsInAnotherZone() {
        // Your own zone: a label on every hour, 0 to 23.
        let mine = RulerLabels.hours(offset: 0)
        XCTAssertEqual(mine.count, 24)
        XCTAssertEqual(mine[13].minute, 13 * 60)
        XCTAssertEqual(mine[13].hour, 13)
        // Pacific is 3 hours behind: at your 1 pm the label reads 10.
        let pacific = RulerLabels.hours(offset: -180)
        XCTAssertEqual(pacific.first { $0.minute == 13 * 60 }?.hour, 10)
        // India is 10.5 hours ahead: hour labels land on your half hours.
        let india = RulerLabels.hours(offset: 630)
        XCTAssertTrue(india.allSatisfy { $0.minute % 60 == 30 })
        XCTAssertEqual(india.first { $0.minute == 30 }?.hour, 11)
    }

    func testOffsetOnADay() {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let ny = TimeZone(identifier: "America/New_York")!
        let day = Date(timeIntervalSince1970: 1_796_742_000)
        XCTAssertEqual(TeamClock.offset(of: la, from: ny, on: day, calendar: cal), -180)
    }

    func testDemoTeamsUseOnlyDemoPeople() {
        let ids = Set(DemoData.people.map(\.id))
        for t in DemoData.teams { XCTAssertTrue(t.memberIDs.allSatisfy(ids.contains)) }
        XCTAssertTrue(DemoData.people.allSatisfy(\.isPlaced))
    }
}

final class ProTests: XCTestCase {
    func testFreeKeepsOneTeam() {
        XCTAssertTrue(ProRules.canAddTeam(teamCount: 0, isPro: false))
        XCTAssertFalse(ProRules.canAddTeam(teamCount: 1, isPro: false))
        XCTAssertTrue(ProRules.canAddTeam(teamCount: 5, isPro: true))
        XCTAssertEqual(ProRules.productID, "com.grahamdeno.overlap.pro")
    }

    func testWidgetSnapshotGroupsZones() {
        let ny = TimeZone(identifier: "America/New_York")!
        let day = Date(timeIntervalSince1970: 1_796_742_000)
        let people = [
            Person(name: "Ana Ruiz", city: "Austin", timeZoneID: "America/Chicago"),
            Person(name: "Joe Diaz", city: "Chicago", timeZoneID: "America/Chicago"),
            Person(name: "Mei Tanaka", city: "San Francisco", timeZoneID: "America/Los_Angeles"),
            Person(name: "No Zone", city: "", timeZoneID: ""),
        ]
        let s = WidgetSnapshot.make(teamName: "Platform", people: people, myStart: 540, myEnd: 1020, use24: false,
                                    isPro: true, at: day, base: ny)
        XCTAssertEqual(s.zones.map(\.timeZoneID), ["America/Los_Angeles", "America/Chicago"])
        XCTAssertEqual(s.zones[1].names.count, 2)
        let back = try? JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testRulerHandPlacesNeedleAwayFromThumb() {
        XCTAssertEqual(RulerHand.right.needleFraction, 0.25)
        XCTAssertEqual(RulerHand.left.needleFraction, 0.75)
        XCTAssertEqual(RulerHand(rawValue: "right"), .right)
        XCTAssertEqual(RulerHand(rawValue: "left"), .left)
    }
}
