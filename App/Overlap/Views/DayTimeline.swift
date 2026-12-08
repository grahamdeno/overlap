import SwiftUI
import UIKit

/// Your day as a line you slide under a fixed center marker, the same way Held Dear's Home timeline slides.
/// Stems mark when each person's working day starts and ends; the best shared stretch is amber along the axis.
/// The time under the marker is `minutes` (after your midnight), snapped to 15 minutes.
struct DayTimeline: View {
    let participants: [Participant]
    let day: Date
    let fromMinute: Int
    let toMinute: Int
    let best: BestWindow?
    let clock: Clock
    @Binding var minutes: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(x: 0)
    @State private var userScrolling = false

    static let perHour: CGFloat = 96
    static let axisY: CGFloat = 120
    static let tops: [CGFloat] = [0, 26, 52, 78]

    private var perMinute: CGFloat { Self.perHour / 60 }
    private var lineWidth: CGFloat { CGFloat(toMinute - fromMinute) * perMinute }

    struct Mark: Identifiable {
        let id: String
        let minute: Int
        let wordings: [String]
        var x: CGFloat = 0
        var top: CGFloat = 0
        var left = false
        var shown: String? = nil
    }

    var body: some View {
        let marks = layoutMarks()
        let selected = Int(minutes)
        GeometryReader { geo in
            let half = geo.size.width / 2
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: half)
                    ZStack(alignment: .topLeading) {
                        axis
                        ForEach(marks) { m in
                            markView(m, selected: abs(m.minute - selected) < 8)
                        }
                    }
                    .frame(width: lineWidth, height: Self.axisY + 30, alignment: .topLeading)
                    Color.clear.frame(width: half)
                }
            }
            .scrollPosition($position)
            // With half-width pads on both sides, contentOffset.x is the line position under the marker.
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
                guard userScrolling else { return }
                let raw = Double(fromMinute) + Double(x / perMinute)
                let snapped = min(Double(toMinute - 15), max(Double(fromMinute), (raw / 15).rounded() * 15))
                if snapped != minutes { minutes = snapped }
            }
            .onScrollPhaseChange { _, phase in
                userScrolling = phase == .interacting || phase == .decelerating
                if phase == .idle { scroll(to: minutes, animated: true) }
            }
            .onAppear { scroll(to: minutes, animated: false) }
            .overlay(alignment: .topLeading) {
                Rectangle()
                    .fill(Theme.accent)
                    .frame(width: 2, height: Self.axisY + 8)
                    .offset(x: half - 1)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: Self.axisY + 30)
        .sensoryFeedback(.selection, trigger: Int(minutes) / 60)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time to try. Swipe up or down to move it by 15 minutes.")
        .accessibilityValue(clock.time(day.addingTimeInterval(minutes * 60)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: minutes = min(Double(toMinute - 15), minutes + 15)
            case .decrement: minutes = max(Double(fromMinute), minutes - 15)
            @unknown default: break
            }
            scroll(to: minutes, animated: false)
        }
    }

    private func x(for minute: Double) -> CGFloat {
        CGFloat(minute - Double(fromMinute)) * perMinute
    }

    private func scroll(to minute: Double, animated: Bool) {
        if animated && !reduceMotion {
            withAnimation(.snappy) { position.scrollTo(x: x(for: minute)) }
        } else {
            position.scrollTo(x: x(for: minute))
        }
    }

    private var axis: some View {
        ZStack(alignment: .topLeading) {
            ForEach(best?.ranges ?? [], id: \.self) { r in
                let a = lineWidth * Shared.fraction(r.start, day: day, fromMinute: fromMinute, toMinute: toMinute)
                let b = lineWidth * Shared.fraction(r.end, day: day, fromMinute: fromMinute, toMinute: toMinute)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.sharedFill)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.sharedEdge, lineWidth: 1.5))
                    .frame(width: max(4, b - a), height: 10)
                    .offset(x: a, y: Self.axisY - 5)
            }
            Rectangle()
                .fill(Theme.ink)
                .frame(width: lineWidth, height: 1.5)
                .offset(y: Self.axisY)
            ForEach(Array(stride(from: fromMinute, through: toMinute, by: 60)), id: \.self) { m in
                let hx = x(for: Double(m))
                Rectangle()
                    .fill(Theme.ink)
                    .frame(width: 1.5, height: m % 180 == 0 ? 10 : 6)
                    .offset(x: hx, y: Self.axisY - (m % 180 == 0 ? 10 : 6))
                if m % 120 == 0 {
                    Text(hourLabel(m))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .fixedSize()
                        .offset(x: hx - 10, y: Self.axisY + 8)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func hourLabel(_ m: Int) -> String {
        let h = (m / 60) % 24
        if clock.use24 { return String(format: "%02d", h) }
        let h12 = (h + 11) % 12 + 1
        return "\(h12)\(h < 12 ? "a" : "p")"
    }

    private func markView(_ m: Mark, selected: Bool) -> some View {
        let color = selected ? Theme.accent : Theme.ink
        return Button {
            minutes = Double(m.minute)
            scroll(to: Double(m.minute), animated: true)
        } label: {
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(selected ? Theme.accent : Theme.muted)
                    .frame(width: selected ? 2 : 1.5, height: max(8, Self.axisY - m.top - 22))
                    .offset(y: 22)
                if let text = m.shown {
                    let w = Self.measure(text)
                    Text(text)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(color)
                        .fixedSize()
                        .frame(width: w, alignment: m.left ? .trailing : .leading)
                        .offset(x: m.left ? -w - BandLayout.inset : BandLayout.inset)
                }
            }
            .frame(width: 44, height: Self.axisY - m.top, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: m.x, y: m.top)
    }

    static func measure(_ text: String) -> CGFloat {
        let size = UIFontMetrics(forTextStyle: .subheadline).scaledValue(for: 15)
        let font = UIFont.systemFont(ofSize: size, weight: .semibold)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width) + 2
    }

    /// Each person's start and end of day inside the window, labelled and placed so no labels touch.
    private func layoutMarks() -> [Mark] {
        var marks: [Mark] = []
        let dayStart = Calendar.current.startOfDay(for: day)
        for p in participants {
            let name = p.isMe ? "You" : p.firstName
            for r in Shared.ranges([p], day: day, fromMinute: fromMinute, toMinute: toMinute) {
                let s = Int(r.start.timeIntervalSince(dayStart) / 60)
                let e = Int(r.end.timeIntervalSince(dayStart) / 60)
                if s > fromMinute {
                    marks.append(Mark(id: p.id + "-s\(s)", minute: s, wordings: ["\(name) starts", name]))
                }
                if e < toMinute {
                    marks.append(Mark(id: p.id + "-e\(e)", minute: e, wordings: ["\(name) wraps up", name]))
                }
            }
        }
        marks.sort { $0.minute < $1.minute }
        let items = marks.map { m in
            BandLayout.Item(x: x(for: Double(m.minute)), widths: m.wordings.map(Self.measure))
        }
        let placed = BandLayout.placeBest(items, tops: Self.tops)
        for i in marks.indices {
            marks[i].x = items[i].x
            let p = placed[i]
            marks[i].top = p.level.map { Self.tops[$0] } ?? (Self.tops.max() ?? 78)
            marks[i].left = p.left
            marks[i].shown = p.level == nil ? nil : marks[i].wordings[p.option]
        }
        return marks
    }
}
