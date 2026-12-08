import EventKit
import EventKitUI
import SwiftUI
import UIKit

/// Try another time for a meeting: drag, watch everyone's time move, then copy or make the event.
struct ScrubSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60

    let meeting: Meeting
    @State private var minutes: Double
    @State private var copied = false
    @State private var making = false

    init(meeting: Meeting) {
        self.meeting = meeting
        _minutes = State(initialValue: Double(TimeMath.minutesOfDay(meeting.start, in: .current)))
    }

    private var clock: Clock { Clock(use24: use24) }

    var body: some View {
        let me = Participant(meWorkStart: myStart, workEnd: myEnd)
        let placed = Insights.insight(for: meeting, people: model.people, me: me, clock: clock).placed.map { $0.participant }
        let participants = [me] + placed
        let day = Calendar.current.startOfDay(for: meeting.start)
        let start = day.addingTimeInterval(minutes * 60)
        let fits = Insights.fits(start: start, duration: max(meeting.duration, 900), participants: participants)
        let inHours = participants.filter { TimeMath.stage(for: $0, at: start).kind == .work }.count

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(meeting.title).font(.headline).foregroundStyle(Theme.muted)
                        Text(clock.time(start))
                            .font(.system(size: 52, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .minimumScaleFactor(0.6)
                        Text(fits ? "Everyone in working hours" : "\(inHours) of \(participants.count) in working hours")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(fits ? Theme.calm : Theme.accentDeep)
                    }
                    Slider(value: Binding(get: { minutes }, set: { minutes = ($0 / 15).rounded() * 15 }), in: 0...1425, step: 15)
                        .accessibilityLabel("Meeting start")
                        .accessibilityValue(clock.time(start))
                        .sensoryFeedback(.selection, trigger: Int(minutes) / 60)
                    DayBandAxis(use24: use24)

                    ForEach(participants) { p in
                        TryRow(participant: p, date: start, clock: clock)
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = Insights.copyText(title: meeting.title, at: start,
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
                        .disabled(!model.isCalendarAuthorized)
                    }
                    .font(.headline)
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .background(Theme.ground)
            .navigationTitle("Try another time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: minutes) { _, _ in copied = false }
            .sheet(isPresented: $making) {
                EventEditor(store: model.calendar.store,
                            title: meeting.title,
                            start: start,
                            end: start.addingTimeInterval(max(meeting.duration, 900)),
                            notes: Insights.copyText(title: nil, at: start, participants: participants, clock: clock, zulu: zulu))
                    .ignoresSafeArea()
            }
        }
    }
}

struct TryRow: View {
    let participant: Participant
    let date: Date
    let clock: Clock

    var body: some View {
        let stage = TimeMath.stage(for: participant, at: date)
        let shift = TimeMath.dayShift(date, tz: participant.timeZone, base: .current)
        HStack(spacing: 12) {
            StageBadge(stage: stage)
            VStack(alignment: .leading, spacing: 2) {
                Text(participant.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                Text("\(participant.city) · \(stage.word)").font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(clock.time(date, in: participant.timeZone))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                if shift != 0 {
                    Text(clock.weekday(date, in: participant.timeZone))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .card()
        .accessibilityElement(children: .combine)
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
