import EventKit
import EventKitUI
import SwiftUI
import UIKit

/// Find a time, on navy: each person's working day is a frosted pane, the best window glows amber behind them,
/// and a strip under the slider prints how many people are in hours each hour.
/// Opens full screen from a meeting (its attendees) or from People (everyone).
struct FindTimeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60

    let meeting: Meeting?
    @State private var minutes: Double
    @State private var copied = false
    @State private var making = false

    /// The timeline runs from 6 am to 10 pm your time.
    private let fromMinute = 6 * 60
    private let toMinute = 22 * 60

    init(meeting: Meeting?) {
        self.meeting = meeting
        let start: Int
        if let meeting {
            start = TimeMath.minutesOfDay(meeting.start, in: .current)
        } else {
            let now = TimeMath.minutesOfDay(.now, in: .current)
            start = ((now + 29) / 30) * 30
        }
        _minutes = State(initialValue: Double(min(max(start, 6 * 60), 21 * 60 + 45)))
    }

    private var clock: Clock { Clock(use24: use24) }
    private var duration: TimeInterval { max(meeting?.duration ?? 1800, 900) }

    var body: some View {
        let me = Participant(meWorkStart: myStart, workEnd: myEnd)
        let others: [Participant]
        if let meeting {
            others = Insights.insight(for: meeting, people: model.people, me: me, clock: clock).placed.map { $0.participant }
        } else {
            others = model.people.map(Participant.init(person:))
        }
        let participants = [me] + others
        let day = Calendar.current.startOfDay(for: meeting?.start ?? .now)
        let start = day.addingTimeInterval(minutes * 60)

        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header(participants: participants, start: start, day: day)
                    PaneTimeline(participants: participants, day: day, selected: start,
                                 fromMinute: fromMinute, toMinute: toMinute, reduceTransparency: reduceTransparency)
                    sliderBlock(participants: participants, day: day, start: start)
                    readout(participants: participants, start: start)
                    buttons(participants: participants, start: start)
                }
                .padding(16)
            }
            .background(Theme.navy.ignoresSafeArea())
            .navigationTitle(meeting?.title ?? "Find a time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.navy, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: minutes) { _, _ in copied = false }
            .sheet(isPresented: $making) {
                EventEditor(store: model.calendar.store,
                            title: meeting?.title ?? "",
                            start: start,
                            end: start.addingTimeInterval(duration),
                            notes: Insights.copyText(title: nil, at: start, participants: participants, clock: clock, zulu: zulu))
                    .ignoresSafeArea()
            }
        }
        .environment(\.colorScheme, .dark)
        .tint(.white)
    }

    private func header(participants: [Participant], start: Date, day: Date) -> some View {
        let count = Shared.count(participants, at: start)
        let all = count == participants.count
        let best = BestWindow.find(participants, day: day, fromMinute: fromMinute, toMinute: toMinute)
        return VStack(alignment: .leading, spacing: 4) {
            Text(participants.count == 1 ? "Just you" : "\(participants.count) people")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.navySoft)
            Text(clock.time(start))
                .font(.system(size: 52, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
            Text(all ? "Everyone in working hours" : "\(count) of \(participants.count) in working hours")
                .font(.headline)
                .foregroundStyle(all ? Theme.shared : .white)
            if let best, participants.count > 1 {
                Text(best.count == participants.count
                     ? "Shared by everyone: \(Shared.text(best.ranges, clock: clock))"
                     : "Best: \(Shared.text(best.ranges, clock: clock)), \(best.count) of \(participants.count)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.navySoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func sliderBlock(participants: [Participant], day: Date, start: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Slider(value: Binding(get: { minutes }, set: { minutes = ($0 / 15).rounded() * 15 }),
                   in: Double(fromMinute)...Double(toMinute - 15), step: 15)
                .accessibilityLabel("Time to try")
                .accessibilityValue(clock.time(start))
                .sensoryFeedback(.selection, trigger: Int(minutes) / 60)
            GlowStrip(participants: participants, day: day, fromMinute: fromMinute, toMinute: toMinute)
            Text("The number in each hour is how many people are in working hours. Brighter amber means more people.")
                .font(.caption)
                .foregroundStyle(Theme.navySoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readout(participants: [Participant], start: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(participants) { p in
                let stage = TimeMath.stage(for: p, at: start)
                let shift = TimeMath.dayShift(start, tz: p.timeZone, base: .current)
                HStack(spacing: 10) {
                    Image(systemName: stage.symbol)
                        .frame(width: 22)
                        .foregroundStyle(stage.kind == .work ? Theme.shared : Theme.navySoft)
                        .accessibilityHidden(true)
                    Text(p.isMe ? "You" : p.firstName)
                        .font(.body.weight(.semibold))
                    Text(stage.word)
                        .font(.subheadline)
                        .foregroundStyle(Theme.navySoft)
                    Spacer(minLength: 4)
                    Text(clock.time(start, in: p.timeZone) + (shift == 0 ? "" : " " + clock.weekday(start, in: p.timeZone)))
                        .font(.body.weight(.bold))
                        .monospacedDigit()
                }
                .foregroundStyle(.white)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(reduceTransparency ? AnyShapeStyle(Theme.navyPane) : AnyShapeStyle(.ultraThinMaterial))
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.18)))
    }

    private func buttons(participants: [Participant], start: Date) -> some View {
        HStack(spacing: 10) {
            Button {
                UIPasteboard.general.string = Insights.copyText(title: meeting?.title, at: start,
                                                                participants: participants, clock: clock, zulu: zulu)
                copied = true
            } label: {
                Text(copied ? "Copied" : "Copy times").frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.bordered)
            Button { making = true } label: {
                Text("Make the event").frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(!model.isCalendarAuthorized)
        }
        .font(.headline)
        .foregroundStyle(.white)
    }
}

/// The best stretch of the day: where the most people are in working hours at once (at least two).
struct BestWindow {
    let count: Int
    let ranges: [TimeRange]

    static func find(_ participants: [Participant], day: Date, fromMinute: Int, toMinute: Int) -> BestWindow? {
        guard participants.count > 1 else { return nil }
        let start = Calendar.current.startOfDay(for: day)
        var counts: [Int] = []
        var m = fromMinute
        while m < toMinute {
            counts.append(Shared.count(participants, at: start.addingTimeInterval(TimeInterval((m + 15) * 60))))
            m += 30
        }
        guard let top = counts.max(), top >= 2 else { return nil }
        var ranges: [TimeRange] = []
        var runStart: Int? = nil
        for (i, c) in counts.enumerated() {
            let slot = fromMinute + i * 30
            if c == top, runStart == nil { runStart = slot }
            if c != top, let s = runStart {
                ranges.append(TimeRange(start: start.addingTimeInterval(TimeInterval(s * 60)),
                                        end: start.addingTimeInterval(TimeInterval(slot * 60))))
                runStart = nil
            }
        }
        if let s = runStart {
            ranges.append(TimeRange(start: start.addingTimeInterval(TimeInterval(s * 60)),
                                    end: start.addingTimeInterval(TimeInterval(toMinute * 60))))
        }
        return BestWindow(count: top, ranges: ranges)
    }
}

/// One lane per person; their working hours are a frosted pane. The best window glows amber behind all lanes.
struct PaneTimeline: View {
    let participants: [Participant]
    let day: Date
    let selected: Date
    let fromMinute: Int
    let toMinute: Int
    let reduceTransparency: Bool

    var body: some View {
        let best = BestWindow.find(participants, day: day, fromMinute: fromMinute, toMinute: toMinute)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .topLeading) {
                    ForEach(best?.ranges ?? [], id: \.self) { r in
                        let a = Shared.fraction(r.start, day: day, fromMinute: fromMinute, toMinute: toMinute)
                        let b = Shared.fraction(r.end, day: day, fromMinute: fromMinute, toMinute: toMinute)
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Theme.shared.opacity(0.24))
                            .shadow(color: Theme.shared.opacity(0.5), radius: 12)
                            .frame(width: max(6, w * (b - a)), height: geo.size.height)
                            .offset(x: w * a)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(participants) { p in
                            lane(p, width: w)
                        }
                    }
                    let x = w * Shared.fraction(selected, day: day, fromMinute: fromMinute, toMinute: toMinute)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(.white)
                        .frame(width: 2, height: geo.size.height + 8)
                        .offset(x: min(max(0, x - 1), w - 2), y: -4)
                }
            }
            .frame(height: CGFloat(participants.count) * 34 + CGFloat(max(0, participants.count - 1)) * 10)
            HStack {
                ForEach(Array(["6a", "10a", "2p", "6p", "10p"].enumerated()), id: \.offset) { pair in
                    Text(pair.element)
                    if pair.offset < 4 { Spacer(minLength: 0) }
                }
            }
            .font(.caption2)
            .foregroundStyle(Theme.navySoft)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.14)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(best: best))
    }

    @ViewBuilder
    private func lane(_ p: Participant, width w: CGFloat) -> some View {
        let ranges = Shared.ranges([p], day: day, fromMinute: fromMinute, toMinute: toMinute)
        let on = TimeMath.stage(for: p, at: selected).kind == .work
        ZStack(alignment: .topLeading) {
            Color.clear.frame(height: 34)
            if ranges.isEmpty {
                Text("\(p.isMe ? "You" : p.firstName): outside 6 am to 10 pm")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.navySoft)
                    .frame(height: 34)
            }
            ForEach(Array(ranges.enumerated()), id: \.offset) { pair in
                let a = Shared.fraction(pair.element.start, day: day, fromMinute: fromMinute, toMinute: toMinute)
                let b = Shared.fraction(pair.element.end, day: day, fromMinute: fromMinute, toMinute: toMinute)
                Text(pair.offset == 0 ? (p.isMe ? "You" : p.firstName) : "")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(width: max(8, w * (b - a)), height: 34, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(paneStyle(on: on))
                    }
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(on ? 0.5 : 0.28)))
                    .offset(x: w * a)
            }
        }
    }

    private func paneStyle(on: Bool) -> AnyShapeStyle {
        if reduceTransparency { return AnyShapeStyle(on ? Color(hex: 0x3A4A72) : Theme.navyPane) }
        return on ? AnyShapeStyle(Color.white.opacity(0.26)) : AnyShapeStyle(Color.white.opacity(0.12))
    }

    private func accessibilityText(best: BestWindow?) -> String {
        guard let best else { return "No time when two or more people are in working hours." }
        return "Best window: \(best.count) of \(participants.count) in working hours."
    }
}

