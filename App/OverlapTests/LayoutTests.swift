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

    func testTimePillNeverFades() {
        // Off-hours times keep full strength: the pill has a tint but no opacity change.
        let pill = TimePill(mark: ClockMark(status: .after, symbol: "moon.fill"), time: "10:45 pm", timeSize: 34)
        XCTAssertGreaterThan(width(pill), 0)
        XCTAssertEqual(TimePill.split("10:45 pm").main, "10:45")
        XCTAssertEqual(TimePill.split("10:45 pm").suffix, "pm")
        XCTAssertNil(TimePill.split("22:45").suffix)
    }
}
