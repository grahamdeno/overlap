import SwiftUI
import UIKit
import XCTest
@testable import Overlap

/// Checks your card fits a small iPhone at default and at the largest accessibility text size.
/// A small iPhone (375 points wide) leaves about 343 points for your card.
@MainActor
final class LayoutTests: XCTestCase {
    let cardWidth: CGFloat = 343
    let date = Date(timeIntervalSince1970: 1_796_769_900)

    func card(_ dynamic: DynamicTypeSize, mates: [Person] = []) -> some View {
        YourCardLine(date: date, now: date.addingTimeInterval(-10_680), isNow: false, mates: mates,
                     clock: Clock(use24: false), myStart: 9 * 60, myEnd: 17 * 60, inShared: false)
            .environment(\.dynamicTypeSize, dynamic)
    }

    func width(_ view: some View) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: cardWidth, height: 2000)).width
    }

    func testCardFitsAtDefaultTextSize() {
        XCTAssertLessThanOrEqual(width(card(.large)), cardWidth)
    }

    func testCardFitsAtLargestAccessibilityTextSize() {
        XCTAssertLessThanOrEqual(width(card(.accessibility5)), cardWidth)
    }

    func testTimePillSplitsAmPm() {
        let pill = TimePill(time: "10:45 pm", timeSize: 34)
        XCTAssertGreaterThan(width(pill), 0)
        XCTAssertEqual(TimePill.split("10:45 pm").main, "10:45")
        XCTAssertEqual(TimePill.split("10:45 pm").suffix, "pm")
        XCTAssertNil(TimePill.split("22:45").suffix)
    }

    func testCardFitsWhileSettingAnotherZone() {
        let v = YourCardLine(date: date, now: date, isNow: false, mates: [], clock: Clock(use24: false),
                             myStart: 9 * 60, myEnd: 17 * 60, inShared: false, reference: "Pacific")
            .environment(\.dynamicTypeSize, .large)
        XCTAssertLessThanOrEqual(width(v), cardWidth)
    }

    func height(_ view: some View) -> CGFloat {
        UIHostingController(rootView: view.frame(width: cardWidth))
            .sizeThatFits(in: CGSize(width: cardWidth, height: 2000)).height
    }

    func cardAt(hour: Int, minute: Int, inShared: Bool) -> some View {
        let d = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: date)!
        let mates = [Person(name: "Avery Lane", city: "New York", timeZoneID: "America/New_York"),
                     Person(name: "Jordan Pike", city: "Boston", timeZoneID: "America/New_York")]
        return YourCardLine(date: d, now: d.addingTimeInterval(-5_940), isNow: false, mates: mates,
                            clock: Clock(use24: false), myStart: 9 * 60, myEnd: 17 * 60, inShared: inShared)
            .environment(\.dynamicTypeSize, .large)
    }

    func testCardHeightStaysTheSameAsTheTimeMoves() {
        // 1:00 pm in hours, 12:45 pm in hours, 5:15 pm after hours: one height.
        let a = height(cardAt(hour: 13, minute: 0, inShared: true))
        let b = height(cardAt(hour: 12, minute: 45, inShared: true))
        let c = height(cardAt(hour: 17, minute: 15, inShared: false))
        XCTAssertEqual(a, b, accuracy: 0.5)
        XCTAssertEqual(a, c, accuracy: 0.5)
    }
}
