import XCTest
@testable import Overlap

/// The place field in the person editor: what typed text means, and which places are known.
final class PlaceEntryTests: XCTestCase {
    private func entry(_ text: String, saved: String = "", placed: Bool = false, guess: String? = nil) -> Cities.Entry {
        Cities.entry(text, savedCity: saved, isPlaced: placed, guess: guess)
    }

    func testTypingAnotherCityOverASavedOneUsesIt() {
        XCTAssertEqual(entry("Tokyo", saved: "London", placed: true), .place(City(name: "Tokyo", timeZoneID: "Asia/Tokyo")))
        XCTAssertEqual(entry(" tokyo ", saved: "London", placed: true), .place(City(name: "Tokyo", timeZoneID: "Asia/Tokyo")))
    }

    func testUnsettledTextNeverKeepsTheOldCity() {
        XCTAssertEqual(entry("Tok", saved: "London", placed: true), .pick)
        XCTAssertEqual(entry("Zzyzx", saved: "London", placed: true), .noMatch)
        XCTAssertEqual(entry("  ", saved: "London", placed: true), .empty)
    }

    /// Names the list doesn't have still save, so editing a nickname never gets stuck.
    func testSavedPlaceStaysSavable() {
        for name in ["Eastern time", "Central time", "Korea Time", "Central European Time", "Somewhere old"] {
            XCTAssertEqual(entry(name, saved: name, placed: true), .unchanged, name)
        }
    }

    func testAGuessNeedsATap() {
        XCTAssertEqual(entry("Berlin", guess: "Berlin"), .pick)
        XCTAssertEqual(entry("GMT+5", guess: "GMT+5"), .noMatch)
        XCTAssertEqual(entry("Munich", guess: "Berlin"), .place(City(name: "Munich", timeZoneID: "Europe/Berlin")))
    }

    func testPlacesTheAuditCouldNotFind() {
        let expected = ["Barcelona": "Europe/Madrid", "Milan": "Europe/Rome", "Hamburg": "Europe/Berlin",
                        "Manchester": "Europe/London", "Chennai": "Asia/Kolkata", "Osaka": "Asia/Tokyo",
                        "Milwaukee": "America/Chicago", "Cleveland": "America/New_York", "Calgary": "America/Edmonton",
                        "Germany": "Europe/Berlin", "Japan": "Asia/Tokyo", "India": "Asia/Kolkata"]
        for (name, zone) in expected { XCTAssertEqual(Cities.match(name)?.timeZoneID, zone, name) }
        XCTAssertEqual(Cities.search("India").first?.name, "India")
    }

    /// A place on several clocks, or a name two places share, is never settled without a pick.
    func testAmbiguousPlacesAskForAPick() {
        for name in ["Texas", "Canada", "Florida", "Australia", "Spain", "Georgia", "Washington", "Birmingham",
                     "Newcastle", "Durham", "Richmond", "Valencia", "St Petersburg", "Saint Petersburg"] {
            XCTAssertEqual(entry(name), .pick, name)
        }
        XCTAssertTrue(Cities.search("Texas").allSatisfy { $0.name.hasPrefix("Texas") })
    }

    func testEveryListedZoneExists() {
        for (name, zone) in Cities.common + Cities.more + Cities.regions {
            XCTAssertNotNil(TimeZone(identifier: zone), "\(name): \(zone)")
        }
    }

    /// Longer lists must not rename a zone elsewhere in the app.
    func testZoneNamesAreUnchanged() {
        XCTAssertEqual(Cities.displayName(for: "America/Toronto"), "Toronto")
        XCTAssertEqual(Cities.displayName(for: "Europe/Berlin"), "Berlin")
    }
}
