import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }

    /// A color with a light and a dark value, following the iPhone's appearance.
    init(light: UInt32, dark: UInt32) {
        let l = UIColor(Color(hex: light))
        let d = UIColor(Color(hex: dark))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
}

enum Theme {
    // Named colors, each with a light and a dark value. Every screen uses only these.
    static let ground = Color(light: 0xF4F6F9, dark: 0x0E1116)
    static let card = Color(light: 0xFFFFFF, dark: 0x1A1F27)
    static let ink = Color(light: 0x12161C, dark: 0xF2F4F7)
    static let muted = Color(light: 0x4A5260, dark: 0xA7AFBC)
    static let line = Color(light: 0xDDE2EA, dark: 0x2B323D)
    static let hair = Color(light: 0xEDF0F4, dark: 0x2B323D)
    static let chip = Color(light: 0xEDEFF2, dark: 0x262C36)
    static let accent = Color(light: 0x2F5BD3, dark: 0x6F94FF)
    static let accentDeep = Color(light: 0x1F3F9A, dark: 0x9DB7FF)
    static let accentSoft = Color(light: 0xE8EEFB, dark: 0x1B2744)
    /// Text and symbols on the accent color.
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x0E1116)
    /// Unchecked circles and other quiet controls (3:1 against the card in both looks).
    static let control = Color(light: 0x8A93A3, dark: 0x5E6775)
    static let avatar = Color(light: 0xE3E6EB, dark: 0x2B323D)
    static let avatarInk = Color(light: 0x2E3440, dark: 0xD8DDE5)
    static let tickHour = Color(light: 0x4A5260, dark: 0xA7AFBC)
    static let tickHalf = Color(light: 0x9AA3B2, dark: 0x5E6775)
    static let tickQuarter = Color(light: 0xC5CBD6, dark: 0x3A424E)
    /// The in-hours sun: quiet, so before and after hours stand out.
    static let quietSun = Color(light: 0x9AA3B2, dark: 0x7D8696)

    /// Shared hours on the ruler: a light tint behind the ticks with thin edges.
    static let sharedFill = Color(light: 0x2F5BD3, dark: 0x6F94FF).opacity(0.10)
    static let sharedEdge = Color(light: 0x2F5BD3, dark: 0x6F94FF).opacity(0.6)
    static let sharedInk = Color(light: 0x1F3F9A, dark: 0x9DB7FF)
    /// Your meetings with the team, on the ruler: violet, distinct from the blue shared hours.
    static let meetingFill = Color(light: 0x6A55B0, dark: 0xA898F0).opacity(0.85)
    static let meetingInk = Color(light: 0x4A3A8C, dark: 0xC3B8F5)
}

/// Wraps chips onto as many lines as they need.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        var widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            let w = min(size.width, maxW)
            if x > 0, x + w > maxW {
                y += rowH + spacing
                x = 0
                rowH = 0
            }
            x += w + spacing
            rowH = max(rowH, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            let w = min(size.width, bounds.width)
            if x > bounds.minX, x + w > bounds.maxX {
                y += rowH + spacing
                x = bounds.minX
                rowH = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: w, height: size.height))
            x += w + spacing
            rowH = max(rowH, size.height)
        }
    }
}
