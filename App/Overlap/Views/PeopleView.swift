import SwiftUI
import UIKit

struct PeopleView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60

    @State private var input = ""
    @State private var scrubMinutes: Double? = nil
    @State private var editing: Person? = nil
    @State private var showSettings = false
    @State private var showFind = false
    @State private var copied = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                content(now: context.date)
            }
            .background(Theme.ground)
            .navigationTitle("People")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showFind = true } label: { Label("Find a time", systemImage: "rectangle.on.rectangle") }
                        .labelStyle(.titleAndIcon)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .sheet(item: $editing) { person in
                PersonEditor(person: person)
            }
            .fullScreenCover(isPresented: $showFind) { FindTimeSheet(meeting: nil) }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    private var clock: Clock { Clock(use24: use24) }
    private var me: Participant { Participant(meWorkStart: myStart, workEnd: myEnd) }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let day = Calendar.current.startOfDay(for: now)
        let nowMinutes = Double(TimeMath.minutesOfDay(now, in: .current))
        let minutes = scrubMinutes ?? nowMinutes
        let shown = day.addingTimeInterval(minutes * 60)
        let participants = [me] + model.people.map(Participant.init(person:))

        List {
            Section {
                QuickInputBar(text: $input, focused: $inputFocused)
                QuickResultView(text: input, people: model.people, clock: clock, onAdd: { name, city in
                    var p = Person(name: name, city: city.name, timeZoneID: city.timeZoneID)
                    p.workStart = 9 * 60
                    p.workEnd = 17 * 60
                    model.save(p)
                    input = ""
                    inputFocused = false
                })
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

            Section {
                ScrubControl(minutes: Binding(get: { minutes }, set: { scrubMinutes = $0 }),
                             isLive: scrubMinutes == nil,
                             label: clock.time(shown),
                             count: participants.filter { TimeMath.stage(for: $0, at: shown).kind == .work }.count,
                             total: participants.count,
                             onNow: { scrubMinutes = nil },
                             onCopy: {
                                 UIPasteboard.general.string = Insights.copyText(title: nil, at: shown, participants: participants,
                                                                                 clock: clock, zulu: zulu)
                                 copied = true
                             },
                             copied: copied)
                DayBandAxis(use24: use24)
                    .padding(.horizontal, 14)
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))

            Section {
                PersonRow(participant: me, me: me, date: shown, day: day, marker: minutes / 1440, clock: clock)
                ForEach(model.people) { person in
                    PersonRow(participant: Participant(person: person), me: me, date: shown, day: day,
                              marker: minutes / 1440, clock: clock)
                        .contentShape(Rectangle())
                        .onTapGesture { editing = person }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Edit")
                        .swipeActions {
                            Button(role: .destructive) { model.delete(person.id) } label: { Label("Delete", systemImage: "trash") }
                        }
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))

            if model.people.isEmpty {
                Section {
                    EmptyPeopleCard()
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            SuggestionsSection(onPick: { s in
                let tz = s.timeZoneID ?? TimeZone.current.identifier
                editing = Person(name: s.name, city: Cities.displayName(for: tz), timeZoneID: tz,
                                 emails: s.email.map { [$0] } ?? [])
            })
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: minutes) { _, _ in copied = false }
    }
}

struct QuickInputBar: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.cursor")
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            TextField("Add “Lena Stuttgart” or convert “4pm Lena”", text: $text)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .focused(focused)
                .submitLabel(.done)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
                    .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
    }
}

struct QuickResultView: View {
    let text: String
    let people: [Person]
    let clock: Clock
    let onAdd: (String, City) -> Void

    var body: some View {
        switch QuickInput.parse(text, people: people) {
        case .none:
            EmptyView()
        case let .add(name, city):
            let off = TimeMath.offsetMinutes(of: city.timeZone, from: .current, at: .now)
            Button { onAdd(name, city) } label: {
                HStack {
                    Image(systemName: "person.badge.plus")
                    Text("Add \(name) in \(city.name)")
                        .font(.body.weight(.semibold))
                    Spacer()
                    Text(TimeMath.offsetLabel(off)).monospacedDigit().font(.footnote.weight(.semibold))
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .foregroundStyle(.white)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        case let .convert(minutes, label, tzID):
            let tz = TimeZone(identifier: tzID) ?? .current
            let date = TimeMath.date(onDayOf: .now, minutes: minutes, in: tz)
            let shift = TimeMath.dayShift(date, tz: .current, base: tz)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(clock.time(date, in: tz)) for \(label)")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                Text("\(clock.time(date))\(shift == 0 ? "" : " " + clock.weekday(date)) for you")
                    .font(.title2.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Button("Copy") {
                    UIPasteboard.general.string = "\(clock.time(date, in: tz)) \(clock.zoneLabel(tz, at: date)) = \(clock.time(date)) \(clock.zoneLabel(.current, at: date))"
                }
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .accessibilityElement(children: .combine)
        }
    }
}

struct ScrubControl: View {
    @Binding var minutes: Double
    let isLive: Bool
    let label: String
    let count: Int
    let total: Int
    let onNow: () -> Void
    let onCopy: () -> Void
    let copied: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(isLive ? "Now" : "Trying")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    Text(label)
                        .font(.largeTitle.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                }
                Spacer()
                Text("\(count) of \(total) in hours")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accentDeep)
            }
            Slider(value: Binding(get: { minutes }, set: { minutes = ($0 / 15).rounded() * 15 }), in: 0...1425, step: 15)
                .accessibilityLabel("Time to try")
                .accessibilityValue(label)
                .sensoryFeedback(.selection, trigger: Int(minutes) / 60)
            HStack(spacing: 10) {
                Button(action: onNow) {
                    Text("Back to now").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(isLive)
                Button(action: onCopy) {
                    Text(copied ? "Copied" : "Copy times").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
            }
            .font(.subheadline.weight(.semibold))
        }
        .card()
    }
}

struct EmptyPeopleCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Add the people you schedule with")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Type a name and a city above, like “Lena Stuttgart”. Or pick someone from your invites below.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct SuggestionsSection: View {
    @Environment(AppModel.self) private var model
    let onPick: (InviteSuggestion) -> Void

    var body: some View {
        let list = model.suggestions
        if !list.isEmpty {
            Section {
                ForEach(list) { s in
                    Button { onPick(s) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.badge.plus")
                                .font(.title3)
                                .foregroundStyle(Theme.accent)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                Text(detail(s)).font(.footnote).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text("Place").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("From your invites")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
            .listRowBackground(Theme.card)
        }
    }

    private func detail(_ s: InviteSuggestion) -> String {
        let meetings = s.meetingCount == 1 ? "1 meeting" : "\(s.meetingCount) meetings"
        if let city = s.cityName { return "\(meetings) · their invites use \(city) time" }
        return meetings
    }
}
