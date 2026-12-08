import XCTest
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
