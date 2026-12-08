import EventKit
import SwiftUI
import UIKit

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60

    @State private var trying: Meeting? = nil
    @State private var placing: Person? = nil
    @State private var showSettings = false

    private var clock: Clock { Clock(use24: use24) }
    private var me: Participant { Participant(meWorkStart: myStart, workEnd: myEnd) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(clock.dayTitle(.now))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 4)

                    ForEach(ClockChanges.notices(for: model.people, clock: clock)) { n in
                        ClockChangeBanner(text: n.text)
                    }

                    if !model.isCalendarAuthorized {
                        CalendarAccessCard(status: model.calendarStatus) {
                            Task { await model.requestCalendar() }
                        }
                    } else {
                        meetingsList
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .refreshable { await model.refreshAsync() }
            .fullScreenCover(item: $trying) { m in
                FindTimeSheet(meeting: m)
            }
            .sheet(item: $placing) { p in
                PersonEditor(person: p)
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    @ViewBuilder
    private var meetingsList: some View {
        let cal = Calendar.current
        let today = model.meetings.filter { cal.isDateInToday($0.start) }
        let tomorrow = model.meetings.filter { cal.isDateInTomorrow($0.start) }
        if today.isEmpty {
            Text("No more meetings today.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        }
        ForEach(today) { m in card(m) }
        if !tomorrow.isEmpty {
            Text("Tomorrow")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 8)
                .padding(.horizontal, 4)
            ForEach(tomorrow) { m in card(m) }
        }
    }

    private func card(_ m: Meeting) -> some View {
        MeetingCard(meeting: m,
                    insight: Insights.insight(for: m, people: model.people, me: me, clock: clock),
                    me: me,
                    clock: clock,
                    isPast: m.end < .now,
                    onTry: { trying = m },
                    onCopy: {
                        let ins = Insights.insight(for: m, people: model.people, me: me, clock: clock)
                        UIPasteboard.general.string = Insights.copyText(title: m.title, at: m.start,
                                                                        participants: [me] + ins.placed.map { $0.participant },
                                                                        clock: clock, zulu: zulu)
                    },
                    onPlace: { a in
                        let tz = model.zoneHint(email: a.email, name: a.name) ?? TimeZone.current.identifier
                        placing = Person(name: a.name, city: Cities.displayName(for: tz), timeZoneID: tz,
                                         emails: a.email.map { [$0] } ?? [])
                    })
    }
}

struct CalendarAccessCard: View {
    let status: EKAuthorizationStatus
    let onAsk: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("See everyone's time in your meetings")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Overlap reads your calendar on this iPhone to show each attendee's local time. Nothing leaves your phone.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if status == .notDetermined {
                Button(action: onAsk) {
                    Text("Show my meetings").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .font(.headline)
            } else {
                Text("Calendar access is off. Turn it on in Settings, Apps, Overlap, Calendars.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.flag)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Open Settings").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .card()
    }
}

struct ClockChangeBanner: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock.arrow.2.circlepath")
                .foregroundStyle(Theme.flag)
                .accessibilityHidden(true)
            (Text("Clock change ahead. ").bold() + Text(text))
                .font(.footnote)
                .foregroundStyle(Color(hex: 0x5A3008))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.flagSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.flagLine))
    }
}
