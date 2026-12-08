import SwiftUI

/// People who share a time zone and working hours, shown as one lane ("You, James · EST").
struct LaneGroup: Identifiable {
    let id: String
    let names: [String]
    let participant: Participant

    var timeZone: TimeZone { participant.timeZone }
    var includesMe: Bool { participant.isMe || names.contains("You") }

    var title: String {
        names.count <= 3 ? names.joined(separator: ", ") : names.prefix(2).joined(separator: ", ") + " +\(names.count - 2)"
    }
}

enum Lanes {
    /// One lane per time zone and working-hours pair. Your lane first, then east to west.
    static func groups(_ participants: [Participant], at date: Date) -> [LaneGroup] {
        var order: [String] = []
        var names: [String: [String]] = [:]
        var reps: [String: Participant] = [:]
        for p in participants {
            let key = "\(p.timeZone.secondsFromGMT(for: date))|\(p.workStart)|\(p.workEnd)"
            if reps[key] == nil {
                order.append(key)
                reps[key] = p
            }
            names[key, default: []].append(p.isMe ? "You" : p.firstName)
        }
        let groups = order.compactMap { key -> LaneGroup? in
            guard let rep = reps[key] else { return nil }
            return LaneGroup(id: key, names: names[key] ?? [], participant: rep)
        }
        return groups.sorted { a, b in
            if a.includesMe != b.includesMe { return a.includesMe }
            return a.timeZone.secondsFromGMT(for: date) > b.timeZone.secondsFromGMT(for: date)
        }
    }
}

/// Names pinned on the left; each lane runs across the day with working hours as a blue bar and the lane's own clock
/// underneath. Drag the lanes under the fixed blue line; the time under it is `minutes` (after your midnight),
/// snapped to 15 minutes. Light blue columns show the best shared stretch.
struct LanesTimeline: View {
    let participants: [Participant]
    let day: Date
    let best: BestWindow?
    let clock: Clock
    @Binding var minutes: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(x: 0)
    @State private var userScrolling = false

    static let perHour: CGFloat = 40
    static let rowHeight: CGFloat = 62
    static let nameWidth: CGFloat = 112

    private var perMinute: CGFloat { Self.perHour / 60 }
    private var trackWidth: CGFloat { Self.perHour * 24 }

    var body: some View {
        let at = day.addingTimeInterval(minutes * 60)
        let groups = Lanes.groups(participants, at: at)
        let height = CGFloat(max(1, groups.count)) * Self.rowHeight
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 0) {
                ForEach(groups) { g in nameCell(g, at: at) }
            }
            .frame(width: Self.nameWidth)
            GeometryReader { geo in
                let half = geo.size.width / 2
                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        ForEach(best?.ranges ?? [], id: \.self) { r in
                            let a = xOf(r.start)
                            let b = xOf(r.end)
                            Rectangle()
                                .fill(Theme.sharedFill)
                                .overlay(alignment: .leading) { Rectangle().fill(Theme.sharedEdge).frame(width: 1) }
                                .overlay(alignment: .trailing) { Rectangle().fill(Theme.sharedEdge).frame(width: 1) }
                                .frame(width: max(2, b - a), height: height)
                                .offset(x: half + a)
                        }
                        VStack(spacing: 0) {
                            ForEach(groups) { g in lane(g, half: half) }
                        }
                    }
                    .frame(width: trackWidth + half * 2, height: height, alignment: .topLeading)
                }
                .scrollPosition($position)
                // With half-width pads, contentOffset.x is the point on the day under the blue line.
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
                    guard userScrolling else { return }
                    let raw = Double(x / perMinute)
                    let snapped = min(1425, max(0, (raw / 15).rounded() * 15))
                    if snapped != minutes { minutes = snapped }
                }
                .onScrollPhaseChange { _, phase in
                    userScrolling = phase == .interacting || phase == .decelerating
                    if phase == .idle { scroll(animated: true) }
                }
                .onAppear { scroll(animated: false) }
                .overlay(alignment: .topLeading) {
                    Rectangle()
                        .fill(Theme.accent)
                        .frame(width: 2, height: height + 8)
                        .offset(x: half - 1, y: -4)
                        .allowsHitTesting(false)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Time to try. Swipe up or down to move it by 15 minutes.")
                .accessibilityValue(clock.time(at))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: minutes = min(1425, minutes + 15)
                    case .decrement: minutes = max(0, minutes - 15)
                    @unknown default: break
                    }
                    scroll(animated: false)
                }
            }
            .frame(height: height)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: Int(minutes) / 60)
    }

    private func xOf(_ date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(day) / 60) * perMinute
    }

    private func scroll(animated: Bool) {
        let x = CGFloat(minutes) * perMinute
        if animated && !reduceMotion {
            withAnimation(.snappy) { position.scrollTo(x: x) }
        } else {
            position.scrollTo(x: x)
        }
    }

    private func nameCell(_ g: LaneGroup, at date: Date) -> some View {
        let stage = TimeMath.stage(for: g.participant, at: date)
        let offset = TimeMath.offsetMinutes(of: g.timeZone, from: .current, at: date)
        let shift = TimeMath.dayShift(date, tz: g.timeZone, base: .current)
        let zone = clock.zoneLabel(g.timeZone, at: date) + (g.includesMe || offset == 0 ? "" : " " + TimeMath.offsetLabel(offset))
        let time = clock.time(date, in: g.timeZone) + (shift == 0 ? "" : " " + clock.weekday(date, in: g.timeZone))
        return VStack(alignment: .leading, spacing: 1) {
            Text(g.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(zone)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Text(time)
                .font(.footnote.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(stage.kind == .work ? Theme.ink : Theme.muted)
            Text(stage.kind == .work ? "Working" : stage.word)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
        }
        .padding(.trailing, 8)
        .frame(width: Self.nameWidth, height: Self.rowHeight, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func lane(_ g: LaneGroup, half: CGFloat) -> some View {
        let work = Shared.ranges([g.participant], day: day)
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: trackWidth + half * 2, height: Self.rowHeight)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.chip)
                .frame(width: trackWidth, height: 22)
                .offset(x: half, y: 12)
            ForEach(work, id: \.self) { r in
                let a = xOf(r.start)
                let b = xOf(r.end)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Theme.accentSoft)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Theme.accent, lineWidth: 1.5))
                    .frame(width: max(4, b - a), height: 22)
                    .offset(x: half + a, y: 12)
            }
            ForEach(hourLabels(g), id: \.x) { item in
                Text(item.text)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 30)
                    .offset(x: half + item.x - 15, y: 38)
            }
        }
        .accessibilityHidden(true)
    }

    /// The lane's own clock: a label every three local hours, placed at your hour.
    struct HourLabel: Hashable {
        let x: CGFloat
        let text: String
    }

    private func hourLabels(_ g: LaneGroup) -> [HourLabel] {
        var out: [HourLabel] = []
        for h in 0...24 {
            let date = day.addingTimeInterval(TimeInterval(h * 3600))
            let local = TimeMath.minutesOfDay(date, in: g.timeZone)
            guard local % 180 == 0 else { continue }
            let lh = local / 60
            let text: String
            if clock.use24 {
                text = String(format: "%02d", lh)
            } else {
                text = "\((lh + 11) % 12 + 1)\(lh < 12 ? "a" : "p")"
            }
            out.append(HourLabel(x: CGFloat(h) * Self.perHour, text: text))
        }
        return out
    }
}
