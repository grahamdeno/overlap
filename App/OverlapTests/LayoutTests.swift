import SwiftUI
import UIKit
import XCTest
@testable import Overlap

/// Checks your card's time block fits a small iPhone at default and the largest accessibility text size.
/// A small iPhone (375 points wide) leaves about 315 points inside the card.
@MainActor
final class LayoutTests: XCTestCase {
    let cardWidth: CGFloat = 315
    let after = ClockMark(status: .after, symbol: "moon.fill")

    func scaled(_ base: CGFloat, _ style: UIFont.TextStyle, _ size: UIContentSizeCategory) -> CGFloat {
        UIFontMetrics(forTextStyle: style).scaledValue(for: base,
                                                       compatibleWith: UITraitCollection(preferredContentSizeCategory: size))
    }

    func width(at size: UIContentSizeCategory, dynamic: DynamicTypeSize, caption: String, time: String) -> CGFloat {
        let block = TimeBlock(mark: after, time: time, day: nil,
                              timeSize: TimeBlock.cappedCardTime(scaled(42, .largeTitle, size)),
                              wordSize: scaled(16, .callout, size), wordBeside: true, caption: caption)
            .environment(\.dynamicTypeSize, dynamic)
        let host = UIHostingController(rootView: block)
        return host.sizeThatFits(in: CGSize(width: cardWidth, height: 2000)).width
    }

    func testFitsAtDefaultTextSize() {
        XCTAssertLessThanOrEqual(width(at: .large, dynamic: .large, caption: "In 2 hr 58 min · EST", time: "10:45 pm"), cardWidth)
    }

    func testFitsAtLargestAccessibilityTextSize() {
        XCTAssertLessThanOrEqual(width(at: .accessibilityExtraExtraExtraLarge, dynamic: .accessibility5,
                                       caption: "In 2 hr 58 min · EST", time: "10:45 pm"), cardWidth)
    }

    func testCaptionSitsAboveTheTime() {
        // Taller than the time alone: the caption and the status word stack above and below it.
        let block = TimeBlock(mark: after, time: "9:15 pm", day: nil, timeSize: 42, wordSize: 16,
                              wordBeside: true, caption: "In 46 min · EST")
        let alone = TimeBlock(mark: after, time: "9:15 pm", day: nil, timeSize: 42, wordSize: 16)
        let h1 = UIHostingController(rootView: block).sizeThatFits(in: CGSize(width: cardWidth, height: 2000)).height
        let h2 = UIHostingController(rootView: alone).sizeThatFits(in: CGSize(width: cardWidth, height: 2000)).height
        XCTAssertGreaterThan(h1, h2)
    }
}
