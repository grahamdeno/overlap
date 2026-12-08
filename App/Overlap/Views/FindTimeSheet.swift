import EventKit
import EventKitUI
import SwiftUI
import UIKit

/// Find a time: each person's working day is a pane on one timeline, the best window shows in amber behind them,
/// and a strip under the slider prints how many people are in hours each hour.
/// Opens full screen from a meeting (its attendees) or from People (everyone).
struct FindTimeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60

    let meeting: Meeting?
    /// True when shown as the Find a time tab rather than opened from a meeting.
    var asTab: Bool = false
    @State private var minutes: Double
    @State private var copied = false
    @State private var making = false

    /// The timeline runs from 6 am to 10 pm your time.
    private let fromMinute = 6 * 60
    private let toMinute = 22 * 60

    init(meeting: Meeting?, asTab: Bool = false) {
        self.meeting = meeting
        self.asTab = asTab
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
                    readout(participants: participants, start: start)
                }
                .padding(16)
            }
            // The timeline and buttons sit at the bottom, where the thumb reaches (Graham, Dec 8 2026).
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 10) {
                    buttons(participants: participants, start: start)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Slide your day under the line")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                        DayTimeline(participants: participants, day: day, fromMinute: fromMinute, toMinute: toMinute,
                                    best: BestWindow.find(participants, day: day, fromMinute: fromMinute, toMinute: toMinute),
                                    clock: clock, minutes: $minutes)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .background(Theme.card.shadow(.drop(color: Theme.ink.opacity(0.08), radius: 6, y: -2)))
            }
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle(meeting?.title ?? "Find a time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !asTab {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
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
        .tint(Theme.accent)
    }

    private func header(participants: [Participant], start: Date, day: Date) -> some View {
        let count = Shared.count(participants, at: start)
        let all = count == participants.count
        let best = BestWindow.find(participants, day: day, fromMinute: fromMinute, toMinute: toMinute)
        return VStack(alignment: .leading, spacing: 4) {
            Text(participants.count == 1 ? "Just you" : "\(participants.count) people")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
            Text(clock.time(start))
                .font(.system(size: 52, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6)
            Text(all ? "Everyone in working hours" : "\(count) of \(participants.count) in working hours")
                .font(.headline)
                .foregroundStyle(all ? Theme.sharedInk : Theme.accentDeep)
            if let best, participants.count > 1 {
                Text(best.count == participants.count
                     ? "Shared by everyone: \(Shared.text(best.ranges, clock: clock))"
                     : "Best: \(Shared.text(best.ranges, clock: clock)), \(best.count) of \(participants.count)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
                        .foregroundStyle(stage.kind == .work ? Theme.calmMark : Theme.muted)
                        .accessibilityHidden(true)
                    Text(p.isMe ? "You" : p.firstName)
                        .font(.body.weight(.semibold))
                    Text(stage.word)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    Spacer(minLength: 4)
                    Text(clock.time(start, in: p.timeZone) + (shift == 0 ? "" : " " + clock.weekday(start, in: p.timeZone)))
                        .font(.body.weight(.bold))
                        .monospacedDigit()
                }
                .foregroundStyle(Theme.ink)
                .accessibilityElement(children: .combine)
            }
        }
        .card()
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
