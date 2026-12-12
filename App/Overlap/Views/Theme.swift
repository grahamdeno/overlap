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
    // Named colors, each with a light and a dark value (0.16). Live screens use only these.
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
    static let avatar = Color(light: 0xE3E6EB, dark: 0x2B323D)
    static let avatarInk = Color(light: 0x2E3440, dark: 0xD8DDE5)
    static let tickHour = Color(light: 0x4A5260, dark: 0xA7AFBC)
    static let tickHalf = Color(light: 0x9AA3B2, dark: 0x5E6775)
    static let tickQuarter = Color(light: 0xC5CBD6, dark: 0x3A424E)
    static let flag = Color(hex: 0x8A3D06)
    static let flagMark = Color(hex: 0xB4530B)
    static let flagSoft = Color(hex: 0xFFF4E8)
    static let flagLine = Color(hex: 0xF0C9A0)
    static let calm = Color(hex: 0x1E5235)
    static let calmMark = Color(hex: 0x2F7A4F)

    static let night = Color(hex: 0x24304F)
    /// Amber dawn, as in 0.1 (Graham, Dec 8 2026). Shared hours are blue, so amber only means sunrise.
    static let dawn = Color(hex: 0xE9A86A)
    static let day = Color(hex: 0xCFE2F3)
    static let dusk = Color(hex: 0x8E7CC3)

    /// Shared working hours: the app's blue, as a light tint with an outline (Graham, Dec 8 2026: no yellow).
    static let shared = Color(hex: 0x2F5BD3)
    static let sharedFill = Color(light: 0x2F5BD3, dark: 0x6F94FF).opacity(0.18)
    static let sharedFillStrong = Color(light: 0x2F5BD3, dark: 0x6F94FF).opacity(0.34)
    static let sharedEdge = Color(light: 0x2F5BD3, dark: 0x6F94FF).opacity(0.55)
    static let sharedInk = Color(light: 0x1F3F9A, dark: 0x9DB7FF)

    static let navy = Color(hex: 0x121A30)
    static let navySoft = Color(hex: 0xB9C3D6)
    static let navyPane = Color(hex: 0x223052)

    /// Sky color for a local time of day, in minutes after midnight.
    static func sky(minutes m: Int) -> Color {
        switch m {
        case 360..<480: return dawn
        case 480..<1080: return day
        case 1080..<1260: return dusk
        default: return night
        }
    }

    /// The badge matches the part of the band the person is in: day, dawn before hours, dusk in the evening, night.
    static func badgeBackground(_ stage: DayStage) -> Color {
        switch stage.kind {
        case .work: return day
        case .edge: return stage.symbol == "sunset.fill" ? dusk : dawn
        case .night: return night
        }
    }

    static func badgeSymbol(_ kind: DayKind) -> Color {
        kind == .night ? .white : ink
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Theme.ink.opacity(0.07), radius: 1.5, y: 1)
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}

/// The round sun, sunrise or moon mark that goes with every status word.
struct StageBadge: View {
    let stage: DayStage
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: stage.symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(Theme.badgeSymbol(stage.kind))
            .frame(width: size, height: size)
            .background(Theme.badgeBackground(stage), in: Circle())
            .accessibilityHidden(true)
    }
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
