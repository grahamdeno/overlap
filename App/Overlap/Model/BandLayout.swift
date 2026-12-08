import CoreGraphics

/// Where each label sits on Find a time's timeline so no two labels touch and no label is crossed by another
/// line. Taken from Held Dear's Home timeline (BandLayout, Nov 21-22, 2026) so both apps place names the same way.
///
/// Names are placed one at a time in date order. Each tries every height, to the right of its line and then to the
/// left, with its full wording first, then its shorter wording. When nothing fits, the name drops and only its
/// line shows, short, along the axis.
enum BandLayout {
    struct Item {
        /// Where the day's line stands.
        var x: CGFloat
        /// The width of each wording, full first.
        var widths: [CGFloat]
    }

    struct Placed: Equatable {
        /// Index into the heights; nil when the name dropped.
        var level: Int?
        var left: Bool
        /// Which wording fit.
        var option: Int
    }

    /// Space between a name and its line, and between neighbours.
    static let inset: CGFloat = 4
    static let gap: CGFloat = 8
    static let labelHeight: CGFloat = 22

    /// `tops`: the heights a name may sit at, in order of preference, measured down from the top; the axis is below
    /// them all. `minX`: the left edge names may not cross.
    static func place(_ items: [Item], tops: [CGFloat], minX: CGFloat = 0) -> [Placed] {
        struct Box { var lo: CGFloat; var hi: CGFloat; var top: CGFloat }
        var boxes: [Box] = []
        // Each placed line: its x and where it starts (the top of its own name, or the lowest height when dropped).
        var lines: [(x: CGFloat, top: CGFloat)] = []
        let lowest = tops.max() ?? 0
        var out: [Placed] = []

        func span(_ x: CGFloat, _ w: CGFloat, left: Bool) -> (CGFloat, CGFloat) {
            left ? (x - inset - w, x - inset) : (x + inset, x + inset + w)
        }

        for item in items {
            var chosen: Placed?
            search: for (option, w) in item.widths.enumerated() {
                for (level, top) in tops.enumerated() {
                    for left in [false, true] {
                        let (lo, hi) = span(item.x, w, left: left)
                        if lo < minX { continue }
                        // Another name on the same row, too close.
                        let rowsTouch = boxes.contains { b in
                            abs(b.top - top) < labelHeight && lo < b.hi + gap && b.lo < hi + gap
                        }
                        // Another day's line running down through this name.
                        let crossed = lines.contains { l in l.top < top && l.x > lo - 2 && l.x < hi + 2 }
                        // This day's line running down through a name already placed lower.
                        let crosses = boxes.contains { b in b.top > top && item.x > b.lo - 2 && item.x < b.hi + 2 }
                        if !rowsTouch && !crossed && !crosses {
                            chosen = Placed(level: level, left: left, option: option)
                            boxes.append(Box(lo: lo, hi: hi, top: top))
                            lines.append((item.x, top))
                            break search
                        }
                    }
                }
            }
            if let chosen {
                out.append(chosen)
            } else {
                out.append(Placed(level: nil, left: false, option: 0))
                lines.append((item.x, lowest))
            }
        }
        return out
    }

    // MARK: Every name shows (Graham, Nov 22, 2026)

    /// Tries the rows lowest-first (names sit near the line) and highest-first (a crowded run steps down like
    /// stairs, so each day's line passes clear of the names before it), and keeps whichever places more names.
    /// Levels come back as indexes into `tops`.
    static func placeBest(_ items: [Item], tops: [CGFloat]) -> [Placed] {
        var best: [Placed]?
        for order in [tops.sorted(by: >), tops.sorted()] {
            let mapped = place(items, tops: order).map { p -> Placed in
                guard let l = p.level, let i = tops.firstIndex(of: order[l]) else { return p }
                return Placed(level: i, left: p.left, option: p.option)
            }
            if best == nil || mapped.filter({ $0.level == nil }).count < best!.filter({ $0.level == nil }).count {
                best = mapped
            }
        }
        return best ?? []
    }
}