/// Hour cells from 6 am to 10 pm. Each prints its head count; amber brightness only repeats it.
struct GlowStrip: View {
    let participants: [Participant]
    let day: Date
    let fromMinute: Int
    let toMinute: Int

    var body: some View {
        let start = Calendar.current.startOfDay(for: day)
        let total = max(1, participants.count)
        HStack(spacing: 2) {
            ForEach(Array(stride(from: fromMinute, to: toMinute, by: 60)), id: \.self) { m in
                let n = Shared.count(participants, at: start.addingTimeInterval(TimeInterval((m + 30) * 60)))
                let level = Double(n) / Double(total)
                Text("\(n)")
                    .font(.caption2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(level >= 0.6 ? Theme.navy : .white)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Theme.shared.opacity(0.06 + 0.94 * level)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Apple's own event editor. The person reviews and saves it there; Overlap never saves events itself.
struct EventEditor: UIViewControllerRepresentable {
    let store: EKEventStore
    let title: String
    let start: Date
    let end: Date
    let notes: String
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let vc = EKEventEditViewController()
        vc.eventStore = store
        let draft = EKEvent(eventStore: store)
        draft.title = title
        draft.startDate = start
        draft.endDate = end
        draft.notes = notes
        draft.calendar = store.defaultCalendarForNewEvents
        vc.event = draft
        vc.editViewDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: () -> Void
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            dismiss()
        }
    }
}
